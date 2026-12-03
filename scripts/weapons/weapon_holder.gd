class_name WeaponHolder
extends Node2D
## Weapon handling, attached to the player's AimPivot (which rotates toward
## the cursor and mirrors when aiming left).
##
## The gun images have no animation, so everything is procedural:
## - recoil: the gun kicks back and rotates up, then springs back;
## - run bob and idle breathing sway;
## - swap: the new gun comes up from the holster, below and behind;
## - reload: choreographed per type (RELOAD_MOVES), in step with its sounds
##   (Sfx.RELOADS): the gun tilted or raised, the support hand reaching for
##   each magazine, cartridge or shell, a jolt when one seats and when the
##   action is worked, empty magazines dropped on the street.
## Effects (flash, light, tracers, casings, explosions) live in WeaponFX.
##
## Inventory (Zombies mode): the game starts with the Arsenal STARTER pistol;
## wall weapons and the Mystery Box add guns (give_weapon()), up to
## Arsenal.MAX_CARRIED, after that the gun in the hands is replaced. Every gun
## has a magazine and a reserve (Arsenal.reserve_for()); reloading takes from
## the reserve, and an empty reserve means no more shots until the ammo is
## bought again or a MAX AMMO is picked up (refill(), refill_all()).
##
## Controls: LMB shoot, R reload, mouse wheel or Q / E switch between the
## weapons carried. V (pad B) swings the rifle butt (_melee()): a short
## wind-up, then the stock swings forward over the top (pistols whip down);
## it hits the zombies right in front, knocks them back and hurts them
## (Zombie.melee_hit()).
##
## Multiplayer: only the owner's copy shoots. Bullets are traced here and the
## zombie hits sent to the host (NetGame.hit_zombie()); the other copies get
## the shot (_net_fire, _net_explosive) and play it: flash, sound, tracers.
## Puppets show the gun the owner holds (net_update()).

signal weapon_changed(data: Dictionary)
signal ammo_changed(ammo: int, magazine: int, reserve: int)
signal reload_changed(reloading: bool)

const AlienUpgrade := preload("res://scripts/weapons/alien_upgrade.gd")

## Rifle-butt strike (melee key): reach from the player's feet to the
## zombie's (plus the zombie's size), cosine of the half-angle of the cone in
## front of the aim (70°), most zombies hit by one swing, seconds between
## swings, swing length.
const MELEE_RANGE := 44.0
const MELEE_CONE_COS := 0.34
const MELEE_MAX_TARGETS := 3
const MELEE_COOLDOWN := 0.5
const MELEE_TIME := 0.4
## Swing phases (fractions of MELEE_TIME): wind-up ends, the blow lands (hits
## are checked then), the swing ends, the gun is held out until.
const MELEE_WINDUP := 0.15
const MELEE_HIT_AT := 0.26
const MELEE_SWING_END := 0.3
const MELEE_HOLD := 0.45
## Reload choreography per type, over the reload time (fractions):
##   tilt   the pose held during it: rotation (+ down), offset (px, + down)
##   hold   when the gun is in that pose (it eases in before and out after)
##   reach  when the support hand goes for a magazine, a cartridge, a shell
##   jolts  [when, kick back (px), rotation (+ up)]: seating, racking
##   drop   when the empty magazine falls out ("mag"/"box"), or two shells
##          are thrown out of the sawed-off ("shells"); -1: nothing
const RELOAD_MOVES := {
	"pistol": {"tilt": [0.55, -2.0, 3.0], "hold": [0.12, 0.78], "reach": [0.04, 0.4, 0.6],
		"jolts": [[0.62, 1.5, 0.1], [0.87, 3.0, -0.25]], "drop": 0.05, "what": "mag"},
	"smg": {"tilt": [0.5, -2.0, 3.0], "hold": [0.12, 0.75], "reach": [0.04, 0.38, 0.56],
		"jolts": [[0.6, 1.5, 0.1], [0.81, 3.2, -0.3]], "drop": 0.05, "what": "mag"},
	"rifle": {"tilt": [0.6, -3.0, 3.0], "hold": [0.12, 0.76], "reach": [0.04, 0.4, 0.56],
		"jolts": [[0.63, 2.0, 0.12], [0.83, 3.5, -0.3]], "drop": 0.05, "what": "mag"},
	"sniper": {"tilt": [0.4, -2.0, 2.0], "hold": [0.1, 0.8], "reach": [0.02, 0.22, 0.45, 0.6, 0.84],
		"jolts": [[0.66, 2.0, 0.1], [0.85, 2.5, -0.2]], "drop": 0.2, "what": "mag"},
	"lmg": {"tilt": [-0.35, -3.0, -2.0], "hold": [0.1, 0.85], "reach": [0.12, 0.3, 0.45, 0.6, 0.68],
		"jolts": [[0.82, 2.5, 0.2], [0.93, 3.5, -0.3]], "drop": 0.3, "what": "box"},
	"revolver": {"tilt": [-0.7, -3.0, -2.0], "hold": [0.1, 0.84], "reach": [0.3, 0.4, 0.5, 0.6],
		"jolts": [[0.7, 0.5, 0.15], [0.88, 1.0, 0.45]], "drop": -1.0, "what": ""},
	"shotgun": {"tilt": [0.18, -1.0, 4.0], "hold": [0.04, 0.8], "reach": [0.06, 0.28, 0.5, 0.71],
		"jolts": [[0.86, 3.0, -0.2], [0.93, 2.5, 0.15]], "drop": -1.0, "what": ""},
	"sawed_off": {"tilt": [0.95, -2.0, 4.0], "hold": [0.08, 0.84], "reach": [0.47, 0.64],
		"jolts": [[0.08, 1.0, 0.2], [0.87, 2.0, -0.5]], "drop": 0.1, "what": "shells"},
	"rocket": {"tilt": [-0.3, -4.0, -1.0], "hold": [0.1, 0.85], "reach": [0.32, 0.52],
		"jolts": [[0.86, 3.0, 0.2]], "drop": -1.0, "what": ""},
	"grenade": {"tilt": [0.6, -2.0, 3.0], "hold": [0.08, 0.88], "reach": [0.3, 0.52],
		"jolts": [[0.4, 0.5, 0.15], [0.62, 0.5, 0.15], [0.89, 2.0, -0.4]], "drop": -1.0, "what": ""},
}
## After a strike, the gun cannot fire for this long.
const MELEE_SHOT_DELAY := 0.3
## Forward step of the player on the blow (px/s).
const MELEE_LUNGE := 120.0

## Extra multiplier on top of each gun's own scale (see WeaponCatalog "length").
@export var gun_scale: float = 1.0
## Distance from the shoulder to the hand, in world px.
@export var hold_distance: float = 5.0
@export var swap_time: float = 0.26
## Hand pixel size relative to the character pixels (1 = same density).
@export var hand_size: float = 0.8

var data: Dictionary
var index := 0
## Weapons the player carries (catalog indices).
var slots: Array[int] = []
var slot := 0
var reloading := false
## Belongs to each carried gun, including the holstered one.
var upgraded_weapons: Array[int] = []
var loadout_revision := 0
var inventory_revision := 1

var _ammo := {}            # weapon index -> rounds in the magazine
var _reserve := {}         # weapon index -> spare rounds
var _cooldown := 0.0
var _reload_left := 0.0
var _reload_time := 1.0
var _kick := 0.0
var _kick_rot := 0.0
var _swap := 1.0
## How far into the reload the last frame was (fires the jolts and drops once).
var _reload_prev := 0.0
var _t := 0.0
var _bob := 0.0
var _semi_buffer := 0.0
var _pending_shell := -1.0
var _shots_fired := 0
var _melee_cd := 0.0
var _melee_buffer := 0.0
var _melee_t := 1.0        # rifle-butt swing progress (1 = done)
var _melee_off := Vector2.ZERO
var _melee_rot := 0.0
var _hand_main: Sprite2D
var _hand_support: Sprite2D
var _support_base := Vector2.ZERO   # support hand position (gun image px from the grip)

@onready var player: Player = get_parent() as Player
@onready var gun: Sprite2D = $Gun
@onready var muzzle: Marker2D = $Muzzle


func _ready() -> void:
	gun.centered = false
	# Guns are drawn smaller than their art: mipmapped filtering keeps the
	# outlines clean and avoids shimmering while the gun rotates.
	gun.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Hands drawn at the character pixel density (the drawing has no arms).
	var hand_tex := _make_hand_texture()
	_hand_support = _make_hand(hand_tex)
	_hand_main = _make_hand(hand_tex)
	slots.clear()
	slots.append(Arsenal.STARTER)
	slot = 0
	equip(slots[slot])


func _unhandled_input(event: InputEvent) -> void:
	if not player.is_local or player.is_dead() or player.is_injecting() or not player.controls_enabled:
		return
	if event.is_action_pressed(&"next_weapon"):
		switch_slot(1)
	elif event.is_action_pressed(&"previous_weapon"):
		switch_slot(-1)
	elif event.is_action_pressed(&"reload"):
		reload()


func _process(delta: float) -> void:
	_t += delta
	if player.is_dead():
		return
	if not player.is_local:
		if reloading:
			_reload_left = maxf(_reload_left - delta, 0.0)
		_update_pending_shell(delta)
		_animate(delta)
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	_semi_buffer = maxf(_semi_buffer - delta, 0.0)
	if player.is_injecting():
		_semi_buffer = 0.0
		_animate(delta)
		return
	var trigger := player.controls_enabled and Input.is_action_just_pressed(&"shoot")
	if trigger:
		_semi_buffer = 0.15
	_update_reload(delta)
	_update_pending_shell(delta)

	_melee_cd = maxf(_melee_cd - delta, 0.0)
	_melee_buffer = maxf(_melee_buffer - delta, 0.0)
	if player.controls_enabled and Input.is_action_just_pressed(&"melee"):
		_melee_buffer = 0.15
	# Melee key (V / pad B): a rifle-butt strike at any time; it cuts a
	# reload short (the magazine stays as it was) and holds the next shot a moment.
	if _melee_buffer > 0.0 and _melee_cd <= 0.0 and _swap > 0.7:
		_melee_buffer = 0.0
		_cancel_reload()
		_melee()
		_cooldown = maxf(_cooldown, MELEE_SHOT_DELAY)
		_animate(delta)
		return

	var wants: bool = (player.controls_enabled and Input.is_action_pressed(&"shoot")) if data.auto else _semi_buffer > 0.0
	if wants and _cooldown <= 0.0 and not reloading and _swap > 0.7:
		if _ammo[index] > 0:
			_semi_buffer = 0.0
			_fire()
		elif trigger or data.auto:
			if trigger:
				Sfx.play(&"empty")
				_semi_buffer = 0.0
			reload()
	_animate(delta)


# --- Inventory ------------------------------------------------------------------------

## Back to only the starting pistol, full (respawning in multiplayer).
func reset_loadout() -> void:
	_cancel_reload()
	_melee_t = 1.0
	upgraded_weapons.clear()
	inventory_revision += 1
	_ammo.clear()
	_reserve.clear()
	slots.clear()
	slots.append(Arsenal.STARTER)
	slot = 0
	equip(slots[slot])


## Puppet: the gun the owner holds, whether it is reloading, and what it carries.
func net_update(weapon: int, is_reloading: bool, carried: PackedInt32Array,
		upgrades := PackedInt32Array(), revision := -1, inventory := 1) -> void:
	if revision >= 0 and revision < loadout_revision:
		return
	if revision >= 0:
		loadout_revision = revision
	inventory_revision = inventory
	slots.clear()
	for i in carried:
		slots.append(i)
	var before := is_alien_upgraded()
	upgraded_weapons.clear()
	for i in upgrades:
		if i in slots and i not in upgraded_weapons:
			upgraded_weapons.append(i)
	if weapon != index or data.is_empty():
		equip(weapon)
	elif before != is_alien_upgraded():
		_refresh_upgrade()
		if is_alien_upgraded():
			_infest_fx()
	if is_reloading and not reloading:
		reloading = true
		_reload_time = float(data.reload)
		_reload_left = _reload_time
		_reload_prev = 0.0
	elif not is_reloading:
		reloading = false

## Next / previous weapon in the loadout.
func switch_slot(step: int) -> void:
	if slots.size() < 2:
		return
	slot = posmod(slot + step, slots.size())
	equip(slots[slot])


## Adds a weapon with full ammo and takes it in hand. With the hands full,
## the gun in the hands is dropped for it. Already carried: refills it.
func give_weapon(i: int) -> void:
	# Its own shot sound is made now, if it is not yet.
	Sfx.prepare_weapon(i)
	if has_weapon(i):
		refill(i)
		slot = slots.find(i)
		equip(i)
		return
	if slots.size() < Arsenal.MAX_CARRIED:
		slots.append(i)
		slot = slots.size() - 1
	else:
		upgraded_weapons.erase(slots[slot])
		_ammo.erase(slots[slot])
		_reserve.erase(slots[slot])
		slots[slot] = i
	_ammo.erase(i)
	_reserve.erase(i)
	inventory_revision += 1
	equip(i)


func has_weapon(i: int) -> bool:
	return i in slots


## Full magazine and reserve for a carried weapon.
func refill(i: int) -> void:
	if not has_weapon(i):
		return
	_ammo[i] = int(WeaponCatalog.get_weapon(i).mag)
	_reserve[i] = Arsenal.reserve_for(i)
	if i == index:
		_cancel_reload()
		ammo_changed.emit(_ammo[index], data.mag, _reserve[index])


## MAX AMMO: every carried weapon full.
func refill_all() -> void:
	for i in slots:
		refill(i)


## True when a carried weapon has no ammo missing.
func ammo_full(i: int) -> bool:
	return has_weapon(i) and int(_ammo.get(i, 0)) >= int(WeaponCatalog.get_weapon(i).mag) \
		and int(_reserve.get(i, 0)) >= Arsenal.reserve_for(i)


func equip(i: int) -> void:
	_cancel_reload()
	index = posmod(i, WeaponCatalog.count())
	data = WeaponCatalog.get_weapon(index).duplicate()
	if not _ammo.has(index):
		_ammo[index] = data.mag
		_reserve[index] = Arsenal.reserve_for(index)
	gun.texture = data.texture
	# Close to its native size the gun stays crisp like the rest of the pixel art;
	# long guns are drawn much smaller than their art, so they need mipmaps
	# (otherwise they shimmer while rotating).
	if data.scale * gun_scale >= 0.8:
		gun.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	else:
		gun.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	gun.offset = -data.grip
	# One-handed guns: both hands on the grip. Long guns: support hand under the
	# front part of the gun.
	if data.type in ["pistol", "revolver"]:
		_support_base = Vector2(2.5, 3.8)
	else:
		_support_base = Vector2((data.muzzle.x - data.grip.x) * 0.42, 1.6)
	_swap = 0.0
	_cooldown = 0.0
	_pending_shell = -1.0
	if player.is_local:
		loadout_revision += 1
	_refresh_upgrade(false)
	weapon_changed.emit(data)
	ammo_changed.emit(_ammo[index], data.mag, _reserve[index])


func is_alien_upgraded() -> bool:
	return index in upgraded_weapons


## Inventory revision rejects a purchase overtaken by replacing a gun.
## Merely switching slots does not invalidate the purchase or its upgrade.
func apply_alien_upgrade(weapon: int, expected_inventory := -1) -> bool:
	if not has_weapon(weapon) or weapon in upgraded_weapons \
			or (expected_inventory >= 0 and expected_inventory != inventory_revision):
		return false
	upgraded_weapons.append(weapon)
	if player.is_local:
		loadout_revision += 1
		# The upgraded gun comes back full: magazine and reserve.
		refill(weapon)
	if weapon == index:
		_pending_shell = -1.0
		_refresh_upgrade()
		_infest_fx()
	return true


## The gun in hand turns: a burst of spores, goo and a purple flash.
func _infest_fx() -> void:
	if not is_inside_tree():
		return
	var at := gun.global_position
	WeaponFX.sparks(at, Vector2.ZERO, 14, 120.0, 0.45, AlienUpgrade.COLOR)
	WeaponFX.debris(at, AlienUpgrade.COLOR.darkened(0.4), 8, 0.9)
	WeaponFX.flash_light(at, 1.8, 1.4, AlienUpgrade.COLOR, 0.5)
	_swap = 0.35


func _refresh_upgrade(notify := true) -> void:
	data = WeaponCatalog.get_weapon(index).duplicate()
	if is_alien_upgraded():
		data.damage = float(data.damage) * AlienUpgrade.DAMAGE_MULT
		data.texture = AlienUpgrade.texture(index)
		data.name = "INFESTED " + String(data.name)
		data["alien"] = true
	gun.texture = data.texture
	gun.material = AlienUpgrade.material() if is_alien_upgraded() else null
	if notify:
		weapon_changed.emit(data)


## Rounds left in the current magazine.
func current_ammo() -> int:
	return int(_ammo.get(index, 0))


## Spare rounds of the gun in the hands.
func current_reserve() -> int:
	return int(_reserve.get(index, 0))


func reload() -> void:
	if player.is_injecting() or reloading or _ammo[index] >= data.mag or int(_reserve.get(index, 0)) <= 0:
		return
	reloading = true
	_reload_time = data.reload * player.perk_param("quick_hands", "reload_mult", 1.0)
	_reload_left = _reload_time
	_reload_prev = 0.0
	reload_changed.emit(true)
	Sfx.reload(String(data.type), _reload_time, index)


func _cancel_reload() -> void:
	if reloading:
		reloading = false
		if player.is_local:
			Sfx.cancel_reload()
			Cursor.set_reload_progress(-1.0)
		reload_changed.emit(false)


func _update_reload(delta: float) -> void:
	if not reloading:
		return
	_reload_left -= delta
	Cursor.set_reload_progress(1.0 - _reload_left / _reload_time)
	if _reload_left <= 0.0:
		reloading = false
		var take := mini(int(data.mag) - int(_ammo[index]), int(_reserve[index]))
		_ammo[index] += take
		_reserve[index] -= take
		Cursor.set_reload_progress(-1.0)
		_kick = 2.5      # magazine "clack"
		reload_changed.emit(false)
		ammo_changed.emit(_ammo[index], data.mag, _reserve[index])


# --- Firing ------------------------------------------------------------------------------

func _fire() -> void:
	if player.is_injecting():
		return
	_ammo[index] -= 1
	_cooldown = 1.0 / (data.rate * player.perk_param("double_dose", "fire_rate_mult", 1.0))
	var from := muzzle.global_position
	var to_mouse := get_global_mouse_position() - from
	# Bullets go where the aim line points (unless the cursor is on the gun).
	var base := to_mouse.normalized() if to_mouse.length() > 40.0 else Vector2.from_angle(global_rotation)
	var exclude := _exclude()
	var tracer_width: float = data.tracer
	var glow := AlienUpgrade.COLOR if is_alien_upgraded() else WeaponFX.TRACER_GLOW
	# Where every bullet ended, for the other copies.
	var ends := PackedVector2Array()
	var walls := PackedByteArray()
	var normals := PackedVector2Array()

	match String(data.fire):
		"hitscan":
			for i in int(data.pellets):
				var dir := base.rotated(deg_to_rad(randf_range(-0.5, 0.5) * data.spread))
				var reach: float = data.range * (randf_range(0.8, 1.0) if data.pellets > 1 else 1.0)
				var damage := float(data.damage) * player.perk_param("double_dose", "damage_mult", 1.0)
				var end := _hitscan(from, dir, reach, damage, tracer_width, glow, exclude)
				_friendly_fire(from, end[0], damage, dir)
				ends.append(end[0])
				walls.append(1 if end[1] else 0)
				normals.append(end[2])
		"rocket":
			WeaponFX.rocket(from, base, data.range, exclude, float(data.damage), Net.local_id(), is_alien_upgraded())
			if NetGame.online():
				_net_explosive.rpc(&"rocket", from, base, float(data.damage), float(data.range), is_alien_upgraded())
		"grenade":
			var target := from + to_mouse.limit_length(data.range)
			WeaponFX.grenade(from, target, exclude, float(data.damage), Net.local_id(), is_alien_upgraded())
			if NetGame.online():
				_net_explosive.rpc(&"grenade", from, target, float(data.damage), float(data.range), is_alien_upgraded())
	if NetGame.online():
		_net_fire.rpc(index, from, base.angle(), ends, walls, normals, is_alien_upgraded())

	var big: bool = data.type in ["shotgun", "sawed_off", "sniper", "rocket", "revolver"]
	var flash_size := gun_scale * clampf(data.scale * 1.4, 0.7, 1.1)
	if is_alien_upgraded():
		WeaponFX.laser_muzzle(from, base.angle(), big)
	else:
		WeaponFX.muzzle_flash(from, base.angle(), flash_size, big, muzzle)
	Sfx.shot(String(data.type), 0.0, is_alien_upgraded(), index)
	# Recoil: gun kicks back/up; heavy guns also push the player.
	_kick = minf(_kick + data.kick, data.kick * 1.8)
	_kick_rot = minf(_kick_rot + data.kick_rot * randf_range(0.8, 1.2), data.kick_rot * 2.0)
	if data.push > 0.0:
		player.apply_recoil(-base * data.push)
	get_tree().call_group(&"player_camera", &"add_trauma", data.shake)
	# Camera jolts against the shot; heavy guns also punch the zoom.
	get_tree().call_group(&"player_camera", &"add_kick", -base * data.kick * 0.55)
	if big:
		get_tree().call_group(&"player_camera", &"add_zoom_punch", data.shake * 0.12)
	if data.type == "sniper":
		WeaponFX.screen_punch(0.2)
	# Gun smoke: every heavy shot, every few shots on automatic guns.
	_shots_fired += 1
	if not is_alien_upgraded() and (big or _shots_fired % 4 == 0):
		WeaponFX.muzzle_smoke(from, base, 4 if big else 2)
	Cursor.pulse()
	# Casings: shells come out on the pump, a moment later.
	if not is_alien_upgraded() and data.casing == "brass":
		WeaponFX.casing(_port_position(), _eject_direction())
	elif not is_alien_upgraded() and data.casing == "shell":
		_pending_shell = 0.28 if data.type == "shotgun" else -1.0
		if data.type == "sawed_off" and _ammo[index] == 0:
			for k in 2:
				WeaponFX.casing(_port_position(), _eject_direction(), true)
	ammo_changed.emit(_ammo[index], data.mag, _reserve[index])
	if _ammo[index] == 0:
		get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
			if _ammo.get(index, 1) == 0:
				reload())


# --- Rifle butt ----------------------------------------------------------------------------

## Starts a rifle-butt swing: a short wind-up, then the blow (_melee_strike(),
## at MELEE_HIT_AT of the swing), here and on the other copies.
func _melee() -> void:
	_melee_cd = MELEE_COOLDOWN
	_melee_t = 0.0
	if NetGame.online():
		_net_melee.rpc()


## A teammate's rifle-butt swing, played on this copy.
@rpc("authority", "call_remote", "reliable")
func _net_melee() -> void:
	_melee_t = 0.0


## The blow lands (every copy): whoosh and swing trail; on the owner's copy
## it also hits the zombies right in front (the nearest few in a cone around
## the aim, not through walls), each knocked back and hurt (on the host:
## NetGame.melee_zombie()), and the player steps into it.
func _melee_strike() -> void:
	var aim := Vector2.from_angle(global_rotation)
	var origin := player.global_position
	var chest := origin + Vector2(0, -14)
	# The stock swings over the top of the gun: the trail goes the same way
	# (this pivot is mirrored, scale.y = -1, when aiming left).
	WeaponFX.melee_swing(chest, aim, -1.0 if scale.y >= 0.0 else 1.0)
	if player.is_local:
		Sfx.play(&"melee_swing")
	else:
		Sfx.play_at(&"melee_swing", origin, -3.0)
	if not player.is_local:
		return

	aim = player.aim_direction if player.aim_direction != Vector2.ZERO else aim
	var targets: Array = []
	for node in get_tree().get_nodes_in_group(&"zombies"):
		var z := node as Zombie
		if z == null or z.state == Zombie.State.DEAD:
			continue
		var to_z := z.global_position - origin
		var dist := to_z.length()
		var reach := MELEE_RANGE + 9.0 * float(z.stats.get("scale", 1.75))
		if dist > reach:
			continue
		# Very close zombies are hit whatever the aim; the others must be in front.
		if dist > 18.0 and to_z.dot(aim) / dist < MELEE_CONE_COS:
			continue
		var wall := WeaponFX.cast(origin + Vector2(0, -6), z.global_position + Vector2(0, -6), _exclude(), false)
		if not wall.is_empty():
			continue
		targets.append([dist, z])
	targets.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var landed := false
	for k in mini(targets.size(), MELEE_MAX_TARGETS):
		var z: Zombie = targets[k][1]
		var dir := (z.global_position - origin).normalized()
		if dir == Vector2.ZERO:
			dir = aim
		if NetGame.instance:
			Cursor.hit_marker(false)
			NetGame.instance.melee_zombie(z, dir)
		else:
			z.melee_hit(dir)
		landed = true

	player.apply_recoil(aim * MELEE_LUNGE)
	get_tree().call_group(&"player_camera", &"add_kick", aim * 3.0)
	if landed:
		var contact: Vector2 = (targets[0][1] as Zombie).global_position + Vector2(0, -16)
		_melee_impact(contact.lerp(chest, 0.35), aim)
		get_tree().call_group(&"player_camera", &"add_trauma", 0.28)
		get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.04)
		if NetGame.online():
			_net_melee_impact.rpc(contact.lerp(chest, 0.35), aim)


## The stock connects: a heavy thud and a burst of sparks and dust.
func _melee_impact(pos: Vector2, dir: Vector2) -> void:
	if player.is_local:
		Sfx.play(&"melee_hit")
	else:
		Sfx.play_at(&"melee_hit", pos)
	WeaponFX.sparks(pos, dir, 7, 170.0, 0.16, Color(1.0, 0.95, 0.8))
	WeaponFX.dust(pos, dir, 3, 0.35)


@rpc("authority", "call_remote", "reliable")
func _net_melee_impact(pos: Vector2, dir: Vector2) -> void:
	_melee_impact(pos, dir)


## Pose of the gun during the swing (offset, rotation), from its progress.
## Long guns: lean back with the muzzle up, then the stock swings forward over
## the top (the muzzle goes down and back), held out a moment, eased back.
## Pistols and revolvers: raised, then whipped down and forward.
func _update_melee_pose() -> void:
	var t := _melee_t
	var pistol: bool = data.type in ["pistol", "revolver"]
	var back_rot := -0.6 if not pistol else -1.0
	var hit_rot := 2.6 if not pistol else 0.95
	var back := Vector2(-4.0, -2.0)
	var out := Vector2(13.0, -1.0) if not pistol else Vector2(11.0, 3.0)
	if t >= 1.0:
		_melee_off = Vector2.ZERO
		_melee_rot = 0.0
	elif t < MELEE_WINDUP:
		var k := ease(t / MELEE_WINDUP, 0.5)          # ease out
		_melee_off = back * k
		_melee_rot = back_rot * k
	elif t < MELEE_SWING_END:
		var k := (t - MELEE_WINDUP) / (MELEE_SWING_END - MELEE_WINDUP)
		k = 1.0 - pow(1.0 - k, 3.0)                    # fast, then braking
		_melee_off = back.lerp(out, k)
		_melee_rot = lerpf(back_rot, hit_rot, k)
	elif t < MELEE_HOLD:
		# Held out after the blow, with a little shudder from the impact.
		var k := (t - MELEE_SWING_END) / (MELEE_HOLD - MELEE_SWING_END)
		_melee_off = out + Vector2(sin(k * 40.0) * 0.8 * (1.0 - k), 0.0)
		_melee_rot = hit_rot + 0.08 * (1.0 - k)
	else:
		var k := smoothstep(MELEE_HOLD, 1.0, t)
		_melee_off = out.lerp(Vector2.ZERO, k)
		_melee_rot = lerpf(hit_rot, 0.0, k)


## Bodies bullets go through: every player (teammates do not block shots).
func _exclude() -> Array[RID]:
	if NetGame.instance:
		return NetGame.instance.player_rids()
	var out: Array[RID] = [player.get_rid()]
	return out


## One bullet: hurts the zombies on its way (up to the gun's pierce count,
## losing some damage through each) and stops at the first wall.
## Returns [end point, hit a wall, wall normal].
func _hitscan(from: Vector2, dir: Vector2, reach: float, damage: float,
		width: float, glow: Color, exclude: Array[RID]) -> Array:
	# Accuracy counts bullets (each shotgun pellet is one).
	if not Game.stats.is_empty():
		Game.stats.shots_fired += 1
	var end := from + dir * reach
	var ignore: Array[RID] = exclude.duplicate()
	var pierced := 0
	while true:
		var hit := WeaponFX.cast(from, end, ignore)
		if hit.is_empty():
			_draw_tracer(from, end, width, false, Vector2.ZERO, glow)
			return [end, false, Vector2.ZERO]
		if not hit.has("zombie"):
			_draw_tracer(from, hit.position, width, true, hit.normal, glow)
			return [hit.position, true, hit.normal]
		if pierced == 0 and not Game.stats.is_empty():
			Game.stats.shots_hit += 1
		# The hitmarker on the crosshair (red: this hit kills).
		var target := hit.zombie as Zombie
		if player.is_local and target and target.state != Zombie.State.DEAD:
			Cursor.hit_marker(target.health - damage <= 0.0)
		if NetGame.instance:
			NetGame.instance.hit_zombie(hit.zombie, damage, dir, hit.position)
		else:
			hit.zombie.take_hit(damage, dir, hit.position)
		ignore.append(hit.rid)
		pierced += 1
		damage *= 0.7
		if pierced >= int(data.pierce):
			_draw_tracer(from, hit.position, width, false, Vector2.ZERO, glow)
			return [hit.position, false, Vector2.ZERO]
	return [end, false, Vector2.ZERO]


## Friendly fire (multiplayer): the first teammate on their feet the bullet
## passes through (within Tuning.FRIENDLY_FIRE_HIT_RADIUS of their body, before
## the wall it stopped at) takes Tuning.FRIENDLY_FIRE_MULT of its damage.
func _friendly_fire(from: Vector2, to: Vector2, damage: float, dir: Vector2) -> void:
	if not NetGame.online() or NetGame.instance == null or Tuning.FRIENDLY_FIRE_MULT <= 0.0:
		return
	var best: Player = null
	var best_d := INF
	for p in NetGame.instance.standing_players():
		if p == player:
			continue
		var body := p.global_position + Vector2(0, -18)
		var q := Geometry2D.get_closest_point_to_segment(body, from, to)
		if q.distance_to(body) > Tuning.FRIENDLY_FIRE_HIT_RADIUS:
			continue
		var d := from.distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = p
	if best:
		NetGame.instance.friendly_fire(best, damage * Tuning.FRIENDLY_FIRE_MULT, dir)


func _draw_tracer(from: Vector2, to: Vector2, width: float, wall: bool, normal: Vector2, glow: Color) -> void:
	if is_alien_upgraded():
		WeaponFX.laser(from, to, width, wall, normal)
	else:
		WeaponFX.tracer(from, to, width, wall, normal, glow)


## A teammate's shot, played on this copy: flash, sound (quieter far away),
## tracers, casings, recoil of the gun.
@rpc("authority", "call_remote", "unreliable_ordered")
func _net_fire(weapon: int, from: Vector2, angle: float, ends: PackedVector2Array,
		walls: PackedByteArray, normals: PackedVector2Array, alien := false) -> void:
	# A delayed shot must not re-equip a discarded gun or resurrect its upgrade.
	var shot := WeaponCatalog.get_weapon(weapon)
	var big: bool = shot.type in ["shotgun", "sawed_off", "sniper", "rocket", "revolver"]
	var flash_size := gun_scale * clampf(shot.scale * 1.4, 0.7, 1.1)
	if alien:
		WeaponFX.laser_muzzle(from, angle, big)
	else:
		WeaponFX.muzzle_flash(from, angle, flash_size, big, muzzle if weapon == index else null)
	Sfx.shot(String(shot.type), -2.0, alien, weapon, from)
	for k in ends.size():
		var wall := k < walls.size() and walls[k] == 1
		var normal := normals[k] if k < normals.size() else Vector2.ZERO
		if alien:
			WeaponFX.laser(from, ends[k], shot.tracer, wall, normal)
		else:
			WeaponFX.tracer(from, ends[k], shot.tracer, wall, normal, WeaponFX.TRACER_GLOW)
	_kick = minf(_kick + data.kick, data.kick * 1.8)
	_kick_rot = minf(_kick_rot + data.kick_rot, data.kick_rot * 2.0)
	if not alien and shot.casing == "brass":
		WeaponFX.casing(_port_position(), _eject_direction())
	elif not alien and shot.casing == "shell" and shot.type == "shotgun":
		_pending_shell = 0.28


## A teammate's rocket or grenade: it flies on this copy too (only the host's
## copy hurts the zombies).
@rpc("authority", "call_remote", "reliable")
func _net_explosive(kind: StringName, from: Vector2, v: Vector2, damage: float, reach: float, alien := false) -> void:
	if kind == &"rocket":
		WeaponFX.rocket(from, v, reach, _exclude(), damage, player.peer_id, alien)
	else:
		WeaponFX.grenade(from, v, _exclude(), damage, player.peer_id, alien)


func _update_pending_shell(delta: float) -> void:
	if _pending_shell < 0.0:
		return
	_pending_shell -= delta
	if _pending_shell <= 0.0:
		_pending_shell = -1.0
		_kick_rot += 0.12      # pump action jolt
		WeaponFX.casing(_port_position(), _eject_direction(), true)


## Ejection port: middle of the gun, on the top edge.
func _port_position() -> Vector2:
	var local: Vector2 = Vector2((data.grip.x + data.muzzle.x) * 0.5, data.used.position.y + 2.0) - data.grip
	return gun.to_global(local)


## Up and slightly back, relative to how the gun is held.
func _eject_direction() -> Vector2:
	var up := global_transform.basis_xform(Vector2(-0.35, -1.0)).normalized()
	return up.rotated(randf_range(-0.3, 0.3))


# --- Animation -----------------------------------------------------------------------

func _animate(delta: float) -> void:
	_kick *= exp(-16.0 * delta)
	_kick_rot *= exp(-11.0 * delta)
	_swap = minf(_swap + delta / swap_time, 1.0)
	var moving := player.velocity.length() > 40.0 and not player.is_sliding()
	_bob = lerpf(_bob, 1.0 if moving else 0.0, 1.0 - exp(-10.0 * delta))
	var bob := Vector2(cos(_t * 8.0) * 0.8, absf(sin(_t * 8.0)) * -1.8) * _bob
	var breathe := Vector2(0, sin(_t * 2.2) * 0.6) * (1.0 - _bob)

	var reload_rot := 0.0
	var reload_off := Vector2.ZERO
	var reach := 0.0
	if reloading:
		var pose := _reload_pose(1.0 - _reload_left / _reload_time)
		reload_rot = pose[0]
		reload_off = pose[1]
		reach = pose[2]

	# Swap: the new gun comes up from the holster (below and behind), muzzle
	# down, and settles with a small catch; it never grows or shrinks.
	var e := _swap
	var up := 1.0 - pow(1.0 - e, 3.0)
	var catch := sin(e * PI) * 0.12 * (1.0 - e)
	var swap_off := Vector2(-7.0, 14.0) * (1.0 - up)
	var swap_rot := 1.15 * (1.0 - up) - catch

	# Rifle butt: the blow lands partway through the swing.
	if _melee_t < 1.0:
		var before := _melee_t
		_melee_t = minf(_melee_t + delta / MELEE_TIME, 1.0)
		if before < MELEE_HIT_AT and _melee_t >= MELEE_HIT_AT:
			_melee_strike()
	_update_melee_pose()

	gun.position = Vector2(hold_distance - _kick, 0) + bob + breathe + reload_off + swap_off + _melee_off
	gun.rotation = -_kick_rot + reload_rot + swap_rot + _melee_rot
	gun.scale = Vector2.ONE * gun_scale * data.scale
	muzzle.position = gun.transform * (data.muzzle - data.grip)
	# Hands keep the character pixel size whatever the gun scale is.
	var hand_scale := Vector2.ONE * player.visual_scale * hand_size / maxf(gun.scale.x, 0.01)
	_hand_main.scale = hand_scale
	_hand_support.scale = hand_scale
	_hand_main.position = Vector2(0.0, 2.8)
	# Reloading: the support hand goes down for each magazine, cartridge or shell.
	_hand_support.position = _support_base.lerp(Vector2(_support_base.x * 0.5, 7.0), reach)


## The reload at fraction p of its time: [rotation, offset, support hand
## reach 0..1]. Fires the jolts and drops passed since the last frame.
func _reload_pose(p: float) -> Array:
	var m: Dictionary = RELOAD_MOVES.get(String(data.type), RELOAD_MOVES["pistol"])
	var hold: Array = m.hold
	var tilt: Array = m.tilt
	var held := smoothstep(0.0, float(hold[0]), p) * (1.0 - smoothstep(float(hold[1]), 1.0, p))
	var reach := 0.0
	for t in m.reach:
		reach = maxf(reach, 1.0 - clampf(absf(p - float(t)) / 0.08, 0.0, 1.0))
	for jolt in m.jolts:
		if _reload_prev < float(jolt[0]) and p >= float(jolt[0]):
			_kick += float(jolt[1])
			_kick_rot += float(jolt[2])
	var drop := float(m.drop)
	if drop >= 0.0 and _reload_prev < drop and p >= drop:
		_drop_empties(String(m.what))
	_reload_prev = p
	return [float(tilt[0]) * held, Vector2(float(tilt[1]), float(tilt[2])) * held, smoothstep(0.0, 1.0, reach)]


## The empty magazine falls out (or the sawed-off throws its two shells).
func _drop_empties(what: String) -> void:
	if not is_inside_tree():
		return
	var below := global_transform.basis_xform(Vector2(-0.3, 1.0)).normalized()
	match what:
		"mag", "box":
			# Out of the well just ahead of the grip, under the gun.
			WeaponFX.magazine(gun.to_global(Vector2(3.0, 3.0)), below, what)
		"shells":
			for k in 2:
				WeaponFX.casing(_port_position(), _eject_direction().rotated(randf_range(-0.6, 0.6)), true)


func _make_hand(tex: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Small and tucked under the bottom edge of the gun, so they read as hands
	# without covering the gun details.
	s.show_behind_parent = false
	gun.add_child(s)
	return s


## Small rounded hand (4x3) in the character palette: black outline, skin, highlight.
func _make_hand_texture() -> Texture2D:
	var outline := Color.BLACK
	var skin := Color("8b433b")
	var light := Color("96564f")
	var shade := Color("692a30")
	var rows := [".XX.", "XlsX", ".XX."]
	var img := Image.create(4, 3, false, Image.FORMAT_RGBA8)
	for y in 3:
		for x in 4:
			match rows[y][x]:
				"X": img.set_pixel(x, y, outline)
				"s": img.set_pixel(x, y, skin)
				"l": img.set_pixel(x, y, light)
				"d": img.set_pixel(x, y, shade)
	return ImageTexture.create_from_image(img)
