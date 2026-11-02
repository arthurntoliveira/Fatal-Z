class_name Zombie
extends CharacterBody2D
## One zombie (all four types; ZombieCatalog holds their art and stats).
##
## Life cycle: steps out of a dark doorway as a silhouette (EMERGE), chases
## the player along the navigation mesh (CHASE), attacks, staggers, dies and
## stays on the ground as a corpse for a while.
##
## Types:
## - walker:  the common one; shambles in and claws.
## - tank:    big, slow and tough; winds up and CHARGES in a straight line.
##            Slamming into a wall stuns it. Bullets do not stagger it.
## - leaper:  fast and fragile; crouches and POUNCES on the player. Shooting
##            it in the air knocks it down.
## - spitter: keeps its distance and SPITS goo that leaves an acid pool.
## - boss:    THE HEADLINER (last arena). Charges like a tank, and on the bar
##            downbeats raises its fists and SLAMS the ground: a red ring warns
##            two beats ahead, the hit lands on the beat. Enraged below half
##            health (faster, slams every bar).
##
## Rhythm: every zombie bobs with the beat, and a PERFECT on-beat hit knocks
## walkers, leapers and spitters down for a moment.
##
## Physics: the body (feet) collides with the world only; bullets hit a
## separate hurtbox (Area2D on the enemy layer) that covers the whole body.

signal hurt(zombie: Zombie, damage: float, grade: Beat.Grade)
signal died(zombie: Zombie)

enum State { EMERGE, CHASE, WINDUP, RECOVER, CROUCH, LEAP, SPIT, CHARGE_WINDUP, CHARGE, SLAM, STUN, DEAD }

const SLAM_RADIUS := 150.0

const WORLD_MASK := 1
const ENEMY_LAYER := 4
const CORPSE_TIME := 7.0
const MAX_CORPSES := 32
const EMERGE_TIME := 0.95

static var _corpses: Array = []
static var _shadow_texture: Texture2D

var kind := "walker"
var stats: Dictionary
var max_health := 100.0
var health := 100.0
var speed := 64.0
var damage := 25.0
var state := State.EMERGE
## Mini-boss (breakdown): bigger, twice the health, worth more points.
var boss := false
## Cooldown multiplier from the difficulty (lower = more aggressive).
var aggression := 1.0
## Last zombies of a round: they run straight at the player.
var _hurried := false
var _hurry_best := INF
var _hurry_t := 0.0
var _enraged := false

var _player: Player
var _sprite: AnimatedSprite2D
var _shadow: Sprite2D
var _hurtbox: Area2D
var _agent: NavigationAgent2D
var _scale := 1.75
var _state_t := 0.0
var _state_len := 0.0
var _attack_cd := 0.0
var _special_cd := 0.0
var _repath := 0.0
var _los := false
var _los_t := 0.0
var _move_vel := Vector2.ZERO
var _knock := Vector2.ZERO
var _dir := Vector2.LEFT
var _target := Vector2.ZERO
var _leap_from := Vector2.ZERO
var _height := 0.0
var _struck := false
var _door := {}
var _hit_anim := 0.0
var _bar := 0.0
var _death_anim := &"death_0"
# Pose (visual only): offset of the sprite, squash and tint, eased every frame.
var _pose_lunge := Vector2.ZERO
var _pose_squash := Vector2.ONE
var _lunge := Vector2.ZERO
var _squash := Vector2.ONE
var _tint := Color.WHITE
var _flash := 0.0
var _flash_mat: ShaderMaterial
static var _flash_shader: Shader = preload("res://assets/shaders/hit_flash.gdshader")


## Call before adding to the tree. door = a ZombieDoors entry (or {}).
func setup(kind_name: String, hp_mult := 1.0, speed_mult := 1.0, door := {}, is_boss := false) -> void:
	boss = is_boss
	kind = kind_name
	stats = ZombieCatalog.get_type(kind)
	max_health = stats.hp * hp_mult
	health = max_health
	speed = stats.speed * speed_mult * randf_range(0.87, 1.13)
	damage = stats.damage
	_scale = stats.scale
	_door = door
	if boss:
		max_health *= 2.0
		health = max_health
		_scale *= 1.2


func _ready() -> void:
	if stats.is_empty():
		setup(kind)
	add_to_group(&"zombies")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 0  # no collision while stepping out of the door
	var k := _scale / 1.75

	var feet := CollisionShape2D.new()
	var feet_shape := RectangleShape2D.new()
	feet_shape.size = Vector2(12, 6) * _scale
	feet.shape = feet_shape
	feet.position = Vector2(0, -feet_shape.size.y / 2.0)
	add_child(feet)

	_shadow = Sprite2D.new()
	_shadow.texture = _get_shadow_texture()
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow.modulate = Color(0.02, 0.02, 0.05, 0.6)
	_shadow.position = Vector2(0, -1)
	_shadow.scale = Vector2.ONE * k
	add_child(_shadow)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = ZombieCatalog.frames(kind)
	_sprite.offset = Vector2(0, -16)
	_sprite.scale = Vector2.ONE * _scale
	_sprite.play(&"run")
	_sprite.frame = randi() % 8
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = _flash_shader
	_sprite.material = _flash_mat
	add_child(_sprite)

	_hurtbox = Area2D.new()
	_hurtbox.collision_layer = ENEMY_LAYER
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false
	var hb := CollisionShape2D.new()
	var hb_shape := RectangleShape2D.new()
	hb_shape.size = Vector2(16, 24) * _scale
	hb.shape = hb_shape
	hb.position = Vector2(0, -12.5 * _scale)
	_hurtbox.add_child(hb)
	add_child(_hurtbox)

	_agent = NavigationAgent2D.new()
	_agent.path_desired_distance = 14.0
	_agent.target_desired_distance = 10.0
	_agent.radius = 10.0
	add_child(_agent)

	_player = get_tree().get_first_node_in_group(&"player") as Player
	_death_anim = StringName("death_%d" % (randi() % ZombieCatalog.death_count(kind)))
	_special_cd = randf_range(1.2, 2.6)
	if stats.special == "boss":
		Beat.bar.connect(_on_bar)
	if _door.is_empty():
		_door = {"foot": global_position, "exit": global_position + Vector2(0, 12), "up": 0.0}
	global_position = _door.foot
	WeaponFX.dust(global_position, Vector2.DOWN, 4, 0.35)


func _physics_process(delta: float) -> void:
	_state_t += delta
	# Aggression (difficulty) speeds up the attack and special cooldowns.
	_attack_cd -= delta / aggression
	_special_cd -= delta / aggression
	_hit_anim -= delta
	_bar = maxf(_bar - delta, 0.0)
	_pose_lunge = Vector2.ZERO
	_pose_squash = Vector2.ONE
	_tint = Color.WHITE
	match state:
		State.EMERGE: _emerge_state()
		State.CHASE: _chase_state(delta)
		State.WINDUP: _windup_state()
		State.RECOVER: _hold_state(State.CHASE)
		State.STUN: _hold_state(State.CHASE)
		State.CROUCH: _crouch_state()
		State.LEAP: _leap_state(delta)
		State.SPIT: _spit_state()
		State.CHARGE_WINDUP: _charge_windup_state()
		State.SLAM: _slam_state()
		State.CHARGE: _charge_state()
		State.DEAD: _dead_state(delta)
	_knock *= exp(-7.0 * delta)
	_update_visual(delta)


# --- States ------------------------------------------------------------------------

func _set_state(s: State, length := 0.0) -> void:
	state = s
	_state_t = 0.0
	_state_len = length


## Steps out of the doorway: a black silhouette that takes color as it walks
## out of the dark into the street light.
func _emerge_state() -> void:
	var k := clampf(_state_t / EMERGE_TIME, 0.0, 1.0)
	var from: Vector2 = _door.foot
	var to: Vector2 = _door.exit
	global_position = from.lerp(to, k)
	_dir = (to - from).normalized() if to != from else Vector2.DOWN
	if k >= 1.0:
		collision_mask = WORLD_MASK
		_set_state(State.CHASE)


func _chase_state(delta: float) -> void:
	if not _player_alive():
		_move_vel = _move_vel.move_toward(Vector2.ZERO, 400.0 * delta)
		_move()
		return
	var to_p := _player.global_position - global_position
	var dist := to_p.length()
	if _hurried:
		# Not getting any closer (stuck on a corner): come out somewhere else.
		_hurry_t += delta
		if dist < _hurry_best - 40.0:
			_hurry_best = dist
			_hurry_t = 0.0
		elif _hurry_t > 4.0:
			_pop_up_near_player()
	_update_los(delta)
	if _special_cd <= 0.0 and _los:
		match String(stats.special):
			"leap":
				if dist > 70.0 and dist < 210.0:
					_set_state(State.CROUCH, 0.42)
					return
			"spit":
				if dist > 90.0 and dist < 330.0:
					_set_state(State.SPIT, 0.6)
					return
			"charge", "boss":
				if dist > 120.0 and dist < 300.0:
					_set_state(State.CHARGE_WINDUP, 0.8)
					return
	if dist < float(stats.reach) + 6.0 and _attack_cd <= 0.0:
		_dir = to_p / maxf(dist, 0.01)
		_set_state(State.WINDUP, stats.windup)
		return
	var dir := _path_direction(delta, dist)
	var desired := dir * speed if dist > float(stats.reach) * 0.7 else Vector2.ZERO
	_move_vel = _move_vel.move_toward(desired + _separation(), 900.0 * delta)
	if desired != Vector2.ZERO:
		_dir = dir
	_move()


## Melee: leans back, then lunges and claws.
func _windup_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := _state_t / _state_len
	_pose_lunge = -_dir * 5.0 * k
	_pose_squash = Vector2(1.0 + 0.1 * k, 1.0 - 0.08 * k)
	_move()
	if _state_t >= _state_len:
		_pose_lunge = _dir * 10.0
		_lunge = _pose_lunge
		if _player_alive() and global_position.distance_to(_player.global_position) <= float(stats.reach) + 14.0:
			_player.take_damage(damage, _dir)
		_attack_cd = stats.cooldown
		_set_state(State.RECOVER, 0.3)


## Recover / stun: stand still (or lie dizzy) for the state length.
func _hold_state(next: State) -> void:
	_move_vel = _move_vel.move_toward(Vector2.ZERO, 600.0 * get_physics_process_delta_time())
	_move()
	if _state_t >= _state_len:
		_set_state(next)


## Leaper wind-up: crouches low and trembles, then jumps where the player is going.
func _crouch_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := _state_t / _state_len
	_pose_squash = Vector2(1.0 + 0.25 * k, 1.0 - 0.28 * k)
	_pose_lunge = Vector2(roundf(randf_range(-1.0, 1.0)) * k, 0.0)
	_tint = Color.WHITE.lerp(Color(1.0, 0.55, 0.5), k * 0.6)
	_move()
	if _state_t >= _state_len:
		if not _player_alive():
			_set_state(State.CHASE)
			return
		var aim := _player.global_position + _player.velocity * 0.22
		_target = global_position + (aim - global_position).limit_length(240.0)
		_leap_from = global_position
		_struck = false
		_dir = (_target - global_position).normalized()
		_set_state(State.LEAP, clampf(_leap_from.distance_to(_target) / 480.0, 0.28, 0.5))
		WeaponFX.dust(global_position, -_dir, 5, 0.4)


func _leap_state(_delta: float) -> void:
	var k := minf(_state_t / _state_len, 1.0)
	_height = sin(k * PI) * 40.0
	_pose_squash = Vector2(0.86, 1.18)
	var step := _leap_from.lerp(_target, k) - global_position
	var col := move_and_collide(step)
	if not _struck and k > 0.35 and _player_alive() \
			and global_position.distance_to(_player.global_position) < 28.0:
		_struck = true
		_player.take_damage(damage * 1.5, _dir)
	if k >= 1.0 or col:
		_land(0.55)


func _land(recover: float) -> void:
	_height = 0.0
	_squash = Vector2(1.3, 0.72)
	WeaponFX.dust(global_position, Vector2.UP, 6, 0.45)
	if _player:
		var near := 1.0 - clampf(global_position.distance_to(_player.global_position) / 400.0, 0.0, 1.0)
		get_tree().call_group(&"player_camera", &"add_trauma", 0.12 * near)
	_special_cd = randf_range(2.8, 4.0)
	_set_state(State.RECOVER, recover)


## Spitter: swells up glowing, then spits goo at where the player is heading.
func _spit_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := _state_t / _state_len
	var swell := sin(_state_t * 30.0) * 0.04 + 0.12 * k
	_pose_squash = Vector2(1.0 + swell, 1.0 + swell * 0.6)
	_tint = Color.WHITE.lerp(Color(0.85, 1.0, 0.35), k * 0.8)
	_move()
	if _state_t >= _state_len:
		if _player_alive():
			var aim := _player.global_position + _player.velocity * 0.45
			var mouth := global_position + Vector2(_dir.x * 6.0, -24.0 * _scale / 1.75)
			ZombieSpit.launch(mouth, aim)
			_lunge = -_dir * 6.0
		_special_cd = randf_range(3.0, 4.2)
		_set_state(State.RECOVER, 0.4)


## Tank wind-up: two heavy stomps, flushing red, then a straight charge.
func _charge_windup_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := _state_t / _state_len
	var stomp := fmod(_state_t, 0.4) < 0.08
	_pose_squash = Vector2(1.12, 0.88) if stomp else Vector2(1.0 + 0.05 * k, 1.0 - 0.04 * k)
	_tint = Color.WHITE.lerp(Color(1.0, 0.4, 0.35), (0.5 + 0.5 * sin(_state_t * 24.0)) * k)
	if stomp and fmod(_state_t - get_physics_process_delta_time(), 0.4) >= 0.08:
		WeaponFX.dust(global_position, Vector2.UP, 6, 0.45)
		_camera_thump(0.14)
	_move()
	if _state_t >= _state_len:
		if _player_alive():
			_dir = (_player.global_position - global_position).normalized()
		_struck = false
		_set_state(State.CHARGE, 1.0)


func _charge_state() -> void:
	_move_vel = _dir * 380.0
	_pose_squash = Vector2(1.08, 0.94)
	_move()
	if int(_state_t * 12.0) != int((_state_t - get_physics_process_delta_time()) * 12.0):
		WeaponFX.dust(global_position, -_dir, 2, 0.4)
	if not _struck and _player_alive() and global_position.distance_to(_player.global_position) < 38.0:
		_struck = true
		if _player.take_damage(damage, _dir):
			_player.velocity += _dir * 420.0
	if _hit_wall() and _state_t > 0.08:
		# Slammed into a wall: dazed.
		WeaponFX.dust(global_position - _dir * 4.0, -_dir, 12, 0.55)
		_camera_thump(0.35)
		_move_vel = Vector2.ZERO
		_knock = -_dir * 120.0
		_special_cd = 5.0
		_set_state(State.STUN, 1.4)
		return
	if _state_t >= _state_len:
		_special_cd = randf_range(4.5, 6.0)
		_set_state(State.RECOVER, 0.5)


## True if the last move bumped into the map (not into the player).
func _hit_wall() -> bool:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() != _player:
			return true
	return false


func _dead_state(delta: float) -> void:
	_move_vel = _move_vel.move_toward(Vector2.ZERO, 600.0 * delta)
	_move()


func _move() -> void:
	velocity = _move_vel + _knock
	move_and_slide()


# --- Steering ----------------------------------------------------------------------

func _player_alive() -> bool:
	return is_instance_valid(_player) and not _player.is_dead()


func _face_player() -> void:
	if _player:
		var d := _player.global_position - global_position
		if d.length_squared() > 1.0:
			_dir = d.normalized()


## Clear line from the waist to the player (refreshed a few times per second).
func _update_los(delta: float) -> void:
	_los_t -= delta
	if _los_t > 0.0:
		return
	_los_t = randf_range(0.15, 0.25)
	var from := global_position + Vector2(0, -6)
	var to := _player.global_position + Vector2(0, -6)
	var q := PhysicsRayQueryParameters2D.create(from, to, WORLD_MASK, [get_rid(), _player.get_rid()])
	_los = get_world_2d().direct_space_state.intersect_ray(q).is_empty()


## Straight at the player when in sight and close; otherwise along the navmesh.
func _path_direction(delta: float, dist: float) -> Vector2:
	var to_p := (_player.global_position - global_position) / maxf(dist, 0.01)
	if _los and dist < 280.0:
		return to_p
	_repath -= delta
	if _repath <= 0.0:
		_repath = randf_range(0.25, 0.4)
		_agent.target_position = _player.global_position
	var next := _agent.get_next_path_position()
	var d := next - global_position
	if d.length_squared() < 4.0:
		return to_p
	return d.normalized()


## Keeps zombies from stacking on top of each other.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	var radius := 18.0 * _scale / 1.75
	for z in get_tree().get_nodes_in_group(&"zombies"):
		if z == self:
			continue
		var d: Vector2 = global_position - (z as Node2D).global_position
		var r: float = radius + 18.0 * (z as Zombie)._scale / 1.75
		var l := d.length()
		if l < r and l > 0.01:
			push += d / l * (r - l) * 4.0
	return push.limit_length(speed * 0.8)


# --- Damage ------------------------------------------------------------------------

## A bullet hit (called by the weapons).
func take_hit(amount: float, dir: Vector2, point: Vector2, grade: Beat.Grade = Beat.Grade.NONE) -> void:
	if state == State.DEAD:
		return
	health -= amount
	_hit_anim = 0.14
	_knock += dir * clampf(amount / 50.0, 0.4, 2.2) * 80.0 / float(stats.mass)
	var blood: Color = stats.blood
	# Hit flash and a damage number (gold on a PERFECT).
	_flash = 1.0
	_flash_mat.set_shader_parameter(&"flash_color", Color(1.0, 0.86, 0.45) if grade == Beat.Grade.PERFECT else Color(1.0, 0.96, 0.9))
	if amount < 50000.0:
		WeaponFX.damage_number(global_position + Vector2(0, -34.0 * _scale / 1.75 - _height), amount,
			grade == Beat.Grade.PERFECT, get_instance_id())
	WeaponFX.blood(point, dir, blood, 5 + int(amount / 25.0))
	if randf() < 0.3:
		WeaponFX.blood_splat(global_position + dir * randf_range(8.0, 26.0), 0.55, blood)
	if kind == "tank":
		_bar = 3.0
	if stats.special == "boss" and not _enraged and health < max_health * 0.5:
		_enraged = true
		speed *= 1.3
		_camera_thump(0.5)
	hurt.emit(self, amount, grade)
	Sfx.play(&"hit_perfect" if grade == Beat.Grade.PERFECT else &"hit", -3.0 if grade == Beat.Grade.PERFECT else -6.0)
	if health <= 0.0:
		_die(dir, amount)
		return
	if state == State.LEAP:
		# Shot out of the air.
		_land(0.0)
		_stun(0.6)
	elif state == State.EMERGE:
		pass
	elif grade == Beat.Grade.PERFECT and float(stats.mass) < 4.0:
		_stun(0.55)


## Explosions hurt and stagger every zombie in range (tanks too).
func explosion_hit(pos: Vector2, radius: float, damage_amount := 250.0) -> void:
	if state == State.DEAD:
		return
	var reach := radius * 1.35
	var d := global_position.distance_to(pos)
	if d > reach:
		return
	var f := 1.0 - d / reach
	var dir := (global_position - pos).normalized() if d > 1.0 else Vector2.from_angle(randf() * TAU)
	_knock += dir * 380.0 * f / sqrt(float(stats.mass))
	take_hit(damage_amount * (0.35 + 0.65 * f), dir, global_position + Vector2(0, -18), Beat.Grade.NONE)
	if state != State.DEAD and state != State.EMERGE and stats.special != "boss":
		_stun(0.3 + 0.8 * f)


## End of a round: run at the player, and pop up closer if very far away.
func hurry() -> void:
	if _hurried or state == State.DEAD or stats.special == "boss":
		return
	_hurried = true
	speed *= 1.8
	if _player_alive() and global_position.distance_to(_player.global_position) > 1100.0:
		_pop_up_near_player()


## Crawls out of the ground near the player (a stuck or far straggler).
func _pop_up_near_player() -> void:
	var spawner := get_tree().get_first_node_in_group(&"spawn_service")
	if spawner == null or not _player_alive():
		return
	WeaponFX.dust(global_position, Vector2.UP, 6, 0.4)
	global_position = spawner.call(&"on_navmesh", _player.global_position + Vector2.from_angle(randf() * TAU) * 420.0)
	WeaponFX.dust(global_position, Vector2.UP, 8, 0.45)
	_hurry_best = INF
	_hurry_t = 0.0


## STAGE DIVE perk: an on-beat slide shoves the zombies around the player.
func shove(pos: Vector2, radius: float, damage_amount: float) -> void:
	if state == State.DEAD or state == State.EMERGE:
		return
	var d := global_position.distance_to(pos)
	if d > radius:
		return
	var dir := (global_position - pos).normalized() if d > 1.0 else Vector2.from_angle(randf() * TAU)
	_knock += dir * 420.0 / sqrt(float(stats.mass))
	take_hit(damage_amount, dir, global_position + Vector2(0, -18), Beat.Grade.NONE)
	if state != State.DEAD and float(stats.mass) < 4.0:
		_stun(0.5)


## Boss: on the downbeat of every other bar (every bar when enraged) it winds
## up a slam that lands two beats later, on the beat.
func _on_bar(index: int) -> void:
	if state != State.CHASE or not _player_alive():
		return
	if not _enraged and index % 2 == 1:
		return
	if global_position.distance_to(_player.global_position) > SLAM_RADIUS * 2.0:
		return
	_set_state(State.SLAM, Beat.seconds_per_beat() * 2.0)


func _slam_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := clampf(_state_t / _state_len, 0.0, 1.0)
	# Rises up, then comes down hard.
	_height = sin(minf(k * 1.15, 1.0) * PI * 0.5) * 26.0 if k < 0.9 else 0.0
	_pose_squash = Vector2(0.9, 1.12) if k < 0.85 else Vector2(1.3, 0.75)
	_tint = Color.WHITE.lerp(Color(1.0, 0.45, 0.4), k * 0.7)
	_move()
	queue_redraw()
	if _state_t >= _state_len:
		_height = 0.0
		_squash = Vector2(1.4, 0.7)
		WeaponFX.dust(global_position, Vector2.UP, 16, 0.6)
		WeaponFX.shockwave(global_position, SLAM_RADIUS)
		Sfx.play(&"slam", 2.0)
		_camera_thump(0.55)
		if _player_alive() and global_position.distance_to(_player.global_position) < SLAM_RADIUS:
			var away := (_player.global_position - global_position).normalized()
			if _player.take_damage(damage, away):
				_player.velocity += away * 380.0
		_set_state(State.RECOVER, 0.45)


func _stun(time: float) -> void:
	if state == State.EMERGE:
		return
	_height = 0.0
	_set_state(State.STUN, time)


func _die(dir: Vector2, amount: float) -> void:
	_set_state(State.DEAD)
	Sfx.play(&"kill", 0.0 if float(stats.mass) < 4.0 else 3.0, 1.0 if float(stats.mass) < 4.0 else 0.7)
	remove_from_group(&"zombies")
	_hurtbox.set_deferred(&"monitorable", false)
	_hurtbox.get_child(0).set_deferred(&"disabled", true)
	collision_mask = WORLD_MASK
	_height = 0.0
	_bar = 0.0
	_move_vel = Vector2.ZERO
	_knock += dir * clampf(amount / 40.0, 0.5, 3.0) * 60.0
	_sprite.speed_scale = 1.0
	_sprite.play(_death_anim)
	var blood: Color = stats.blood
	WeaponFX.blood(global_position + Vector2(0, -16 * _scale / 1.75), dir, blood, 16, 1.3)
	WeaponFX.blood_splat(global_position + dir * 6.0, 0.9 * _scale / 1.75, blood)
	if kind == "spitter":
		ZombieSpit.pool(global_position, 0.75)
	Frenzy.add_kill()
	died.emit(self)
	# Corpse: lies there for a while, then fades away (oldest go first).
	_corpses = _corpses.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	_corpses.append(self)
	if _corpses.size() > MAX_CORPSES:
		var old: Variant = _corpses.pop_front()
		if is_instance_valid(old):
			(old as Zombie)._fade_out(0.0)
	_fade_out(CORPSE_TIME)


func _fade_out(delay: float) -> void:
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_property(self, "modulate:a", 0.0, 1.2)
	t.tween_callback(queue_free)


func _camera_thump(amount: float) -> void:
	if _player:
		var near := 1.0 - clampf(global_position.distance_to(_player.global_position) / 450.0, 0.0, 1.0)
		get_tree().call_group(&"player_camera", &"add_trauma", amount * near)


# --- Visuals -------------------------------------------------------------------------

func _update_visual(delta: float) -> void:
	_flash = maxf(_flash - delta * 9.0, 0.0)
	if _flash_mat:
		_flash_mat.set_shader_parameter(&"flash", _flash * 0.85 if state != State.DEAD else 0.0)
	_lunge = _lunge.lerp(_pose_lunge, 1.0 - exp(-14.0 * delta))
	_squash = _squash.lerp(_pose_squash, 1.0 - exp(-12.0 * delta))
	if absf(_dir.x) > 0.15:
		# The art faces LEFT: mirror when heading right.
		_sprite.flip_h = _dir.x > 0.0
	var bob := Vector2.ONE
	if state != State.DEAD:
		# The horde bobs on the beat, harder on higher Frenzy tiers.
		var hb := Beat.heartbeat() * (0.35 + 0.65 * Frenzy.level())
		bob = Vector2(1.0 + 0.035 * hb, 1.0 - 0.05 * hb)
	_sprite.scale = Vector2.ONE * _scale * _squash * bob
	var y := -_height
	var color := _tint
	if state == State.EMERGE:
		var k := clampf(_state_t / EMERGE_TIME, 0.0, 1.0)
		y -= float(_door.get("up", 0.0)) * (1.0 - k)
		var light := smoothstep(0.3, 1.0, k)
		color = Color(light, light, light, smoothstep(0.0, 0.22, k))
	_sprite.position = (_lunge + Vector2(0, y)).round()
	_sprite.self_modulate = color
	# Shadow stays on the ground and shrinks while airborne.
	var air := clampf(_height / 40.0, 0.0, 1.0)
	_shadow.scale = Vector2.ONE * (_scale / 1.75) * lerpf(1.0, 0.6, air)
	_shadow.modulate.a = lerpf(0.6, 0.3, air) * (0.0 if state == State.EMERGE and _state_t < 0.2 else 1.0)
	_update_animation()
	if _bar > 0.0 or state == State.DEAD or state == State.RECOVER:
		queue_redraw()


func _update_animation() -> void:
	match state:
		State.DEAD:
			return
		State.STUN:
			_play(&"knocked")
		State.LEAP:
			_play(&"run")
			_sprite.pause()
			_sprite.frame = 3
		State.WINDUP, State.CROUCH, State.SPIT, State.CHARGE_WINDUP, State.RECOVER, State.SLAM:
			_play(&"hit" if _hit_anim > 0.0 else &"idle")
		_:
			if _hit_anim > 0.0:
				_play(&"hit")
			elif velocity.length() > 12.0:
				_play(&"run")
				_sprite.speed_scale = clampf(velocity.length() / float(stats.speed), 0.6, 2.2)
			else:
				_play(&"idle")


func _play(anim: StringName) -> void:
	if _sprite.animation != anim:
		_sprite.speed_scale = 1.0
		_sprite.play(anim)
	elif not _sprite.is_playing():
		_sprite.play()


## Tank health bar (only after it has been hurt recently) and the boss slam
## warning ring.
func _draw() -> void:
	if state == State.SLAM:
		var k := clampf(_state_t / _state_len, 0.0, 1.0)
		var col := Color(1.0, 0.18, 0.12, 0.35 + 0.5 * k)
		PixelArt.ring(self, Vector2.ZERO, SLAM_RADIUS, col, PixelArt.FX_PIXEL, 2)
		PixelArt.ring(self, Vector2.ZERO, SLAM_RADIUS * k, Color(col, 0.5))
	if _bar <= 0.0 or state == State.DEAD:
		return
	var a := clampf(_bar, 0.0, 1.0)
	var w := 36.0
	var top := Vector2(-w / 2.0, -33.0 * _scale - 8.0 - _height).round()
	draw_rect(Rect2(top - Vector2(2, 2), Vector2(w + 4, 7)), Color(0.02, 0.02, 0.04, 0.85 * a))
	draw_rect(Rect2(top, Vector2(w, 3)), Color(0.25, 0.04, 0.04, a))
	draw_rect(Rect2(top, Vector2(roundf(w * health / max_health), 3)), Color(0.85, 0.12, 0.08, a))


static func _get_shadow_texture() -> Texture2D:
	if _shadow_texture:
		return _shadow_texture
	_shadow_texture = PixelArt.shadow(14, 5)
	return _shadow_texture
