class_name Player
extends CharacterBody2D
## Player movement (top-down, 8 directions) + mouse aiming + slide.
## No combat, health or other mechanics yet.
##
## Aiming (as in the prototype): the character always faces the cursor and the
## gun pivot (AimPivot) rotates 360° toward it. The aim line starts at the
## Muzzle; the camera leans toward the aim (see player_camera.gd).
##
## Slide (as in the prototype, without charges/cooldown): launches in the input
## direction, starts fast and loses speed until the player is running again.
## It can be chained in the middle of another slide: changes direction and
## speeds up. While sliding the body faces the slide direction. Effects live in
## slide_fx.gd.
##
## Controls: WASD or arrows; mouse to aim; Space to slide.

enum State { MOVE, SLIDE }

## Max speed in px/s (1 tile = 48 px).
@export var max_speed: float = 240.0
## Acceleration and braking in px/s². Higher values = snappier response.
@export var acceleration: float = 2400.0
@export var friction: float = 3000.0
## Sprite scale (the original drawing is 32x32 px). Settled at 1.75.
@export_range(0.5, 4.0, 0.25) var visual_scale: float = 1.75:
	set(value):
		visual_scale = value
		_apply_scale()
## Distance from the shoulder (AimPivot) to the gun tip (Muzzle), in original
## drawing px (multiplied by the scale). Prototype: 12 px.
@export var muzzle_distance: float = 13.7
## If true, starts at the map "PlayerSpawn" marker (group player_spawn).
@export var use_map_spawn: bool = true

## Prototype values multiplied by 1.6 (running speed here is 240 versus 150
## there), so the slide has the same duration and feel.
@export_group("Slide")
## Initial slide speed.
@export var slide_speed: float = 528.0
## Extra speed when chaining one slide into another.
@export var slide_chain_bonus: float = 80.0
@export var slide_max_speed: float = 736.0
## Deceleration while sliding.
@export var slide_friction: float = 832.0
## The slide ends below this speed.
@export var slide_min_speed: float = 240.0
## Backward body lean while sliding (radians).
@export var slide_lean: float = 0.35
## Time after the slide during which is_stylish() stays true.
@export var slide_bonus_grace: float = 0.3

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shape: CollisionShape2D = $Collision
@onready var camera: Camera2D = $Camera
@onready var aim_pivot: Node2D = $AimPivot
@onready var muzzle: Marker2D = $AimPivot/Muzzle
@onready var slide_fx: Node2D = $SlideFX

var state: State = State.MOVE
## Aim direction (from the player to the cursor), normalized.
var aim_direction := Vector2.LEFT

var _base_shape_size := Vector2.ZERO
var _slide_direction := Vector2.ZERO
var _since_slide := INF ## time since the last slide ended
var _squash := Vector2.ONE ## sprite squash & stretch (start/stop)
var _squash_tween: Tween


func _ready() -> void:
	_base_shape_size = (shape.shape as RectangleShape2D).size
	shape.shape = shape.shape.duplicate()
	_apply_scale()
	if use_map_spawn:
		var spawn := get_tree().get_first_node_in_group(&"player_spawn") as Node2D
		if spawn:
			global_position = spawn.global_position
	_setup_camera_limits()
	camera.reset_smoothing()
	sprite.play(&"idle")


func _physics_process(delta: float) -> void:
	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var wants_slide := Input.is_action_just_pressed(&"slide") and input != Vector2.ZERO

	match state:
		State.MOVE:
			_since_slide += delta
			if wants_slide:
				_start_slide(input)
			else:
				_move_state(input, delta)
		State.SLIDE:
			# Chaining: a new slide during another one changes direction and speeds up.
			if wants_slide:
				_start_slide(input)
			else:
				_slide_state(delta)

	move_and_slide()
	_update_aim()
	_update_animation(input)


func _process(_delta: float) -> void:
	# Also updated per frame so the aim follows the mouse without lag.
	_update_aim()


func _move_state(input: Vector2, delta: float) -> void:
	if input != Vector2.ZERO:
		velocity = velocity.move_toward(input * max_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


func _start_slide(direction: Vector2) -> void:
	var chained := state == State.SLIDE
	_slide_direction = direction
	state = State.SLIDE
	var start_speed := maxf(slide_speed, velocity.length())
	if chained:
		start_speed += slide_chain_bonus
	velocity = _slide_direction * minf(start_speed, slide_max_speed)
	slide_fx.start(_slide_direction, chained)
	# Start: the body stretches horizontally and "sinks" a little.
	_play_squash(Vector2(1.16, 0.86), 0.22)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.08)


func _slide_state(delta: float) -> void:
	# velocity.length() already reflects wall hits from the previous move_and_slide.
	var current_speed := velocity.length() - slide_friction * delta
	if current_speed <= slide_min_speed:
		_end_slide()
		return
	velocity = _slide_direction * current_speed
	slide_fx.update(_slide_direction, delta)


func _end_slide() -> void:
	state = State.MOVE
	_since_slide = 0.0
	slide_fx.stop(_slide_direction)
	# Stop: the body "stands up" with a small bounce.
	_play_squash(Vector2(0.93, 1.07), 0.2)


func _play_squash(from: Vector2, duration: float) -> void:
	if _squash_tween:
		_squash_tween.kill()
	_squash = from
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_aim() -> void:
	var to_mouse := aim_pivot.get_global_mouse_position() - aim_pivot.global_position
	if to_mouse.length_squared() < 1.0:
		return
	aim_direction = to_mouse.normalized()
	aim_pivot.rotation = to_mouse.angle()
	# Aiming left, mirror so the gun is not upside down.
	aim_pivot.scale.y = -1.0 if to_mouse.x < 0.0 else 1.0
	# Aiming up, the gun goes behind the body.
	aim_pivot.z_index = -1 if aim_direction.y < -0.5 else 0


func _update_animation(input: Vector2) -> void:
	sprite.scale = Vector2.ONE * visual_scale * _squash
	sprite.rotation = 0.0
	match state:
		State.MOVE:
			# Always faces where it is aiming.
			_face(aim_direction.x)
			if input != Vector2.ZERO or velocity.length() > 10.0:
				sprite.play(&"run")
			else:
				sprite.play(&"idle")
		State.SLIDE:
			# Faces the slide direction, leaning back (pivoting on the feet).
			var facing := _face(_slide_direction.x)
			sprite.play(&"run")
			sprite.pause()
			sprite.rotation = -slide_lean * facing


## Turns the sprite toward x and returns 1 (right) or -1 (left).
func _face(x: float) -> float:
	# The original drawing faces LEFT: mirror when x points right.
	if x != 0.0:
		sprite.flip_h = x > 0.0
	return 1.0 if sprite.flip_h else -1.0


func is_sliding() -> bool:
	return state == State.SLIDE


## Sliding or just finished a slide (for future damage/score bonuses).
func is_stylish() -> bool:
	return is_sliding() or _since_slide <= slide_bonus_grace


func _apply_scale() -> void:
	if not is_node_ready():
		return
	sprite.scale = Vector2(visual_scale, visual_scale)
	(shape.shape as RectangleShape2D).size = _base_shape_size * visual_scale
	shape.position = Vector2(0, -_base_shape_size.y * visual_scale / 2.0)
	# Shoulder at the center of the drawing (the sprite has a -16 px offset).
	aim_pivot.position = Vector2(0, -16.0 * visual_scale)
	muzzle.position = Vector2(muzzle_distance * visual_scale, 0)


func _setup_camera_limits() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var tl := scene.find_child("CameraLimitTopLeft", true, false) as Node2D
	var br := scene.find_child("CameraLimitBottomRight", true, false) as Node2D
	if tl and br:
		camera.limit_left = int(tl.global_position.x)
		camera.limit_top = int(tl.global_position.y)
		camera.limit_right = int(br.global_position.x)
		camera.limit_bottom = int(br.global_position.y)
