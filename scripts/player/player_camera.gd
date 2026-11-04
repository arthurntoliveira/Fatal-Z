extends Camera2D
## Player camera, with the same behavior as the prototype:
##
## - Locked to the player (no position lag / smoothing).
## - Leans toward the aim (look-ahead): a fraction of the distance from the
##   screen center to the cursor, capped at a maximum, with exponential easing.
##   Uses the mouse position ON SCREEN (not in the world) to avoid feedback.
## - Aim (right mouse button): zooms in and leans further toward the cursor.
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

@export_group("Aim")
## Holding the aim button (right mouse button) zooms in and pushes the camera
## further toward the cursor, so distant targets are easier to hit.
## Extra zoom while aiming (0.2 = 20% closer).
@export var aim_zoom: float = 0.2
## Look-ahead fraction and max lead (world px) while aiming.
@export var aim_look_ahead: float = 0.45
@export var aim_look_ahead_max: float = 170.0
## How fast the camera eases in and out of aiming.
@export var aim_speed: float = 9.0

@export_group("Shake")
## Maximum offset, in world pixels, at trauma = 1.
@export var max_shake_offset: float = 12.0
## Trauma lost per second.
@export var shake_decay: float = 2.5
## Shake noise frequency. The prototype picked a new random offset every
## frame; here continuous noise gives the same jolt without hard jumps.
@export var shake_frequency: float = 28.0

@export_group("Punch")
## How fast the directional kick springs back (higher = snappier).
@export var kick_return: float = 14.0
## Max directional kick, in world px.
@export var max_kick: float = 16.0
## How fast a zoom punch settles.
@export var zoom_return: float = 9.0

## When true, the camera returns to the player center (e.g. on death).
var hold_center := false
## Extra zoom while sliding (negative = zooms out for a sense of speed).
var slide_zoom := 0.0
## Multiplayer, while dead: the teammate the camera watches (null = own player).
var follow: Node2D

var _trauma := 0.0
var _kick := Vector2.ZERO
var _zoom_punch := 0.0
var _slide_zoom_now := 0.0
var _aim := 0.0 ## 0 = normal, 1 = fully aiming (eased)
var _base_zoom := Vector2.ONE
var _shake := Vector2.ZERO
var _noise := FastNoiseLite.new()
var _noise_t := 0.0


func _ready() -> void:
	add_to_group(&"player_camera")
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_base_zoom = zoom


func _process(delta: float) -> void:
	_update_look_ahead(delta)
	_update_shake(delta)
	_update_punch(delta)


func _update_look_ahead(delta: float) -> void:
	var viewport := get_viewport()
	var from_center := viewport.get_mouse_position() - viewport.get_visible_rect().size / 2.0
	var aiming := Input.is_action_pressed(&"aim") and not hold_center
	_aim = lerpf(_aim, 1.0 if aiming else 0.0, 1.0 - exp(-aim_speed * delta))
	var fraction := lerpf(look_ahead, aim_look_ahead, _aim)
	var lead := lerpf(look_ahead_max, aim_look_ahead_max, _aim)
	var target := (from_center / zoom * fraction).limit_length(lead)
	if hold_center:
		target = Vector2.ZERO
	if is_instance_valid(follow):
		# Spectating: the camera goes over to a teammate.
		target = follow.global_position - (get_parent() as Node2D).global_position
		position = position.lerp(target, 1.0 - exp(-4.0 * delta))
		return
	position = position.lerp(target, 1.0 - exp(-look_ahead_speed * delta))


func _update_shake(delta: float) -> void:
	if _trauma <= 0.0:
		_shake = Vector2.ZERO
		return
	_trauma = maxf(_trauma - shake_decay * delta, 0.0)
	_noise_t += delta * shake_frequency
	# trauma² keeps small shakes subtle and big ones strong.
	var strength := _trauma * _trauma * max_shake_offset
	_shake = Vector2(_noise.get_noise_2d(_noise_t, 0.0), _noise.get_noise_2d(0.0, _noise_t + 100.0)) \
		* strength


## Adds shake (0..1). Prototype values: shot ~0.08, hit 0.35,
## explosion 0.6.
func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## Directional kick (world px), e.g. opposite to a shot. Springs back.
func add_kick(v: Vector2) -> void:
	_kick = (_kick + v).limit_length(max_kick)


## Quick zoom-in punch (0.03 = 3%) that settles back.
func add_zoom_punch(amount: float) -> void:
	_zoom_punch = minf(_zoom_punch + amount, 0.12)


func _update_punch(delta: float) -> void:
	_kick *= exp(-kick_return * delta)
	_zoom_punch *= exp(-zoom_return * delta)
	_slide_zoom_now = lerpf(_slide_zoom_now, slide_zoom, 1.0 - exp(-8.0 * delta))
	offset = _shake + _kick
	zoom = _base_zoom * (1.0 + _zoom_punch + _slide_zoom_now + aim_zoom * _aim)
