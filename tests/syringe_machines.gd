extends Node
## Run the companion scene headlessly to exercise purchases, effects and HUD.

class TracedWeapon extends WeaponHolder:
	var traced_damage := 0.0
	func _hitscan(from: Vector2, dir: Vector2, reach: float, damage: float,
			_width: float, _glow: Color, _exclude_list: Array[RID]) -> Array:
		traced_damage = damage
		return [from + dir * reach, false, Vector2.ZERO]

var failures := 0
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func press_f(interactor: Interactor) -> void:
	interactor._process(0.0)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.keycode = KEY_F
	event.pressed = true
	interactor._unhandled_input(event)


func _run() -> void:
	var world := Node2D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	var hub := NetGame.new()
	hub.name = "NetGame"
	world.add_child(hub)
	hub.power.sync_state(CityPower.Stage.ONLINE, PackedInt32Array([0, 1, 2, 3]))
	hub.spawn_players(world, Vector2(500, 500))
	var player := hub.local_player
	player.set_physics_process(false)
	player.set_process(false)
	var holder := player.aim_pivot as WeaponHolder
	holder.set_process(false)
	var director := RoundDirector.new()
	director.name = "RoundDirector"
	world.add_child(director)
	director.set_process(false)
	director.phase = RoundDirector.Phase.BREAK
	director.points[1] = 0
	var interactor := Interactor.new()
	interactor.name = "Interactor"
	world.add_child(interactor)
	interactor.set_process(false)
	var hud = load("res://scripts/ui/game_hud.gd").new()
	world.add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	hud.set_process(false)
	var machines := {}
	var machine_scene := load("res://scenes/maps/poi/perk_spot.tscn") as PackedScene
	for spot in Perks.SPOT_PERKS:
		var machine := machine_scene.instantiate() as PerkSpot
		machine.spot_id = StringName(spot)
		machine.position = Vector2(200 + machines.size() * 200, 300)
		world.add_child(machine)
		machines[machine.syringe_data().id] = machine
		check(machine.is_in_group(&"interactables"), "Machine registered: " + spot)
		check(Perks.icon(machine.syringe_data().id).get_size() == Vector2(Perks.ICON_SIZE, Perks.ICON_SIZE), "Badge generated: " + spot)
	check(machines.size() == 6, "All six existing map spots sell distinct syringes")
	check(player.slide_cooldown == 5.0, "Default dash remains five seconds")
	var reflex: PerkSpot = machines.reflex
	player.global_position = reflex.interact_point()
	press_f(interactor)
	check(not player.is_injecting() and director.player_points(1) == 0, "Insufficient funds cannot purchase syringe")
	# Fund every syringe plus one Reflex repurchase after revival.
	var purchase_budget := int(reflex.syringe_data().price)
	for data in Perks.LIST:
		purchase_budget += int(data.price)
	director.points[1] = purchase_budget
	var points_after_reflex := purchase_budget - int(reflex.syringe_data().price)
	player.global_position += Vector2(150, 0)
	reflex.interact(player)
	check(director.player_points(1) == purchase_budget, "Out-of-range purchase is rejected")
	player.global_position = reflex.interact_point()
	press_f(interactor)
	check(player.pending_perk == "reflex" and director.player_points(1) == points_after_reflex, "F purchases and charges exact price")
	check(not player.has_perk("reflex") and player.slide_cooldown == 5.0, "Buff waits for animation completion")
	check(player._syringe_fx.visible and not player.aim_pivot.visible, "Syringe replaces weapon during animation")
	check(not player.can_slide(), "Dash blocked while injecting")
	var ammo_before := holder.current_ammo()
	holder._fire()
	check(holder.current_ammo() == ammo_before, "Shooting blocked while injecting")
	holder._ammo[holder.index] -= 1
	holder.reload()
	check(not holder.reloading, "Reload blocked while injecting")
	press_f(interactor)
	check(director.player_points(1) == points_after_reflex, "Repeated F cannot charge during injection")
	hud._update_perks()
	check(hud._perk_row.get_child_count() == 1 and hud._perk_row.get_child(0).modulate.a < 0.9, "HUD shows pending syringe filling in")
	player._update_injection(0.8)
	check(not player.has_perk("reflex") and player._syringe_fx.progress > 0.4, "Animation advances before effect is granted")
	player.set_physics_process(true)
	get_tree().paused = true
	var before := player.injection_remaining
	for frame in 4:
		await get_tree().process_frame
	check(player.injection_remaining == before, "Solo pause freezes injection")
	get_tree().paused = false
	player.set_physics_process(false)
	player._update_injection(0.81)
	check(player.has_perk("reflex") and player.slide_cooldown == 2.0, "Reflex grants two-second cooldown")
	check(not player._syringe_fx.visible and player.aim_pivot.visible, "Weapon returns after injection")
	hud._update_perks()
	check(hud._perk_row.get_child_count() == 1 and hud._perk_row.get_child(0).modulate.a == 1.0, "Acquired icon persists after animation")
	check(bool(reflex.interact_prompt().get("info", false)), "Owned syringe shows already-active prompt")
	reflex.interact(player)
	check(director.player_points(1) == points_after_reflex and player.perks.size() == 1, "Owned syringe cannot be bought twice")
	player._start_slide(Vector2.RIGHT)
	check(player.slide_cooldown_remaining == 2.0, "Dash activation uses reduced cooldown")
	player._end_slide()
	player._physics_process(1.99)
	check(not player.can_slide(), "Reflex cannot dash before two seconds")
	player._physics_process(0.02)
	check(player.can_slide(), "Reflex becomes ready after two seconds")
	for data in Perks.LIST:
		if player.has_perk(data.id):
			continue
		var machine: PerkSpot = machines[data.id]
		player.global_position = machine.interact_point()
		var points_before := director.player_points(1)
		press_f(interactor)
		check(player.pending_perk == data.id and director.player_points(1) == points_before - int(data.price), "Purchase: " + data.id)
		player._update_injection(Perks.INJECTION_TIME + 0.01)
		check(player.has_perk(data.id), "Effect activated: " + data.id)
	hud._update_perks()
	check(hud._perk_row.get_child_count() == 6, "All six acquired icons appear")
	check(player.max_health == 250.0 and player.health == 250.0, "Vitality grants 250 HP")
	check(player.max_speed == 300.0, "Endurance increases movement speed by 25 percent")
	check(player.regen_delay == 1.75 and player.regen_rate == 55.0, "Recovery improves health regeneration")
	holder.reload()
	check(is_equal_approx(holder._reload_time, float(holder.data.reload) * 0.5), "Quick Hands halves real weapon reload time")
	holder._cancel_reload()
	var gun := TracedWeapon.new()
	var sprite := Sprite2D.new()
	sprite.name = "Gun"
	gun.add_child(sprite)
	var muzzle := Marker2D.new()
	muzzle.name = "Muzzle"
	gun.add_child(muzzle)
	player.add_child(gun)
	gun.set_process(false)
	gun._fire()
	check(is_equal_approx(gun.traced_damage, float(gun.data.damage) * 2.0), "Double Dose doubles damage delivered to bullet tracing")
	check(is_equal_approx(gun._cooldown, 1.0 / (float(gun.data.rate) * 1.33)), "Double Dose increases real fire rate")
	var remote := NetGame.PLAYER_SCENE.instantiate() as Player
	remote.is_local = false
	remote.peer_id = 2
	remote.use_map_spawn = false
	world.add_child(remote)
	remote.set_physics_process(false)
	hub.players[2] = remote
	check(remote.perks.is_empty() and remote.slide_cooldown == 5.0, "A second player does not inherit local buffs")
	remote.state = Player.State.DOWNED
	check(float(remote.interact_prompt().hold) == 1.5, "Recovery halves teammate revive duration")
	remote.state = Player.State.MOVE
	remote.inject_syringe("reflex")
	remote._update_injection(Perks.INJECTION_TIME + 0.01)
	check(remote.has_perk("reflex") and player.perks.size() == 6, "Remote syringe inventory is independent")
	remote._net_perks(PackedStringArray(["unknown", "reflex", "reflex"]))
	check(remote.perks.size() == 1, "Replication ignores unknown and duplicate IDs")
	player._go_down()
	hud._update_perks()
	check(player.perks.is_empty() and not hud._perk_box.visible, "Going down removes buffs and HUD icons")
	check(player.max_health == 100.0 and player.max_speed == 240.0 and player.slide_cooldown == 5.0, "Going down restores base stats")
	player.revive()
	player.global_position = reflex.interact_point()
	reflex.interact(player)
	check(player.is_injecting(), "Lost syringe can be bought again after revival")
	player._go_down()
	check(not player.is_injecting() and not player._syringe_fx.visible, "Going down cancels pending injection")
	player._update_injection(3.0)
	check(not player.has_perk("reflex"), "Interrupted injection cannot grant a buff later")
	player.state = Player.State.MOVE
	player.inject_syringe("thick_skin")
	player._update_injection(2.0)
	player._die()
	check(player.perks.is_empty(), "Death removes syringes")
	player.respawn(Vector2(500, 500))
	check(player.health == 100.0 and player.can_slide(), "Respawn starts without buffs and with dash ready")
	print("SYRINGE CHECKS: %d passed, %d failed" % [checks - failures, failures])
	world.queue_free()
	# Let detached muzzle flashes and audio effects finish before shutdown.
	for frame in 180:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
