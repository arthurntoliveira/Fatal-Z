class_name SongLibrary
extends RefCounted
## The playlist: every .ogg / .mp3 / .wav in res://assets/music/.
##
## Optional metadata per file in res://assets/music/songs.json:
##   {
##     "my_song.ogg": {
##       "title": "My Song", "artist": "Someone",
##       "bpm": 140, "offset": 0.12,          (seconds until the first beat)
##       "beats_per_bar": 4,
##       "preview": 42.0,                     (seconds; where the hub preview starts)
##       "sections": [["intro", 0], ["verse", 8], ["chorus", 24, 1.1], ...]
##     }
##   }
## Sections are [name, starting bar] or [name, bar, intensity]. Without them a
## standard structure is laid over the song length. Section names with a
## default intensity: intro, verse, build, chorus, bridge, breakdown, drop,
## outro. "breakdown" brings a mini-boss.

const DIR := "res://assets/music/"
const META_PATH := "res://assets/music/songs.json"
const EXTENSIONS := ["ogg", "mp3", "wav"]
const INTENSITY := {"intro": 0.2, "verse": 0.5, "build": 0.75, "chorus": 1.0, "bridge": 0.45,
	"breakdown": 0.35, "drop": 1.15, "outro": 0.3}

static func songs() -> Array[Dictionary]:
	var meta := _load_meta()
	var out: Array[Dictionary] = []
	var seen := {}
	if DirAccess.dir_exists_absolute(DIR):
		var files := DirAccess.get_files_at(DIR)
		files.sort()
		for f in files:
			var file := f.trim_suffix(".import").trim_suffix(".remap")
			if seen.has(file) or not (file.get_extension().to_lower() in EXTENSIONS):
				continue
			seen[file] = true
			var stream := load(DIR + file) as AudioStream
			if stream == null:
				continue
			out.append(_make_song(file, stream, meta.get(file, {})))
	return out


## Stream of a song.
static func stream_for(song: Dictionary) -> AudioStream:
	return song.stream


static func _make_song(id: String, stream: AudioStream, info: Dictionary) -> Dictionary:
	var length := stream.get_length()
	var song := {
		"id": id,
		"title": String(info.get("title", id.get_basename().replace("_", " ").capitalize())),
		"artist": String(info.get("artist", "Unknown artist")),
		"stream": stream,
		"bpm": float(info.get("bpm", 120.0)),
		"bpm_known": info.has("bpm"),
		"offset": float(info.get("offset", 0.0)),
		"beats_per_bar": int(info.get("beats_per_bar", 4)),
		"length": length,
		"preview": float(info.get("preview", length * 0.3)),
	}
	song["sections"] = _sections(info.get("sections", []), song)
	return song


## Sections as [{name, start, end, intensity, boss}] in seconds from the song start.
static func _sections(raw: Array, song: Dictionary) -> Array[Dictionary]:
	var bar := 60.0 / float(song.bpm) * int(song.beats_per_bar)
	var plan: Array = []
	if raw.is_empty():
		var total := int((float(song.length) - float(song.offset)) / bar)
		plan.append(["intro", 0])
		var used := 8
		var cycle := [["verse", 16], ["build", 8], ["chorus", 16]]
		var k := 0
		while used + int(cycle[k % 3][1]) + 32 <= total:
			plan.append([cycle[k % 3][0], used])
			used += int(cycle[k % 3][1])
			k += 1
		for t in [["breakdown", 8], ["chorus", 16], ["outro", 8]]:
			plan.append([t[0], used])
			used += int(t[1])
	else:
		plan = raw
	var out: Array[Dictionary] = []
	for i in plan.size():
		var entry: Array = plan[i]
		var name := String(entry[0])
		var start := float(song.offset) + int(entry[1]) * bar
		if start >= float(song.length):
			break
		var end := float(song.length)
		if i + 1 < plan.size():
			end = minf(float(song.offset) + int(plan[i + 1][1]) * bar, end)
		out.append({
			"name": name,
			"start": start,
			"end": end,
			"intensity": float(entry[2]) if entry.size() > 2 else float(INTENSITY.get(name, 0.6)),
			"boss": name == "breakdown",
		})
	if not out.is_empty():
		out[0].start = 0.0
		out[-1].end = float(song.length)
	return out


static func _load_meta() -> Dictionary:
	if not FileAccess.file_exists(META_PATH):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	return data if data is Dictionary else {}

