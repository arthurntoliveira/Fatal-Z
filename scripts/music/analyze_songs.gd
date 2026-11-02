extends SceneTree
## Song analyzer: finds the BPM, the first-beat offset and the sections of the
## songs in res://assets/music/ and writes them to songs.json (fields already
## set by hand are kept; use "bpm_hint" to point it at the right tempo).
##
## Run from the project folder:
##   godot --headless --path . --script res://scripts/music/analyze_songs.gd
## Add "-- --force" to analyze songs that already have a BPM.
##
## How it works: the song is decoded in code, an onset curve (how much the
## sound jumps up in each 11 ms slice) is built, the tempo is the beat period
## that best lines up with the onsets, and the offset is the phase where the
## beats land on the strongest onsets. Sections come from the loudness of each
## group of bars: quiet start = intro, loudest parts = chorus, a quiet dip
## after loud parts = breakdown, the end = outro, the rest = verse / build.

const DIR := "res://assets/music/"
const META_PATH := "res://assets/music/songs.json"
const RATE := 22050
const HOP := 256
const MIN_BPM := 70.0
const MAX_BPM := 220.0


func _initialize() -> void:
	var force := "--force" in OS.get_cmdline_user_args()
	var meta := {}
	if FileAccess.file_exists(META_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if parsed is Dictionary:
			meta = parsed
	for f in DirAccess.get_files_at(DIR):
		var file := f.trim_suffix(".import")
		if file != f or not (file.get_extension().to_lower() in ["ogg", "mp3", "wav"]):
			continue
		var info: Dictionary = meta.get(file, {})
		if info.has("bpm") and not force:
			print("skip (has bpm): ", file)
			continue
		var stream := load(DIR + file) as AudioStream
		if stream == null:
			continue
		print("analyzing ", file, " (", snappedf(stream.get_length(), 0.1), " s)")
		var mono := _decode(stream)
		var onset := _onsets(mono)
		var hint := float(info.get("bpm_hint", 0.0))
		var bpm := _refine(onset, _tempo(onset, hint))
		var offset := _offset(onset, bpm)
		var sections := _sections(mono, bpm, offset, stream.get_length())
		info["bpm"] = snappedf(bpm, 0.01)
		info["offset"] = snappedf(offset, 0.001)
		info["beats_per_bar"] = int(info.get("beats_per_bar", 4))
		if not info.has("sections") or force:
			info["sections"] = sections
		if not info.has("preview"):
			info["preview"] = _preview(sections, bpm, offset)
		meta[file] = info
		print("  bpm %.2f  offset %.3f s  sections %s" % [bpm, offset, str(sections)])
	var out := FileAccess.open(META_PATH, FileAccess.WRITE)
	out.store_string(JSON.stringify(meta, "\t"))
	out.close()
	print("wrote ", META_PATH)
	quit()


## Whole song as mono samples at RATE.
func _decode(stream: AudioStream) -> PackedFloat32Array:
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	var mix_rate := AudioServer.get_mix_rate()
	var step := mix_rate / RATE
	var total := int(stream.get_length() * mix_rate)
	var out := PackedFloat32Array()
	out.resize(int(total / step) + 1)
	var n := 0
	var acc := 0.0
	var got := 0
	while got < total:
		var buf: PackedVector2Array = pb.mix_audio(1.0, 8192)
		for v in buf:
			acc += 1.0
			if acc >= step:
				acc -= step
				if n < out.size():
					out[n] = (v.x + v.y) * 0.5
					n += 1
		got += buf.size()
	out.resize(n)
	return out


## Onset strength per hop: positive jumps of the high-passed energy.
func _onsets(mono: PackedFloat32Array) -> PackedFloat32Array:
	var count := mono.size() / HOP
	var energy := PackedFloat32Array()
	energy.resize(count)
	for i in count:
		var e := 0.0
		var base := i * HOP
		for k in range(1, HOP):
			var d := mono[base + k] - mono[base + k - 1]
			e += d * d
		energy[i] = log(1.0 + 1000.0 * e)
	var onset := PackedFloat32Array()
	onset.resize(count)
	for i in range(1, count):
		onset[i] = maxf(energy[i] - energy[i - 1], 0.0)
	# Remove the slow trend so loud sections do not dominate.
	var out := PackedFloat32Array()
	out.resize(count)
	var win := 40
	var sum := 0.0
	for i in count:
		sum += onset[i]
		if i >= win:
			sum -= onset[i - win]
		out[i] = maxf(onset[i] - sum / mini(i + 1, win), 0.0)
	return out


## Beat period that best lines up with the onsets (autocorrelation, with the
## double tempo counted in, then refined). hint > 0 prefers the closest octave.
func _tempo(full: PackedFloat32Array, hint: float) -> float:
	var hops_per_s := float(RATE) / HOP
	# A minute from the middle of the song is enough (and keeps it fast).
	var span := int(60.0 * hops_per_s)
	var start := maxi(int(full.size() / 2.0) - span / 2, 0)
	var onset := full.slice(start, mini(start + span, full.size()))
	var best := 0.0
	var best_bpm := 120.0
	var bpm := MIN_BPM
	while bpm <= MAX_BPM:
		var lag := hops_per_s * 60.0 / bpm
		var score := _autocorr(onset, lag) + 0.5 * _autocorr(onset, lag * 2.0) + 0.25 * _autocorr(onset, lag * 4.0)
		if hint > 0.0:
			score *= 1.0 / (1.0 + absf(log(bpm / hint)) * 4.0)
		if score > best:
			best = score
			best_bpm = bpm
		bpm += 0.5
	# Fine search around the winner.
	var center := best_bpm
	bpm = center - 0.5
	while bpm <= center + 0.5:
		var lag := hops_per_s * 60.0 / bpm
		var score := _autocorr(onset, lag) + 0.5 * _autocorr(onset, lag * 2.0) + 0.25 * _autocorr(onset, lag * 4.0)
		if hint > 0.0:
			score *= 1.0 / (1.0 + absf(log(bpm / hint)) * 4.0)
		if score > best:
			best = score
			best_bpm = bpm
		bpm += 0.05
	return best_bpm


func _autocorr(onset: PackedFloat32Array, lag: float) -> float:
	var s := 0.0
	var n := onset.size()
	var i := 0
	while i + lag + 1 < n:
		var j := i + lag
		var j0 := int(j)
		var f := j - j0
		s += onset[i] * (onset[j0] * (1.0 - f) + onset[j0 + 1] * f)
		i += 1
	return s / maxf(n - lag, 1.0)


## Fine tempo: the BPM near the estimate whose beat grid, at its best phase,
## lands on the most onsets over the WHOLE song (a small error drifts a lot
## over minutes, so this is far more precise than a slice of the song).
func _refine(onset: PackedFloat32Array, estimate: float) -> float:
	var best := -1.0
	var best_bpm := estimate
	var bpm := estimate - 2.0
	while bpm <= estimate + 2.0:
		var s := _comb(onset, bpm, _offset(onset, bpm))
		if s > best:
			best = s
			best_bpm = bpm
		bpm += 0.05
	return best_bpm


func _comb(onset: PackedFloat32Array, bpm: float, offset: float) -> float:
	var hops_per_s := float(RATE) / HOP
	var period := hops_per_s * 60.0 / bpm
	var s := 0.0
	var t := offset * hops_per_s
	while t < onset.size() - 1:
		s += onset[int(round(t))]
		t += period
	return s


## Seconds to the first beat: the phase where beats hit the strongest onsets.
func _offset(onset: PackedFloat32Array, bpm: float) -> float:
	var hops_per_s := float(RATE) / HOP
	var period := hops_per_s * 60.0 / bpm
	var best := -1.0
	var best_phase := 0.0
	var phase := 0.0
	while phase < period:
		var s := 0.0
		var t := phase
		while t < onset.size() - 1:
			var k := int(round(t))
			s += onset[k] + 0.5 * (onset[maxi(k - 1, 0)] + onset[mini(k + 1, onset.size() - 1)])
			t += period
		if s > best:
			best = s
			best_phase = phase
		phase += 0.25
	return best_phase / hops_per_s


## Section plan [[name, bar], ...] from the loudness of 4-bar blocks.
func _sections(mono: PackedFloat32Array, bpm: float, offset: float, length: float) -> Array:
	var bar := 60.0 / bpm * 4.0
	var bars := int((length - offset) / bar)
	var block := 4
	var blocks := bars / block
	var loud := PackedFloat32Array()
	loud.resize(blocks)
	for b in blocks:
		var s0 := int((offset + b * block * bar) * RATE)
		var s1 := mini(int((offset + (b + 1) * block * bar) * RATE), mono.size())
		var e := 0.0
		var i := s0
		while i < s1:
			e += mono[i] * mono[i]
			i += 16
		loud[b] = sqrt(e / maxf((s1 - s0) / 16.0, 1.0))
	var sorted := Array(loud)
	sorted.sort()
	var lo: float = sorted[int(sorted.size() * 0.3)]
	var hi: float = sorted[int(sorted.size() * 0.7)]
	var names: Array[String] = []
	for b in blocks:
		var v := loud[b]
		var name := "verse"
		if v >= hi:
			name = "chorus"
		elif v <= lo:
			name = "breakdown"
		names.append(name)
	# Quiet start = intro, quiet end = outro, loud-ish just before a chorus = build.
	var i := 0
	while i < blocks and names[i] != "chorus" and i < 4:
		if names[i] == "breakdown" or i == 0:
			names[i] = "intro"
		i += 1
	if blocks > 0:
		names[blocks - 1] = "outro"
	for b in range(1, blocks - 1):
		if names[b] == "verse" and names[b + 1] == "chorus":
			names[b] = "build"
		if names[b] == "breakdown" and not ("chorus" in names.slice(0, b)):
			names[b] = "verse"
	var plan: Array = []
	for b in blocks:
		if plan.is_empty() or plan[-1][0] != names[b]:
			plan.append([names[b], b * block])
	return plan


func _preview(sections: Array, bpm: float, offset: float) -> float:
	for s in sections:
		if s[0] == "chorus":
			return snappedf(offset + int(s[1]) * 60.0 / bpm * 4.0, 0.01)
	return 0.0
