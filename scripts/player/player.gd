class_name Player
extends CharacterBody2D
## Player movement (top-down, 8 directions) + mouse aiming + slide.
## Health: zombies call take_damage(); health regenerates after a short
## break (CoD style). At zero the player dies and "died" is emitted.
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

signal health_changed(health: float, max_health: float)
signal damaged(amount: float)
signal died

enum State { MOVE, SLIDE, DEAD }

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
## How far the hand moves to the side when aiming up, in original drawing px
## (multiplied by the scale), so the gun shows beside the head.
@export var hand_side_offset: float = 10.5
## If true, starts at the map "PlayerSpawn" marker (group player_spawn).
@export var use_map_spawn: bool = true
## False in the hospital hub: no gun, aim line or combat HUD.
@export var armed: bool = true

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

@export_group("Health")
@export var max_health: float = 100.0
## Seconds without damage before health starts coming back.
@export var regen_delay: float = 3.5
@export var regen_rate: float = 35.0
## Invulnerable for a moment after each hit and at the start of a slide.
@export var hit_iframes: float = 0.45
@export var slide_iframes: float = 0.22
@export var hit_knockback: float = 240.0

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shape: CollisionShape2D = $Collision
@onready var camera: Camera2D = $Camera
@onready var aim_pivot: Node2D = $AimPivot
@onready var slide_fx: Node2D = $SlideFX

var state: State = State.MOVE
## Aim direction (from the player to the cursor), normalized.
var aim_direction := Vector2.LEFT

var _base_shape_size := Vector2.ZERO
var _hand_base := Vector2.ZERO ## hand position when aiming sideways
var _hand_side := 1.0 ## shoulder used when aiming up (1 right, -1 left)
var _slide_direction := Vector2.ZERO
var _since_slide := INF ## time since the last slide ended
var _squash := Vector2.ONE ## sprite squash & stretch (start/stop)
var _squash_tween: Tween
var _shadow: Sprite2D
## Off while a hub menu is open (no moving or sliding).
var controls_enabled := true
var health := 100.0
var _since_hurt := INF
var _iframes := 0.0
var _hurt_anim := 0.0
var _slow := 1.0
var _slow_time := 0.0
var _ghost_color := Color.WHITE ## slide afterimage color from the scene (on-beat slides recolor it)


func _ready() -> void:
	add_to_group(&"player")
	health = max_health
	sprite.sprite_frames.set_animation_loop(&"death", false)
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
	_make_shadow()
	_ghost_color = slide_fx.get(&"ghost_color")
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	if not armed:
		_disarm.call_deferred()


func _physics_process(delta: float) -> void:
	_update_health(delta)
	if state == State.DEAD:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		move_and_slide()
		return
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var wants_slide := controls_enabled and Input.is_action_just_pressed(&"slide") and input != Vector2.ZERO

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
	if state != State.DEAD:
		_update_aim()


func _move_state(input: Vector2, delta: float) -> void:
	if input != Vector2.ZERO:
		velocity = velocity.move_toward(input * max_speed * _slow, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


func _start_slide(direction: Vector2) -> void:
	var chained := state == State.SLIDE
	_iframes = maxf(_iframes, slide_iframes)
	# Rhythm: a slide on the beat counts like an on-beat shot and burns hotter.
	var grade := Beat.judge()
	var on_beat := grade == Beat.Grade.PERFECT or grade == Beat.Grade.GOOD
	slide_fx.set(&"ghost_color", Color(Frenzy.color().lerp(Color.WHITE, 0.15), 0.55) if on_beat else _ghost_color)
	_slide_direction = direction
	state = State.SLIDE
	var start_speed := maxf(slide_speed, velocity.length())
	if chained:
		start_speed += slide_chain_bonus
	velocity = _slide_direction * minf(start_speed, slide_max_speed)
	slide_fx.start(_slide_direction, chained)
	Sfx.play(&"slide", -6.0, 1.15 if chained else 1.0)
	# Start: the body stretches horizontally and "sinks" a little.
	_play_squash(Vector2(1.16, 0.86), 0.22)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.08)
	# Camera pulls back a little while sliding (sense of speed) and kicks along.
	camera.set(&"slide_zoom", -0.045)
	get_tree().call_group(&"player_camera", &"add_kick", _slide_direction * 6.0)
	if on_beat:
		get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.015)
		if Game.has_perk("stage_dive"):
			var r := Game.perk_param("stage_dive", "radius", 96.0)
			get_tree().call_group(&"zombies", &"shove", global_position, r, Game.perk_param("stage_dive", "damage", 45.0))
			WeaponFX.shockwave(global_position + Vector2(0, -4), r)
		WeaponFX.sparks(global_position + Vector2(0, -4), -_slide_direction, 8, 200.0, 0.2, Frenzy.color())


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
	camera.set(&"slide_zoom", 0.0)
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
	# Aiming up, the hand moves out to the shoulder on the facing side, so the
	# gun shows beside the head instead of vanishing behind the body.
	# (Small dead zone around straight up so the side does not flicker.)
	if absf(aim_direction.x) > 0.12:
		_hand_side = signf(aim_direction.x)
	var up := smoothstep(0.3, 0.95, -aim_direction.y)
	var hand_target := _hand_base + Vector2(_hand_side * hand_side_offset * visual_scale * up, -1.5 * up)
	# Glides between the shoulders instead of jumping when crossing straight up.
	aim_pivot.position = aim_pivot.position.lerp(hand_target, 1.0 - exp(-18.0 * get_process_delta_time()))
	# Aiming up, the gun goes behind the body.
	# (Reordered among the siblings: a negative z_index would hide it under the map.)
	var behind := aim_direction.y < -0.5
	var target_index := sprite.get_index() if behind else sprite.get_index() + 1
	if behind != (aim_pivot.get_index() < sprite.get_index()):
		move_child(aim_pivot, target_index)


## Pixel-art ground shadow under the feet.
func _make_shadow() -> void:
	_shadow = Sprite2D.new()
	_shadow.name = "Shadow"
	_shadow.texture = PixelArt.shadow(14, 5)
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow.modulate = Color(0.02, 0.02, 0.05, 0.62)
	_shadow.position = Vector2(0, -1)
	add_child(_shadow)
	move_child(_shadow, 0)


## Running: a small dust puff on each footfall.
func _on_sprite_frame_changed() -> void:
	if state == State.MOVE and sprite.animation == &"run" and sprite.frame in [1, 5] \
			and velocity.length() > max_speed * 0.6:
		WeaponFX.dust(global_position + Vector2(0, -2), -velocity.normalized(), 2, 0.3)


func _update_animation(input: Vector2) -> void:
	sprite.scale = Vector2.ONE * visual_scale * _squash
	sprite.rotation = 0.0
	# Blink while invulnerable after a hit.
	sprite.visible = _hurt_anim > 0.0 or _iframes <= 0.0 or state == State.SLIDE or fmod(_iframes, 0.1) < 0.06
	if _shadow:
		# Stretches along the slide, breathes slightly with the squash.
		var stretch := Vector2(1.35, 0.85) if state == State.SLIDE else Vector2.ONE
		_shadow.scale = _shadow.scale.lerp(stretch * Vector2(_squash.x, 1.0), 0.3)
	match state:
		State.MOVE:
			# Always faces where it is aiming.
			_face(aim_direction.x)
			if _hurt_anim > 0.0:
				sprite.play(&"hit")
			elif input != Vector2.ZERO or velocity.length() > 10.0:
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


## Hub mode: hides and stops the gun, the aim line and the combat HUD.
func _disarm() -> void:
	aim_pivot.visible = false
	aim_pivot.process_mode = Node.PROCESS_MODE_DISABLED
	for n in [^"AimLayer", ^"WeaponHUD", ^"FrenzyHUD"]:
		var layer := get_node_or_null(n) as CanvasLayer
		if layer:
			layer.visible = false
			layer.process_mode = Node.PROCESS_MODE_DISABLED


func is_dead() -> bool:
	return state == State.DEAD


## Zombie hit. Returns false if it did not land (invulnerable or dead).
## source "acid" is a burn: no claw marks or knockback, lighter shake.
func take_damage(amount: float, from_dir: Vector2, source := &"melee") -> bool:
	if state == State.DEAD or _iframes > 0.0:
		return false
	health = maxf(health - amount, 0.0)
	_since_hurt = 0.0
	_iframes = hit_iframes
	_hurt_anim = 0.22
	if source == &"acid":
		get_tree().call_group(&"player_camera", &"add_trauma", 0.12)
	else:
		velocity += from_dir * hit_knockback
		get_tree().call_group(&"player_camera", &"add_trauma", 0.38)
		get_tree().call_group(&"player_camera", &"add_kick", from_dir * 10.0)
		WeaponFX.blood(global_position + Vector2(0, -22), from_dir, Color(0.62, 0.05, 0.05), 9)
		WeaponFX.slash(global_position + Vector2(0, -24), from_dir)
	Frenzy.hurt(amount / 25.0)
	Sfx.play(&"hurt", -2.0 if source != &"acid" else -10.0)
	health_changed.emit(health, max_health)
	damaged.emit(amount)
	if health <= 0.0:
		_die()
	return true


## Health back (on-beat kills). Shows a small green flash on the body.
func heal(amount: float) -> void:
	if state == State.DEAD or health >= max_health:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)
	Sfx.play(&"heal", -12.0)
	sprite.self_modulate = Color(0.75, 1.0, 0.75)
	create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.25)


## Slows the player down (acid, etc.): speed × factor for 'time' seconds.
func apply_slow(factor: float, time: float) -> void:
	_slow = minf(_slow, factor)
	_slow_time = maxf(_slow_time, time)


func _update_health(delta: float) -> void:
	_iframes = maxf(_iframes - delta, 0.0)
	_hurt_anim = maxf(_hurt_anim - delta, 0.0)
	_slow_time -= delta
	if _slow_time <= 0.0:
		_slow = 1.0
	if state == State.DEAD:
		return
	_since_hurt += delta
	if _since_hurt > regen_delay and health < max_health:
		health = minf(health + regen_rate * delta, max_health)
		health_changed.emit(health, max_health)


func _die() -> void:
	if state == State.SLIDE:
		slide_fx.stop(_slide_direction)
		camera.set(&"slide_zoom", 0.0)
	state = State.DEAD
	sprite.visible = true
	sprite.rotation = 0.0
	sprite.play(&"death")
	aim_pivot.visible = false
	var aim_layer := get_node_or_null(^"AimLayer") as CanvasLayer
	if aim_layer:
		aim_layer.visible = false
	camera.set(&"hold_center", true)
	died.emit()


func is_sliding() -> bool:
	return state == State.SLIDE


## Sliding or just finished a slide (for future damage/score bonuses).
func is_stylish() -> bool:
	return is_sliding() or _since_slide <= slide_bonus_grace


## Weapon recoil push (only while running; does not disturb the slide).
func apply_recoil(impulse: Vector2) -> void:
	if state == State.MOVE:
		velocity += impulse


func _apply_scale() -> void:
	if not is_node_ready():
		return
	sprite.scale = Vector2(visual_scale, visual_scale)
	(shape.shape as RectangleShape2D).size = _base_shape_size * visual_scale
	shape.position = Vector2(0, -_base_shape_size.y * visual_scale / 2.0)
	# Hands at chest height (the drawing is mostly head; its center is the face).
	_hand_base = Vector2(0, -9.0 * visual_scale)
	aim_pivot.position = _hand_base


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
