extends Node
## The multiplayer side of the playtest feedback, over a real ENet connection.
## Launch two copies of tests/playtest_feedback_network.tscn:
##   one with  -- --fb-host   and the other with  -- --fb-client
## Checks: friendly fire (a bullet and a blast), the slide shove reaching the
## host's zombie, a host spit leaving the client reeking (and the host's
## zombie going for them), a buy request
## paid by the teammate, the death penalty and switching the watched player.

const PORT := 24742
const HOST_AT := Vector2(500, 534)
const CLIENT_AT := Vector2(300, 534)

var hub: NetGame
var director: RoundDirector
var box: MysteryBox
var client_id := 0
var failures := 0
var started_at := Time.get_ticks_msec()
var host_stage := 0


func _ready() -> void:
	multiplayer.connected_to_server.disconnect(Net._on_connected)
	var peer := ENetMultiplayerPeer.new()
	var host := "--fb-host" in OS.get_cmdline_user_args()
	var result := peer.create_server(PORT, 2) if host else peer.create_client("127.0.0.1", PORT)
	if result != OK:
		push_error("Could not create test peer: " + str(result))
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	Net._session = true
	Net._hosting = host
	Net.playing = true
	if host:
		multiplayer.peer_connected.connect(_setup)
	else:
		multiplayer.connected_to_server.connect(func() -> void: _setup(multiplayer.get_unique_id()))


func _process(delta: float) -> void:
	if hub and hub.local_player:
		hub.local_player._send_state(delta)
	if Time.get_ticks_msec() - started_at > 30000:
		push_error("Feedback network test timed out")
		get_tree().quit(1)


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("NETWORK PASS: ", message)


func wait_for(condition: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			check(false, message)
			return false
		await get_tree().process_frame
	return true


func _setup(peer: int) -> void:
	client_id = peer
	Net.players = {1: {"name": "Host"}, peer: {"name": "Client"}}
	var world := Node2D.new()
	world.name = "World"
	add_child(world)
	hub = NetGame.new()
	hub.name = "NetGame"
	world.add_child(hub)
	hub.spawn_players(world, HOST_AT)
	for actor in hub.all_players():
		actor.global_position = HOST_AT if actor.peer_id == 1 else CLIENT_AT
		actor.set_physics_process(false)
		actor.set_process(false)
		actor.aim_pivot.set_process(false)
	director = RoundDirector.new()
	director.name = "RoundDirector"
	world.add_child(director)
	director.set_process(false)
	director.phase = RoundDirector.Phase.ROUND
	director.points[1] = 5000
	director.points[peer] = 0
	# (The director hooks the players once the game starts; here by hand.)
	for p in hub.all_players():
		p.state_changed.connect(director._on_player_state.bind(p))
	hub.is_started = true
	box = MysteryBox.new()
	box.name = "Box"
	world.add_child(box)
	if not multiplayer.is_server():
		_client_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if multiplayer.is_server():
		# A zombie run by the host, between the two players.
		var z := Zombie.new()
		z.kind = "walker"
		z.setup("walker")
		z.position = Vector2(400, 700)
		hub.register_zombie(z)
		hub.get_node("..").add_child(z)
		z.set_physics_process(false)
		z.state = Zombie.State.CHASE
		_run_client.rpc_id(client_id, z.net_id)


## Client: drives the checks; the host confirms its side with _host_check().
@rpc("authority", "call_remote", "reliable")
func _run_client(zid: int) -> void:
	var me := hub.local_player
	var host_player := hub.get_player(1)
	var holder := me.aim_pivot as WeaponHolder
	for frame in 10:
		await get_tree().process_frame
	# 1. Friendly fire: a bullet right through the host's body.
	holder._friendly_fire(CLIENT_AT + Vector2(20, -18), HOST_AT + Vector2(200, -18), 100.0, Vector2.RIGHT)
	await _host_check(1)
	# A bullet well over the host's head does not hit.
	holder._friendly_fire(CLIENT_AT + Vector2(20, -120), HOST_AT + Vector2(200, -120), 100.0, Vector2.RIGHT)
	await _host_check(2)
	# 2. Slide shove: the client asks, the host's zombie staggers.
	await wait_for(func() -> bool: return hub.get_zombie(zid) != null, "The host's zombie reaches the client")
	hub.shove_zombie(hub.get_zombie(zid), Vector2.RIGHT, 9999.0, 9999.0)
	await _host_check(3)
	# 3. A spit from the host lands on the client: the client reeks, and the
	# host learns it (its zombie goes for the client).
	await _host_check(4)
	await wait_for(func() -> bool: return me.is_stinking(), "Host spit leaves the client reeking")
	check(me.is_stinking(), "Host spit leaves the client reeking")
	# 4. Buy request: the client cannot pay the box, the host pays.
	var prompt := box.interact_prompt()
	check(director.can_request(box, prompt), "Short of points, the client can ask the squad")
	director.request_buy(box, prompt)
	await wait_for(func() -> bool: return director._requests.size() == 1, "The request comes back to the client")
	check(director.open_requests().is_empty(), "The client is not offered their own request")
	await _host_check(5)
	await wait_for(func() -> bool: return box.state == MysteryBox.State.ROLLING and box.roller == client_id,
		"The paid roll is the client's")
	check(box.roller == client_id and director.player_points(client_id) == 0
		and director.player_points(1) == 5000 - Arsenal.BOX_PRICE, "Host paid, the client's roll, client paid nothing")
	await wait_for(func() -> bool: return director._requests.is_empty(), "The paid request closes on the client")
	check(director._requests.is_empty(), "The paid request closes on the client")
	# 5. Death penalty: the client bleeds out with 1000 points.
	await _host_check(6)
	await wait_for(func() -> bool: return director.player_points(client_id) == 1000, "Client funded")
	me._die()
	await wait_for(func() -> bool: return director.player_points(client_id) == 500, "Bleeding out halves the points")
	check(director.player_points(client_id) == 500, "Bleeding out costs half the points")
	# 6. Dead: watching the host, switching works.
	me.camera.set(&"follow", null)
	me.spectate_next(1)
	check(me.spectating() == host_player, "Dead, the client watches the host")
	_finish_host.rpc_id(1, failures)


## Client: asks the host to run check `stage` and waits for it.
func _host_check(stage: int) -> void:
	_host_stage.rpc_id(1, stage)
	await wait_for(func() -> bool: return host_stage >= stage, "Host check %d" % stage)


@rpc("any_peer", "call_remote", "reliable")
func _host_stage(stage: int) -> void:
	if not multiplayer.is_server():
		return
	var me := hub.local_player
	match stage:
		1:
			var ok := await wait_for(func() -> bool: return me.health < me.max_health, "Friendly bullet")
			check(ok and is_equal_approx(me.health, me.max_health - 100.0 * Tuning.FRIENDLY_FIRE_MULT),
				"A teammate's bullet hurts the host at %d%%" % roundi(Tuning.FRIENDLY_FIRE_MULT * 100.0))
			check(me._iframes == 0.0, "Friendly fire leaves no invulnerability")
			var before := me.health
			WeaponFX._friendly_blast(me.global_position, 95.0, 200.0, 1)
			check(me.health == before, "The host's own blast does not hurt the host")
			WeaponFX._friendly_blast(me.global_position, 95.0, 200.0, client_id)
			check(me.health < before and me.health > before - 200.0 * Tuning.FRIENDLY_FIRE_EXPLOSION_MULT - 0.1,
				"A teammate's blast hurts the host a little")
			me.health = me.max_health
		2:
			for frame in 20:
				await get_tree().process_frame
			check(me.health == me.max_health, "A bullet that misses the teammate does nothing")
		3:
			var z := hub.zombies.values()[0] as Zombie
			var ok := await wait_for(func() -> bool: return z.state == Zombie.State.STUN, "Shove")
			check(ok, "The client's slide shove staggers the host's zombie")
			check(z._state_len <= Tuning.SLIDE_SHOVE_STUN + 0.001, "The host caps what a client asks for")
		4:
			hub.spit(CLIENT_AT + Vector2(-150, 0), CLIENT_AT)
			var them := hub.get_player(client_id)
			var ok := await wait_for(func() -> bool: return them.is_stinking(), "Stench reaches the host")
			check(ok, "The host learns the client reeks")
			var z := hub.zombies.values()[0] as Zombie
			z._retarget()
			check(z._smelling and z._player == them, "The host's zombie smells the client and goes for them")
		5:
			check(director.open_requests().size() == 1, "The client's request shows up on the host")
			director.accept_request()
		6:
			director._set_points(client_id, 1000, 1000)
	_stage_done.rpc_id(client_id, stage)


@rpc("authority", "call_remote", "reliable")
func _stage_done(stage: int) -> void:
	host_stage = stage


@rpc("any_peer", "call_remote", "reliable")
func _finish_host(client_failures: int) -> void:
	if not multiplayer.is_server():
		return
	failures += client_failures
	print("FEEDBACK NETWORK: %d failed" % failures)
	_finish_client.rpc_id(client_id, failures)
	for frame in 10:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func _finish_client(total_failures: int) -> void:
	print("FEEDBACK CLIENT: %d failed" % total_failures)
	get_tree().quit(0 if total_failures == 0 else 1)
