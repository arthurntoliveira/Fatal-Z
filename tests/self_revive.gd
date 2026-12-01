extends Node
## Run the companion scene headlessly: RECOVERY in solo gets the player back
## up alone after Perks.SELF_REVIVE_TIME, up to Perks.SELF_REVIVES times a
## game, then the hospital machine runs out; without it a fall is death.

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
	Game.reset_stats()
	var world := Node2D.new()
	add_child(world)
	var hub := NetGame.new()
	hub.name = "NetGame"
	world.add_child(hub)
	hub.power.sync_state(CityPower.Stage.ONLINE, PackedInt32Array([0, 1, 2, 3]))
	hub.spawn_players(world, Vector2(500, 500))
	var player := hub.local_player
	player.set_physics_process(false)
	player.set_process(false)
	var director := RoundDirector.new()
	director.name = "RoundDirector"
	world.add_child(director)
	director.set_process(false)
	director.phase = RoundDirector.Phase.BREAK
	director.points[1] = 0
	var hud = load("res://scripts/ui/game_hud.gd").new()
	world.add_child(hud)
	var machine := (load("res://scenes/maps/poi/perk_spot.tscn") as PackedScene).instantiate() as PerkSpot
	machine.spot_id = &"perk_hospital"
	machine.position = Vector2(300, 300)
	world.add_child(machine)
	await get_tree().process_frame
	await get_tree().process_frame
	hud.set_process(false)
	check(not NetGame.online() and not hub.can_revive(), "Solo: no teammate can revive")
	check(machine.syringe_data().id == "adrenaline", "The hospital machine sells RECOVERY")
	check(String(machine.interact_prompt().text).contains("GET BACK UP") \
		and String(machine.interact_prompt().text).contains("%d LEFT" % Perks.SELF_REVIVES),
		"Solo prompt tells it gets you back up and how many times: " + String(machine.interact_prompt().text))

	for i in Perks.SELF_REVIVES:
		_give_recovery(player)
		player._iframes = 0.0
		player.take_damage(99999.0, Vector2.RIGHT)
		check(player.is_down() and player.self_reviving, "Fall %d with RECOVERY: down, not dead" % (i + 1))
		check(is_equal_approx(player.bleed, Perks.SELF_REVIVE_TIME), "Gets up after the self revive time")
		check(not player.has_perk("adrenaline"), "The fall uses up the syringe")
		check(Game.self_revives == i + 1, "Self revives counted: %d" % Game.self_revives)
		director._check_team()
		check(director.phase != RoundDirector.Phase.OVER, "The game goes on while getting back up")
		hud._update_status()
		check(hud._status.visible and String(hud._status_sub.text).contains("GETTING BACK UP"),
			"HUD shows the countdown while down")
		# Time runs out: up again, on half health, with a moment of safety.
		player.bleed = 0.01
		player._physics_process(0.05)
		check(player.is_standing() and not player.self_reviving, "Back on their feet alone (%d)" % (i + 1))
		check(is_equal_approx(player.health, player.max_health * 0.5), "Gets up on half health")
		check(player._iframes >= 2.9, "A few seconds of safety after getting up")

	check(Game.self_revives_left() == 0, "No self revives left after %d" % Perks.SELF_REVIVES)
	check(String(machine.interact_prompt().text).contains("EMPTY"), "The machine is empty")
	check(not machine._lit(), "The empty machine goes dark")
	director.points[1] = 50000
	player.global_position = machine.interact_point()
	machine.interact(player)
	check(director.player_points(1) == 50000 and not player.is_injecting(), "An empty machine sells nothing")

	# Holding RECOVERY with no self revives left, or not holding it: death.
	_give_recovery(player)
	player._iframes = 0.0
	player.take_damage(99999.0, Vector2.RIGHT)
	check(player.is_dead(), "Out of self revives: a fall is death")

	print("SELF REVIVE CHECKS: %d passed, %d failed" % [checks - failures, failures])
	get_tree().quit(1 if failures else 0)


func _give_recovery(player: Player) -> void:
	if not player.perks.has("adrenaline"):
		player.perks.append("adrenaline")
	player.refresh_perks()
