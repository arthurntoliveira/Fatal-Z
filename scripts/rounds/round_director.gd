class_name RoundDirector
extends Node
## Plays a game of the Zombies mode on a map (Game.map): rounds of zombies
## that get harder and harder until the player dies (CoD Zombies style).
##
## - ROUND: Rounds.count() zombies come out of the dark doorways around the
##   player (in the open areas of the map), one every few seconds, a few at a
##   time (Rounds.max_alive()). They get tougher, faster and more varied every
##   round (Rounds). The last ones run at the player. Every 10th round a
##   mini-boss (THE HEADLINER) joins the horde; the round only ends when it
##   falls, and it drops a Max Ammo.
## - BREAK: a few seconds between rounds.
## - OVER: the player died. Game.finish_game() records the round reached.
##
## Points are the money of the game (start with 500): 10 per hit and the
## zombie's value per kill. They buy wall weapons, barricades and Mystery Box
## rolls (spend()). The score (records) adds up every point earned.
##
## Power-ups drop from kills now and then (at most four a round): MAX AMMO,
## INSTA-KILL, DOUBLE POINTS and NUKE.
##
## In group "round_director" (the box, the wall weapons, the barricades and
## the HUD find it).
##
## Debug: F1 walker, F2 tank, F3 leaper, F4 spitter spawn nearby; F5 ends the
## round; F6 gives 5000 points; F7 drops a random power-up.

signal round_started(number: int)
signal round_ended(number: int)
signal boss_spawned(boss: Zombie)
signal notice(text: String, color: Color)
signal points_changed(total: int, delta: int)
signal purchase_failed
signal power_up_started(kind: String, duration: float)
signal power_up_ended(kind: String)
signal game_over

enum Phase { WAITING, BREAK, ROUND, OVER }

const POWER_UP_NAMES := {"max_ammo": "MAX AMMO", "insta_kill": "INSTA-KILL",
	"double_points": "DOUBLE POINTS", "nuke": "NUKE"}
const POWER_UP_KINDS := ["max_ammo", "insta_kill", "double_points", "nuke"]

@export var city_path: NodePath = ^"../City"
## Seconds before round 1.
@export var first_round_delay: float = 4.0
## Seconds into a mini-boss round before the boss crawls out.
@export var boss_delay: float = 8.0
@export var debug_keys: bool = true

var phase := Phase.WAITING
var round_number := 0
var points := 0
var alive := 0
var boss: Zombie
var spawner: SpawnService

var _to_spawn := 0
var _boss_pending := false
var _spawn_wait := 0.0
var _break_left := 0.0
var _tanks := 0
var _player: Player
var _drops := 0
var _last_drop := ""
var _power_ups := {}       # kind -> seconds left
var _nuking := false


func _ready() -> void:
	add_to_group(&"round_director")
	Game.reset_stats()
	Zombie.insta_kill = false
	spawner = SpawnService.new()
	spawner.name = "SpawnService"
	add_child(spawner)
	spawner.spawned.connect(_on_spawned)
	# The player is moved into the map on the first frame (city_playtest.gd).
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player == null:
		return
	_player.died.connect(_on_player_died)
	_apply_player_perks()
	spawner.setup(get_node_or_null(city_path), _player, Game.map.bounds)
	points = Rounds.STARTING_POINTS
	points_changed.emit(points, 0)
	phase = Phase.BREAK
	_break_left = first_round_delay
	if int(Save.data.lifetime.games) < 2:
		_first_game_hints()


func _exit_tree() -> void:
	Zombie.insta_kill = false


func _process(delta: float) -> void:
	if phase == Phase.OVER or phase == Phase.WAITING:
		return
	Game.stats.time += delta
	_update_power_ups(delta)
	if phase == Phase.BREAK:
		_break_left -= delta
		if _break_left <= 0.0:
			_start_round(round_number + 1)
	elif phase == Phase.ROUND:
		_update_spawning(delta)
		if _to_spawn <= 0 and not _boss_pending and spawner.pending == 0:
			if alive <= 0:
				_end_round()
			elif alive <= 2:
				# The last ones run at the player.
				get_tree().call_group(&"zombies", &"hurry")


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if phase == Phase.OVER or phase == Phase.WAITING:
		return
	var kinds := {KEY_F1: "walker", KEY_F2: "tank", KEY_F3: "leaper", KEY_F4: "spitter"}
	var key: int = (event as InputEventKey).physical_keycode
	if kinds.has(key):
		_spawn(kinds[key])
	elif key == KEY_F5 and phase == Phase.ROUND:
		_to_spawn = 0
		_boss_pending = false
		_nuke(false)
		if is_instance_valid(boss):
			boss.take_hit(99999.0, Vector2.UP, boss.global_position)
	elif key == KEY_F6:
		_add_points(5000, false)
	elif key == KEY_F7 and is_instance_valid(_player):
		drop_power_up(POWER_UP_KINDS.pick_random(), _player.global_position + Vector2(60, 0))


# --- Points ----------------------------------------------------------------------------

func can_afford(amount: int) -> bool:
	return points >= amount


## Pays for something. False (and nothing changes) when there are not enough points.
func spend(amount: int) -> bool:
	if amount < 0 or phase == Phase.OVER:
		return false
	if points < amount:
		purchase_failed.emit()
		return false
	points -= amount
	points_changed.emit(points, -amount)
	return true


## Gives points back (a refund, not earnings: no score).
func refund(amount: int) -> void:
	points += amount
	points_changed.emit(points, amount)


func _add_points(base: int, earned := true) -> void:
	var delta := base * (2 if _power_ups.has("double_points") else 1)
	points += delta
	if earned:
		Game.stats.points_earned += delta
		Game.stats.score += delta
	points_changed.emit(points, delta)


# --- Rounds ------------------------------------------------------------------------------

## Zombies of this round still to come or alive (for the HUD).
func remaining() -> int:
	return _to_spawn + alive + spawner.pending + (1 if _boss_pending else 0)


func _start_round(n: int) -> void:
	round_number = n
	Game.stats.round = n
	_to_spawn = maxi(roundi(Rounds.count(n) * Game.diff("enemy_count")), 1)
	_drops = 0
	_spawn_wait = 0.0      # the first one comes out right away
	phase = Phase.ROUND
	Sfx.play(&"round_start", 0.0, 1.0, 0.0)
	if Rounds.is_boss_round(n):
		_boss_pending = true
		get_tree().create_timer(boss_delay, false).timeout.connect(_spawn_boss)
	round_started.emit(n)


func _end_round() -> void:
	phase = Phase.BREAK
	_break_left = Rounds.BREAK_TIME
	Sfx.play(&"round_end", 0.0, 1.0, 0.0)
	round_ended.emit(round_number)


## One zombie every Rounds.spawn_interval() seconds, while there is room.
func _update_spawning(delta: float) -> void:
	if _to_spawn <= 0:
		return
	_spawn_wait -= delta
	if _spawn_wait > 0.0:
		return
	var cap := maxi(roundi(Rounds.max_alive(round_number) * Game.diff("enemy_count")), 2)
	if alive + spawner.pending >= cap:
		return
	var kind := _pick(Rounds.mix(round_number))
	if kind == "tank" and _tanks >= Rounds.max_tanks(round_number):
		kind = "walker"
	if _spawn(kind):
		_to_spawn -= 1
		_spawn_wait = Rounds.spawn_interval(round_number) * randf_range(0.8, 1.2)


func _pick(mix: Dictionary) -> String:
	var total := 0.0
	for w in mix.values():
		total += float(w)
	var r := randf() * total
	for k in mix:
		r -= float(mix[k])
		if r <= 0.0:
			return String(k)
	return "walker"


func _spawn(kind: String) -> bool:
	var r := maxi(round_number, 1)
	return spawner.spawn(kind, _setup_zombie.bind(Game.diff("enemy_hp") * Rounds.health(r),
		Game.diff("enemy_speed") * Rounds.speed(r)))


func _setup_zombie(z: Zombie, door: Dictionary, hp_mult: float, speed_mult: float) -> void:
	z.setup(z.kind, hp_mult, speed_mult, door)
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")


func _on_spawned(z: Zombie) -> void:
	alive += 1
	if z.kind == "tank":
		_tanks += 1
	z.hurt.connect(_on_zombie_hurt)
	z.died.connect(_on_zombie_died)
	if z == boss:
		_boss_pending = false
		get_tree().call_group(&"player_camera", &"add_trauma", 0.6)
		Sfx.play(&"boss_roar", 3.0, 0.85, 0.0)
		boss_spawned.emit(z)


# --- Mini-boss ---------------------------------------------------------------------------

func _spawn_boss() -> void:
	if phase != Phase.ROUND or not _boss_pending:
		return
	notice.emit("THE HEADLINER IS COMING", Color(0.74, 0.08, 0.06))
	Sfx.play(&"boss_roar", 0.0, 1.0, 0.0)
	spawner.spawn_boss("boss", _setup_boss)


func _setup_boss(z: Zombie, door: Dictionary) -> void:
	z.setup("boss", Game.diff("enemy_hp") * Rounds.boss_health(round_number), Game.diff("enemy_speed"), door)
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")
	boss = z


func _on_boss_down(z: Zombie) -> void:
	Game.stats.bosses += 1
	notice.emit("THE HEADLINER FALLS", Color(1.0, 0.8, 0.4))
	drop_power_up("max_ammo", z.global_position, true)
	Engine.time_scale = 0.35
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(0.5)
	t.tween_property(Engine, "time_scale", 1.0, 0.7)


# --- Power-ups ---------------------------------------------------------------------------

func _maybe_drop(pos: Vector2) -> void:
	if _drops >= Rounds.DROPS_PER_ROUND:
		return
	if randf() > Rounds.DROP_CHANCE:
		return
	var options: Array = POWER_UP_KINDS.filter(func(k: String) -> bool: return k != _last_drop)
	drop_power_up(options.pick_random(), pos)


## Puts a power-up on the ground. forced = does not count for the round limit.
func drop_power_up(kind: String, pos: Vector2, forced := false) -> void:
	var world := WeaponFX.world()
	if world == null:
		return
	if not forced:
		_drops += 1
	_last_drop = kind
	var p := PowerUp.new()
	p.kind = kind
	p.position = spawner.on_navmesh(pos)
	p.collected.connect(activate_power_up)
	world.add_child(p)


func activate_power_up(kind: String) -> void:
	if phase == Phase.OVER:
		return
	notice.emit(POWER_UP_NAMES.get(kind, kind), PowerUp.COLOR)
	match kind:
		"max_ammo":
			var holder := _holder()
			if holder:
				holder.refill_all()
			power_up_started.emit(kind, 0.0)
		"nuke":
			power_up_started.emit(kind, 0.0)
			_nuke(true)
		"insta_kill", "double_points":
			_power_ups[kind] = Rounds.POWER_UP_TIME
			if kind == "insta_kill":
				Zombie.insta_kill = true
			power_up_started.emit(kind, Rounds.POWER_UP_TIME)


## Seconds left of a timed power-up (0 when off).
func power_up_left(kind: String) -> float:
	return float(_power_ups.get(kind, 0.0))


func _update_power_ups(delta: float) -> void:
	for kind in _power_ups.keys():
		_power_ups[kind] -= delta
		if _power_ups[kind] <= 0.0:
			_power_ups.erase(kind)
			if kind == "insta_kill":
				Zombie.insta_kill = false
			power_up_ended.emit(kind)


## Every zombie on the map dies (not the mini-boss). The kills give no points;
## the nuke pays a flat bonus instead.
func _nuke(pay: bool) -> void:
	_nuking = true
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var zn := z as Zombie
		if zn == boss or zn.state == Zombie.State.EMERGE:
			continue
		zn.take_hit(99999.0, Vector2.UP, zn.global_position + Vector2(0, -18))
	_nuking = false
	if pay:
		_add_points(Rounds.POINTS_NUKE)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.5)
	Sfx.play(&"explosion", 2.0, 0.7, 0.0)


# --- Score and stats ---------------------------------------------------------------

func _on_zombie_hurt(_z: Zombie, damage: float) -> void:
	if phase == Phase.OVER or _nuking:
		return
	Game.stats.damage_dealt += minf(damage, 5000.0)
	_add_points(Rounds.POINTS_HIT)


func _on_zombie_died(z: Zombie) -> void:
	alive -= 1
	if z.kind == "tank":
		_tanks -= 1
	if phase == Phase.OVER:
		return
	Game.stats.kills += 1
	if _nuking:
		return
	_add_points(int(z.stats.points))
	if z == boss:
		_on_boss_down(z)
	else:
		_maybe_drop(z.global_position)


func _on_player_died() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	Zombie.insta_kill = false
	Game.finish_game()
	game_over.emit()


# --- Player ----------------------------------------------------------------------------

func _holder() -> WeaponHolder:
	return _player.get_node_or_null(^"AimPivot") as WeaponHolder if is_instance_valid(_player) else null


## Perks that change the player (Perks params, read through Game).
func _apply_player_perks() -> void:
	_player.max_health = Game.perk_param("thick_skin", "max_health", _player.max_health)
	_player.health = _player.max_health
	_player.regen_delay = Game.perk_param("adrenaline", "regen_delay", _player.regen_delay)
	_player.regen_rate = Game.perk_param("adrenaline", "regen_rate", _player.regen_rate)


## The first games teach the basics with a few notices.
func _first_game_hints() -> void:
	var hints := [
		[2.0, "SURVIVE AS MANY ROUNDS AS YOU CAN", Color(0.91, 0.86, 0.74)],
		[9.0, "F: BUY WEAPONS FROM THE WALLS", Color(0.91, 0.86, 0.74)],
		[16.0, "F: CLEAR BARRICADES TO OPEN NEW AREAS", Color(1.0, 0.8, 0.4)],
		[23.0, "THE LIGHT IN THE SKY IS THE MYSTERY BOX", Color(0.75, 0.9, 1.0)],
	]
	for h in hints:
		get_tree().create_timer(h[0], false).timeout.connect(func() -> void:
			if phase != Phase.OVER:
				notice.emit(h[1], h[2]))
