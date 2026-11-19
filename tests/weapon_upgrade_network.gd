extends Node
## Launch two copies with -- --upgrade-host and -- --upgrade-client.

const Upgrade := preload("res://scripts/weapons/alien_upgrade.gd")
const PORT := 24741
var hub: NetGame
var director: RoundDirector
var machine: Node2D
var parts: Node2D
var generator: Node2D
var client_id := 0
var failures := 0
var stage_done := 0
var started_at := Time.get_ticks_msec()


func _ready() -> void:
	# This harness starts inside a game; skip the lobby registration handshake.
	multiplayer.connected_to_server.disconnect(Net._on_connected)
	var peer := ENetMultiplayerPeer.new()
	var host := "--upgrade-host" in OS.get_cmdline_user_args()
	var result := peer.create_server(PORT, 2) if host else peer.create_client("127.0.0.1", PORT)
	if result != OK:
		push_error("Could not create upgrade test peer: " + str(result))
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
	if Time.get_ticks_msec() - started_at > 20000:
		push_error("Upgrade network test timed out")
		get_tree().quit(1)


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("NETWORK PASS: ", message)


func _setup(peer: int) -> void:
	client_id = peer
	Net.players = {1: {"name": "Host"}, peer: {"name": "Client"}}
	var world := Node2D.new()
	world.name = "World"
	add_child(world)
	hub = NetGame.new()
	hub.name = "NetGame"
	world.add_child(hub)
	hub.spawn_players(world, Vector2(500, 534))
	for actor in hub.all_players():
		actor.global_position = Vector2(500, 534)
		actor.set_physics_process(false)
		actor.set_process(false)
		actor.aim_pivot.set_process(false)
	director = RoundDirector.new()
	world.add_child(director)
	director.set_process(false)
	director.phase = RoundDirector.Phase.BREAK
	director.points[1] = Upgrade.PRICE
	director.points[peer] = Upgrade.PRICE
	hub.is_started = true
	machine = load("res://scenes/maps/poi/weapon_upgrade_machine.tscn").instantiate()
	machine.position = Vector2(500, 500)
	world.add_child(machine)
	parts = preload("res://scenes/maps/poi/generator_parts.tscn").instantiate()
	for part in parts.get_children():
		part.position = Vector2(500, 534)
	world.add_child(parts)
	generator = preload("res://scenes/maps/poi/power_annex.tscn").instantiate()
	generator.position = Vector2(480, 538)
	world.add_child(generator)
	if not multiplayer.is_server():
		_client_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == client_id:
		hub.interact(parts.get_child(0))
		hub.interact(parts.get_child(1))
		_run_client.rpc_id(client_id)


func wait_for(condition: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			check(false, message)
			return false
		await get_tree().process_frame
	return true


func request_stage(stage: int) -> void:
	_check_host.rpc_id(1, stage)
	await wait_for(func() -> bool: return stage_done >= stage, "Host stage acknowledgement %d" % stage)


@rpc("authority", "call_remote", "reliable")
func _run_client() -> void:
	var holder := hub.local_player.aim_pivot as WeaponHolder
	for frame in 8:
		await get_tree().process_frame
	await wait_for(func() -> bool: return hub.power.collected.size() == 2, "Host pickups reach the client")
	hub.interact(machine)
	hub.interact(parts.get_child(1))
	hub.interact(parts.get_child(2))
	hub.interact(parts.get_child(3))
	await wait_for(func() -> bool: return hub.power.collected.size() == 4, "Both players contribute to one set of parts")
	check(not holder.is_alien_upgraded() and director.player_points(client_id) == Upgrade.PRICE, "Offline purchase is rejected by the host without a charge")
	hub.interact(generator.get_node("RepairPoint"))
	await wait_for(func() -> bool: return hub.power.stage == CityPower.Stage.REPAIRED, "Repair replicates separately from activation")
	hub.interact(generator.get_node("SwitchPoint"))
	await wait_for(func() -> bool: return hub.power.stage == CityPower.Stage.ONLINE, "Grid activation reaches the client")
	hub.interact(machine)
	await wait_for(func() -> bool: return holder.is_alien_upgraded() and director.player_points(client_id) == 0, "Client received paid upgrade")
	check(holder.is_alien_upgraded(), "Client receives the upgrade over ENet")
	await request_stage(1)
	holder.give_weapon(31)
	holder.switch_slot(-1)
	check(holder.index == 0 and holder.is_alien_upgraded(), "Client keeps upgrade across slot switching")
	await request_stage(2)
	holder.give_weapon(43)
	check(not holder.is_alien_upgraded() and 0 not in holder.upgraded_weapons, "Client discards only the replaced gun's buff")
	await request_stage(3)
	await wait_for(func() -> bool: return director.player_points(client_id) == Upgrade.PRICE, "Second purchase funding")
	hub.interact(machine)
	await wait_for(func() -> bool: return holder.is_alien_upgraded() and director.player_points(client_id) == 0, "Launcher upgrade arrived")
	holder._fire()
	await request_stage(4)
	holder.switch_slot(1)
	await request_stage(5)
	await wait_for(func() -> bool: return director.player_points(client_id) == Upgrade.PRICE, "Race purchase funding")
	# The click targets the rifle; discard it before the host's reply arrives.
	hub.interact(machine)
	holder.give_weapon(44)
	await request_stage(6)
	check(not holder.is_alien_upgraded() and 43 in holder.upgraded_weapons, "A racing purchase cannot improve the replacement gun")
	_finish_host.rpc_id(1, failures)


@rpc("any_peer", "call_remote", "reliable")
func _check_host(stage: int) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != client_id:
		return
	var holder := hub.get_player(client_id).aim_pivot as WeaponHolder
	var condition: Callable
	match stage:
		1: condition = func() -> bool: return holder.is_alien_upgraded() and director.player_points(client_id) == 0
		2: condition = func() -> bool: return holder.index == 0 and holder.slots.size() == 2 and 0 in holder.upgraded_weapons
		3: condition = func() -> bool: return holder.index == 43 and 0 not in holder.slots and 0 not in holder.upgraded_weapons
		4: condition = func() -> bool: return holder.index == 43 and holder.is_alien_upgraded() and director.player_points(client_id) == 0
		5: condition = func() -> bool: return holder.index == 31 and not holder.is_alien_upgraded()
		6: condition = func() -> bool: return holder.index == 44 and not holder.is_alien_upgraded() \
			and director.player_points(client_id) == Upgrade.PRICE and not hub.weapon_upgrade_pending(client_id)
	var ok := await wait_for(condition, "Host replica stage %d" % stage)
	check(ok, "Host validates replica and payment stage %d" % stage)
	if stage in [3, 5]:
		director.refund(Upgrade.PRICE, client_id)
	if stage == 4:
		var plasma := false
		for effect in WeaponFX.overlay.get_children():
			if effect is WeaponFX.Grenade and effect.alien and effect.damage == 300.0:
				plasma = true
		check(plasma, "Client plasma projectile replicates on the host with doubled damage")
	_stage_finished.rpc_id(client_id, stage)


@rpc("authority", "call_remote", "reliable")
func _stage_finished(stage: int) -> void:
	stage_done = stage


@rpc("any_peer", "call_remote", "reliable")
func _finish_host(client_failures: int) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != client_id:
		return
	check((hub.local_player.aim_pivot as WeaponHolder).upgraded_weapons.is_empty(), "Host's own inventory remains independent")
	failures += client_failures
	print("UPGRADE NETWORK: %d failed" % failures)
	_finish_client.rpc_id(client_id, failures)
	for frame in 10:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func _finish_client(total_failures: int) -> void:
	print("UPGRADE CLIENT: %d failed" % total_failures)
	get_tree().quit(0 if total_failures == 0 else 1)
