class_name LoopSound
extends AudioStreamPlayer2D
## A sound that loops at a place in the world (a fire, the generator, a
## machine humming): one of Sfx's loops, heard near it and panned. It waits
## for the loop to be made (Sfx makes the sounds while the menus are up),
## starts at a random point so neighbours are not in step, and fades in and
## out when switched on or off (on).

var sound_id: StringName
## Extra level on top of Sfx.LEVEL (dB).
var gain_db := 0.0
var on := true:
	set(value):
		on = value
		_target = 0.0 if on else -60.0

var _target := 0.0
var _fade := -60.0


static func make(id: StringName, reach: float, gain := 0.0, start_on := true) -> LoopSound:
	var s := LoopSound.new()
	s.sound_id = id
	s.max_distance = reach
	s.attenuation = 1.6
	s.panning_strength = 0.6
	s.bus = &"World"
	s.gain_db = gain
	s.on = start_on
	s.pitch_scale = randf_range(0.94, 1.06)
	return s


func _process(delta: float) -> void:
	if stream == null:
		stream = Sfx.stream(sound_id)
		if stream == null:
			return
	_fade = move_toward(_fade, _target, delta * 40.0)
	volume_db = Sfx.level(sound_id) + gain_db + _fade
	if _fade <= -59.0:
		if playing:
			stop()
	elif not playing:
		play(randf() * stream.get_length())
