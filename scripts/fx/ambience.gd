class_name Ambience
extends Node
## The city around the fight: wind in the streets all the time, and now and
## then something far away (a moan, a shot, a blast, a scream, metal
## creaking, a crow), somewhere off to one side. Far sounds go through the
## "Far" bus (dark, lots of reverb), see Sfx.

const EVENTS := [&"far_moan", &"far_moan", &"far_shot", &"far_boom", &"far_scream",
	&"metal_creak", &"metal_creak", &"crow"]
## Seconds between far sounds.
const EVERY := Vector2(9.0, 20.0)

var _wind: AudioStreamPlayer
var _next := 4.0
var _last := &""


func _ready() -> void:
	_wind = AudioStreamPlayer.new()
	_wind.bus = &"World"
	_wind.volume_db = -60.0
	add_child(_wind)


func _process(delta: float) -> void:
	if _wind.stream == null:
		_wind.stream = Sfx.wind()
		if _wind.stream:
			_wind.play()
			create_tween().tween_property(_wind, "volume_db", Sfx.MASTER_DB - 30.0, 4.0)
	_next -= delta
	if _next > 0.0:
		return
	_next = randf_range(EVERY.x, EVERY.y)
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var id: StringName = EVENTS.pick_random()
	if id == _last:
		id = EVENTS.pick_random()
	_last = id
	# Off to one side, so it pans: left or right of the screen, never on it.
	var side := -1.0 if randf() < 0.5 else 1.0
	var at := cam.get_screen_center_position() + Vector2(side * randf_range(520.0, 760.0), randf_range(-250.0, 250.0))
	Sfx.play_at(id, at, 6.0, randf_range(0.85, 1.1), 0.0)
