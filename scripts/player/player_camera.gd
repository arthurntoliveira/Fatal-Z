extends Camera2D
## Player camera, with the same behavior as the prototype:
##
## - Locked to the player (no position lag / smoothing).
## - Leans toward the aim (look-ahead): a fraction of the distance from the
##   screen center to the cursor, capped at a maximum, with exponential easing.
##   Uses the mouse position ON SCREEN (not in the world) to avoid feedback.
## - "Trauma" screen shake: add_trauma(0..1); strength = trauma²,
##   trauma decays by itself over time.
##
## Values are the prototype ones converted to this project scale
## (the player here is 2x bigger in world pixels).
## To shake the screen from anywhere:
##   get_tree().call_group(&"player_camera", &"add_trauma", 0.3)

@export_group("Look-ahead")
## Fraction of the distance to the cursor the camera moves ahead.
@export var look_ahead: float = 0.25
## Maximum lead, in world pixels (prototype: 36 with a 2x smaller player).
@export var look_ahead_max: float = 72.0
## How fast the camera reaches the target (higher = faster).
@export var look_ahead_speed: float = 6.0

@export_group("Shake")
## Maximum offset, in world pixels, at trauma = 1.
@export var max_shake_offset: float = 12.0
## Trauma lost per second.
@export var shake_decay: float = 2.5
## Shake noise frequency. The prototype picked a new random offset every
## frame; here continuous noise gives the same jolt without hard jumps.
@export var shake_frequency: float = 28.0

## When true, the camera returns to the player center (e.g. on death).
var hold_center := false

var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _noise_t := 0.0


func _ready() -> void:
	add_to_group(&"player_camera")
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE


func _process(delta: float) -> void:
	_update_look_ahead(delta)
	_update_shake(delta)


func _update_look_ahead(delta: float) -> void:
	var viewport := get_viewport()
	var from_center := viewport.get_mouse_position() - viewport.get_visible_rect().size / 2.0
	var target := (from_center / zoom * look_ahead).limit_length(look_ahead_max)
	if hold_center:
		target = Vector2.ZERO
	position = position.lerp(target, 1.0 - exp(-look_ahead_speed * delta))


func _update_shake(delta: float) -> void:
	if _trauma <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	_trauma = maxf(_trauma - shake_decay * delta, 0.0)
	_noise_t += delta * shake_frequency
	# trauma² keeps small shakes subtle and big ones strong.
	var strength := _trauma * _trauma * max_shake_offset
	offset = Vector2(_noise.get_noise_2d(_noise_t, 0.0), _noise.get_noise_2d(0.0, _noise_t + 100.0)) \
		* strength


## Adds shake (0..1). Prototype values: shot ~0.08, hit 0.35,
## explosion 0.6.
func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)
