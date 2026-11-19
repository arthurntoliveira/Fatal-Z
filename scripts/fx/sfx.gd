extends Node
## Sound effects, registered as the "Sfx" autoload. Every sound is synthesized
## once at startup (noise, filtered thumps, swept tones), so the project needs
## no audio files and they all share one gritty, lo-fi character that sits
## under everything else.
##
##   Sfx.play(&"hit", volume_db, pitch)    one-shot from a small voice pool
##   Sfx.shot(weapon_type)                  the gun sound for a weapon type
##
## The same sound is never started twice within MIN_GAP seconds (a shotgun's
## eight pellets make one hit sound, not eight), and pitch varies a little so
## repeats do not sound robotic.

const RATE := 22050
const VOICES := 16
const MIN_GAP := 0.03
## Overall effects level.
const MASTER_DB := -7.0

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1234
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build()


func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()


func play(id: StringName, volume_db := 0.0, pitch := 1.0, vary := 0.06) -> void:
	if not _streams.has(id):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(id, -1.0)) < MIN_GAP:
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[id]
	p.volume_db = MASTER_DB + volume_db
	p.pitch_scale = maxf(pitch * randf_range(1.0 - vary, 1.0 + vary), 0.05)
	p.play()


## The shot of a weapon type (volume_db: quieter for a teammate far away).
func shot(weapon_type: String, volume_db := 0.0, alien := false) -> void:
	if alien:
		play(&"laser_heavy" if weapon_type in ["shotgun", "sawed_off", "sniper", "rocket", "grenade", "revolver"] else &"laser_light", volume_db)
		return
	var id := &"shot_light"
	match weapon_type:
		"revolver", "sniper":
			id = &"shot_heavy"
		"shotgun", "sawed_off":
			id = &"shot_shotgun"
		"rocket", "grenade":
			id = &"shot_launcher"
	play(id, volume_db)


# --- Synthesis -----------------------------------------------------------------------

func _build() -> void:
	_streams[&"laser_light"] = _render(0.24, func(t: float, _s: Dictionary) -> float:
		var phase := _sweep(t, 1800.0, 160.0, 19.0)
		var carrier := sin(TAU * phase + sin(TAU * 87.0 * t) * 2.3)
		return carrier * exp(-t * 21.0) + sin(TAU * 110.0 * t) * exp(-t * 32.0) * 0.3)
	_streams[&"laser_heavy"] = _render(0.48, func(t: float, _s: Dictionary) -> float:
		var phase := _sweep(t, 1300.0, 65.0, 12.0)
		var carrier := sin(TAU * phase + sin(TAU * 43.0 * t) * 3.7)
		return _shape(carrier * exp(-t * 11.0) + sin(TAU * 70.0 * t) * exp(-t * 15.0) * 0.6, 1.3))
	_streams[&"alien_upgrade"] = _render(0.9, func(t: float, _s: Dictionary) -> float:
		var rise := sin(TAU * _sweep(t, 90.0, 800.0, 3.0) + sin(t * 47.0) * 2.0)
		return rise * sin(PI * minf(t / 0.9, 1.0)) * exp(-t * 1.5) * 0.6)
	# City power: a part picked up, the generator repaired, the breaker thrown.
	_streams[&"part_pickup"] = _render(0.32, func(t: float, s: Dictionary) -> float:
		var clink := sin(TAU * 1480.0 * t) * exp(-t * 28.0) * 0.5 + sin(TAU * 2230.0 * t) * exp(-t * 34.0) * 0.3
		var thud := sin(TAU * _sweep(t, 220.0, 80.0, 30.0)) * exp(-t * 30.0) * 0.6
		return clink + thud + _lowpass(s, _noise(s), 0.4) * exp(-t * 80.0) * 0.3)
	_streams[&"repair"] = _render(0.95, func(t: float, s: Dictionary) -> float:
		var v := 0.0
		if t < 0.55:
			var lt := fposmod(t, 0.11)
			v += _lowpass(s, _noise(s), 0.6) * exp(-lt * 90.0) * 0.8 + _square(900.0 * t) * exp(-lt * 120.0) * 0.15
		else:
			var lt := t - 0.55
			v += sin(TAU * _sweep(lt, 160.0, 60.0, 14.0)) * exp(-lt * 10.0) * 1.1
			v += (sin(TAU * 620.0 * lt) * 0.3 + sin(TAU * 1340.0 * lt) * 0.15) * exp(-lt * 7.0)
		return _shape(v, 1.4))
	_streams[&"power_on"] = _render(2.4, func(t: float, s: Dictionary) -> float:
		# The breaker clunks, the diesel coughs a few times and catches.
		var clunk := sin(TAU * _sweep(t, 130.0, 40.0, 16.0)) * exp(-t * 14.0) * 1.2 \
			+ _lowpass(s, _noise(s), 0.3, "c") * exp(-t * 40.0) * 0.8
		var motor := 0.0
		if t > 0.3:
			var mt := t - 0.3
			var rate := lerpf(5.0, 16.0, smoothstep(0.0, 1.0, mt))
			var chug := 0.55 + 0.45 * sin(TAU * rate * mt)
			var body := _lowpass(s, _square(_sweep(mt, 22.0, 44.0, 2.0)), 0.07, "m")
			var hum := sin(TAU * 100.0 * mt) * smoothstep(0.4, 1.4, mt) * 0.25
			motor = (body * 1.6 * chug + hum) * smoothstep(0.0, 0.2, mt) * (1.0 - smoothstep(1.4, 2.1, mt))
		return _shape(clunk + motor, 1.6))
	_streams[&"shot_light"] = _render(0.2, func(t: float, s: Dictionary) -> float:
		var crack := _noise(s) * exp(-t * 60.0) * 0.9
		var thump := sin(TAU * _sweep(t, 220.0, 70.0, 25.0)) * exp(-t * 22.0) * 0.8
		return _shape(crack + thump, 1.6))
	_streams[&"shot_heavy"] = _render(0.45, func(t: float, s: Dictionary) -> float:
		var crack := _lowpass(s, _noise(s), 0.5) * exp(-t * 28.0)
		var boom := sin(TAU * _sweep(t, 160.0, 45.0, 14.0)) * exp(-t * 9.0)
		var tail := _lowpass(s, _noise(s), 0.08, "lp2") * exp(-t * 6.0) * 0.5
		return _shape(crack + boom + tail, 1.8))
	_streams[&"shot_shotgun"] = _render(0.5, func(t: float, s: Dictionary) -> float:
		var blast := _lowpass(s, _noise(s), 0.35) * exp(-t * 14.0) * 1.2
		var boom := sin(TAU * _sweep(t, 120.0, 40.0, 10.0)) * exp(-t * 8.0)
		return _shape(blast + boom, 2.0))
	_streams[&"shot_launcher"] = _render(0.35, func(t: float, s: Dictionary) -> float:
		var thunk := sin(TAU * _sweep(t, 140.0, 60.0, 20.0)) * exp(-t * 16.0)
		var hiss := _noise(s) * exp(-t * 10.0) * 0.35 * smoothstep(0.0, 0.03, t)
		return _shape(thunk + hiss, 1.5))
	_streams[&"explosion"] = _render(1.2, func(t: float, s: Dictionary) -> float:
		var rumble := _lowpass(s, _noise(s), 0.05) * exp(-t * 3.0) * 2.2
		var boom := sin(TAU * _sweep(t, 90.0, 30.0, 6.0)) * exp(-t * 5.0)
		var crack := _noise(s) * exp(-t * 40.0) * 0.6
		return _shape(rumble + boom + crack, 2.2))
	_streams[&"hit"] = _render(0.07, func(t: float, s: Dictionary) -> float:
		return _shape(_lowpass(s, _noise(s), 0.6) * exp(-t * 70.0) + sin(TAU * 900.0 * t) * exp(-t * 90.0) * 0.4, 1.2))
	_streams[&"kill"] = _render(0.22, func(t: float, s: Dictionary) -> float:
		var squelch := _lowpass(s, _noise(s), 0.15 + 0.3 * exp(-t * 20.0)) * exp(-t * 14.0) * 1.4
		var drop := sin(TAU * _sweep(t, 300.0, 80.0, 18.0)) * exp(-t * 16.0) * 0.6
		return _shape(squelch + drop, 1.5))
	_streams[&"reload"] = _render(0.25, func(t: float, s: Dictionary) -> float:
		var c1 := _noise(s) * exp(-t * 120.0) * 0.8
		var t2 := maxf(t - 0.13, 0.0)
		var c2 := _noise(s) * exp(-t2 * 110.0) * (1.0 if t > 0.13 else 0.0)
		var metal := sin(TAU * 2400.0 * t2) * exp(-t2 * 60.0) * 0.3 * (1.0 if t > 0.13 else 0.0)
		return c1 + c2 + metal)
	_streams[&"empty"] = _render(0.06, func(t: float, s: Dictionary) -> float:
		return (_noise(s) * 0.4 + sin(TAU * 3000.0 * t) * 0.3) * exp(-t * 140.0))
	_streams[&"hurt"] = _render(0.3, func(t: float, s: Dictionary) -> float:
		var thud := sin(TAU * _sweep(t, 110.0, 50.0, 12.0)) * exp(-t * 12.0) * 1.2
		var grit := _lowpass(s, _noise(s), 0.2) * exp(-t * 18.0) * 0.8
		return _shape(thud + grit, 2.5))
	_streams[&"melee_swing"] = _render(0.16, func(t: float, s: Dictionary) -> float:
		var k := t / 0.16
		return _lowpass(s, _noise(s), 0.08 + 0.4 * k) * sin(PI * k) * 0.7)
	_streams[&"melee_hit"] = _render(0.18, func(t: float, s: Dictionary) -> float:
		var thud := sin(TAU * _sweep(t, 180.0, 60.0, 25.0)) * exp(-t * 22.0) * 1.3
		var crack := _lowpass(s, _noise(s), 0.5) * exp(-t * 60.0) * 0.9
		return _shape(thud + crack, 2.0))
	_streams[&"slide"] = _render(0.32, func(t: float, s: Dictionary) -> float:
		var k := t / 0.32
		return _lowpass(s, _noise(s), 0.05 + 0.25 * k) * sin(PI * k) * 0.9)
	_streams[&"heal"] = _render(0.16, func(t: float, _s: Dictionary) -> float:
		return sin(TAU * _sweep(t, 600.0, 900.0, 20.0)) * exp(-t * 18.0) * 0.35)
	_streams[&"game_over"] = _render(0.35, func(t: float, _s: Dictionary) -> float:
		return _square(_sweep(t, 300.0, 90.0, 6.0)) * exp(-t * 7.0) * 0.25)
	_streams[&"boss_roar"] = _render(1.4, func(t: float, s: Dictionary) -> float:
		var growl := _lowpass(s, _noise(s), 0.06) * (0.6 + 0.4 * sin(TAU * 28.0 * t)) * 2.2
		var body := _square(_sweep(t, 70.0, 45.0, 2.0)) * 0.35
		return _shape((growl + body) * smoothstep(0.0, 0.15, t) * exp(-t * 1.6), 2.4))
	_streams[&"slam"] = _render(0.7, func(t: float, s: Dictionary) -> float:
		var boom := sin(TAU * _sweep(t, 80.0, 28.0, 8.0)) * exp(-t * 6.0) * 1.4
		var debris := _lowpass(s, _noise(s), 0.1) * exp(-t * 8.0) * 1.2
		return _shape(boom + debris, 2.0))
	_streams[&"spawn"] = _render(0.5, func(t: float, s: Dictionary) -> float:
		return _lowpass(s, _noise(s), 0.04) * (0.5 + 0.5 * sin(TAU * 18.0 * t)) * sin(PI * t / 0.5) * 1.2)
	# Interface.
	_streams[&"ui_move"] = _render(0.05, func(t: float, _s: Dictionary) -> float:
		return _square(1300.0 * t) * exp(-t * 60.0) * 0.18)
	_streams[&"ui_select"] = _render(0.12, func(t: float, _s: Dictionary) -> float:
		var f := 880.0 if t < 0.05 else 1320.0
		return _square(f * t) * exp(-fmod(t, 0.05) * 30.0) * 0.2)
	_streams[&"ui_back"] = _render(0.1, func(t: float, _s: Dictionary) -> float:
		var f := 900.0 if t < 0.05 else 600.0
		return _square(f * t) * exp(-fmod(t, 0.05) * 30.0) * 0.18)
	_streams[&"ui_buy"] = _render(0.35, func(t: float, _s: Dictionary) -> float:
		var notes := [660.0, 880.0, 1320.0]
		var i := mini(int(t / 0.08), 2)
		return (_square(notes[i] * t) * 0.18 + sin(TAU * notes[i] * 2.0 * t) * 0.08) * exp(-(t - i * 0.08) * 9.0))
	_streams[&"ui_error"] = _render(0.18, func(t: float, _s: Dictionary) -> float:
		return _square(140.0 * t) * exp(-t * 14.0) * 0.25)
	# Rounds: a low bell toll to start, a falling three-note chime to end.
	_streams[&"round_start"] = _render(2.2, func(t: float, s: Dictionary) -> float:
		var bell := 0.0
		for p in [[110.0, 1.0], [220.5, 0.5], [331.0, 0.3], [552.0, 0.15]]:
			bell += sin(TAU * p[0] * t) * p[1] * exp(-t * (1.4 + p[0] / 300.0))
		var rumble := _lowpass(s, _noise(s), 0.02) * exp(-t * 2.0) * 1.5
		return _shape((bell + rumble) * smoothstep(0.0, 0.01, t), 1.4))
	_streams[&"round_end"] = _render(1.4, func(t: float, _s: Dictionary) -> float:
		var notes := [392.0, 311.0, 233.0]
		var i := mini(int(t / 0.22), 2)
		var lt := t - i * 0.22
		return (sin(TAU * notes[i] * t) * 0.5 + sin(TAU * notes[i] * 2.01 * t) * 0.15) \
			* exp(-lt * (2.5 if i == 2 else 6.0)) * smoothstep(0.0, 0.005, lt))
	# Mystery Box: a tick per weapon shown while it spins.
	_streams[&"box_tick"] = _render(0.05, func(t: float, _s: Dictionary) -> float:
		return sin(TAU * 2200.0 * t) * exp(-t * 90.0) * 0.4)
	_streams[&"box_open"] = _render(0.5, func(t: float, s: Dictionary) -> float:
		var creak := _square(_sweep(t, 90.0, 140.0, 4.0)) * 0.2 * exp(-t * 4.0)
		var thud := sin(TAU * _sweep(t, 120.0, 50.0, 12.0)) * exp(-t * 14.0) * 0.8
		return _shape(creak + thud + _lowpass(s, _noise(s), 0.1) * exp(-t * 20.0) * 0.4, 1.4))
	# A low, wobbling "ha ha" when the box leaves.
	_streams[&"box_laugh"] = _render(1.1, func(t: float, _s: Dictionary) -> float:
		var k := fposmod(t, 0.27) / 0.27
		var f := 150.0 - 30.0 * floorf(t / 0.27)
		return _square(f * t + 0.3 * sin(TAU * 7.0 * t)) * sin(PI * k) * 0.3 * (1.0 - t / 1.1))
	# Power-ups: a shimmer when one drops, a bright arpeggio when picked up.
	_streams[&"power_up_drop"] = _render(0.6, func(t: float, _s: Dictionary) -> float:
		return sin(TAU * _sweep(t, 900.0, 1500.0, 5.0)) * (0.5 + 0.5 * sin(TAU * 18.0 * t)) * exp(-t * 4.0) * 0.4)
	_streams[&"power_up"] = _render(0.7, func(t: float, _s: Dictionary) -> float:
		var notes := [523.0, 659.0, 784.0, 1047.0, 1319.0]
		var i := mini(int(t / 0.06), 4)
		var lt := t - i * 0.06
		return (_square(notes[i] * t) * 0.15 + sin(TAU * notes[i] * t) * 0.3) * exp(-lt * (3.0 if i == 4 else 12.0)))


## Renders a sound: f(t, state) for every sample, into a 16-bit stream.
func _render(length: float, f: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var state := {"lp": 0.0, "rng": _rng}
	var peak := 0.0
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var v: float = f.call(float(i) / RATE, state)
		buf[i] = v
		peak = maxf(peak, absf(v))
	var gain := 0.9 / maxf(peak, 0.001)
	for i in n:
		# Short fade out so nothing clicks at the end.
		var tail := clampf((n - i) / (RATE * 0.01), 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(buf[i] * gain * tail, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


func _noise(s: Dictionary) -> float:
	return (s.rng as RandomNumberGenerator).randf_range(-1.0, 1.0)


## One-pole low-pass (k: 0..1, lower = darker).
func _lowpass(s: Dictionary, x: float, k: float, slot := "lp") -> float:
	var y := float(s.get(slot, 0.0))
	y += (x - y) * clampf(k, 0.001, 1.0)
	s[slot] = y
	return y


## Phase of a tone sweeping from f0 to f1 (exponential, rate r).
func _sweep(t: float, f0: float, f1: float, r: float) -> float:
	return f1 * t + (f0 - f1) * (1.0 - exp(-r * t)) / r


func _square(phase: float) -> float:
	return 1.0 if fposmod(phase, 1.0) < 0.5 else -1.0


## Soft saturation (grit).
func _shape(x: float, drive: float) -> float:
	return tanh(x * drive)
