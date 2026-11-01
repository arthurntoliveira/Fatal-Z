extends Node
## Beat conductor, registered as the "Beat" autoload. Everything rhythmic
## (crosshair beat marks, Frenzy HUD, screen pulse, on-beat bonuses) listens to
## this clock.
##
## With a song playing (start_song) the clock follows the music playback
## position, compensated for the audio output latency. Without one it runs on
## its own at a fixed BPM with an optional metronome tick.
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
## The song reached its end (runs end here).
signal song_finished

enum Grade { NONE, PERFECT, GOOD, MISS }

@export var bpm: float = 120.0
@export var beats_per_bar: int = 4
## Hit windows, in seconds either side of the beat, at ELEVATED (the
## difficulty scales them, see window_scale). The same for every song: the
## song never changes how hard the timing is.
@export var perfect_window: float = 0.045
@export var good_window: float = 0.09
## Safety cap for very fast songs only (above ~200 BPM): a window never covers
## more than this share of the beat, so pressing nonstop cannot pass for rhythm.
@export var perfect_share_max: float = 0.16
@export var good_share_max: float = 0.33
## Input latency calibration in seconds (positive = player tends to be late).
@export var input_offset: float = 0.0
## Multiplier on the hit windows (set by the difficulty).
var window_scale := 1.0
## Weight of the action being judged (see judge()): Frenzy gains scale with it.
var last_weight := 1.0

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
var _music: AudioStreamPlayer
var _music_tween: Tween
var _song := {}
var _song_offset := 0.0
var _loops := 0
var _last_raw := 0.0
var _playing := false
var _looping := false
## Position inside the current pass of the audio (seconds, latency compensated).
var _pass_pos := 0.0


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_tick_stream = _make_tick(1250.0, 0.6)
	_accent_stream = _make_tick(1850.0, 0.85)
	_tick = AudioStreamPlayer.new()
	_tick.volume_db = metronome_volume_db
	add_child(_tick)
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	add_child(_music)


## Let go of the song when the game closes (clean shutdown).
func _exit_tree() -> void:
	_music.stop()
	_music.stream = null
	_song = {}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		metronome = not metronome


func _process(delta: float) -> void:
	if _playing:
		_follow_music()
	else:
		song_time += delta
	_last_tick_usec = Time.get_ticks_usec()
	var current := floori(song_time / seconds_per_beat())
	while beat_index < current:
		beat_index += 1
		var downbeat := posmod(beat_index, beats_per_bar) == 0
		if metronome and not _playing:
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


## Current PERFECT window (seconds either side of the beat).
func perfect_now() -> float:
	return minf(perfect_window * window_scale, seconds_per_beat() * perfect_share_max)


## Current GOOD window (seconds either side of the beat).
func good_now() -> float:
	return minf(good_window * window_scale, seconds_per_beat() * good_share_max)


## Judges a rhythm action done at time "at" and returns its grade. Also emits
## the judged signal (the Frenzy meter and the crosshair react to it). weight:
## how many beats the action is worth (a slow gun that fires every third beat
## counts as three), so slow weapons fill the Frenzy meter as fast as quick ones.
func judge(at: float = now(), weight := 1.0) -> Grade:
	last_weight = weight
	var t := at - input_offset
	var spb := seconds_per_beat()
	var nearest := roundi(t / spb)
	var offset := t - nearest * spb
	var grade := Grade.MISS
	if absf(offset) <= good_now():
		if nearest == _claimed:
			grade = Grade.NONE
		else:
			_claimed = nearest
			grade = Grade.PERFECT if absf(offset) <= perfect_now() else Grade.GOOD
	judged.emit(grade, offset)
	return grade


# --- Music --------------------------------------------------------------------------

## Plays a song (SongLibrary entry) and locks the beat clock to it. from = seconds
## into the song (the menu previews from the chorus). A looping song never
## finishes: the run keeps going until the boss falls.
func start_song(song: Dictionary, from := 0.0, volume_db := 0.0, loop := false) -> void:
	if _music_tween:
		_music_tween.kill()
	_song = song
	bpm = float(song.bpm)
	beats_per_bar = int(song.beats_per_bar)
	_song_offset = float(song.offset)
	var stream := SongLibrary.stream_for(song)
	_looping = loop
	if "loop" in stream:
		stream.set(&"loop", loop)
	_music.stream = stream
	_music.volume_db = volume_db
	_music.play(from)
	_loops = 0
	_last_raw = from
	_pass_pos = from
	_playing = true
	song_time = from - _song_offset
	# Restart beat counting here, without firing the beats in between.
	beat_index = floori(song_time / seconds_per_beat()) - 1
	_claimed = -1000


## Stops the song (optionally fading out). The clock keeps running on its own.
func stop_song(fade := 0.0) -> void:
	if not _playing and not _music.playing:
		return
	_playing = false
	if _music_tween:
		_music_tween.kill()
	if fade <= 0.0:
		_music.stop()
		return
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -50.0, fade)
	_music_tween.tween_callback(_music.stop)


## Pauses / resumes the song (the pause menu).
func pause_song(paused: bool) -> void:
	_music.stream_paused = paused


func is_playing_song() -> bool:
	return _playing


## Id of the song playing ("" when none).
func current_song_id() -> String:
	return String(_song.get("id", "")) if _playing else ""


## Seconds since the start of the song (0 when no song is playing). Keeps
## growing across loops.
func song_position() -> float:
	return song_time + _song_offset if _playing else 0.0


## Position inside the current pass of the song (wraps when it loops).
func song_position_in_loop() -> float:
	return _pass_pos if _playing else 0.0


func _follow_music() -> void:
	var raw := _music.get_playback_position()
	# A looping stream jumps back to the start: count the loops.
	if raw < _last_raw - 0.5:
		_loops += 1
	_last_raw = raw
	var length := _music.stream.get_length() if _music.stream else 0.0
	_pass_pos = raw + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	# Songs rarely last a whole number of beats, but every pass starts on the
	# first beat again: each loop moves the clock on by a WHOLE number of beats
	# (rounded up), so the beat grid stays locked to the music after looping.
	var loop_span := ceilf(length / seconds_per_beat() - 0.001) * seconds_per_beat()
	var pos := _loops * loop_span + _pass_pos
	# Never run backwards (the mix position advances in chunks).
	song_time = maxf(song_time, pos - _song_offset)
	if not _looping and (song_position() >= float(_song.get("length", INF)) or not _music.playing):
		_playing = false
		_music.stop()
		song_finished.emit()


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
