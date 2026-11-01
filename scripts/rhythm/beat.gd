extends Node
## Beat conductor, registered as the "Beat" autoload. Everything rhythmic
## (crosshair beat marks, Frenzy HUD, screen pulse, on-beat bonuses) listens to
## this clock.
##
## For now it runs on its own (fixed BPM + an optional metronome tick). When
## the game has music, song_time should follow the music playback position
## instead; the rest of the game does not need to change.
##
## Judging: call Beat.judge() when the player does a rhythm action (trigger
## press, slide). The nearest beat decides the grade. Each beat can be claimed
## only once: a second action in the same window is neutral (NONE), and an
## action outside the window is a MISS.
##
## Debug: M toggles the metronome tick.

signal beat(index: int)
signal bar(index: int)
signal judged(grade: Grade, offset: float)

enum Grade { NONE, PERFECT, GOOD, MISS }

@export var bpm: float = 120.0
@export var beats_per_bar: int = 4
## Hit windows, in seconds either side of the beat.
@export var perfect_window: float = 0.05
@export var good_window: float = 0.11
## Input latency calibration in seconds (positive = player tends to be late).
@export var input_offset: float = 0.0

@export_group("Metronome")
@export var metronome: bool = true
@export var metronome_volume_db: float = -15.0

## Seconds since the conductor started (pauses with the game).
var song_time := 0.0
## Index of the last beat that started (-1 before the first one).
var beat_index := -1

var _last_tick_usec := 0
var _claimed := -1000
var _tick: AudioStreamPlayer
var _tick_stream: AudioStreamWAV
var _accent_stream: AudioStreamWAV


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_tick_stream = _make_tick(1250.0, 0.6)
	_accent_stream = _make_tick(1850.0, 0.85)
	_tick = AudioStreamPlayer.new()
	_tick.volume_db = metronome_volume_db
	add_child(_tick)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		metronome = not metronome


func _process(delta: float) -> void:
	song_time += delta
	_last_tick_usec = Time.get_ticks_usec()
	var current := floori(song_time / seconds_per_beat())
	while beat_index < current:
		beat_index += 1
		var downbeat := beat_index % beats_per_bar == 0
		if metronome:
			_tick.volume_db = metronome_volume_db
			_tick.stream = _accent_stream if downbeat else _tick_stream
			_tick.play()
		beat.emit(beat_index)
		if downbeat:
			bar.emit(floori(beat_index / float(beats_per_bar)))


## Precise current time: song_time plus the time elapsed since this frame began
## (input events arrive between frames).
func now() -> float:
	if get_tree().paused:
		return song_time
	return song_time + (Time.get_ticks_usec() - _last_tick_usec) / 1_000_000.0


func seconds_per_beat() -> float:
	return 60.0 / maxf(bpm, 1.0)


## Position inside the current beat: 0 right on the beat, approaching 1 just before the next.
func phase(at: float = now()) -> float:
	return fposmod(at / seconds_per_beat(), 1.0)


## Seconds elapsed since the last beat.
func since_beat(at: float = now()) -> float:
	return phase(at) * seconds_per_beat()


## Heartbeat envelope (0..1): a strong "lub" on the beat and a softer "dub"
## right after it. Used by every pulsing visual so they all beat alike.
func heartbeat(at: float = now()) -> float:
	var t := since_beat(at)
	var lub := exp(-t * 13.0)
	var dub := 0.0
	var d := t - seconds_per_beat() * 0.3
	if d >= 0.0:
		dub = 0.55 * exp(-d * 15.0)
	return clampf(maxf(lub, dub), 0.0, 1.0)


## Judges a rhythm action done at time 'at' and returns its grade. Also emits
## the judged signal (the Frenzy meter and the crosshair react to it).
func judge(at: float = now()) -> Grade:
	var t := at - input_offset
	var spb := seconds_per_beat()
	var nearest := roundi(t / spb)
	var offset := t - nearest * spb
	var grade := Grade.MISS
	if absf(offset) <= good_window:
		if nearest == _claimed:
			grade = Grade.NONE
		else:
			_claimed = nearest
			grade = Grade.PERFECT if absf(offset) <= perfect_window else Grade.GOOD
	judged.emit(grade, offset)
	return grade


## Short percussive tick (a filtered "clock" click), generated so the project
## needs no audio files yet.
func _make_tick(freq: float, gain: float) -> AudioStreamWAV:
	var rate := 44100
	var length := int(rate * 0.06)
	var data := PackedByteArray()
	data.resize(length * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq)
	for i in length:
		var t := float(i) / rate
		var body := sin(TAU * freq * t) * exp(-t * 70.0)
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 400.0) * 0.5
		var v := clampf((body + click) * gain, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
