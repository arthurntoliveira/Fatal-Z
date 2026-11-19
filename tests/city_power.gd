extends Node
## Exercises the shipped map, interact prompts, team inventory and power gates.

var checks := 0
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func press_f(interactor: Interactor, target: Node) -> void:
	interactor._process(0.0)
	check(interactor._current == target, "F selects " + String(target.name))
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.pressed = true
	interactor._unhandled_input(event)


func _run() -> void:
	var game := preload("res://scenes/maps/city_playtest.tscn").instantiate()
	add_child(game)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hub := game.get_node("NetGame") as NetGame
	var grid := hub.power
	var actor := hub.local_player
	actor.set_physics_process(false)
	var interactor := game.get_node("Interactor") as Interactor
	var areas := game.get_node("MapAreas") as MapAreas
	var director := game.get_node("RoundDirector") as RoundDirector
	director.set_process(false)
	director.points[1] = 30000
	var world := game.get_node("City/World")
	var parts := world.get_node("GeneratorParts").get_children()
	var annex := world.get_node("Props/Industrial/PowerAnnex")
	var repair := annex.get_node("RepairPoint") as Marker2D
	var lever := annex.get_node("SwitchPoint") as Marker2D
	var infestor := world.get_node("Props/Military/WeaponUpgradeMachine") as Node2D
	var syringes := get_tree().get_nodes_in_group(&"perk_spots")
	var lamps := get_tree().get_nodes_in_group(&"grid_lights")
	var lamp := annex.get_node("UtilityWall/StatusLamp") as Polygon2D
	var exhaust := annex.get_node("DieselGenerator/ExhaustPoint/Smoke") as CPUParticles2D
	var hud := game.get_node("GameHUD")
	check(grid.stage == CityPower.Stage.BROKEN and "0 / 4" in hud._generator_goal.text, "New match starts with four missing parts")
	check(not lamps.is_empty() and lamps.all(func(l): return not l.enabled), "Street lamps start off")
	check(parts.size() == 4 and syringes.size() == 6, "Map contains four parts and six syringe machines")
	for machine in syringes:
		actor.global_position = machine.interact_point()
		check(machine.interact_prompt().get("info", false) and not machine.get_node("Glow").enabled, "Offline syringe prompt and light")
		machine.interact(actor)
	check(not actor.is_injecting() and director.local_points() == 30000, "Offline syringes cannot charge a funded player")
	actor.global_position = infestor.interact_point()
	infestor.interact(actor)
	check(infestor.interact_prompt().get("info", false) and not infestor.get_node("Glow").enabled and director.local_points() == 30000, "Infestor blocks offline purchases")
	actor.global_position = parts[0].global_position
	parts[0].interact(actor)
	check(grid.collected.is_empty(), "Part behind a closed barricade cannot be taken")
	for id in ["camp", "school", "plaza", "gas", "factory"]:
		areas.open_area(id)
	await get_tree().physics_frame
	actor.global_position = lever.global_position
	lever.interact(actor)
	check(grid.stage == CityPower.Stage.BROKEN, "Breaker cannot bypass repair")
	var regions := {}
	for item in parts:
		regions[areas.area_at(item.global_position).id] = true
		actor.global_position = repair.global_position
		repair.interact(actor)
		check(grid.stage == CityPower.Stage.BROKEN, "Incomplete parts cannot repair the engine")
		item.interact(actor)
		check(item.visible, "Distant pickup is rejected")
		actor.global_position = item.global_position + Vector2(0, 40)
		check(not actor.test_move(actor.global_transform, Vector2(0, -40)), "Approach from yard to " + String(item.name))
		actor.global_position = item.global_position
		press_f(interactor, item)
		var count := grid.collected.size()
		item.interact(actor)
		check(not item.visible and item.interact_prompt().is_empty() and count == grid.collected.size(), "Pickup disappears for everyone and cannot count twice")
	check(regions.size() == 4 and grid.collected.size() == 4, "Each region provides one distinct part")
	check(grid.stage == CityPower.Stage.BROKEN and "REPAIR" in hud._generator_goal.text, "Fourth pickup does not install the parts")
	var helper := NetGame.PLAYER_SCENE.instantiate() as Player
	helper.is_local = false
	helper.peer_id = 2
	helper.use_map_spawn = false
	world.add_child(helper)
	helper.set_physics_process(false)
	hub.players[2] = helper
	helper.global_position = repair.global_position
	repair.interact(helper)
	check(grid.stage == CityPower.Stage.REPAIRED and "SWITCH" in hud._generator_goal.text, "A teammate can install the shared parts")
	repair.interact(helper)
	check(not infestor.get_node("Glow").enabled and grid.stage == CityPower.Stage.REPAIRED, "Repeated repair cannot turn on the grid")
	actor.global_position = lever.global_position + Vector2(0, 30)
	check(not actor.test_move(actor.global_transform, Vector2(0, -30)), "Breaker has a clear approach")
	press_f(interactor, lever)
	check(grid.stage == CityPower.Stage.ONLINE and lamp.color.g > lamp.color.r and not hud._generator_goal.visible, "Breaker turns green and completes the objective")
	check(lamps.all(func(l): return l.enabled) and syringes.all(func(m): return m.get_node("Glow").enabled and m.interact_prompt().price > 0), "Street lights and all dispensers come online")
	check(exhaust.emitting, "Diesel exhaust starts when the breaker closes")
	actor.global_position = infestor.interact_point()
	press_f(interactor, infestor)
	check((actor.aim_pivot as WeaponHolder).is_alien_upgraded() and director.local_points() == 15000, "Infestor only charges its 15000 points after power")
	var syringe := syringes[0] as PerkSpot
	actor.global_position = syringe.interact_point()
	press_f(interactor, syringe)
	check(actor.is_injecting() and director.local_points() == 15000 - int(syringe.syringe_data().price), "Syringe unlocks at its normal price")
	game.queue_free()
	await get_tree().process_frame
	var fresh := preload("res://scenes/maps/city_playtest.tscn").instantiate()
	add_child(fresh)
	await get_tree().physics_frame
	check(NetGame.instance.power.collected.is_empty() and NetGame.instance.power.stage == CityPower.Stage.BROKEN and get_tree().get_nodes_in_group(&"generator_parts").all(func(p): return p.visible), "Restart restores the four pickups and resets the generator")
	print("CITY POWER: %d passed, %d failed" % [checks - failures, failures])
	get_tree().quit(0 if failures == 0 else 1)
