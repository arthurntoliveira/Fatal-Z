class_name RoundDirector
extends Node
## Plays a game of the Zombies mode on a map (Game.map): rounds of zombies
## that get harder and harder until every player is down (CoD Zombies style).
##
## - ROUND: Rounds.count() zombies come out of the dark doorways around the
##   players (in the open areas of the map), one every few seconds, a few at a
##   time (Rounds.max_alive()). They get tougher, faster and more varied every
##   round (Rounds). The last ones run at the players. Every 10th round a
##   mini-boss (PATIENT ZERO) joins the horde; the round only ends when it
##   falls, and it drops a Max Ammo.
## - BREAK: a few seconds between rounds. Players who died come back.
## - OVER: nobody is left standing. Game.finish_game() records the game.
##
## Points are the money of the game, each player's own (start with 500): 10
## per hit and the zombie's value per kill. They buy wall weapons, barricades
## and Mystery Box rolls (spend()). The score adds up every point earned.
##
## Power-ups drop from kills now and then (at most four a round): MAX AMMO,
## INSTA-KILL, DOUBLE POINTS and NUKE (they count for everyone).
##
## Multiplayer (NetGame): the host runs all of this. The other copies have a
## director too, which mirrors the host (the _c_* messages) so the HUD reads
## the same things everywhere: round, phase, zombies left, points, power-ups.
##
## In group "round_director" (the box, the wall weapons, the barricades and
## the HUD find it).
##
## Debug (host): F1 walker, F2 tank, F3 leaper, F4 spitter spawn nearby; F5
## ends the round; F6 gives 5000 points; F7 drops a random power-up.

signal round_started(number: int)
signal round_ended(number: int)
signal boss_spawned(boss: Zombie)
signal notice(text: String, color: Color)
## The points of this copy's player changed.
signal points_changed(total: int, delta: int)
## Any player's points changed (the team panel).
signal team_points_changed
signal purchase_failed
signal power_up_started(kind: String, duration: float)
signal power_up_ended(kind: String)
signal game_over

enum Phase { WAITING, BREAK, ROUND, OVER }

const POWER_UP_NAMES := {"max_ammo": "MAX AMMO", "insta_kill": "INSTA-KILL",
	"double_points": "DOUBLE POINTS", "nuke": "NUKE"}
const POWER_UP_KINDS := ["max_ammo", "insta_kill", "double_points", "nuke"]
## How often the host tells the others the round state (zombies left...).
const STATE_EVERY := 0.25

@export var city_path: NodePath = ^"../City"
## Seconds before round 1.
@export var first_round_delay: float = 4.0
## Seconds into a mini-boss round before the boss crawls out.
@export var boss_delay: float = 8.0
@export var debug_keys: bool = true

var phase := Phase.WAITING
var round_number := 0
## Peer id -> points.
var points := {}
var alive := 0
var boss: Zombie
var spawner: SpawnService

var _to_spawn := 0
var _boss_pending := false
var _spawn_wait := 0.0
var _break_left := 0.0
var _tanks := 0
var _drops := 0
var _last_drop := ""
var _power_ups := {}       # kind -> seconds left
var _nuking := false
var _remaining := 0        # zombies left (the others: from the host)
var _state_t := 0.0
var _next_drop_id := 1
var _hub: NetGame


func _ready() -> void:
	add_to_group(&"round_director")
	Game.reset_stats()
	Zombie.insta_kill = false
	_hub = NetGame.instance
	if _host():
		spawner = SpawnService.new()
		spawner.name = "SpawnService"
		add_child(spawner)
		spawner.spawned.connect(_on_spawned)
		spawner.eyes_shown.connect(_on_eyes)
	if _hub and not _hub.is_started:
		await _hub.started
	for id in Net.ids():
		points[id] = Rounds.STARTING_POINTS
	points_changed.emit(local_points(), 0)
	team_points_changed.emit()
	if _hub:
		_hub.player_removed.connect(_on_player_left)
	_apply_player_perks()
	if _host():
		spawner.setup(get_node_or_null(city_path), Game.map.bounds)
		phase = Phase.BREAK
		_break_left = first_round_delay


func _exit_tree() -> void:
	Zombie.insta_kill = false


func _host() -> bool:
	return Net.is_host()


func _process(delta: float) -> void:
	if phase == Phase.OVER:
		return
	if phase != Phase.WAITING:
		Game.stats.time += delta
	_update_power_ups(delta)
	if not _host():
		return
	if phase == Phase.WAITING:
		return
	_check_team()
	if phase == Phase.OVER:
		return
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
				# The last ones run at the players.
				get_tree().call_group(&"zombies", &"hurry")
	_remaining = _to_spawn + alive + spawner.pending + (1 if _boss_pending else 0)
	_state_t -= delta
	if NetGame.online() and _state_t <= 0.0:
		_state_t = STATE_EVERY
		_c_state.rpc(phase, round_number, _remaining, _power_ups)


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys or not _host() or not (event is InputEventKey) or not event.pressed or event.echo:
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
		_add_points(Net.local_id(), 5000, false)
	elif key == KEY_F7 and _hub and is_instance_valid(_hub.local_player):
		drop_power_up(POWER_UP_KINDS.pick_random(), _hub.local_player.global_position + Vector2(60, 0))


## A notice on every copy (host).
func announce(text: String, color: Color) -> void:
	notice.emit(text, color)
	if NetGame.online() and _host():
		_c_notice.rpc(text, color)


# --- Points ----------------------------------------------------------------------------

## Points of a player (this copy's player by default).
func player_points(id: int) -> int:
	return int(points.get(id, 0))


func local_points() -> int:
	return player_points(Net.local_id())


## Whether this copy's player can pay amount (the HUD prompt).
func can_afford(amount: int) -> bool:
	return local_points() >= amount


## Host: player id pays for something. False (and nothing changes) when they
## do not have enough points.
func spend(amount: int, id := 0) -> bool:
	if id == 0:
		id = Net.local_id()
	if amount < 0 or phase == Phase.OVER:
		return false
	if player_points(id) < amount:
		if id == Net.local_id():
			purchase_failed.emit()
		elif NetGame.online():
			_c_purchase_failed.rpc_id(id)
		return false
	_set_points(id, player_points(id) - amount, -amount)
	return true


## Host: gives points back (a refund, not earnings: no score).
func refund(amount: int, id := 0) -> void:
	if id == 0:
		id = Net.local_id()
	_set_points(id, player_points(id) + amount, amount)


func _add_points(id: int, base: int, earned := true, kill := false, damage := 0.0) -> void:
	if not points.has(id):
		return
	var delta := base * (2 if _power_ups.has("double_points") else 1)
	_award(id, player_points(id) + delta, delta, earned, kill, damage)
	if NetGame.online():
		_c_award.rpc(id, player_points(id), delta, earned, kill, damage)


func _set_points(id: int, total: int, delta: int) -> void:
	_award(id, total, delta, false, false, 0.0)
	if NetGame.online():
		_c_award.rpc(id, total, delta, false, false, 0.0)


## Points (and this player's stats) on every copy.
func _award(id: int, total: int, delta: int, earned: bool, kill: bool, damage: float) -> void:
	points[id] = total
	team_points_changed.emit()
	if id != Net.local_id():
		return
	if earned:
		Game.stats.points_earned += delta
		Game.stats.score += delta
	if kill:
		Game.stats.kills += 1
	Game.stats.damage_dealt += damage
	# Points spent on anything (a wall gun, a barricade, a syringe, the box,
	# the INFESTOR): the cash register.
	if delta < 0:
		Sfx.play(&"cash")
	points_changed.emit(total, delta)


@rpc("authority", "call_remote", "reliable")
func _c_award(id: int, total: int, delta: int, earned: bool, kill: bool, damage: float) -> void:
	_award(id, total, delta, earned, kill, damage)


@rpc("authority", "call_remote", "reliable")
func _c_purchase_failed() -> void:
	purchase_failed.emit()


# --- Rounds ------------------------------------------------------------------------------

## Zombies of this round still to come or alive (for the HUD).
func remaining() -> int:
	return _remaining


func _start_round(n: int) -> void:
	_to_spawn = maxi(roundi(Rounds.count(n) * Game.diff("enemy_count") * _team_scale()), 1)
	_drops = 0
	_spawn_wait = 0.0      # the first one comes out right away
	if Rounds.is_boss_round(n):
		_boss_pending = true
		get_tree().create_timer(boss_delay, false).timeout.connect(_spawn_boss)
	_respawn_dead()
	_on_round_started(n)
	if NetGame.online():
		_c_round_started.rpc(n)


## More players, more zombies (CoD style): +50% per extra player... a bit less.
func _team_scale() -> float:
	return 1.0 + 0.45 * maxi(points.size() - 1, 0)


func _on_round_started(n: int) -> void:
	if n == round_number and phase == Phase.ROUND:
		return
	round_number = n
	Game.stats.round = n
	phase = Phase.ROUND
	Sfx.play(&"round_start", 0.0, 1.0, 0.0)
	round_started.emit(n)


@rpc("authority", "call_remote", "reliable")
func _c_round_started(n: int) -> void:
	_on_round_started(n)


func _end_round() -> void:
	_break_left = Rounds.BREAK_TIME
	_on_round_ended(round_number)
	if NetGame.online():
		_c_round_ended.rpc(round_number)


func _on_round_ended(n: int) -> void:
	phase = Phase.BREAK
	Sfx.play(&"round_end", 0.0, 1.0, 0.0)
	round_ended.emit(n)


@rpc("authority", "call_remote", "reliable")
func _c_round_ended(n: int) -> void:
	_on_round_ended(n)


@rpc("authority", "call_remote", "unreliable_ordered")
func _c_state(p: int, n: int, left: int, power_ups: Dictionary) -> void:
	if phase == Phase.OVER:
		return
	if p != Phase.WAITING and phase == Phase.WAITING:
		phase = p as Phase
	if n > round_number and p == Phase.ROUND:
		# The start of this round was missed (joined late): catch up.
		_on_round_started(n)
	round_number = n
	_remaining = left
	# Timed power-ups: the host's seconds left (the end comes as a message).
	for kind in power_ups:
		_power_ups[kind] = float(power_ups[kind])


@rpc("authority", "call_remote", "reliable")
func _c_notice(text: String, color: Color) -> void:
	notice.emit(text, color)


## A group of zombies (Rounds.spawn_burst()) every Rounds.spawn_interval()
## seconds, while there is room.
func _update_spawning(delta: float) -> void:
	if _to_spawn <= 0:
		return
	_spawn_wait -= delta
	if _spawn_wait > 0.0:
		return
	var cap := maxi(roundi(Rounds.max_alive(round_number) * Game.diff("enemy_count") * _team_scale()), 2)
	if alive + spawner.pending >= cap:
		return
	var spawned := false
	for k in Rounds.spawn_burst(round_number):
		if _to_spawn <= 0 or alive + spawner.pending >= cap:
			break
		var kind := _pick(Rounds.mix(round_number))
		if kind == "tank" and _tanks >= Rounds.max_tanks(round_number):
			kind = "walker"
		if _spawn(kind):
			_to_spawn -= 1
			spawned = true
	if spawned:
		_spawn_wait = Rounds.spawn_interval(round_number) * randf_range(0.8, 1.2) / _team_scale()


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
	if z.kind == "walker" and randf() < Rounds.runner_chance(round_number):
		z.runner = true
		z.speed *= Rounds.RUNNER_SPEED
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")
	if _hub:
		_hub.register_zombie(z)


func _on_spawned(z: Zombie) -> void:
	alive += 1
	if z.kind == "tank":
		_tanks += 1
	z.hurt.connect(_on_zombie_hurt)
	z.died.connect(_on_zombie_died)
	if z == boss:
		_boss_pending = false
		_on_boss_spawned(z)
		if NetGame.online():
			_c_boss.rpc(z.net_id)


func _on_boss_spawned(z: Zombie) -> void:
	boss = z
	get_tree().call_group(&"player_camera", &"add_trauma", 0.6)
	Sfx.play(&"boss_roar", 3.0, 0.85, 0.0)
	boss_spawned.emit(z)


@rpc("authority", "call_remote", "reliable")
func _c_boss(id: int) -> void:
	var z := _hub.get_zombie(id) if _hub else null
	if z:
		_on_boss_spawned(z)


## The glowing eyes in a doorway before a zombie steps out (other copies).
func _on_eyes(pos: Vector2, duration: float, big: bool, sound: float) -> void:
	if NetGame.online():
		_c_eyes.rpc(pos, duration, big, sound)


@rpc("authority", "call_remote", "reliable")
func _c_eyes(pos: Vector2, duration: float, big: bool, sound: float) -> void:
	SpawnService.show_eyes(pos, duration, big)
	if not is_nan(sound):
		Sfx.play_at(&"spawn", pos, sound + 9.0, 1.0 if not big else 0.7)


# --- Mini-boss ---------------------------------------------------------------------------

func _spawn_boss() -> void:
	if phase != Phase.ROUND or not _boss_pending:
		return
	announce("PATIENT ZERO IS COMING", Color(0.74, 0.08, 0.06))
	Sfx.play(&"boss_roar", 0.0, 1.0, 0.0)
	spawner.spawn_boss("boss", _setup_boss)


func _setup_boss(z: Zombie, door: Dictionary) -> void:
	z.setup("boss", Game.diff("enemy_hp") * Rounds.boss_health(round_number) * _team_scale(),
		Game.diff("enemy_speed"), door, false)
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")
	boss = z
	if _hub:
		_hub.register_zombie(z)


func _on_boss_down(z: Zombie) -> void:
	for id in points:
		_award_stat(id, "bosses", 1)
	announce("PATIENT ZERO FALLS", Color(1.0, 0.8, 0.4))
	drop_power_up("max_ammo", z.global_position, true)
	if NetGame.online():
		return
	Engine.time_scale = 0.35
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(0.5)
	t.tween_property(Engine, "time_scale", 1.0, 0.7)


## Adds to a player's stats of the game (on their copy).
func _award_stat(id: int, key: String, amount: float) -> void:
	if id == 0:
		return
	var p := _hub.get_player(id) if _hub else null
	if p:
		_hub.to_owner(p, &"add_stat", [key, amount])
	elif id == Net.local_id() and Game.stats.has(key):
		Game.stats[key] += amount


# --- Power-ups ---------------------------------------------------------------------------

func _maybe_drop(pos: Vector2) -> void:
	if _drops >= Rounds.DROPS_PER_ROUND:
		return
	if randf() > Rounds.DROP_CHANCE:
		return
	var options: Array = POWER_UP_KINDS.filter(func(k: String) -> bool: return k != _last_drop)
	drop_power_up(options.pick_random(), pos)


## Host: puts a power-up on the ground. forced = does not count for the round limit.
func drop_power_up(kind: String, pos: Vector2, forced := false) -> void:
	if not forced:
		_drops += 1
	_last_drop = kind
	var at := spawner.on_navmesh(pos) if spawner else pos
	var id := _next_drop_id
	_next_drop_id += 1
	_c_drop(id, kind, at)
	if NetGame.online():
		_c_drop.rpc(id, kind, at)


@rpc("authority", "call_remote", "reliable")
func _c_drop(id: int, kind: String, at: Vector2) -> void:
	var world := WeaponFX.world()
	if world == null:
		return
	var p := PowerUp.new()
	p.name = "PowerUp%d" % id
	p.kind = kind
	p.position = at
	if _host():
		p.collected.connect(_on_power_up_collected.bind(p))
	world.add_child(p)


func _on_power_up_collected(kind: String, p: PowerUp) -> void:
	if NetGame.online():
		_c_picked.rpc(String(p.name))
	activate_power_up(kind)


@rpc("authority", "call_remote", "reliable")
func _c_picked(node_name: String) -> void:
	var world := WeaponFX.world()
	var p := world.get_node_or_null(NodePath(node_name)) as PowerUp if world else null
	if p:
		p.take()


## Host: a power-up for the whole team.
func activate_power_up(kind: String) -> void:
	if phase == Phase.OVER:
		return
	match kind:
		"max_ammo":
			if _hub:
				for p in _hub.all_players():
					_hub.to_owner(p, &"refill_all")
		"nuke":
			_nuke(true)
		"insta_kill", "double_points":
			_power_ups[kind] = Rounds.POWER_UP_TIME
			if kind == "insta_kill":
				Zombie.insta_kill = true
	var duration := Rounds.POWER_UP_TIME if kind in ["insta_kill", "double_points"] else 0.0
	_on_power_up(kind, duration)
	if NetGame.online():
		_c_power_up.rpc(kind, duration)


func _on_power_up(kind: String, duration: float) -> void:
	notice.emit(POWER_UP_NAMES.get(kind, kind), PowerUp.COLOR)
	if duration > 0.0:
		_power_ups[kind] = duration
	if kind == "nuke":
		get_tree().call_group(&"player_camera", &"add_trauma", 0.5)
		# Everywhere at once, not from a spot: kept under a blast close by.
		Sfx.play(&"explosion", -4.0, 0.75, 0.0)
	# Each one sounds like what it does, under the dark chord of the pickup.
	match kind:
		"max_ammo":
			Sfx.play(&"rack", 2.0, 0.9)
			Sfx.play(&"mag_in", 0.0, 0.9)
		"double_points":
			Sfx.play(&"coins", 2.0)
		"insta_kill":
			Sfx.play(&"heartbeat", 4.0, 0.7, 0.0)
	power_up_started.emit(kind, duration)


@rpc("authority", "call_remote", "reliable")
func _c_power_up(kind: String, duration: float) -> void:
	_on_power_up(kind, duration)


## Seconds left of a timed power-up (0 when off).
func power_up_left(kind: String) -> float:
	return float(_power_ups.get(kind, 0.0))


func _update_power_ups(delta: float) -> void:
	for kind in _power_ups.keys():
		_power_ups[kind] -= delta
		if _power_ups[kind] <= 0.0 and _host():
			_end_power_up(kind)
			if NetGame.online():
				_c_power_up_end.rpc(kind)


func _end_power_up(kind: String) -> void:
	_power_ups.erase(kind)
	if kind == "insta_kill":
		Zombie.insta_kill = false
	Sfx.play(&"power_up_end")
	power_up_ended.emit(kind)


@rpc("authority", "call_remote", "reliable")
func _c_power_up_end(kind: String) -> void:
	_end_power_up(kind)


## Every zombie on the map dies (not the mini-boss). The kills give no points;
## the nuke pays every player a flat bonus instead.
func _nuke(pay: bool) -> void:
	_nuking = true
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var zn := z as Zombie
		if zn == boss or zn.state == Zombie.State.EMERGE:
			continue
		zn.take_hit(99999.0, Vector2.UP, zn.global_position + Vector2(0, -18))
	_nuking = false
	if pay:
		for id in points.keys():
			_add_points(id, Rounds.POINTS_NUKE)


# --- Score and stats ---------------------------------------------------------------

func _on_zombie_hurt(z: Zombie, damage: float) -> void:
	if phase == Phase.OVER or _nuking:
		return
	_add_points(z.last_hit_by, Rounds.POINTS_HIT, true, false, minf(damage, 5000.0))


func _on_zombie_died(z: Zombie) -> void:
	alive -= 1
	if z.kind == "tank":
		_tanks -= 1
	if phase == Phase.OVER:
		return
	if _nuking:
		_award_stat(z.last_hit_by, "kills", 1)
		return
	_add_points(z.last_hit_by, int(z.stats.points), true, true)
	if z == boss:
		_on_boss_down(z)
	else:
		_maybe_drop(z.global_position)


# --- The team -------------------------------------------------------------------------

## Host: the game is over when nobody is left on their feet (a solo player
## down with RECOVERY, getting back up alone, still counts as in the game).
func _check_team() -> void:
	if _hub == null or _hub.all_players().is_empty():
		return
	if not _hub.standing_players().is_empty():
		return
	for p in _hub.all_players():
		if p.is_down() and p.self_reviving:
			return
	_over()
	if NetGame.online():
		_c_over.rpc()


func _over() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	if _hub:
		_hub.stop()
	Zombie.insta_kill = false
	Game.finish_game()
	game_over.emit()


@rpc("authority", "call_remote", "reliable")
func _c_over() -> void:
	_over()


## Start of a round: the players who died get back up next to a teammate.
func _respawn_dead() -> void:
	if _hub == null:
		return
	var standing := _hub.standing_players()
	if standing.is_empty():
		return
	for p in _hub.all_players():
		if p.is_dead():
			var mate: Player = standing.pick_random()
			var at := spawner.open_point_near(mate.global_position, 60.0) if spawner else mate.global_position
			_hub.to_owner(p, &"respawn", [at])
			announce("%s IS BACK" % Net.player_name(p.peer_id), Color(0.91, 0.86, 0.74))


func _on_player_left(id: int) -> void:
	points.erase(id)
	team_points_changed.emit()


## Player effects are recalculated from the player's own syringe inventory.
func _apply_player_perks() -> void:
	if _hub == null or not is_instance_valid(_hub.local_player):
		return
	var p := _hub.local_player
	p.refresh_perks()
	p.health = p.max_health
