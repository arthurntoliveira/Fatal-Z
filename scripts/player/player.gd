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
## Slide: launches in the input direction, starts fast and loses speed until
## the player is running again. Each use starts a five-second cooldown.
## While sliding the body faces the slide direction. Effects live in slide_fx.gd.
##
## Controls: WASD or arrows; mouse to aim; Space to slide.
##
## Multiplayer (NetGame): every copy of the game has one Player per player in
## the session. The one of this copy (is_local) reads the input, owns its
## health and sends its state ~30 times a second; the others are puppets that
## follow those updates and play the shots and hits they are told about.
## With teammates around, a player who loses all health goes DOWN instead of
## dying: they crawl and can still shoot, a teammate holds F next to them to
## revive them (interact()), and after BLEED_TIME they die. A dead player
## watches a teammate and comes back at the start of the next round
## (respawn()).
## Solo with the RECOVERY syringe: a fall puts the player down the same way,
## and after Perks.SELF_REVIVE_TIME they get back up alone (self_reviving).
## A dead player switches between the teammates on their feet with a click,
## Q / E or the mouse wheel (spectate_next()).
##
## Zombies are solid enough to block the way (_zombie_block()), but never
## lock the player in; the slide goes through them and shoves them aside
## (_slide_shove()). Numbers in Tuning (ZOMBIE_BLOCK_*, SLIDE_SHOVE_*).
##
## A spitter's glob that lands right on the player leaves them reeking
## (stench, make_stink()): the zombies near them smell it (Zombie) and the
## fumes show on every copy (StenchFX). Gone when they go down.

signal health_changed(health: float, max_health: float)
signal damaged(amount: float)
signal died
## Went down (multiplayer), got back up, or any change of state (also on
## the puppets).
signal downed
signal revived
signal state_changed(old: int, new: int)
signal perks_changed

enum State { MOVE, SLIDE, DEAD, DOWNED }

## Seconds a downed player lasts before dying, and holding F to revive.
const BLEED_TIME := 30.0
const REVIVE_TIME := 3.0
const REVIVE_RADIUS := 56.0
## Crawling speed while down (fraction of max_speed).
const CRAWL := 0.18
## State updates sent per second to the other copies.
const NET_RATE := 30.0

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
## Seconds between slide activations, counted from the start of each slide.
@export_range(0.1, 60.0, 0.1, "or_greater") var slide_cooldown: float = 5.0
## Initial slide speed.
@export var slide_speed: float = 528.0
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
## Read by the HUD; only the local player's physics tick advances the cooldown.
var slide_cooldown_remaining := 0.0
var _since_slide := INF ## time since the last slide ended
var _squash := Vector2.ONE ## sprite squash & stretch (start/stop)
var _squash_tween: Tween
## The body leans into the run, jerks over when hit (radians), and settles
## when a run stops.
var _flinch := 0.0
var _was_running := false
var _shadow: Sprite2D
## Off while a hub menu is open (no moving or sliding).
var controls_enabled := true
var health := 100.0
var _since_hurt := INF
var _iframes := 0.0
var _hurt_anim := 0.0
var _slow := 1.0
var _slow_time := 0.0
## Seconds left of the spitter's stench (every copy counts it down; the
## owner starts it, make_stink()).
var stench := 0.0
## Multiplayer: the peer that plays this character, and whether it is this
## copy's own player. Set before it enters the tree (NetGame).
var peer_id := 1
var is_local := true
## Seconds left before a downed player dies (or, self_reviving, gets up).
var bleed := 0.0
## Solo with RECOVERY: down, but getting back up alone when bleed runs out.
var self_reviving := false
var _net_t := 0.0
var _net_pos := Vector2.ZERO
var _net_vel := Vector2.ZERO
var _net_age := 0.0
var _net_synced := false
var _tag: Label
## Each player owns their own syringes, including in multiplayer.
var perks: Array[String] = []
var pending_perk := ""
var injection_remaining := 0.0
var _perk_base := {}
var _syringe_fx: SyringeFX
## Blood, the ring of time and the heartbeat while down.
var downed_fx: DownedFX
## Zombies already shoved by the current slide (each one once).
var _slide_shoved := {}


func _ready() -> void:
	add_to_group(&"player")
	_perk_base = {"max_health": max_health, "max_speed": max_speed,
		"regen_delay": regen_delay, "regen_rate": regen_rate, "slide_cooldown": slide_cooldown}
	_syringe_fx = SyringeFX.new()
	_syringe_fx.name = "SyringeFX"
	_syringe_fx.visible = false
	add_child(_syringe_fx)
	var stench_fx := StenchFX.new()
	stench_fx.name = "StenchFX"
	stench_fx.visible = false
	add_child(stench_fx)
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
	downed_fx = DownedFX.new()
	downed_fx.name = "DownedFX"
	add_child(downed_fx)
	move_child(downed_fx, 1)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	sprite.sprite_frames.set_animation_loop(&"knocked", false)
	set_multiplayer_authority(peer_id)
	add_to_group(&"interactables")
	if not is_local:
		_make_puppet()
	else:
		# The screen follows this copy's player, whatever order the players
		# were created in.
		camera.enabled = true
		camera.make_current()
	if not armed:
		_disarm.call_deferred()


func _physics_process(delta: float) -> void:
	_update_injection(delta)
	stench = maxf(stench - delta, 0.0)
	if not is_local:
		_puppet_physics(delta)
		return
	slide_cooldown_remaining = maxf(slide_cooldown_remaining - delta, 0.0)
	_update_health(delta)
	_send_state(delta)
	if state == State.DEAD:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		move_and_slide()
		return
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var wants_slide := can_slide() \
		and Input.is_action_just_pressed(&"slide") and input != Vector2.ZERO

	match state:
		State.DOWNED:
			# Crawling, slowly.
			_move_state(input * CRAWL, delta)
			bleed -= delta
			if bleed <= 0.0:
				if self_reviving:
					_get_up_alone()
				else:
					_die()
		State.MOVE:
			_since_slide += delta
			if wants_slide:
				_start_slide(input)
			else:
				_move_state(input, delta)
				_zombie_block(delta)
		State.SLIDE:
			_slide_state(delta)
			_slide_shove()

	move_and_slide()
	_update_aim()
	_update_animation(input)


func _process(_delta: float) -> void:
	if not is_local:
		return
	# Also updated per frame so the aim follows the mouse without lag.
	if state != State.DEAD:
		_update_aim()
	_update_spectate()


func _move_state(input: Vector2, delta: float) -> void:
	if input != Vector2.ZERO:
		var injecting_speed := 0.45 if is_injecting() else 1.0
		velocity = velocity.move_toward(input * max_speed * _slow * injecting_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


## Zombies block the way: most of the push into a zombie is cancelled and an
## overlapping player is eased out of it. Never all of it
## (Tuning.ZOMBIE_BLOCK_STRENGTH < 1), so the player can always squeeze
## through slowly and is never locked in by the horde.
func _zombie_block(delta: float) -> void:
	var push := Vector2.ZERO
	var wanted := velocity
	for n in get_tree().get_nodes_in_group(&"zombies"):
		var z := n as Zombie
		if z == null or z.state == Zombie.State.EMERGE or z.state == Zombie.State.LEAP \
				or z.state == Zombie.State.DEAD:
			continue
		var r := Tuning.ZOMBIE_BLOCK_RADIUS * z.body_scale()
		var d := global_position - z.global_position
		var l2 := d.length_squared()
		if l2 >= r * r or l2 < 0.01:
			continue
		var l := sqrt(l2)
		var out := d / l
		var into := -velocity.dot(out)
		if into > 0.0:
			velocity += out * into * Tuning.ZOMBIE_BLOCK_STRENGTH
		push += out * Tuning.ZOMBIE_BLOCK_PUSH * (1.0 - l / r)
	# However many zombies are in the way, the player keeps at least
	# (1 - STRENGTH) of their speed where they want to go: never locked in.
	var speed := wanted.length()
	if speed > 1.0:
		var ahead := wanted / speed
		var short := speed * (1.0 - Tuning.ZOMBIE_BLOCK_STRENGTH) - velocity.dot(ahead)
		if short > 0.0:
			velocity += ahead * short
			# ...and the easing-out does not push them back against it.
			push -= ahead * minf(push.dot(ahead), 0.0)
	if push != Vector2.ZERO:
		# Eased out without going into the walls.
		move_and_collide(push.limit_length(Tuning.ZOMBIE_BLOCK_PUSH) * delta)


## Sliding into zombies: they are shoved aside (each one once per slide) and
## the slide goes on through them.
func _slide_shove() -> void:
	for n in get_tree().get_nodes_in_group(&"zombies"):
		var z := n as Zombie
		if z == null or z.state == Zombie.State.EMERGE or z.state == Zombie.State.DEAD \
				or _slide_shoved.has(z):
			continue
		var r := Tuning.ZOMBIE_BLOCK_RADIUS * z.body_scale() + 8.0
		var d := z.global_position - global_position
		if d.length_squared() > r * r:
			continue
		_slide_shoved[z] = true
		var away := d.normalized() if d.length_squared() > 0.01 else _slide_direction.orthogonal()
		var dir := (away + _slide_direction * 0.5).normalized()
		if NetGame.instance:
			NetGame.instance.shove_zombie(z, dir, Tuning.SLIDE_SHOVE_FORCE, Tuning.SLIDE_SHOVE_STUN)
		else:
			z.shove(dir, Tuning.SLIDE_SHOVE_FORCE, Tuning.SLIDE_SHOVE_STUN)


func can_slide() -> bool:
	return is_local and controls_enabled and state == State.MOVE \
		and not is_injecting() and slide_cooldown_remaining <= 0.0


func _start_slide(direction: Vector2) -> void:
	if not can_slide() or direction == Vector2.ZERO:
		return
	slide_cooldown_remaining = slide_cooldown
	_iframes = maxf(_iframes, slide_iframes)
	_slide_direction = direction
	_slide_shoved.clear()
	state = State.SLIDE
	var start_speed := maxf(slide_speed, velocity.length())
	velocity = _slide_direction * minf(start_speed, slide_max_speed)
	slide_fx.start(_slide_direction, false)
	_body_sound(&"slide")
	# Start: the body stretches horizontally and "sinks" a little.
	_play_squash(Vector2(1.16, 0.86), 0.22)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.08)
	# Camera pulls back a little while sliding (sense of speed) and kicks along.
	camera.set(&"slide_zoom", -0.045)
	get_tree().call_group(&"player_camera", &"add_kick", _slide_direction * 6.0)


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
	_apply_aim(aim_pivot.get_global_mouse_position() - aim_pivot.global_position)


## Points the gun along to_mouse (puppets: along the owner's aim).
func _apply_aim(to_mouse: Vector2) -> void:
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


## Running: footsteps, and a small dust puff on each footfall.
func _on_sprite_frame_changed() -> void:
	if state != State.MOVE or sprite.animation != &"run" or not (sprite.frame in [1, 5]):
		return
	var speed := velocity.length()
	if speed > max_speed * 0.25:
		_body_sound(&"step", -4.0 * (1.0 - minf(speed / max_speed, 1.0)))
	if speed > max_speed * 0.6:
		WeaponFX.dust(global_position + Vector2(0, -2), -velocity.normalized(), 2, 0.3)


## A sound of this character: from the player's own spot for this copy's
## player, from where they are for a teammate.
func _body_sound(id: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	if is_local:
		Sfx.play(id, volume_db, pitch)
	else:
		Sfx.play_at(id, global_position, volume_db - 2.0, pitch)


func _update_animation(input: Vector2) -> void:
	sprite.scale = Vector2.ONE * visual_scale * _squash
	sprite.rotation = 0.0
	# Blink while invulnerable after a hit.
	sprite.visible = _hurt_anim > 0.0 or _iframes <= 0.0 or state == State.SLIDE or fmod(_iframes, 0.1) < 0.06
	if _shadow:
		# Stretches along the slide, breathes slightly with the squash.
		var stretch := Vector2(1.35, 0.85) if state == State.SLIDE else Vector2.ONE
		_shadow.scale = _shadow.scale.lerp(stretch * Vector2(_squash.x, 1.0), 0.3)
	sprite.modulate = Color.WHITE
	if is_injecting() and is_standing():
		_face(aim_direction.x)
		# Walking is allowed (slowly) while applying it.
		sprite.play(&"run" if input != Vector2.ZERO or velocity.length() > 10.0 else &"idle")
		var progress := 1.0 - injection_remaining / Perks.INJECTION_TIME
		var lean := sin(progress * PI)
		sprite.rotation = lean * 0.08 * (1.0 if sprite.flip_h else -1.0)
		# The needle going in makes the body flinch; the dose glows on it.
		var stab := SyringeFX.stab_at(progress)
		sprite.scale *= Vector2(1.0 - lean * 0.04 + stab * 0.08, 1.0 + lean * 0.03 - stab * 0.07)
		var tint: Color = Perks.get_perk(pending_perk).get("color", Color.WHITE)
		var glow := SyringeFX.glow_at(progress) * (0.75 + 0.25 * sin(progress * 40.0))
		sprite.modulate = Color.WHITE.lerp(tint.lightened(0.45), glow * 0.35)
		return
	match state:
		State.MOVE:
			# Always faces where it is aiming.
			_face(aim_direction.x)
			_body_motion(input)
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
		State.DOWNED:
			_face(aim_direction.x)
			sprite.visible = true
			if sprite.animation != &"knocked":
				sprite.play(&"knocked")
			# Breathing hard on the ground, in time with the heart.
			var b := downed_fx.beat if is_local else Pulse.heartbeat()
			sprite.scale *= Vector2(1.0 + 0.035 * b, 1.0 - 0.05 * b)


## Weight in the body: it jerks over when hit and settles with a small squash
## when a run comes to a stop. (No lean into the run: a pixel-art body turned
## by a few degrees all the time comes out with jagged, sheared pixels.)
func _body_motion(input: Vector2) -> void:
	var delta := get_physics_process_delta_time()
	var speed := velocity.length()
	_flinch *= exp(-12.0 * delta)
	sprite.rotation = _flinch if absf(_flinch) > 0.01 else 0.0
	if speed > max_speed * 0.8:
		_was_running = true
	elif _was_running and speed < max_speed * 0.2 and input == Vector2.ZERO:
		_was_running = false
		_play_squash(Vector2(1.07, 0.93), 0.18)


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
	for n in [^"AimLayer", ^"WeaponHUD"]:
		var layer := get_node_or_null(n) as CanvasLayer
		if layer:
			layer.visible = false
			layer.process_mode = Node.PROCESS_MODE_DISABLED


func is_dead() -> bool:
	return state == State.DEAD


func is_down() -> bool:
	return state == State.DOWNED


## On their feet: can buy, revive, and zombies go after them.
func is_standing() -> bool:
	return state == State.MOVE or state == State.SLIDE


## Zombie hit. Returns false if it did not land (invulnerable, down or dead).
## source "acid" is a burn: no claw marks or knockback, lighter shake.
## source "friendly" (a teammate's shot) is as light, and leaves no
## invulnerability (so it never shields the player from the zombies).
## Only the copy that owns the player takes damage (NetGame.damage_player()).
func take_damage(amount: float, from_dir: Vector2, source := &"melee") -> bool:
	if not is_local or not is_standing() or _iframes > 0.0:
		return false
	var light := source == &"acid" or source == &"friendly"
	health = maxf(health - amount, 0.0)
	_since_hurt = 0.0
	if source != &"friendly":
		_iframes = hit_iframes
	_hurt_anim = 0.22
	_flinch = signf(from_dir.x if from_dir.x != 0.0 else 1.0) * (0.06 if light else 0.2)
	if light:
		get_tree().call_group(&"player_camera", &"add_trauma", 0.12)
	else:
		velocity += from_dir * hit_knockback
		get_tree().call_group(&"player_camera", &"add_trauma", 0.38)
		get_tree().call_group(&"player_camera", &"add_kick", from_dir * 10.0)
		_hurt_fx(from_dir)
		if NetGame.online():
			_net_hurt.rpc(from_dir)
	Sfx.play(&"hurt", 0.0 if not light else -8.0)
	health_changed.emit(health, max_health)
	damaged.emit(amount)
	if health <= 0.0:
		if NetGame.instance and NetGame.instance.can_revive():
			_go_down()
		elif _can_get_up_alone():
			_go_down(true)
		else:
			_die()
	return true


func _hurt_fx(from_dir: Vector2) -> void:
	WeaponFX.blood(global_position + Vector2(0, -22), from_dir, Color(0.62, 0.05, 0.05), 9)
	WeaponFX.slash(global_position + Vector2(0, -24), from_dir)


## Solo, holding RECOVERY, with self revives left this game.
func _can_get_up_alone() -> bool:
	return not NetGame.online() and has_perk("adrenaline") and Game.self_revives_left() > 0


## Down: crawls and can still shoot; a teammate can revive them, or (alone,
## solo with RECOVERY) they get back up by themselves when bleed runs out.
func _go_down(alone := false) -> void:
	self_reviving = alone
	if alone:
		Game.self_revives += 1
	clear_perks()
	if state == State.SLIDE:
		slide_fx.stop(_slide_direction)
		camera.set(&"slide_zoom", 0.0)
	_set_state(State.DOWNED)
	bleed = Perks.SELF_REVIVE_TIME if alone else BLEED_TIME
	health = 0.0
	sprite.visible = true
	sprite.rotation = 0.0
	sprite.play(&"knocked")
	Sfx.play(&"hurt", 2.0, 0.7, 0.0)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.5)
	downed.emit()


## A teammate got them back up (the host asks the owner, NetGame.to_owner()).
func revive() -> void:
	if state != State.DOWNED:
		return
	self_reviving = false
	_set_state(State.MOVE)
	health = max_health * 0.5
	_since_hurt = 0.0
	_iframes = 1.5
	sprite.play(&"idle")
	health_changed.emit(health, max_health)
	revived.emit()


## Solo, RECOVERY: back up alone, with a burst that throws back the zombies
## around and a few seconds to get away.
func _get_up_alone() -> void:
	revive()
	_iframes = 3.0
	var tint: Color = Perks.get_perk("adrenaline").get("color", Color.WHITE)
	SyringeFX.burst(global_position, tint)
	# The shove: dust pushed out along the ground all around.
	WeaponFX.dust_ring(global_position, 150.0, 0.5, 28)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.35)
	get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.06)
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var zombie := z as Node2D
		if zombie and zombie.global_position.distance_to(global_position) < 150.0 and zombie.has_method(&"shove"):
			zombie.shove((zombie.global_position - global_position).normalized(), 420.0)


## Dead in multiplayer: back on their feet at pos (next round), with only the
## starting pistol.
func respawn(pos: Vector2) -> void:
	if state != State.DEAD:
		return
	clear_perks()
	_set_state(State.MOVE)
	slide_cooldown_remaining = 0.0
	global_position = pos
	velocity = Vector2.ZERO
	health = max_health
	_since_hurt = 0.0
	_iframes = 2.0
	sprite.play(&"idle")
	aim_pivot.visible = true
	var aim_layer := get_node_or_null(^"AimLayer") as CanvasLayer
	if aim_layer:
		aim_layer.visible = true
	camera.set(&"hold_center", false)
	camera.set(&"follow", null)
	camera.reset_smoothing()
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder.reset_loadout()
	WeaponFX.dust(global_position, Vector2.UP, 10, 0.5)
	Sfx.play(&"get_up", 0.0, 1.0, 0.0)
	health_changed.emit(health, max_health)


func _set_state(s: State) -> void:
	if s == state:
		return
	var old := state
	state = s
	if s == State.DOWNED or s == State.DEAD:
		stench = 0.0
	state_changed.emit(old, s)


# --- Things the host asks the owner to do (NetGame.to_owner()) ----------------------

func give_weapon(i: int) -> void:
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder.give_weapon(i)


func refill_weapon(i: int) -> void:
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder.refill(i)


func refill_all() -> void:
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder.refill_all()


## A sound only this player hears (bought, not enough points...).
func feedback(sound: StringName) -> void:
	Sfx.play(sound, 0.0, 1.0, 0.0)


## Adds to this player's stats of the game (Game.stats).
func add_stat(key: String, amount: float) -> void:
	if Game.stats.has(key):
		Game.stats[key] += amount


# --- Syringes ------------------------------------------------------------------------

func has_perk(id: String) -> bool:
	return id in perks


func perk_param(id: String, key: String, default: float) -> float:
	return float(Perks.get_perk(id).params.get(key, default)) if has_perk(id) else default


func is_injecting() -> bool:
	return pending_perk != ""


## Called on every copy by the host after a successful purchase.
func inject_syringe(id: String) -> void:
	if not is_standing() or is_injecting() or has_perk(id) or Perks.get_perk(id).is_empty():
		return
	if state == State.SLIDE:
		_end_slide()
	pending_perk = id
	injection_remaining = Perks.INJECTION_TIME
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder._cancel_reload()
	aim_pivot.visible = false
	var aim_layer := get_node_or_null(^"AimLayer") as CanvasLayer
	if aim_layer:
		aim_layer.visible = false
	_syringe_fx.pose(0.0, aim_direction.x, visual_scale, Perks.get_perk(id).color)
	_body_sound(&"syringe_cap")
	perks_changed.emit()


func _update_injection(delta: float) -> void:
	if not is_injecting():
		return
	if not is_standing():
		_cancel_injection()
		return
	var before := 1.0 - injection_remaining / Perks.INJECTION_TIME
	injection_remaining = maxf(injection_remaining - delta, 0.0)
	var now := 1.0 - injection_remaining / Perks.INJECTION_TIME
	# The needle goes in, then the plunger pushes the dose.
	if before < SyringeFX.STAB_AT and now >= SyringeFX.STAB_AT:
		_body_sound(&"syringe_stab")
	elif before < SyringeFX.STAB_AT + 0.06 and now >= SyringeFX.STAB_AT + 0.06:
		_body_sound(&"syringe_push")
	var id := pending_perk
	_syringe_fx.pose(1.0 - injection_remaining / Perks.INJECTION_TIME,
		aim_direction.x, visual_scale, Perks.get_perk(id).color)
	if injection_remaining > 0.0:
		return
	if not has_perk(id):
		perks.append(id)
	_cancel_injection()
	refresh_perks(true)
	SyringeFX.burst(global_position, Perks.get_perk(id).color)
	_body_sound(&"syringe_rush")
	if is_local:
		if NetGame.online():
			_net_perks.rpc(PackedStringArray(perks))
	perks_changed.emit()


func _cancel_injection() -> void:
	pending_perk = ""
	injection_remaining = 0.0
	if _syringe_fx:
		_syringe_fx.visible = false
	if is_instance_valid(aim_pivot):
		aim_pivot.visible = armed and not is_dead()
	var aim_layer := get_node_or_null(^"AimLayer") as CanvasLayer
	if aim_layer:
		aim_layer.visible = armed and not is_dead()


## Recalculate from original values so effects never stack with themselves.
func refresh_perks(add_health := false) -> void:
	if _perk_base.is_empty():
		return
	var old_health := max_health
	var old_cooldown := slide_cooldown
	max_health = perk_param("thick_skin", "max_health", float(_perk_base.max_health))
	max_speed = float(_perk_base.max_speed) * perk_param("endurance", "speed_mult", 1.0)
	regen_delay = float(_perk_base.regen_delay) * perk_param("adrenaline", "regen_delay_mult", 1.0)
	regen_rate = perk_param("adrenaline", "regen_rate", float(_perk_base.regen_rate))
	slide_cooldown = perk_param("reflex", "slide_cooldown", float(_perk_base.slide_cooldown))
	if old_cooldown != slide_cooldown:
		slide_cooldown_remaining = clampf(slide_cooldown_remaining / maxf(old_cooldown, 0.001), 0.0, 1.0) * slide_cooldown
	health = minf(max_health, health + (maxf(max_health - old_health, 0.0) if add_health else 0.0))
	if is_local:
		Game.perks.assign(perks)
		health_changed.emit(health, max_health)


func clear_perks(sync := true) -> void:
	_cancel_injection()
	perks.clear()
	refresh_perks()
	perks_changed.emit()
	if sync and is_local and NetGame.online():
		_net_perks.rpc(PackedStringArray())


@rpc("authority", "call_remote", "reliable")
func _net_perks(ids: PackedStringArray) -> void:
	perks.clear()
	for id in ids:
		if not Perks.get_perk(id).is_empty() and not has_perk(id):
			perks.append(id)
	if ids.is_empty():
		_cancel_injection()
	refresh_perks()
	perks_changed.emit()


# --- Reviving (teammates hold F next to a downed player) -------------------------

func interact_point() -> Vector2:
	return global_position


func interact_radius() -> float:
	return REVIVE_RADIUS


func interact_prompt() -> Dictionary:
	if is_local or state != State.DOWNED:
		return {}
	var actor := NetGame.instance.local_player if NetGame.instance else null
	var duration := REVIVE_TIME * (actor.perk_param("adrenaline", "revive_mult", 1.0) if actor else 1.0)
	return {"text": "REVIVE %s" % Net.player_name(peer_id), "price": 0, "hold": duration}


## Host: actor finished reviving this player.
func interact(actor: Player) -> void:
	if state != State.DOWNED or actor == self or not actor.is_standing():
		return
	if NetGame.instance:
		NetGame.instance.to_owner(self, &"revive")
		var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
		if director:
			director.announce("%s REVIVED %s" % [Net.player_name(actor.peer_id), Net.player_name(peer_id)],
				Color(0.55, 1.0, 0.45))


## Health back. Shows a small green flash on the body.
func heal(amount: float) -> void:
	if state == State.DEAD or health >= max_health:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)
	Sfx.play(&"heal")
	sprite.self_modulate = Color(0.75, 1.0, 0.75)
	create_tween().tween_property(sprite, "self_modulate", Color.WHITE, 0.25)


## A spitter's direct hit (owner): the player reeks for Tuning.STENCH_TIME
## (a new hit starts it over). The other copies are told, so the host's
## zombies smell it and everyone sees the fumes.
func make_stink() -> void:
	if not is_local or not is_standing():
		return
	_set_stench(Tuning.STENCH_TIME)
	if NetGame.online():
		_net_stench.rpc(Tuning.STENCH_TIME)


@rpc("authority", "call_remote", "reliable")
func _net_stench(time: float) -> void:
	_set_stench(time)


func _set_stench(time: float) -> void:
	stench = maxf(stench, time)


## Reeking and on their feet: the zombies around go for them.
func is_stinking() -> bool:
	return stench > 0.0 and is_standing()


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
	if not is_standing():
		return
	_since_hurt += delta
	if _since_hurt > regen_delay and health < max_health:
		health = minf(health + regen_rate * delta, max_health)
		health_changed.emit(health, max_health)


func _die() -> void:
	clear_perks()
	if state == State.SLIDE:
		slide_fx.stop(_slide_direction)
		camera.set(&"slide_zoom", 0.0)
	_set_state(State.DEAD)
	health = 0.0
	_show_dead()
	camera.set(&"hold_center", true)
	died.emit()


func _show_dead() -> void:
	sprite.visible = true
	sprite.rotation = 0.0
	sprite.play(&"death")
	aim_pivot.visible = false
	var aim_layer := get_node_or_null(^"AimLayer") as CanvasLayer
	if aim_layer:
		aim_layer.visible = false


## Dead in multiplayer: the camera watches a teammate on their feet.
func _update_spectate() -> void:
	if state != State.DEAD or NetGame.instance == null:
		return
	var follow: Variant = camera.get(&"follow")
	if is_instance_valid(follow) and (follow as Player).is_standing():
		return
	var mates := NetGame.instance.standing_players()
	camera.set(&"follow", mates[0] if not mates.is_empty() else null)


## Dead: a click, Q / E or the mouse wheel switches to another teammate.
func _unhandled_input(event: InputEvent) -> void:
	if not is_local or state != State.DEAD or NetGame.instance == null or not controls_enabled:
		return
	var step := 0
	if event.is_action_pressed(&"next_weapon") or event.is_action_pressed(&"shoot"):
		step = 1
	elif event.is_action_pressed(&"previous_weapon"):
		step = -1
	if step != 0:
		spectate_next(step)
		get_viewport().set_input_as_handled()


## Watches the next (step 1) or previous (-1) teammate on their feet.
func spectate_next(step: int) -> void:
	if NetGame.instance == null:
		return
	var mates := NetGame.instance.standing_players()
	mates.erase(self)
	if mates.is_empty():
		return
	var i := mates.find(spectating())
	camera.set(&"follow", mates[posmod(i + step, mates.size())])


## Who the camera watches while dead (null = nobody / itself).
func spectating() -> Player:
	var follow: Variant = camera.get(&"follow")
	return follow as Player if is_instance_valid(follow) else null


# --- Network copies -----------------------------------------------------------------

## A copy of another player: no camera, no input, no aim line or gun HUD,
## does not block anything; a name tag over the head.
func _make_puppet() -> void:
	camera.enabled = false
	camera.remove_from_group(&"player_camera")
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	for n in [^"AimLayer", ^"WeaponHUD"]:
		var layer := get_node_or_null(n)
		if layer:
			layer.queue_free()
	collision_layer = 0
	collision_mask = 0
	_tag = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 10
	ls.font_color = Color(0.91, 0.86, 0.74)
	ls.outline_size = 4
	ls.outline_color = Color(0.02, 0.02, 0.04, 0.9)
	_tag.label_settings = ls
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.custom_minimum_size = Vector2(120, 0)
	_tag.position = Vector2(-60, -64)
	_tag.text = Net.player_name(peer_id)
	_tag.z_index = 20
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_tag.material = mat
	add_child(_tag)


## Owner: sends its state to the other copies NET_RATE times a second.
func _send_state(delta: float) -> void:
	if not NetGame.online() or NetGame.instance == null or not NetGame.instance.is_started:
		return
	_net_t -= delta
	if _net_t > 0.0:
		return
	_net_t = 1.0 / NET_RATE
	var holder := aim_pivot as WeaponHolder
	_net_state.rpc(global_position, velocity, aim_direction.angle(), state, _slide_direction,
		holder.index if holder else 0, holder.reloading if holder else false,
		PackedInt32Array(holder.slots) if holder else PackedInt32Array(),
		PackedInt32Array(holder.upgraded_weapons) if holder else PackedInt32Array(),
		holder.loadout_revision if holder else 0, holder.inventory_revision if holder else 0,
		health, max_health, bleed)


@rpc("authority", "call_remote", "unreliable_ordered")
func _net_state(pos: Vector2, vel: Vector2, aim: float, s: int, slide_dir: Vector2,
		weapon: int, reloading: bool, slots: PackedInt32Array, upgrades: PackedInt32Array,
		loadout_revision: int, inventory_revision: int, hp: float, max_hp: float, bleed_left: float) -> void:
	_net_pos = pos
	_net_vel = vel
	_net_age = 0.0
	if not _net_synced:
		_net_synced = true
		global_position = pos
	_apply_aim(Vector2.from_angle(aim) * 40.0)
	_slide_direction = slide_dir
	health = hp
	max_health = max_hp
	bleed = bleed_left
	var holder := aim_pivot as WeaponHolder
	if holder:
		holder.net_update(weapon, reloading, slots, upgrades, loadout_revision, inventory_revision)
	var new_state := s as State
	if new_state != state:
		var old := state
		_set_state(new_state)
		match new_state:
			State.SLIDE:
				slide_fx.start(_slide_direction, old == State.SLIDE)
			State.DEAD:
				clear_perks(false)
				_show_dead()
			State.DOWNED:
				clear_perks(false)
				sprite.play(&"knocked")
			State.MOVE:
				aim_pivot.visible = armed and not is_injecting()
		if old == State.SLIDE:
			slide_fx.stop(_slide_direction)


## Puppet frame: glides toward the owner's position (a little ahead by its
## speed) and animates.
func _puppet_physics(delta: float) -> void:
	_hurt_anim = maxf(_hurt_anim - delta, 0.0)
	if not _net_synced:
		return
	_net_age += delta
	var target := _net_pos + _net_vel * minf(_net_age, 0.12)
	global_position = global_position.lerp(target, 1.0 - exp(-16.0 * delta))
	velocity = _net_vel
	if state == State.SLIDE:
		slide_fx.update(_slide_direction, delta)
	if state != State.DEAD:
		_update_animation(_net_vel)
	if _tag:
		_tag.text = Net.player_name(peer_id) + ("  DOWN" if state == State.DOWNED else "")
		_tag.label_settings.font_color = Color(1.0, 0.35, 0.3) if state == State.DOWNED else Color(0.91, 0.86, 0.74)


@rpc("authority", "call_remote", "reliable")
func _net_hurt(from_dir: Vector2) -> void:
	_hurt_anim = 0.22
	_flinch = signf(from_dir.x if from_dir.x != 0.0 else 1.0) * 0.2
	_hurt_fx(from_dir)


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
