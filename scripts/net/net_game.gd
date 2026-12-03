class_name NetGame
extends Node
## The game side of multiplayer: one per game scene (CityPlaytest/NetGame).
## Solo games use it too, as a session of one where this copy is the host, so
## the game code has one path.
##
## Who runs what:
## - The host runs the game: the Round Director, the zombies (their AI and
##   their health), points, the Mystery Box, barricades and power-ups.
## - Every player runs their own character: movement, aim, health (zombies
##   ask the owner to take the damage, take_damage()), and their gun. Bullets
##   are traced on the shooter's screen and the hits sent to the host
##   (hit_zombie()), so shooting feels instant.
## - The others see copies ("puppets"): players are sent ~30 times a second
##   by their owner (Player), zombies ~20 times a second by the host (here,
##   in one packet), plus events (hits, deaths, shots, effects).
##
## Pressing F (Interactor) asks the host to use the thing (interact()); the
## host checks the points of that player and replies to everyone.
##
## The game starts when every copy has loaded the scene (started).

signal started
## A player joined the scene (spawn) or left the game.
signal player_added(p: Player)
signal player_removed(id: int)

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const ZOMBIE_RATE := 20.0
## Floats per zombie in a snapshot.
const ZSTRIDE := 20
const AlienUpgrade := preload("res://scripts/weapons/alien_upgrade.gd")
## Where the players start, around the start point of the map.
const START_OFFSETS := [Vector2(0, 0), Vector2(44, 6), Vector2(-44, 6), Vector2(0, 40)]

static var instance: NetGame

## peer id -> Player
var players := {}
var local_player: Player
## Network id -> Zombie (host: every zombie; others: their copies).
var zombies := {}
var is_started := false
var power := CityPower.new()
var _began := false

var _next_zid := 1
# Others: zombies asked for again, and zombies already dead here.
var _asked := {}
var _gone := {}
var _loaded := {}
var _upgrade_tickets := {}
var _next_upgrade_ticket := 1
var _snap_t := 0.0


func _enter_tree() -> void:
	instance = self
	add_to_group(&"net_game")


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	power.name = "CityPower"
	add_child(power)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


static func online() -> bool:
	return Net.in_session()


# --- Players -------------------------------------------------------------------------

## Creates the players of the session in world, around start (world px).
func spawn_players(world: Node, start: Vector2) -> void:
	var ids := Net.ids()
	for k in ids.size():
		var id: int = ids[k]
		var p: Player = PLAYER_SCENE.instantiate()
		p.name = "P%d" % id
		p.peer_id = id
		p.is_local = id == Net.local_id()
		p.use_map_spawn = false
		p.position = start + START_OFFSETS[k % START_OFFSETS.size()]
		world.add_child(p)
		players[id] = p
		if p.is_local:
			local_player = p
		player_added.emit(p)


func get_player(id: int) -> Player:
	var p: Variant = players.get(id)
	return p if is_instance_valid(p) else null


func all_players() -> Array[Player]:
	var out: Array[Player] = []
	for p in players.values():
		if is_instance_valid(p):
			out.append(p)
	return out


## Players on their feet (not down, not dead): the ones zombies go after.
func standing_players() -> Array[Player]:
	var out: Array[Player] = []
	for p in all_players():
		if p.is_standing():
			out.append(p)
	return out


## The standing player closest to pos (null when nobody is standing).
func nearest_standing(pos: Vector2) -> Player:
	var best: Player = null
	var best_d := INF
	for p in standing_players():
		var d := p.global_position.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = p
	return best


## RIDs of every player body (bullets go through teammates).
func player_rids() -> Array[RID]:
	var out: Array[RID] = []
	for p in all_players():
		out.append(p.get_rid())
	return out


## True when a player who falls can be revived (more than one player).
func can_revive() -> bool:
	return players.size() > 1


func _on_peer_disconnected(id: int) -> void:
	for ticket in _upgrade_tickets.keys():
		if int(_upgrade_tickets[ticket].peer) == id:
			_upgrade_tickets.erase(ticket)
	var p := get_player(id)
	players.erase(id)
	_loaded.erase(id)
	if p:
		var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
		if director:
			director.notice.emit("%s LEFT THE GAME" % Net.player_name(id), Color(0.58, 0.55, 0.49))
		p.queue_free()
	player_removed.emit(id)
	if multiplayer.is_server():
		_check_all_loaded()


# --- Starting together ------------------------------------------------------------------

## Called by the game scene once it is set up.
func scene_ready() -> void:
	if not online():
		_begin()
		return
	if multiplayer.is_server():
		_loaded[1] = true
		_check_all_loaded()
		# Somebody stuck loading does not hold the others forever.
		get_tree().create_timer(15.0).timeout.connect(func() -> void:
			if not _began:
				_begin.rpc())
	else:
		# Said again until the game starts: the host may still be loading the
		# scene when the first one arrives (and then it is lost).
		while not _began and is_inside_tree() and online():
			_client_loaded.rpc_id(1)
			await get_tree().create_timer(0.5).timeout


@rpc("any_peer", "call_remote", "reliable")
func _client_loaded() -> void:
	var id := multiplayer.get_remote_sender_id()
	_loaded[id] = true
	if _began:
		# Late (slow computer): the game already started without them.
		_begin.rpc_id(id)
		power.sync_state.rpc_id(id, power.stage, power.collected)
		var box := get_tree().get_first_node_in_group(&"mystery_box") as MysteryBox
		if box:
			box.sync_to(id)
		return
	_check_all_loaded()


func _check_all_loaded() -> void:
	if _began:
		return
	for id in players:
		if not _loaded.has(id):
			return
	_begin.rpc()


## The game is over: no more updates are sent (the copies leave for the
## results at slightly different times).
func stop() -> void:
	is_started = false


@rpc("authority", "call_local", "reliable")
func _begin() -> void:
	if _began:
		return
	_began = true
	is_started = true
	started.emit()


# --- Interacting (F) -------------------------------------------------------------------

## The local player uses thing (an interactable): the host does it.
func interact(thing: Node) -> void:
	if not is_instance_valid(local_player):
		return
	var weapon_context := Vector2i(-1, -1)
	if thing.is_in_group(&"weapon_upgrade_machines"):
		var holder := local_player.aim_pivot as WeaponHolder
		weapon_context = Vector2i(holder.index, holder.inventory_revision)
	if Net.is_host():
		if thing.is_in_group(&"weapon_upgrade_machines"):
			thing.call(&"interact", local_player, weapon_context)
		else:
			thing.call(&"interact", local_player)
		return
	_request_interact.rpc_id(1, get_tree().current_scene.get_path_to(thing), weapon_context)


@rpc("any_peer", "call_remote", "reliable")
func _request_interact(path: NodePath, weapon_context := Vector2i(-1, -1)) -> void:
	var actor := get_player(multiplayer.get_remote_sender_id())
	var thing := get_tree().current_scene.get_node_or_null(path)
	if actor == null or thing == null or not thing.has_method(&"interact"):
		return
	if thing.is_in_group(&"weapon_upgrade_machines"):
		thing.call(&"interact", actor, weapon_context)
	else:
		thing.call(&"interact", actor)


## Runs a method of player on the copy that owns it (give a gun, refill ammo,
## revive, play a sound...).
func to_owner(p: Player, method: StringName, args: Array = []) -> void:
	if not is_instance_valid(p):
		return
	if p.is_local:
		p.callv(method, args)
	else:
		_owner_call.rpc_id(p.peer_id, p.peer_id, method, args)


const OWNER_METHODS := [&"give_weapon", &"refill_weapon", &"refill_all", &"feedback",
	&"revive", &"respawn", &"add_stat"]


@rpc("authority", "call_remote", "reliable")
func _owner_call(id: int, method: StringName, args: Array) -> void:
	var p := get_player(id)
	if p and p.is_local and method in OWNER_METHODS:
		p.callv(method, args)


## The host starts the purchased syringe animation on all copies. Inventory
## and effects remain individual; the owner synchronizes changes reliably.
func give_syringe(p: Player, id: String) -> void:
	if not Net.is_host():
		return
	if online():
		_give_syringe.rpc(p.peer_id, id)
	else:
		_give_syringe(p.peer_id, id)


@rpc("authority", "call_local", "reliable")
func _give_syringe(peer: int, id: String) -> void:
	var p := get_player(peer)
	if p:
		p.inject_syringe(id)


## Host purchases target a carried weapon, not whichever gun is held when a
## delayed reply arrives. A discarded/replaced inventory causes a refund.
func weapon_upgrade_pending(peer: int) -> bool:
	for purchase in _upgrade_tickets.values():
		if int(purchase.peer) == peer:
			return true
	return false


func buy_weapon_upgrade(actor: Player, weapon_context := Vector2i(-1, -1)) -> bool:
	if not Net.is_host() or power.stage != CityPower.Stage.ONLINE or weapon_upgrade_pending(actor.peer_id):
		return false
	var holder := actor.aim_pivot as WeaponHolder
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	if holder == null or director == null:
		return false
	var weapon := weapon_context.x if weapon_context.x >= 0 else holder.index
	var inventory := weapon_context.y if weapon_context.y >= 0 else holder.inventory_revision
	if not holder.has_weapon(weapon) or weapon in holder.upgraded_weapons \
			or inventory != holder.inventory_revision:
		return false
	if not director.spend(AlienUpgrade.PRICE, actor.peer_id):
		to_owner(actor, &"feedback", [&"ui_error"])
		return false
	if actor.is_local:
		if not holder.apply_alien_upgrade(weapon, inventory):
			director.refund(AlienUpgrade.PRICE, actor.peer_id)
			return false
		actor.feedback(&"alien_upgrade")
		return true
	var ticket := _next_upgrade_ticket
	_next_upgrade_ticket += 1
	_upgrade_tickets[ticket] = {"peer": actor.peer_id, "weapon": weapon, "inventory": inventory}
	_offer_weapon_upgrade.rpc_id(actor.peer_id, ticket, weapon, inventory)
	return true


@rpc("authority", "call_remote", "reliable")
func _offer_weapon_upgrade(ticket: int, weapon: int, inventory: int) -> void:
	var holder := local_player.aim_pivot as WeaponHolder if is_instance_valid(local_player) else null
	var applied := holder != null and local_player.is_standing() \
		and local_player.controls_enabled and not local_player.is_injecting() \
		and holder.apply_alien_upgrade(weapon, inventory)
	if local_player:
		local_player.feedback(&"alien_upgrade" if applied else &"ui_error")
	_upgrade_reply.rpc_id(1, ticket, applied, holder.loadout_revision if holder else 0)


@rpc("any_peer", "call_remote", "reliable")
func _upgrade_reply(ticket: int, applied: bool, revision: int) -> void:
	_finish_weapon_upgrade(ticket, multiplayer.get_remote_sender_id(), applied, revision)


func _finish_weapon_upgrade(ticket: int, peer: int, applied: bool, revision: int) -> void:
	if not Net.is_host() or not _upgrade_tickets.has(ticket):
		return
	var purchase: Dictionary = _upgrade_tickets[ticket]
	if int(purchase.peer) != peer:
		return
	_upgrade_tickets.erase(ticket)
	if not applied:
		var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
		if director:
			director.refund(AlienUpgrade.PRICE, peer)
		return
	var actor := get_player(peer)
	if actor:
		var holder := actor.aim_pivot as WeaponHolder
		if holder and holder.inventory_revision == int(purchase.inventory):
			holder.apply_alien_upgrade(int(purchase.weapon), int(purchase.inventory))
			holder.loadout_revision = maxi(holder.loadout_revision, revision)


# --- Damage to players --------------------------------------------------------------------

## A zombie hurts a player (called by the host). Returns false when it surely
## did not land (the owner decides about invulnerability on remote players).
func damage_player(p: Player, amount: float, dir: Vector2, source := &"melee") -> bool:
	if not is_instance_valid(p):
		return false
	if p.is_local:
		return p.take_damage(amount, dir, source)
	_damage.rpc_id(p.peer_id, p.peer_id, amount, dir, source)
	return p.is_standing()


@rpc("authority", "call_remote", "reliable")
func _damage(id: int, amount: float, dir: Vector2, source: StringName) -> void:
	var p := get_player(id)
	if p and p.is_local:
		p.take_damage(amount, dir, source)


## Friendly fire: the local player's bullet hit teammate p. They take the
## (already reduced, Tuning.FRIENDLY_FIRE_MULT) damage on their own copy.
func friendly_fire(p: Player, amount: float, dir: Vector2) -> void:
	if not online() or not is_instance_valid(p) or p.is_local or amount <= 0.0:
		return
	_friendly_hit.rpc_id(p.peer_id, p.peer_id, amount, dir)


@rpc("any_peer", "call_remote", "reliable")
func _friendly_hit(id: int, amount: float, dir: Vector2) -> void:
	var p := get_player(id)
	if p and p.is_local and multiplayer.get_remote_sender_id() != id:
		p.take_damage(amount, dir, &"friendly")


## Shoves a player (tank charge, boss slam).
func push_player(p: Player, v: Vector2) -> void:
	if not is_instance_valid(p):
		return
	if p.is_local:
		p.velocity += v
	else:
		_push.rpc_id(p.peer_id, p.peer_id, v)


@rpc("authority", "call_remote", "reliable")
func _push(id: int, v: Vector2) -> void:
	var p := get_player(id)
	if p and p.is_local:
		p.velocity += v


# --- Zombies -----------------------------------------------------------------------------

## Host: a new zombie (before it enters the tree). Copies appear everywhere.
func register_zombie(z: Zombie) -> void:
	z.net_id = _next_zid
	_next_zid += 1
	z.name = "Z%d" % z.net_id
	zombies[z.net_id] = z
	var id := z.net_id
	z.tree_exited.connect(func() -> void: zombies.erase(id))
	if online():
		_zspawn.rpc(z.net_id, z.kind, z.max_health, z.boss, z.door)


@rpc("authority", "call_remote", "reliable")
func _zspawn(id: int, kind: String, max_health: float, boss: bool, door: Dictionary) -> void:
	var world := WeaponFX.world()
	if world == null or get_zombie(id) or _gone.has(id):
		return
	var z := Zombie.new()
	z.puppet = true
	z.kind = kind
	z.setup(kind, 1.0, 1.0, door, boss)
	z.max_health = max_health
	z.health = max_health
	z.net_id = id
	z.name = "Z%d" % id
	zombies[id] = z
	z.tree_exited.connect(func() -> void: zombies.erase(id))
	world.add_child(z)


func get_zombie(id: int) -> Zombie:
	var z: Variant = zombies.get(id)
	return z if is_instance_valid(z) else null


## The local player's bullet hit a zombie (the host applies it).
func hit_zombie(z: Zombie, amount: float, dir: Vector2, point: Vector2) -> void:
	if not is_instance_valid(z):
		return
	if Net.is_host():
		z.take_hit(amount, dir, point, Net.local_id())
	else:
		_zhit.rpc_id(1, z.net_id, amount, dir, point)


@rpc("any_peer", "call_remote", "reliable")
func _zhit(id: int, amount: float, dir: Vector2, point: Vector2) -> void:
	var z := get_zombie(id)
	if z:
		z.take_hit(amount, dir, point, multiplayer.get_remote_sender_id())


## The local player's rifle-butt strike landed on a zombie (the host applies it).
func melee_zombie(z: Zombie, dir: Vector2) -> void:
	if not is_instance_valid(z):
		return
	if Net.is_host():
		z.melee_hit(dir, Net.local_id())
	else:
		_zmelee.rpc_id(1, z.net_id, dir)


@rpc("any_peer", "call_remote", "reliable")
func _zmelee(id: int, dir: Vector2) -> void:
	var z := get_zombie(id)
	if z:
		z.melee_hit(dir, multiplayer.get_remote_sender_id())


## The local player slid into a zombie: it is shoved aside (the host applies it).
func shove_zombie(z: Zombie, dir: Vector2, force: float, stun: float) -> void:
	if not is_instance_valid(z):
		return
	if Net.is_host():
		z.shove(dir, force, stun)
	else:
		_zshove.rpc_id(1, z.net_id, dir, force, stun)


@rpc("any_peer", "call_remote", "reliable")
func _zshove(id: int, dir: Vector2, force: float, stun: float) -> void:
	var z := get_zombie(id)
	if z:
		z.shove(dir.normalized(), minf(force, Tuning.SLIDE_SHOVE_FORCE), minf(stun, Tuning.SLIDE_SHOVE_STUN))


## Host: what a hit looks like, on the other copies.
func zombie_hit_fx(z: Zombie, amount: float, dir: Vector2, point: Vector2) -> void:
	if online():
		_zhit_fx.rpc(z.net_id, amount, dir, point, z.health)


@rpc("authority", "call_remote", "unreliable_ordered")
func _zhit_fx(id: int, amount: float, dir: Vector2, point: Vector2, health: float) -> void:
	var z := get_zombie(id)
	if z:
		z.health = health
		z.hit_visuals(amount, dir, point)


## Host: a zombie died (the copies fall too).
func zombie_died(z: Zombie, dir: Vector2, amount: float) -> void:
	if online():
		_zdie.rpc(z.net_id, dir, amount)


@rpc("authority", "call_remote", "reliable")
func _zdie(id: int, dir: Vector2, amount: float) -> void:
	_gone[id] = true
	var z := get_zombie(id)
	if z:
		z.puppet_die(dir, amount)


## Host: a zombie effect (slam, landing, stun...) on the other copies.
func zombie_fx(z: Zombie, kind: StringName) -> void:
	if online():
		_zfx.rpc(z.net_id, kind)


@rpc("authority", "call_remote", "reliable")
func _zfx(id: int, kind: StringName) -> void:
	var z := get_zombie(id)
	if z:
		z.play_effect(kind)


## Host: a spitter spits (the glob flies on every copy; each player checks
## whether it lands on them).
func spit(from: Vector2, to: Vector2) -> void:
	ZombieSpit.launch(from, to)
	if online():
		_spit.rpc(from, to)


@rpc("authority", "call_remote", "reliable")
func _spit(from: Vector2, to: Vector2) -> void:
	ZombieSpit.launch(from, to)


func _physics_process(delta: float) -> void:
	if not (online() and multiplayer.is_server() and is_started):
		return
	_snap_t -= delta
	if _snap_t > 0.0:
		return
	_snap_t = 1.0 / ZOMBIE_RATE
	var data := PackedFloat32Array()
	for z in zombies.values():
		if is_instance_valid(z) and z.state != Zombie.State.DEAD:
			data.append_array(z.snapshot())
	_zsnap.rpc(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _zsnap(data: PackedFloat32Array) -> void:
	for i in range(0, data.size() - ZSTRIDE + 1, ZSTRIDE):
		var id := int(data[i])
		var z := get_zombie(id)
		if z:
			z.apply_snapshot(data, i)
		elif not _asked.has(id) and not _gone.has(id):
			# A zombie this copy never heard of (its message was missed): ask.
			_asked[id] = true
			_zrequest.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func _zrequest(id: int) -> void:
	var z := get_zombie(id)
	if z and z.state != Zombie.State.DEAD:
		_zspawn.rpc_id(multiplayer.get_remote_sender_id(), z.net_id, z.kind, z.max_health, z.boss, z.door)


# --- Sound for things far away -------------------------------------------------------

## Volume of a sound at pos for the local player (quieter far away), or NAN
## when it is too far to hear.
func volume_at(pos: Vector2, volume_db: float) -> float:
	if not is_instance_valid(local_player):
		return volume_db
	var d := local_player.global_position.distance_to(pos)
	if d > 1500.0:
		return NAN
	return volume_db - clampf((d - 200.0) / 60.0, 0.0, 22.0)
