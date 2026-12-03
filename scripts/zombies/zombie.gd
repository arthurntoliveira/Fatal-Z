class_name Zombie
extends CharacterBody2D
## One zombie (all four types; ZombieCatalog holds their art and stats).
##
## Life cycle: steps out of a dark doorway as a silhouette (EMERGE), chases
## the player along the navigation mesh (CHASE), attacks, staggers, dies and
## stays on the ground as a corpse for a while.
##
## Hunting (CHASE): about half the walkers and leapers are flankers: each picks a side
## of the player (one of SECTORS around them, the least crowded near its own
## side, _pick_approach()) and comes in from there along the streets, so the
## horde closes in all around instead of queueing up in front. The others
## press straight in. All of them lead a running player (head for where they
## will be), put on a burst of speed for the last steps, and the claw lunges
## forward. From round 4 some walkers are runners (Rounds.runner_chance()).
##
## The spitter's stench: a player hit right by a glob reeks for a while
## (Player.stench). Every zombie within Tuning.STENCH_RADIUS of them (but
## PATIENT ZERO) smells it: it goes for them before anyone else, gives up
## flanking and comes straight in, a little faster (never past
## Tuning.STENCH_SPEED_CAP), flushed red; catching the scent it growls.
##
## Types:
## - walker:  the common one; shambles in and claws.
## - tank:    big, slow and tough; winds up and CHARGES in a straight line.
##            Slamming into a wall stuns it. Bullets do not stagger it.
## - leaper:  fast and fragile; crouches and POUNCES on the player. Shooting
##            it in the air knocks it down.
## - spitter: keeps its distance and SPITS goo that leaves an acid pool.
## - boss:    PATIENT ZERO, the mini-boss of every 10th round. CHARGES like a
##            tank but leads the player and steers through the first part
##            of it; up close it SLAMS the ground, from further away it LEAPS
##            at the player and slams where it lands (a red ring marks the
##            spot). Enraged below half health: faster, slams sooner, wider
##            and more often, and follows a slam with a charge.
##
##
## Physics: the body (feet) collides with the world only; bullets hit a
## separate hurtbox (Area2D on the enemy layer) that covers the whole body.
##
## Multiplayer (NetGame): the host runs every zombie and goes after the
## nearest player on their feet. The other copies are puppets: they follow
## the host's snapshots (apply_snapshot()) and play the hits, deaths and
## effects it sends (hit_visuals(), puppet_die(), play_effect()).

signal hurt(zombie: Zombie, damage: float)
signal died(zombie: Zombie)

enum State { EMERGE, CHASE, WINDUP, RECOVER, CROUCH, LEAP, SPIT, CHARGE_WINDUP, CHARGE, SLAM, STUN, DEAD }

const SLAM_RADIUS := 150.0
## Boss slam (calm): warning time and seconds between slams, and how far it
## leaps at the player to slam (px). Enraged: Tuning.BOSS_ENRAGE_*.
const SLAM_WINDUP := 0.85
const SLAM_EVERY := 2.8
const SLAM_LEAP := 360.0
## Around the player: how many sides the horde spreads over, and how close a
## flanker gets before it stops circling and goes straight in.
const SECTORS := 8
const FLANK_CLOSE := 130.0
## A flanker first takes up its spot this far from the player on its side,
## then goes in; it is there when within STAGE_REACH of it.
const STAGE_RADIUS := 200.0
const STAGE_REACH := 70.0
## The last steps: a burst of speed when this close and in sight.
const CLOSE_IN := 110.0

const WORLD_MASK := 1
const ENEMY_LAYER := 4
const CORPSE_TIME := 7.0
const MAX_CORPSES := 32
const EMERGE_TIME := 0.95
## Only reposition a zombie when it is well outside the player's area.
const REPOSITION_DISTANCE := 1100.0
## Rifle-butt strike (melee_hit()): damage on round 1 (scaled by the zombie's
## health multiplier), knockback speed (divided by the mass) and stagger time.
const MELEE_DAMAGE := 40.0
const MELEE_KNOCK := 340.0
const MELEE_STUN := 0.4

static var _corpses: Array = []
## INSTA-KILL power-up: every hit kills (not the mini-boss).
static var insta_kill := false
static var _shadow_texture: Texture2D

var kind := "walker"
var stats: Dictionary
var max_health := 100.0
var health := 100.0
var speed := 64.0
var damage := 25.0
var state := State.EMERGE
## Bigger variant (debug / future use): twice the health, 1.2x the size.
var boss := false
## Cooldown multiplier from the difficulty (lower = more aggressive).
var aggression := 1.0
## Last zombies of a round: they run straight at the player.
var _hurried := false
var _hurry_best := INF
var _hurry_t := 0.0
## Comes in from its own side of the player (an angle around them), or
## presses straight in (see the top). Runners are fast walkers.
var flanker := false
var runner := false
var _approach := INF
var _approach_t := 0.0
## A flanker reached its spot and is going in (see _goal()).
var _staged := false
## Seconds spent making for the spot (it gives up and goes in after a while).
var _stage_t := 0.0
## Boss: this slam is a leap at the player (lands on _target).
var _slam_leap := false
var _enraged := false
## Smelling a reeking player (the spitter's stench): going for them.
var _smelling := false
var _slam_cd := 0.0
## Network id (NetGame), and true on the copies that follow the host.
var net_id := 0
var puppet := false
var _retarget_t := 0.0
# Puppets: where the host says it is, and how it is moving.
var _net_pos := Vector2.ZERO
var _net_vel := Vector2.ZERO
var _net_age := 0.0
var _net_synced := false
## Peer id of the player who hit it last (gets the points for the kill; 0 =
## nobody yet).
var last_hit_by := 0
## The doorway it came out of (see setup()).
var door: Dictionary:
	get:
		return _door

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
## The last state its voice answered to, and seconds to its next moan.
var _voiced := -1
## The jolt of the last hit: the body knocked back along the shot (px).
var _jolt := Vector2.ZERO
var _moan_in := randf_range(1.0, 8.0)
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

	_retarget()
	flanker = (kind == "walker" or kind == "leaper") and randf() < 0.45
	_death_anim = StringName("death_%d" % (randi() % ZombieCatalog.death_count(kind)))
	_special_cd = randf_range(1.2, 2.6)
	if stats.special == "boss":
		_slam_cd = SLAM_EVERY
	if _door.is_empty():
		_door = {"foot": global_position, "exit": global_position + Vector2(0, 12), "up": 0.0}
	global_position = _door.foot
	WeaponFX.dust(global_position, Vector2.DOWN, 4, 0.35)
	# The pose of its first frame (one coming out of the ground starts under it).
	_update_visual(0.0)


func _physics_process(delta: float) -> void:
	_state_t += delta
	if puppet:
		_puppet_step(delta)
		return
	# Goes after the nearest player on their feet.
	_retarget_t -= delta
	if _retarget_t <= 0.0 or not _player_alive():
		_retarget()
	# Aggression (difficulty) speeds up the attack and special cooldowns.
	_attack_cd -= delta / aggression
	_special_cd -= delta / aggression
	_hit_anim -= delta
	_bar = maxf(_bar - delta, 0.0)
	if stats.special == "boss":
		_update_slam(delta)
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
			# A zombie stuck near the player must stay visible; only truly
			# distant stragglers get repositioned.
			if not _pop_up_near_player():
				_hurry_t = 0.0
				_hurry_best = dist
	_update_los(delta)
	if _special_cd <= 0.0 and _los:
		var charge_far := 420.0 if kind == "boss" else 300.0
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
				if dist > 120.0 and dist < charge_far:
					_set_state(State.CHARGE_WINDUP, 0.8)
					return
	if dist < float(stats.reach) + 6.0 and _attack_cd <= 0.0:
		_dir = to_p / maxf(dist, 0.01)
		_set_state(State.WINDUP, stats.windup)
		return
	var dir := _path_direction(delta, dist)
	# The last steps: a burst of speed once it is close and sees the player.
	var pace := _chase_speed() * (1.3 if _los and dist < CLOSE_IN else 1.0)
	if _smelling:
		# Flushed with the scent (the tint reaches the other copies).
		_tint = Color.WHITE.lerp(Color(1.0, 0.55, 0.45), 0.28 + 0.1 * sin(_state_t * 7.0))
	var desired := dir * pace if dist > float(stats.reach) * 0.7 else Vector2.ZERO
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
		# The claw lunges forward: backing off is not always enough.
		_knock += _dir * 150.0 / sqrt(float(stats.mass))
		if _player_alive() and global_position.distance_to(_player.global_position) <= float(stats.reach) + 26.0:
			_hurt_player(damage, _dir)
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
		_effect(&"leap")


func _leap_state(_delta: float) -> void:
	var k := minf(_state_t / _state_len, 1.0)
	_height = sin(k * PI) * 40.0
	_pose_squash = Vector2(0.86, 1.18)
	var step := _leap_from.lerp(_target, k) - global_position
	var col := move_and_collide(step)
	if not _struck and k > 0.35 and _player_alive() \
			and global_position.distance_to(_player.global_position) < 28.0:
		_struck = true
		_hurt_player(damage * 1.5, _dir)
	if k >= 1.0 or col:
		_land(0.55)


func _land(recover: float) -> void:
	_height = 0.0
	_effect(&"land")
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
			var mouth := global_position + Vector2(_dir.x * 6.0, -24.0 * _scale / 1.75)
			var aim := _spit_aim(mouth)
			if NetGame.instance:
				NetGame.instance.spit(mouth, aim)
			else:
				ZombieSpit.launch(mouth, aim)
			_lunge = -_dir * 6.0
		_special_cd = randf_range(3.0, 4.2)
		_set_state(State.RECOVER, 0.4)


## Where to spit: where the player will be when the goo lands if they keep
## moving the same way (the flight time grows with the distance, see
## ZombieSpit.flight_time()), at most Tuning.SPIT_MAX_LEAD ahead of them.
func _spit_aim(from: Vector2) -> Vector2:
	var p := _player.global_position
	var lead := _player.velocity * Tuning.SPIT_LEAD
	var aim := p
	# A few passes: the landing spot changes the flight time.
	for i in 4:
		var t := ZombieSpit.flight_time(from.distance_to(aim))
		aim = p + (lead * t).limit_length(Tuning.SPIT_MAX_LEAD)
	return aim


## Tank wind-up: two heavy stomps, flushing red, then a straight charge.
func _charge_windup_state() -> void:
	_move_vel = Vector2.ZERO
	_face_player()
	var k := _state_t / _state_len
	var stomp := fmod(_state_t, 0.4) < 0.08
	_pose_squash = Vector2(1.12, 0.88) if stomp else Vector2(1.0 + 0.05 * k, 1.0 - 0.04 * k)
	_tint = Color.WHITE.lerp(Color(1.0, 0.4, 0.35), (0.5 + 0.5 * sin(_state_t * 24.0)) * k)
	if stomp and fmod(_state_t - get_physics_process_delta_time(), 0.4) >= 0.08:
		_effect(&"stomp")
	_move()
	if _state_t >= _state_len:
		if _player_alive():
			# Aims where the player is going, not where they stand.
			var lead := _player.velocity * (0.35 if kind == "boss" else 0.2)
			_dir = (_player.global_position + lead - global_position).normalized()
		_struck = false
		_set_state(State.CHARGE, 1.0)


func _charge_state() -> void:
	# Steers after the player through the first part of the charge (the
	# boss harder and longer), then it is committed.
	var window := 0.55 if kind == "boss" else 0.3
	if _state_t < window and _player_alive():
		var turn := (2.6 if kind == "boss" else 1.2) * get_physics_process_delta_time()
		var want := (_player.global_position - global_position).angle()
		_dir = _dir.rotated(clampf(angle_difference(_dir.angle(), want), -turn, turn))
	_move_vel = _dir * 380.0
	_pose_squash = Vector2(1.08, 0.94)
	_move()
	if int(_state_t * 12.0) != int((_state_t - get_physics_process_delta_time()) * 12.0):
		WeaponFX.dust(global_position, -_dir, 2, 0.4)
	if not _struck and _player_alive() and global_position.distance_to(_player.global_position) < 38.0:
		_struck = true
		if _hurt_player(damage, _dir):
			_push_player(_dir * 420.0)
	if _hit_wall() and _state_t > 0.08:
		# Slammed into a wall: dazed.
		_effect(&"wall")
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
	return is_instance_valid(_player) and _player.is_standing()


## Picks the nearest player on their feet (null when nobody is standing).
func _retarget() -> void:
	_retarget_t = randf_range(0.4, 0.6)
	if NetGame.instance:
		_player = NetGame.instance.nearest_standing(global_position)
	else:
		_player = get_tree().get_first_node_in_group(&"player") as Player
	var reeking := _reeking_player()
	if reeking:
		_player = reeking
	var was := _smelling
	_smelling = reeking != null
	# Catching the scent: a growl (not every one, or the street roars).
	if _smelling and not was and state == State.CHASE and randf() < 0.5:
		_effect(&"smell")


## The nearest player reeking of spitter goo within Tuning.STENCH_RADIUS
## (null if none; PATIENT ZERO does not care).
func _reeking_player() -> Player:
	if stats.special == "boss" or state == State.DEAD:
		return null
	var players: Array = NetGame.instance.all_players() if NetGame.instance \
		else get_tree().get_nodes_in_group(&"player")
	var best: Player = null
	var best_d := Tuning.STENCH_RADIUS * Tuning.STENCH_RADIUS
	for p: Player in players:
		if not p.is_stinking():
			continue
		var d := p.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


## Its chasing speed: smelling the stench, a little more, up to the cap.
func _chase_speed() -> float:
	if not _smelling or _hurried:
		return speed
	return maxf(speed, minf(speed * Tuning.STENCH_SPEED, Tuning.STENCH_SPEED_CAP))


## Hurts the target player (on whichever copy owns it). False if it surely
## did not land.
func _hurt_player(amount: float, dir: Vector2) -> bool:
	if NetGame.instance:
		return NetGame.instance.damage_player(_player, amount, dir)
	return _player.take_damage(amount, dir)


func _push_player(v: Vector2) -> void:
	if NetGame.instance:
		NetGame.instance.push_player(_player, v)
	else:
		_player.velocity += v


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


## Straight at the player when in sight and near (a presser from closer
## further, a flanker only at the end); otherwise along the navmesh to its
## goal (_goal()).
func _path_direction(delta: float, dist: float) -> Vector2:
	var to_p := (_player.global_position - global_position) / maxf(dist, 0.01)
	var goal := _goal(delta, dist)
	var near := FLANK_CLOSE if flanker else 240.0
	if _los and dist < near:
		var to_goal := goal - global_position
		return to_goal.normalized() if to_goal.length_squared() > 16.0 else to_p
	_repath -= delta
	if _repath <= 0.0:
		_repath = randf_range(0.25, 0.4)
		_agent.target_position = goal
	var next := _agent.get_next_path_position()
	var d := next - global_position
	if d.length_squared() < 4.0:
		return to_p
	return d.normalized()


## Where to head for: the player, a little ahead of them when they run; for
## a flanker, first its spot on its own side of them (STAGE_RADIUS away),
## then the player: the horde closes in from all around at once.
func _goal(delta: float, dist: float) -> Vector2:
	var p := _player.global_position
	var lead := clampf(dist / maxf(speed, 1.0), 0.0, 0.9)
	p += _player.velocity * lead * 0.5
	# The player got away from it: it has to take up a spot again.
	if _staged and dist > STAGE_RADIUS * 2.2:
		_staged = false
		_stage_t = 0.0
	if not flanker or _staged or dist < FLANK_CLOSE or _hurried or _smelling:
		return p
	_approach_t -= delta
	if _approach_t <= 0.0 or _approach == INF:
		_approach_t = randf_range(1.6, 2.4)
		_pick_approach()
	# First to its spot on its side of the player (on walkable ground: never
	# inside a building), then in. It does not wait forever for a spot it
	# cannot reach.
	var spot := _player.global_position + Vector2.from_angle(_approach) * STAGE_RADIUS
	var spawner := get_tree().get_first_node_in_group(&"spawn_service")
	if spawner:
		spot = spawner.call(&"on_navmesh", spot)
	_stage_t += delta
	if global_position.distance_to(spot) < STAGE_REACH or _stage_t > 2.5 \
			or spot.distance_to(_player.global_position) < FLANK_CLOSE:
		_staged = true
		return p
	return spot


## Picks the side of the player to come in from: the least crowded of the
## SECTORS around them, favoring the ones on its own side (it does not run
## all the way round when a near side is free).
func _pick_approach() -> void:
	var p := _player.global_position
	var crowd: Array[float] = []
	crowd.resize(SECTORS)
	crowd.fill(0.0)
	for n in get_tree().get_nodes_in_group(&"zombies"):
		var z := n as Zombie
		if z == null or z == self or z._player != _player or z.state == State.DEAD:
			continue
		if z.global_position.distance_squared_to(p) > 700.0 * 700.0:
			continue
		var a: float = z._approach if z.flanker and z._approach != INF else (z.global_position - p).angle()
		crowd[posmod(roundi(a / TAU * SECTORS), SECTORS)] += 1.0
	var mine := (global_position - p).angle()
	var best := 0
	var best_cost := INF
	for s in SECTORS:
		var angle := TAU * s / SECTORS
		var cost := crowd[s] * 1.5 + absf(angle_difference(mine, angle)) / PI * 1.2
		if cost < best_cost:
			best_cost = cost
			best = s
	_approach = TAU * best / SECTORS + randf_range(-0.25, 0.25)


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

## A hit (bullets, explosions; on the host). by = peer id of the player who
## shot (0 = this copy's player); they get the points.
func take_hit(amount: float, dir: Vector2, point: Vector2, by := 0) -> void:
	if state == State.DEAD or puppet:
		return
	last_hit_by = by if by != 0 else Net.local_id()
	if insta_kill and stats.special != "boss":
		amount = maxf(amount, health)
	health -= amount
	_knock += dir * clampf(amount / 50.0, 0.4, 2.2) * 80.0 / float(stats.mass)
	hit_visuals(amount, dir, point)
	if NetGame.instance:
		NetGame.instance.zombie_hit_fx(self, amount, dir, point)
	if stats.special == "boss" and not _enraged and health < max_health * 0.5:
		_enraged = true
		speed *= Tuning.BOSS_ENRAGE_SPEED
		_effect(&"enrage")
	hurt.emit(self, amount)
	if health <= 0.0:
		_die(dir, amount)
		return
	if state == State.LEAP:
		# Shot out of the air.
		_land(0.0)
		_stun(0.6)


## What a hit looks like: flash, blood, sound (every copy). The shooter sees a
## hitmarker on the crosshair (Cursor.hit_marker()).
func hit_visuals(amount: float, dir: Vector2, point: Vector2) -> void:
	_hit_anim = 0.14
	# Jolted back along the shot, more by a heavy hit, less if it is heavy.
	_jolt = dir.normalized() * clampf(amount / 20.0, 1.5, 6.0) / sqrt(maxf(float(stats.mass), 1.0))
	var blood: Color = stats.blood
	_flash = 1.0
	_flash_mat.set_shader_parameter(&"flash_color", Color(1.0, 0.96, 0.9))
	WeaponFX.blood(point, dir, blood, 5 + int(amount / 25.0))
	if randf() < 0.3:
		WeaponFX.blood_splat(global_position + dir * randf_range(8.0, 26.0), 0.55, blood)
	if kind == "tank":
		_bar = 3.0
	_sound(&"hit", -6.0)


## Rifle-butt strike from a player (on the host): knocks the zombie back and
## staggers it (not tanks or the mini-boss, they only get pushed a little).
## The damage grows with the zombie's health (round and difficulty), so a few
## strikes always kill a walker. by = peer id of the player who struck.
func melee_hit(dir: Vector2, by := 0) -> void:
	if state == State.DEAD or puppet:
		return
	var hp_mult := max_health / maxf(float(stats.hp), 1.0)
	if boss:
		hp_mult /= 2.0
	_knock += dir * MELEE_KNOCK / float(stats.mass)
	take_hit(MELEE_DAMAGE * hp_mult, dir, global_position + Vector2(0, -16.0 * _scale / 1.75), by)
	if state == State.DEAD or state == State.EMERGE or state == State.LEAP:
		return
	if kind == "walker" or kind == "leaper" or kind == "spitter":
		_move_vel = Vector2.ZERO
		_attack_cd = maxf(_attack_cd, 0.3)
		_stun(MELEE_STUN)


## A shove that does no harm (a player getting back up alone, RECOVERY, or
## sliding into it): pushed away and staggered for `stun` seconds (tanks and
## the mini-boss only get pushed).
func shove(dir: Vector2, force: float, stun := 0.9) -> void:
	if state == State.DEAD or puppet:
		return
	_knock += dir * force / sqrt(float(stats.mass))
	# Feet scraping back on the ground.
	WeaponFX.dust(global_position + Vector2(0, -2), -dir, 4, 0.45)
	if state == State.EMERGE or state == State.LEAP:
		return
	if kind == "walker" or kind == "leaper" or kind == "spitter":
		_move_vel = Vector2.ZERO
		_attack_cd = maxf(_attack_cd, minf(0.6, stun + 0.2))
		_stun(stun)


## Size of the body relative to a walker (1 = walker; tanks and the boss are
## bigger). The player bumps into this (Player, Tuning.ZOMBIE_BLOCK_RADIUS).
func body_scale() -> float:
	return _scale / 1.75


## Explosions hurt and stagger every zombie in range (tanks too).
## by = peer id of the player whose explosive it was.
func explosion_hit(pos: Vector2, radius: float, damage_amount := 250.0, by := 0) -> void:
	if state == State.DEAD or puppet:
		return
	var reach := radius * 1.35
	var d := global_position.distance_to(pos)
	if d > reach:
		return
	var f := 1.0 - d / reach
	var dir := (global_position - pos).normalized() if d > 1.0 else Vector2.from_angle(randf() * TAU)
	_knock += dir * 380.0 * f / sqrt(float(stats.mass))
	take_hit(damage_amount * (0.35 + 0.65 * f), dir, global_position + Vector2(0, -18), by)
	if state != State.DEAD and state != State.EMERGE and stats.special != "boss":
		_stun(0.3 + 0.8 * f)


## End of a round: run at the player, and pop up closer if very far away.
func hurry() -> void:
	if _hurried or state == State.DEAD or stats.special == "boss":
		return
	_hurried = true
	speed *= 1.8
	if _player_alive() and global_position.distance_to(_player.global_position) > REPOSITION_DISTANCE:
		_pop_up_near_player()


## Crawls out of the ground near the player, but only when far enough away
## that the reposition never happens inside the visible area.
## Returns true if the zombie was moved.
func _pop_up_near_player() -> bool:
	var spawner := get_tree().get_first_node_in_group(&"spawn_service")
	if spawner == null or not _player_alive() \
			or global_position.distance_to(_player.global_position) <= REPOSITION_DISTANCE:
		return false
	WeaponFX.dust(global_position, Vector2.UP, 6, 0.4)
	global_position = spawner.call(&"open_point_near", _player.global_position, 420.0)
	WeaponFX.dust(global_position, Vector2.UP, 8, 0.45)
	_hurry_best = INF
	_hurry_t = 0.0
	return true




## Boss: every few seconds (sooner when enraged), when the player is near it
## raises its fists and slams the ground; from further away (in sight) it
## leaps at where the player is going and slams where it lands.
func _update_slam(delta: float) -> void:
	_slam_cd -= delta / aggression
	if _slam_cd > 0.0 or state != State.CHASE or not _player_alive():
		return
	var d := global_position.distance_to(_player.global_position)
	if d <= _slam_radius() * 0.9:
		_slam_leap = false
	elif d < SLAM_LEAP and _los:
		_slam_leap = true
		_leap_from = global_position
		var aim := _player.global_position + _player.velocity * 0.5
		_target = global_position + (aim - global_position).limit_length(SLAM_LEAP)
		# It lands on walkable ground (never inside a wall or a car).
		var spawner := get_tree().get_first_node_in_group(&"spawn_service")
		if spawner:
			_target = spawner.call(&"on_navmesh", _target)
	else:
		return
	if _enraged:
		_slam_cd = Tuning.BOSS_ENRAGE_SLAM_EVERY_SOLO if _alone() else Tuning.BOSS_ENRAGE_SLAM_EVERY_TEAM
	else:
		_slam_cd = SLAM_EVERY
	var windup := Tuning.BOSS_ENRAGE_SLAM_WINDUP if _enraged else SLAM_WINDUP
	_set_state(State.SLAM, windup + (0.3 if _slam_leap else 0.0))


## How far the slam reaches (wider when enraged).
func _slam_radius() -> float:
	return SLAM_RADIUS * (Tuning.BOSS_ENRAGE_SLAM_RADIUS if _enraged else 1.0)


## True when there is only one player in the game (solo, or a session of one).
func _alone() -> bool:
	return NetGame.instance == null or NetGame.instance.players.size() <= 1


func _slam_state() -> void:
	_move_vel = Vector2.ZERO
	var k := clampf(_state_t / _state_len, 0.0, 1.0)
	if _slam_leap:
		# Crouches a moment, then flies at the spot in a high arc.
		var crouch := 0.3
		if _state_t < crouch:
			_face_player()
			_pose_squash = Vector2(1.25, 0.78)
			_height = 0.0
		else:
			var f := clampf((_state_t - crouch) / (_state_len - crouch), 0.0, 1.0)
			# Up in the air it clears low cover (sandbags, cars, rubble).
			global_position = _leap_from.lerp(_target, f * f * (3.0 - 2.0 * f))
			_dir = (_target - _leap_from).normalized() if _target != _leap_from else _dir
			_height = sin(f * PI) * 70.0
			_pose_squash = Vector2(0.88, 1.16) if f < 0.85 else Vector2(1.3, 0.75)
	else:
		_face_player()
		# Rises up, then comes down hard.
		_height = sin(minf(k * 1.15, 1.0) * PI * 0.5) * 26.0 if k < 0.9 else 0.0
		_pose_squash = Vector2(0.9, 1.12) if k < 0.85 else Vector2(1.3, 0.75)
		_move()
	_tint = Color.WHITE.lerp(Color(1.0, 0.45, 0.4), k * 0.7)
	queue_redraw()
	if _state_t >= _state_len:
		_height = 0.0
		_effect(&"slam")
		# The slam hits every player on their feet in the ring.
		var targets: Array = NetGame.instance.standing_players() if NetGame.instance else [_player]
		for p in targets:
			if is_instance_valid(p) and global_position.distance_to(p.global_position) < _slam_radius():
				var away: Vector2 = (p.global_position - global_position).normalized()
				_player = p
				if _hurt_player(damage, away):
					_push_player(away * 380.0)
		_slam_leap = false
		# Enraged, it often goes straight on into a charge if the player is at
		# range (more often with teammates around).
		var chain := Tuning.BOSS_ENRAGE_CHAIN_SOLO if _alone() else Tuning.BOSS_ENRAGE_CHAIN_TEAM
		if _enraged and randf() < chain:
			_special_cd = minf(_special_cd, 0.4)
		_set_state(State.RECOVER, Tuning.BOSS_ENRAGE_RECOVER if _enraged else 0.45)


func _stun(time: float) -> void:
	if state == State.EMERGE:
		return
	_height = 0.0
	_set_state(State.STUN, time)


func _die(dir: Vector2, amount: float) -> void:
	collision_mask = WORLD_MASK
	_fall(dir, amount)
	if NetGame.instance:
		NetGame.instance.zombie_died(self, dir, amount)
	died.emit(self)


## Puppet: the host says it died.
func puppet_die(dir: Vector2, amount: float) -> void:
	if state == State.DEAD:
		return
	health = minf(health, 0.0)
	_fall(dir, amount)


## Falls dead: death animation, blood, then a corpse that fades away.
func _fall(dir: Vector2, amount: float) -> void:
	_set_state(State.DEAD)
	_sound(&"kill", 0.0 if float(stats.mass) < 4.0 else 3.0, 1.0 if float(stats.mass) < 4.0 else 0.7)
	remove_from_group(&"zombies")
	_hurtbox.set_deferred(&"monitorable", false)
	_hurtbox.get_child(0).set_deferred(&"disabled", true)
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


## Shakes this copy's camera, more when its player is close.
func _camera_thump(amount: float) -> void:
	var me := _local_player()
	if me:
		var near := 1.0 - clampf(global_position.distance_to(me.global_position) / 450.0, 0.0, 1.0)
		get_tree().call_group(&"player_camera", &"add_trauma", amount * near)


func _local_player() -> Player:
	if NetGame.instance:
		return NetGame.instance.local_player
	return get_tree().get_first_node_in_group(&"player") as Player


## A sound from the zombie, from where it is (panned, quieter far away).
func _sound(id: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	Sfx.play_at(id, global_position, volume_db, pitch)


## Its voice, on every copy (host and puppets follow the same states):
## a moan now and then while it shambles, and a cry for each attack.
func _update_voice(delta: float) -> void:
	if state != _voiced:
		_voiced = state
		var low := 0.75 if kind == "tank" or boss else 1.0
		match state:
			State.WINDUP:
				if randf() < 0.6:
					_sound(&"zgrowl", 0.0, low * randf_range(0.9, 1.1))
			State.CROUCH:
				_sound(&"zscreech")
			State.SPIT:
				_sound(&"zhork")
			State.CHARGE_WINDUP:
				_sound(&"ztank")
			State.DEAD:
				if randf() < 0.45:
					_sound(&"zdeath", 0.0, low)
	if state == State.CHASE or state == State.EMERGE:
		_moan_in -= delta
		if _moan_in <= 0.0:
			_moan_in = randf_range(7.0, 16.0)
			var pitch := 0.8 if kind == "tank" else (1.25 if kind == "leaper" else randf_range(0.9, 1.1))
			_sound(&"zmoan", 0.0, pitch)


# --- Effects and network copies --------------------------------------------------------

## An effect here and on the other copies (the host decides when).
func _effect(effect: StringName) -> void:
	play_effect(effect)
	if NetGame.instance and not puppet:
		NetGame.instance.zombie_fx(self, effect)


func play_effect(effect: StringName) -> void:
	match effect:
		&"leap":
			WeaponFX.dust(global_position, -_dir, 5, 0.4)
		&"land":
			_squash = Vector2(1.3, 0.72)
			WeaponFX.dust(global_position, Vector2.UP, 6, 0.45)
			_camera_thump(0.12)
		&"stomp":
			WeaponFX.dust(global_position, Vector2.UP, 6, 0.45)
			_camera_thump(0.14)
		&"wall":
			WeaponFX.dust(global_position - _dir * 4.0, -_dir, 12, 0.55)
			_camera_thump(0.35)
		&"slam":
			_squash = Vector2(1.4, 0.7)
			WeaponFX.dust(global_position, Vector2.UP, 16, 0.6)
			WeaponFX.dust_ring(global_position, SLAM_RADIUS, 0.6, 32)
			WeaponFX.debris(global_position, Color(0.22, 0.2, 0.18), 12, 1.8)
			_sound(&"slam", 2.0)
			_camera_thump(0.55)
		&"enrage":
			_enraged = true
			_camera_thump(0.5)
		&"smell":
			# Rears up and growls at the scent.
			_squash = Vector2(0.88, 1.16)
			_sound(&"zgrowl", -2.0, randf_range(0.95, 1.15))


## Host: this zombie in NetGame.ZSTRIDE floats (see apply_snapshot()).
func snapshot() -> PackedFloat32Array:
	return PackedFloat32Array([net_id, global_position.x, global_position.y, velocity.x, velocity.y,
		_dir.x, _dir.y, state, _state_t, _state_len, _height, _pose_lunge.x, _pose_lunge.y,
		_pose_squash.x, _pose_squash.y, _tint.r, _tint.g, _tint.b, health, _bar])


## Puppet: takes the host's state from a snapshot (data from index i).
func apply_snapshot(data: PackedFloat32Array, i: int) -> void:
	if state == State.DEAD:
		return
	_net_pos = Vector2(data[i + 1], data[i + 2])
	_net_vel = Vector2(data[i + 3], data[i + 4])
	_net_age = 0.0
	if not _net_synced:
		_net_synced = true
		global_position = _net_pos
	_dir = Vector2(data[i + 5], data[i + 6])
	var s := int(data[i + 7]) as State
	if s != state or absf(_state_t - data[i + 8]) > 0.15:
		_state_t = data[i + 8]
	state = s
	_state_len = data[i + 9]
	_height = data[i + 10]
	_pose_lunge = Vector2(data[i + 11], data[i + 12])
	_pose_squash = Vector2(data[i + 13], data[i + 14])
	_tint = Color(data[i + 15], data[i + 16], data[i + 17])
	health = data[i + 18]
	_bar = maxf(_bar, data[i + 19])
	if state == State.SLAM:
		queue_redraw()


## Puppet frame: glides toward where the host says it is (a little ahead,
## by its speed), and draws itself.
func _puppet_step(delta: float) -> void:
	_hit_anim -= delta
	_bar = maxf(_bar - delta, 0.0)
	if state == State.DEAD:
		_knock *= exp(-7.0 * delta)
		global_position += _knock * delta
	elif _net_synced:
		_net_age += delta
		var target := _net_pos + _net_vel * minf(_net_age, 0.15)
		global_position = global_position.lerp(target, 1.0 - exp(-14.0 * delta))
		velocity = _net_vel
		if state == State.CHARGE and int(_state_t * 12.0) != int((_state_t - delta) * 12.0):
			WeaponFX.dust(global_position, -_dir, 2, 0.4)
	_update_visual(delta)


# --- Visuals -------------------------------------------------------------------------

func _update_visual(delta: float) -> void:
	_update_voice(delta)
	_flash = maxf(_flash - delta * 9.0, 0.0)
	if _flash_mat:
		_flash_mat.set_shader_parameter(&"flash", _flash * 0.85 if state != State.DEAD else 0.0)
	_lunge = _lunge.lerp(_pose_lunge, 1.0 - exp(-14.0 * delta))
	_squash = _squash.lerp(_pose_squash, 1.0 - exp(-12.0 * delta))
	if absf(_dir.x) > 0.15:
		# The art faces LEFT: mirror when heading right.
		_sprite.flip_h = _dir.x > 0.0
	_sprite.scale = Vector2.ONE * _scale * _squash
	var y := -_height
	var x := 0.0
	var color := _tint
	var cut := 100000.0
	if state == State.EMERGE and _door.has("ground"):
		# Out of the ground: it pulls itself up through the street, jerking
		# from side to side, and only what is above ground is drawn.
		var k := clampf(_state_t / EMERGE_TIME, 0.0, 1.0)
		var rise := 1.0 - pow(1.0 - clampf(k / 0.85, 0.0, 1.0), 2.0)
		var tex := _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
		var h := float(tex.get_height()) if tex else 32.0
		y += h * _sprite.scale.y * (1.0 - rise)
		x = (1.0 if int(_state_t * 14.0) % 2 == 0 else -1.0) * roundf(2.0 * (1.0 - rise))
		var light := lerpf(0.5, 1.0, rise)
		color = Color(_tint.r * light, _tint.g * light, _tint.b * light, _tint.a)
		cut = _sprite.offset.y + h / 2.0 - roundf(y) / _sprite.scale.y
		# Chunks of the street thrown up as it breaks through.
		if _state_t >= 0.12 and _state_t - delta < 0.12:
			WeaponFX.debris(global_position, Color(0.2, 0.18, 0.16), 6, 0.7)
	elif state == State.EMERGE:
		var k := clampf(_state_t / EMERGE_TIME, 0.0, 1.0)
		y -= float(_door.get("up", 0.0)) * (1.0 - k)
		var light := smoothstep(0.3, 1.0, k)
		color = Color(light, light, light, smoothstep(0.0, 0.22, k))
	if _flash_mat:
		_flash_mat.set_shader_parameter(&"cut_y", cut)
	_jolt = _jolt.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))
	_sprite.position = (_lunge + _jolt + Vector2(x, y)).round()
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
		# A leap is marked where it will land (the host knows the spot; the
		# other copies see the ring travel with it).
		var at := to_local(_target) if _slam_leap and not puppet else Vector2.ZERO
		var r := _slam_radius()
		PixelArt.ring(self, at, r, col, PixelArt.FX_PIXEL, 2)
		PixelArt.ring(self, at, r * k, Color(col, 0.5))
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
