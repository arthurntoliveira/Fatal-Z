extends Node
## Purchases, carried-weapon lifetime, all 50 skins, firing and replica state.

const Upgrade := preload("res://scripts/weapons/alien_upgrade.gd")
var checks := 0
var failures := 0

class TracedWeapon extends WeaponHolder:
	var traced_damage := 0.0
	func _hitscan(from: Vector2, dir: Vector2, reach: float, damage: float,
			width: float, glow: Color, _ignore: Array[RID]) -> Array:
		traced_damage = damage
		_draw_tracer(from, from + dir * reach, width, false, Vector2.ZERO, glow)
		return [from + dir * reach, false, Vector2.ZERO]


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var world := Node2D.new()
	world.name = "World"
	add_child(world)
	var hub := NetGame.new()
	world.add_child(hub)
	hub.power.sync_state(CityPower.Stage.ONLINE, PackedInt32Array([0, 1, 2, 3]))
	hub.spawn_players(world, Vector2(500, 534))
	var player := hub.local_player
	player.set_physics_process(false)
	player.set_process(false)
	var holder := player.aim_pivot as WeaponHolder
	holder.set_process(false)
	var director := RoundDirector.new()
	world.add_child(director)
	director.set_process(false)
	director.phase = RoundDirector.Phase.BREAK
	var machine := load("res://scenes/maps/poi/weapon_upgrade_machine.tscn").instantiate() as Node2D
	machine.position = Vector2(500, 500)
	world.add_child(machine)
	await get_tree().process_frame
	await get_tree().physics_frame
	check(machine.is_in_group(&"interactables"), "Infestor participates in normal F interactions")
	check(int(machine.interact_prompt().price) == 15_000, "Prompt shows the 15000-point price")
	check("15000" in machine.get_node("Caption").text, "The price on the cabinet matches the purchase prompt")
	director.points[1] = Upgrade.PRICE - 1
	machine.interact(player)
	check(not holder.is_alien_upgraded() and director.player_points(1) == Upgrade.PRICE - 1, "Insufficient funds neither grant nor charge")
	director.points[1] = Upgrade.PRICE
	player.global_position += Vector2(200, 0)
	machine.interact(player)
	check(director.player_points(1) == Upgrade.PRICE, "Distance is checked by the host")
	player.global_position = machine.interact_point()
	player.controls_enabled = false
	machine.interact(player)
	check(director.player_points(1) == Upgrade.PRICE, "Disabled controls cannot buy")
	player.controls_enabled = true
	player.pending_perk = "reflex"
	machine.interact(player)
	check(director.player_points(1) == Upgrade.PRICE, "Injecting a syringe cannot buy")
	player.pending_perk = ""
	player.state = Player.State.DOWNED
	machine.interact(player)
	check(director.player_points(1) == Upgrade.PRICE, "Downed players cannot buy")
	player.state = Player.State.MOVE
	machine.interact(player)
	check(holder.is_alien_upgraded() and director.player_points(1) == 0, "Exact price buys the current gun's upgrade")
	var starter_damage := float(WeaponCatalog.get_weapon(Arsenal.STARTER).damage)
	check(is_equal_approx(holder.data.damage, starter_damage * 2.0), "Starter pistol damage really doubles")
	check(bool(holder.data.get("alien", false)) and holder.gun.material is ShaderMaterial, "Living skin and pulse shader are applied")
	director.points[1] = Upgrade.PRICE * 2
	machine.interact(player)
	check(director.player_points(1) == Upgrade.PRICE * 2 and holder.data.damage == starter_damage * 2.0, "Duplicate purchases cannot charge or stack")
	check(bool(machine.interact_prompt().get("info", false)), "Owned upgrade is clearly shown in the prompt")
	holder.give_weapon(31)
	check(not holder.is_alien_upgraded() and 0 in holder.upgraded_weapons, "Taking a second gun keeps the first one's upgrade")
	holder.switch_slot(-1)
	check(holder.index == 0 and holder.is_alien_upgraded(), "Switching back restores the upgraded gun")
	holder.refill(0)
	holder.give_weapon(0)
	check(holder.is_alien_upgraded(), "Ammo purchases and taking an already-carried gun retain the buff")
	holder._ammo[0] -= 1
	holder.reload()
	holder._update_reload(holder._reload_time + 0.01)
	check(holder.is_alien_upgraded() and holder.current_ammo() == holder.data.mag, "Reloading retains the buff")
	holder.switch_slot(1)
	check(holder.apply_alien_upgrade(31), "Both carried weapons can be upgraded independently")
	holder.switch_slot(-1)
	holder.give_weapon(43)
	check(0 not in holder.slots and 0 not in holder.upgraded_weapons and 31 in holder.upgraded_weapons, "Replacement removes only the discarded gun's upgrade")
	check(not holder.is_alien_upgraded(), "Replacement weapon starts ordinary")
	holder.give_weapon(0)
	check(not holder.is_alien_upgraded(), "Reacquiring a discarded weapon cannot recover its old buff")
	var inventory_before := holder.inventory_revision
	holder.give_weapon(44)
	check(not holder.apply_alien_upgrade(31, inventory_before), "An outdated purchase cannot upgrade a changed inventory")
	# Switching slots while a network purchase travels keeps the inventory valid.
	holder.reset_loadout()
	holder.give_weapon(31)
	inventory_before = holder.inventory_revision
	holder.switch_slot(-1)
	check(holder.apply_alien_upgrade(31, inventory_before) and not holder.is_alien_upgraded(), "A delayed purchase may improve its still-carried, holstered target")
	holder.switch_slot(1)
	check(holder.is_alien_upgraded(), "Holstered target is improved when equipped")
	# Every gun uses its original silhouette, stats and ammunition profile.
	for weapon in WeaponCatalog.count():
		holder.reset_loadout()
		holder.give_weapon(weapon)
		var base := WeaponCatalog.get_weapon(weapon)
		var original_name := String(base.name)
		var original_damage := float(base.damage)
		director.points[1] = Upgrade.PRICE
		machine.interact(player)
		check(holder.is_alien_upgraded() and director.player_points(1) == 0, "Purchase on gun %d" % weapon)
		check(is_equal_approx(holder.data.damage, original_damage * 2.0), "Damage on gun %d" % weapon)
		check(holder.data.mag == base.mag and holder.data.rate == base.rate \
			and holder.data.fire == base.fire and holder.data.pellets == base.pellets, "Gun profile preserved: %d" % weapon)
		check(base.damage == original_damage and base.name == original_name \
			and not base.has("alien"), "Catalog is not mutated: %d" % weapon)
		var source: Image = base.texture.get_image()
		if source.is_compressed():
			source.decompress()
		var skin: Image = holder.gun.texture.get_image()
		var same_alpha := source.get_size() == skin.get_size()
		var vein_pixels := 0
		for y in source.get_height():
			for x in source.get_width():
				var color := skin.get_pixel(x, y)
				if not is_equal_approx(source.get_pixel(x, y).a, color.a):
					same_alpha = false
				if color.a > 0.5 and color.r > 0.7 and color.b > 0.7:
					vein_pixels += 1
		check(same_alpha and skin.get_used_rect() == source.get_used_rect(), "Silhouette and transparency preserved: %d" % weapon)
		check(vein_pixels > 0, "Visible living veins: %d" % weapon)
	var traced := TracedWeapon.new()
	var gun := Sprite2D.new()
	gun.name = "Gun"
	traced.add_child(gun)
	var muzzle := Marker2D.new()
	muzzle.name = "Muzzle"
	traced.add_child(muzzle)
	player.add_child(traced)
	traced.set_process(false)
	traced.apply_alien_upgrade(0)
	var effects_before := WeaponFX.overlay.get_child_count()
	traced._fire()
	check(traced.traced_damage == starter_damage * 2.0, "Actual hitscan receives upgraded damage")
	check(WeaponFX.overlay.get_child_count() >= effects_before + 2, "Laser beam and energy muzzle are emitted")
	player.perks.append("double_dose")
	traced._fire()
	check(traced.traced_damage == starter_damage * 4.0, "Double Dose stacks with actual upgraded bullet damage")
	player.perks.clear()
	for weapon in [43, 44]:
		traced.give_weapon(weapon)
		traced.apply_alien_upgrade(weapon)
		traced._fire()
		var found := false
		for effect in WeaponFX.overlay.get_children():
			if (effect is WeaponFX.Rocket or effect is WeaponFX.Grenade) \
					and effect.alien and is_equal_approx(effect.damage, float(WeaponCatalog.get_weapon(weapon).damage) * 2.0):
				found = true
		check(found, "Launcher retains its projectile with upgraded plasma and damage: %d" % weapon)
	var remote := NetGame.PLAYER_SCENE.instantiate() as Player
	remote.peer_id = 2
	remote.is_local = false
	remote.use_map_spawn = false
	world.add_child(remote)
	remote.set_physics_process(false)
	hub.players[2] = remote
	var replica := remote.aim_pivot as WeaponHolder
	replica.set_process(false)
	check(replica.upgraded_weapons.is_empty(), "A second player does not inherit local upgrades")
	replica.net_update(0, false, PackedInt32Array([0, 31]), PackedInt32Array([0, 31]), 20, 2)
	replica.net_update(31, false, PackedInt32Array([0, 31]), PackedInt32Array([0, 31]), 21, 2)
	check(replica.index == 31 and replica.is_alien_upgraded(), "Replica preserves both gun upgrades across a slot switch")
	replica.net_update(0, false, PackedInt32Array([0]), PackedInt32Array(), 19, 1)
	check(replica.index == 31 and replica.is_alien_upgraded(), "Older snapshots cannot remove or resurrect upgrades")
	replica.net_update(44, false, PackedInt32Array([0, 44]), PackedInt32Array([0]), 22, 3)
	replica._net_fire(31, Vector2.ZERO, 0.0, PackedVector2Array(), PackedByteArray(), PackedVector2Array(), true)
	check(replica.index == 44 and not replica.is_alien_upgraded() and 31 not in replica.upgraded_weapons, "Delayed shots cannot restore a discarded gun")
	# Refunds use host-created tickets and acknowledge only the purchasing peer.
	director.points[2] = 0
	hub._upgrade_tickets[50] = {"peer": 2, "weapon": 44, "inventory": 3}
	hub._finish_weapon_upgrade(50, 1, false, 23)
	check(director.player_points(2) == 0 and hub._upgrade_tickets.has(50), "Wrong peer cannot redeem a refund")
	hub._finish_weapon_upgrade(50, 2, false, 23)
	hub._finish_weapon_upgrade(50, 2, false, 23)
	check(director.player_points(2) == Upgrade.PRICE, "A rejected delayed purchase refunds exactly once")
	var sound_ids: Array = SoundLab.new().catalog().map(func(e: Array) -> String: return String(e[0]))
	check("laser_light" in sound_ids and "laser_heavy" in sound_ids and "shot_pistol" in sound_ids, "Laser sounds use separate synthesized audio")
	holder.reset_loadout()
	check(holder.upgraded_weapons.is_empty() and holder.gun.material == null, "New loadout starts without alien buffs")
	# Allow detached projectiles, muzzle lights and reload timers to finish.
	for frame in 240:
		await get_tree().process_frame
	world.queue_free()
	await get_tree().process_frame
	await _check_map_layout()
	print("WEAPON UPGRADE: %d passed, %d failed" % [checks - failures, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _check_map_layout() -> void:
	var city: Node2D = load("res://scenes/maps/city.tscn").instantiate()
	add_child(city)
	var machine := city.get_node_or_null("World/Props/Military/WeaponUpgradeMachine") as Node2D
	if machine == null:
		check(false, "Checkpoint must contain the Infestor")
		city.queue_free()
		return
	var bunker := city.get_node("World/Buildings/Military/bunker_01") as Sprite2D
	var box := city.get_node("World/POIs/MysteryBoxSpawns/Box_Military") as Node2D
	var ground := city.get_node("Ground") as TileMapLayer
	check(get_tree().get_nodes_in_group(&"weapon_upgrade_machines").size() == 1, "City has one Infestor")
	var west_wall := bunker.to_global(Vector2(bunker.get_rect().position.x, 0))
	var setback := west_wall - machine.global_position
	check(setback.x > 0 and setback.x < 96 and setback.y >= 48 and setback.y < 96, "Machine sits along the west wall, behind the bunker entrance")
	for y in range(58, 61):
		for x in range(98, 104):
			var cell := Vector2i(x, y)
			check(ground.get_cell_source_id(cell) == 0 and ground.get_cell_atlas_coords(cell) == Vector2i(x % 2, y % 2), "Checkpoint sand continues under the equipment at %s" % cell)
	var actor := NetGame.PLAYER_SCENE.instantiate() as Player
	actor.use_map_spawn = false
	city.get_node("World").add_child(actor)
	actor.set_process(false)
	actor.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var yard := box.global_position + Vector2(-144, 0)
	var aisle := Vector2(yard.x, bunker.global_position.y + 30)
	actor.global_position = yard
	check(not actor.test_move(actor.global_transform, aisle - yard), "Player can walk up the checkpoint yard between the vehicles")
	actor.global_position = aisle
	check(not actor.test_move(actor.global_transform, machine.interact_point() - aisle), "Yard aisle reaches the Infestor panel")
	check(not actor.test_move(actor.global_transform, bunker.global_position + Vector2(0, 30) - aisle), "Bunker entrance stays accessible from the aisle")
	actor.global_position = Vector2(1800, 3300)
	var collider := machine.get_node("Body") as StaticBody2D
	var shape := machine.get_node("Body/Shape") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape.shape
	query.transform = shape.global_transform
	query.collision_mask = 1
	query.exclude = [collider.get_rid()]
	check(city.get_world_2d().direct_space_state.intersect_shape(query).is_empty(), "Infestor does not overlap other map collision bodies")
	city.queue_free()
	await get_tree().process_frame
