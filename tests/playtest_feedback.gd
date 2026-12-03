extends Node
## Run the companion scene headlessly: the playtest feedback changes that can
## be checked without a network (round curve, boss health, zombies blocking
## the player and the slide shoving them, the spitter's aim and goo, the
## stench of a direct hit and the zombies smelling it, switching the watched
## player, a teammate paying for a buy request).

var failures := 0
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	_check_rounds()
	var world := Node2D.new()
	add_child(world)
	var hub := NetGame.new()
	hub.name = "NetGame"
	world.add_child(hub)
	hub.spawn_players(world, Vector2(500, 500))
	var player := hub.local_player
	player.set_physics_process(false)
	(player.aim_pivot as WeaponHolder).set_process(false)
	# A teammate (a puppet, as on a network copy).
	var mate: Player = NetGame.PLAYER_SCENE.instantiate()
	mate.name = "P2"
	mate.peer_id = 2
	mate.is_local = false
	mate.use_map_spawn = false
	mate.position = Vector2(900, 500)
	world.add_child(mate)
	hub.players[2] = mate
	mate.set_physics_process(false)
	var director := RoundDirector.new()
	director.name = "RoundDirector"
	world.add_child(director)
	director.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame

	_check_block(world, player)
	_check_spit(world, player)
	_check_spectate(player, mate)
	_check_stench(world, player, mate)
	_check_upgrade_refill(player)
	_check_boss(world, player)
	await _check_buy_request(world, director, player)

	print("PLAYTEST FEEDBACK: %d passed, %d failed" % [checks - failures, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _check_rounds() -> void:
	var prev := Rounds.count(1)
	var worst := 0.0
	for r in range(2, 31):
		var n := Rounds.count(r)
		if Rounds.is_boss_round(r) or Rounds.is_boss_round(r - 1):
			prev = n
			continue
		check(n >= prev, "Zombie count never drops (round %d)" % r)
		worst = maxf(worst, float(n) / float(prev))
		prev = n
	check(worst < 1.4, "No round has 40%% more zombies than the last (worst x%.2f)" % worst)
	for r in range(2, 11):
		check(Rounds.count(r) - Rounds.count(r - 1) <= 4 or Rounds.is_boss_round(r),
			"At most 4 more zombies a round early on (round %d)" % r)
	var line := ""
	for r in range(1, 21):
		line += "%d:%d/%d/%.2fs  " % [r, Rounds.count(r), Rounds.max_alive(r), Rounds.spawn_interval(r)]
	print("Round: count/at once/interval  ", line)
	check(Rounds.count(1) == 6, "Round 1 still sends 6 zombies")
	for r in range(2, 31):
		check(Rounds.max_alive(r) - Rounds.max_alive(r - 1) <= 2, "Zombies at once grow slowly (round %d)" % r)
		check(Rounds.spawn_interval(r) <= Rounds.spawn_interval(r - 1), "Spawn pace only speeds up (round %d)" % r)
	for r in range(1, 6):
		check(Rounds.spawn_burst(r) == 1, "One at a time early on (round %d)" % r)
	for r in 40:
		var b := Rounds.spawn_burst(r + 1)
		check(b >= 1 and b <= Rounds.BURST_MAX, "Burst in range (round %d)" % (r + 1))
	check(Rounds.boss_team_health(1) == 1.0, "Solo boss: no team bonus")
	check(is_equal_approx(Rounds.boss_team_health(2), 1.0 + Rounds.BOSS_HEALTH_PER_PLAYER), "Two players: boss tougher")
	check(Rounds.boss_health(10) == Rounds.BOSS_HEALTH_MULT, "Boss health multiplier applies")


func _zombie(world: Node, kind: String, at: Vector2) -> Zombie:
	var z := Zombie.new()
	z.kind = kind
	z.setup(kind)
	world.add_child(z)
	z.set_physics_process(false)
	z.global_position = at
	z.state = Zombie.State.CHASE
	return z


func _check_block(world: Node, player: Player) -> void:
	player.global_position = Vector2(2000, 2000)
	var z := _zombie(world, "walker", Vector2(2018, 2000))
	player.state = Player.State.MOVE
	player.velocity = Vector2(240, 0)
	player._zombie_block(1.0 / 60.0)
	check(player.velocity.x < 240.0 * 0.5, "Walking into a zombie is held back (%.0f)" % player.velocity.x)
	check(player.velocity.x > 0.0, "...but never stopped dead (can squeeze through)")
	player.velocity = Vector2(0, 240)
	player._zombie_block(1.0 / 60.0)
	check(player.velocity.y > 200.0, "Walking past a zombie is not slowed")
	player.velocity = Vector2(-240, 0)
	player._zombie_block(1.0 / 60.0)
	check(player.velocity.x <= -239.0, "Walking away from a zombie is not slowed")
	# Two zombies side by side right in front: still not locked in.
	player.global_position = Vector2(2000, 2000)
	z.global_position = Vector2(2017, 1997)
	var z2 := _zombie(world, "walker", Vector2(2017, 2003))
	var start := player.global_position
	for frame in 60:
		player.velocity = Vector2(240, 0)
		player._zombie_block(1.0 / 60.0)
		check(player.velocity.x >= 240.0 * (1.0 - Tuning.ZOMBIE_BLOCK_STRENGTH) - 0.5,
			"Two zombies in front still let the player squeeze on (frame %d: %.0f)" % [frame, player.velocity.x])
		player.move_and_collide(player.velocity / 60.0)
	check(player.global_position.x > start.x + 30.0, "...and they get through in a second (%.0f px)" % (player.global_position.x - start.x))
	z2.remove_from_group(&"zombies")
	z2.queue_free()
	z.global_position = Vector2(2100, 2000)
	player.global_position = Vector2(2000, 2000)
	player.velocity = Vector2(240, 0)
	player._zombie_block(1.0 / 60.0)
	check(player.velocity.x == 240.0, "Zombies away from the player do not block")
	# Slide: goes through and shoves it aside, once.
	z.global_position = Vector2(2010, 2000)
	player._slide_direction = Vector2.RIGHT
	player._slide_shoved.clear()
	player._slide_shove()
	check(z.state == Zombie.State.STUN, "A slide staggers the zombie it hits")
	check(z._knock.length() > 50.0, "...and shoves it aside")
	var knock := z._knock
	player._slide_shove()
	check(z._knock == knock, "Each zombie is shoved once per slide")
	z.queue_free()


func _check_spit(world: Node, player: Player) -> void:
	var spitter := _zombie(world, "spitter", Vector2(3000, 3000))
	player.global_position = Vector2(3250, 3000)
	player.velocity = Vector2.ZERO
	spitter._player = player
	var still := spitter._spit_aim(spitter.global_position)
	check(still.distance_to(player.global_position) < 1.0, "Standing still: aimed right at the player")
	player.velocity = Vector2(0, 240)
	var aim := spitter._spit_aim(spitter.global_position)
	var t := ZombieSpit.flight_time(spitter.global_position.distance_to(aim))
	check(aim.distance_to(player.global_position + player.velocity * t) < 6.0, "Running: aimed where they will be when it lands")
	player.velocity = Vector2(0, 5000)
	aim = spitter._spit_aim(spitter.global_position)
	check(aim.distance_to(player.global_position) <= Tuning.SPIT_MAX_LEAD + 0.5, "Lead is capped")
	player.velocity = Vector2.ZERO
	spitter.queue_free()
	# The pool lasts longer and slows harder.
	check(ZombieSpit.AcidPool.LIFE == Tuning.SPIT_POOL_LIFE and Tuning.SPIT_POOL_LIFE > 4.0, "Acid pool lasts longer")
	player.global_position = Vector2(3500, 3000)
	player.health = player.max_health
	player._iframes = 0.0
	player._slow = 1.0
	var pool := ZombieSpit.AcidPool.new()
	world.add_child(pool)
	pool.global_position = player.global_position
	pool._hurt_player()
	check(is_equal_approx(player._slow, Tuning.SPIT_SLOW_FACTOR), "Standing in the goo slows the player")
	pool.queue_free()
	# A direct hit leaves the player reeking; a near miss does not.
	player._iframes = 0.0
	player.stench = 0.0
	var miss := ZombieSpit.new()
	miss.start = player.global_position + Vector2(-200, 0)
	miss.target = player.global_position + Vector2(Tuning.SPIT_DIRECT_RADIUS + 20.0, 0)
	WeaponFX.overlay.add_child(miss)
	miss._burst()
	check(player.stench == 0.0, "Goo that lands beside the player does not make them reek")
	var glob := ZombieSpit.new()
	glob.start = player.global_position + Vector2(-200, 0)
	glob.target = player.global_position + Vector2(5, 0)
	WeaponFX.overlay.add_child(glob)
	glob._burst()
	check(is_equal_approx(player.stench, Tuning.STENCH_TIME) and player.is_stinking(),
		"A direct hit leaves the player reeking for %.0f s" % Tuning.STENCH_TIME)
	player.stench = 0.0
	player._slow = 1.0
	player._slow_time = 0.0
	for p in get_tree().get_nodes_in_group(&"zombies"):
		p.free()


## The stench: zombies near a reeking player go for them (even with a
## teammate closer), straight in and a little faster, never past the cap;
## far ones and PATIENT ZERO do not care; it ends when the player goes down.
func _check_stench(world: Node2D, player: Player, mate: Player) -> void:
	var at := Vector2(3000, 600)
	player.global_position = at
	mate.global_position = at + Vector2(120, 0)
	mate.state = Player.State.MOVE
	player.stench = Tuning.STENCH_TIME
	var near := _stench_zombie(world, "walker", at + Vector2(190, 0))
	near.flanker = true
	near._retarget()
	check(near._smelling and near._player == player, "A zombie near the reeking player goes for them, past a closer teammate")
	check(near._goal(0.1, 190.0) == player.global_position + player.velocity * clampf(190.0 / near.speed, 0.0, 0.9) * 0.5,
		"...straight in, no flanking")
	var slow := near.speed
	check(is_equal_approx(near._chase_speed(), minf(slow * Tuning.STENCH_SPEED, Tuning.STENCH_SPEED_CAP)),
		"...%d%% faster" % roundi((Tuning.STENCH_SPEED - 1.0) * 100.0))
	near.speed = Tuning.STENCH_SPEED_CAP - 5.0
	check(is_equal_approx(near._chase_speed(), Tuning.STENCH_SPEED_CAP), "...never past the cap")
	near.speed = Tuning.STENCH_SPEED_CAP * 1.2
	check(is_equal_approx(near._chase_speed(), near.speed), "A runner already past the cap gains nothing")
	var far := _stench_zombie(world, "walker", at + Vector2(Tuning.STENCH_RADIUS + 200.0, 0))
	far._retarget()
	check(not far._smelling, "A zombie far away does not smell it")
	var boss := _stench_zombie(world, "boss", at + Vector2(-100, 0))
	boss._retarget()
	check(not boss._smelling, "PATIENT ZERO does not care")
	player.stench = 0.0
	near._retarget()
	check(not near._smelling and near._chase_speed() == near.speed, "Once it wears off, back to normal")
	player.stench = Tuning.STENCH_TIME
	player._set_state(Player.State.DOWNED)
	check(player.stench == 0.0 and not player.is_stinking(), "Going down ends the stench")
	player._set_state(Player.State.MOVE)
	mate.global_position = Vector2(900, 500)
	for z in [near, far, boss]:
		z.free()


func _stench_zombie(world: Node2D, kind: String, pos: Vector2) -> Zombie:
	var z := Zombie.new()
	z.setup(kind, 1.0, 1.0, {}, kind == "boss")
	world.add_child(z)
	z.set_physics_process(false)
	z.global_position = pos
	z.state = Zombie.State.CHASE
	return z


func _check_upgrade_refill(player: Player) -> void:
	var holder := player.aim_pivot as WeaponHolder
	var gun := holder.index
	holder.upgraded_weapons.erase(gun)
	holder._ammo[gun] = 1
	holder._reserve[gun] = 0
	check(holder.apply_alien_upgrade(gun), "The gun takes the upgrade")
	check(holder.current_ammo() == int(WeaponCatalog.get_weapon(gun).mag), "Upgrade fills the magazine")
	check(holder.current_reserve() == Arsenal.reserve_for(gun), "Upgrade fills the reserve")


func _check_boss(world: Node, player: Player) -> void:
	var boss := Zombie.new()
	boss.kind = "boss"
	boss.setup("boss")
	world.add_child(boss)
	boss.set_physics_process(false)
	boss.state = Zombie.State.CHASE
	check(not boss._alone(), "With a teammate the boss uses the team values")
	var hub := NetGame.instance
	var mate: Player = hub.players[2]
	hub.players.erase(2)
	check(boss._alone(), "Alone, the boss uses the solo values")
	boss.global_position = player.global_position + Vector2(40, 0)
	boss._player = player
	boss._los = true
	boss._enraged = true
	boss._slam_cd = 0.0
	player.state = Player.State.MOVE
	boss._update_slam(0.0)
	check(boss.state == Zombie.State.SLAM, "Enraged, it still slams")
	check(is_equal_approx(boss._slam_cd, Tuning.BOSS_ENRAGE_SLAM_EVERY_SOLO), "Solo: the slower enraged slam pace")
	check(is_equal_approx(boss._slam_radius(), Zombie.SLAM_RADIUS * Tuning.BOSS_ENRAGE_SLAM_RADIUS), "Enraged slam reach")
	hub.players[2] = mate
	boss.queue_free()


func _check_spectate(player: Player, mate: Player) -> void:
	player.state = Player.State.DEAD
	player.camera.set(&"follow", null)
	player.spectate_next(1)
	check(player.spectating() == mate, "A dead player can pick a teammate to watch")
	player.spectate_next(1)
	check(player.spectating() == mate, "With one teammate, switching stays on them")
	player.state = Player.State.MOVE
	player.camera.set(&"follow", null)


func _check_buy_request(world: Node, director: RoundDirector, player: Player) -> void:
	var box := MysteryBox.new()
	box.name = "Box"
	world.add_child(box)
	await get_tree().process_frame
	director.phase = RoundDirector.Phase.ROUND
	director.points[1] = 100
	director.points[2] = 5000
	check(not director.can_request(box, box.interact_prompt()), "Solo: no buy requests")
	var path := get_tree().current_scene.get_path_to(box)
	director._requests[7] = {"from": 1, "path": path, "text": "ROLL", "price": Arsenal.BOX_PRICE,
		"left": Tuning.BUY_REQUEST_TIME}
	check(director.open_requests().is_empty(), "Own requests are not offered to self")
	director._host_accept(1, 7)
	check(director.player_points(1) == 100, "The one who asked cannot pay their own request")
	director._requests[7] = {"from": 1, "path": path, "text": "ROLL", "price": Arsenal.BOX_PRICE,
		"left": Tuning.BUY_REQUEST_TIME}
	player.state = Player.State.DOWNED
	director._host_accept(2, 7)
	check(director.player_points(2) == 5000 and director._requests.has(7),
		"Nothing is bought for a player who is down (the request waits)")
	player.state = Player.State.MOVE
	director._host_accept(2, 7)
	check(director.player_points(2) == 5000 - Arsenal.BOX_PRICE, "The teammate who accepts pays")
	check(director.player_points(1) == 100, "The one who asked pays nothing")
	check(box.state == MysteryBox.State.ROLLING and box.roller == 1, "The roll (and its gun) is the asker's")
	check(box._payer == 2, "A bear would refund the one who paid")
	check(not director._requests.has(7), "A paid request is closed")
	check(director._sponsor.is_empty(), "The sponsor is only used for that purchase")
	director.points[2] = 10
	box._close()
	director._requests[8] = {"from": 1, "path": path, "text": "ROLL", "price": Arsenal.BOX_PRICE,
		"left": Tuning.BUY_REQUEST_TIME}
	director._host_accept(2, 8)
	check(director._requests.has(8) and director.player_points(2) == 10, "A sponsor short of points pays nothing; the request stays")
	box.queue_free()
