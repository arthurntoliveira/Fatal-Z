class_name WeaponHolder
extends Node2D
## Weapon handling, attached to the player's AimPivot (which rotates toward
## the cursor and mirrors when aiming left).
##
## The gun images have no animation, so everything is procedural:
## - recoil: the gun kicks back and rotates up, then springs back;
## - run bob and idle breathing sway;
## - swap: the new gun pops in from below with a little overshoot;
## - reload: the gun tilts down and comes back with a "clack" kick.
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
## weapons carried.
##
## Multiplayer: only the owner's copy shoots. Bullets are traced here and the
## zombie hits sent to the host (NetGame.hit_zombie()); the other copies get
## the shot (_net_fire, _net_explosive) and play it: flash, sound, tracers.
## Puppets show the gun the owner holds (net_update()).

signal weapon_changed(data: Dictionary)
signal ammo_changed(ammo: int, magazine: int, reserve: int)
signal reload_changed(reloading: bool)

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

var _ammo := {}            # weapon index -> rounds in the magazine
var _reserve := {}         # weapon index -> spare rounds
var _cooldown := 0.0
var _reload_left := 0.0
var _reload_time := 1.0
var _kick := 0.0
var _kick_rot := 0.0
var _swap := 1.0
var _t := 0.0
var _bob := 0.0
var _semi_buffer := 0.0
var _pending_shell := -1.0
var _shots_fired := 0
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
	if not player.is_local or player.is_dead() or not player.controls_enabled:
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
	var trigger := player.controls_enabled and Input.is_action_just_pressed(&"shoot")
	if trigger:
		_semi_buffer = 0.15
	_update_reload(delta)
	_update_pending_shell(delta)

	var wants: bool = (player.controls_enabled and Input.is_action_pressed(&"shoot")) if data.auto else _semi_buffer > 0.0
	if wants and _cooldown <= 0.0 and not reloading and _swap > 0.7:
		if _ammo[index] > 0:
			_semi_buffer = 0.0
			_fire()
		elif trigger or data.auto:
			if trigger:
				Sfx.play(&"empty", -4.0)
				_semi_buffer = 0.0
			reload()
	_animate(delta)


# --- Inventory ------------------------------------------------------------------------

## Back to only the starting pistol, full (respawning in multiplayer).
func reset_loadout() -> void:
	_cancel_reload()
	_ammo.clear()
	_reserve.clear()
	slots.clear()
	slots.append(Arsenal.STARTER)
	slot = 0
	equip(slots[slot])


## Puppet: the gun the owner holds, whether it is reloading, and what it carries.
func net_update(weapon: int, is_reloading: bool, carried: PackedInt32Array) -> void:
	slots.clear()
	for i in carried:
		slots.append(i)
	if weapon != index or data.is_empty():
		equip(weapon)
	if is_reloading and not reloading:
		reloading = true
		_reload_time = float(data.reload)
		_reload_left = _reload_time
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
	if has_weapon(i):
		refill(i)
		slot = slots.find(i)
		equip(i)
		return
	if slots.size() < Arsenal.MAX_CARRIED:
		slots.append(i)
		slot = slots.size() - 1
	else:
		_ammo.erase(slots[slot])
		_reserve.erase(slots[slot])
		slots[slot] = i
	_ammo.erase(i)
	_reserve.erase(i)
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
	data = WeaponCatalog.get_weapon(index)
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
	weapon_changed.emit(data)
	ammo_changed.emit(_ammo[index], data.mag, _reserve[index])


## Rounds left in the current magazine.
func current_ammo() -> int:
	return int(_ammo.get(index, 0))


## Spare rounds of the gun in the hands.
func current_reserve() -> int:
	return int(_reserve.get(index, 0))


func reload() -> void:
	if reloading or _ammo[index] >= data.mag or int(_reserve.get(index, 0)) <= 0:
		return
	reloading = true
	_reload_time = data.reload * Game.perk_param("quick_hands", "reload_mult", 1.0)
	_reload_left = _reload_time
	reload_changed.emit(true)
	Sfx.play(&"reload", -6.0, 0.8)


func _cancel_reload() -> void:
	if reloading:
		reloading = false
		if player.is_local:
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
		Sfx.play(&"reload", -2.0, 1.1)
		reload_changed.emit(false)
		ammo_changed.emit(_ammo[index], data.mag, _reserve[index])


# --- Firing ------------------------------------------------------------------------------

func _fire() -> void:
	_ammo[index] -= 1
	_cooldown = 1.0 / data.rate
	var from := muzzle.global_position
	var to_mouse := get_global_mouse_position() - from
	# Bullets go where the aim line points (unless the cursor is on the gun).
	var base := to_mouse.normalized() if to_mouse.length() > 40.0 else Vector2.from_angle(global_rotation)
	var exclude := _exclude()
	var tracer_width: float = data.tracer
	var glow := WeaponFX.TRACER_GLOW
	# Where every bullet ended, for the other copies.
	var ends := PackedVector2Array()
	var walls := PackedByteArray()
	var normals := PackedVector2Array()

	match String(data.fire):
		"hitscan":
			for i in int(data.pellets):
				var dir := base.rotated(deg_to_rad(randf_range(-0.5, 0.5) * data.spread))
				var reach: float = data.range * (randf_range(0.8, 1.0) if data.pellets > 1 else 1.0)
				var end := _hitscan(from, dir, reach, float(data.damage), tracer_width, glow, exclude)
				ends.append(end[0])
				walls.append(1 if end[1] else 0)
				normals.append(end[2])
		"rocket":
			WeaponFX.rocket(from, base, data.range, exclude, float(data.damage), Net.local_id())
			if NetGame.online():
				_net_explosive.rpc(&"rocket", from, base, float(data.damage), float(data.range))
		"grenade":
			var target := from + to_mouse.limit_length(data.range)
			WeaponFX.grenade(from, target, exclude, float(data.damage), Net.local_id())
			if NetGame.online():
				_net_explosive.rpc(&"grenade", from, target, float(data.damage), float(data.range))
	if NetGame.online():
		_net_fire.rpc(index, from, base.angle(), ends, walls, normals)

	var big: bool = data.type in ["shotgun", "sawed_off", "sniper", "rocket", "revolver"]
	var flash_size := gun_scale * clampf(data.scale * 1.4, 0.7, 1.1)
	WeaponFX.muzzle_flash(from, base.angle(), flash_size, big, muzzle)
	Sfx.shot(String(data.type))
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
		WeaponFX.screen_punch(0.45)
	# Gun smoke: every heavy shot, every few shots on automatic guns.
	_shots_fired += 1
	if big or _shots_fired % 4 == 0:
		WeaponFX.muzzle_smoke(from, base, 4 if big else 2)
	Cursor.pulse()
	# Casings: shells come out on the pump, a moment later.
	if data.casing == "brass":
		WeaponFX.casing(_port_position(), _eject_direction())
	elif data.casing == "shell":
		_pending_shell = 0.28 if data.type == "shotgun" else -1.0
		if data.type == "sawed_off" and _ammo[index] == 0:
			for k in 2:
				WeaponFX.casing(_port_position(), _eject_direction(), true)
	ammo_changed.emit(_ammo[index], data.mag, _reserve[index])
	if _ammo[index] == 0:
		get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
			if _ammo.get(index, 1) == 0:
				reload())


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
			WeaponFX.tracer(from, end, width, false, Vector2.ZERO, glow)
			return [end, false, Vector2.ZERO]
		if not hit.has("zombie"):
			WeaponFX.tracer(from, hit.position, width, true, hit.normal, glow)
			return [hit.position, true, hit.normal]
		if pierced == 0 and not Game.stats.is_empty():
			Game.stats.shots_hit += 1
		if NetGame.instance:
			NetGame.instance.hit_zombie(hit.zombie, damage, dir, hit.position)
		else:
			hit.zombie.take_hit(damage, dir, hit.position)
		ignore.append(hit.rid)
		pierced += 1
		damage *= 0.7
		if pierced >= int(data.pierce):
			WeaponFX.tracer(from, hit.position, width, false, Vector2.ZERO, glow)
			return [hit.position, false, Vector2.ZERO]
	return [end, false, Vector2.ZERO]


## A teammate's shot, played on this copy: flash, sound (quieter far away),
## tracers, casings, recoil of the gun.
@rpc("authority", "call_remote", "unreliable_ordered")
func _net_fire(weapon: int, from: Vector2, angle: float, ends: PackedVector2Array,
		walls: PackedByteArray, normals: PackedVector2Array) -> void:
	if weapon != index:
		equip(weapon)
		_swap = 1.0
	var big: bool = data.type in ["shotgun", "sawed_off", "sniper", "rocket", "revolver"]
	var flash_size := gun_scale * clampf(data.scale * 1.4, 0.7, 1.1)
	WeaponFX.muzzle_flash(muzzle.global_position, angle, flash_size, big, muzzle)
	var volume := 0.0
	if NetGame.instance:
		volume = NetGame.instance.volume_at(from, -3.0)
	if not is_nan(volume):
		Sfx.shot(String(data.type), volume)
	for k in ends.size():
		var wall := k < walls.size() and walls[k] == 1
		WeaponFX.tracer(from, ends[k], data.tracer, wall, normals[k] if k < normals.size() else Vector2.ZERO,
			WeaponFX.TRACER_GLOW)
	_kick = minf(_kick + data.kick, data.kick * 1.8)
	_kick_rot = minf(_kick_rot + data.kick_rot, data.kick_rot * 2.0)
	if data.casing == "brass":
		WeaponFX.casing(_port_position(), _eject_direction())
	elif data.casing == "shell" and data.type == "shotgun":
		_pending_shell = 0.28


## A teammate's rocket or grenade: it flies on this copy too (only the host's
## copy hurts the zombies).
@rpc("authority", "call_remote", "reliable")
func _net_explosive(kind: StringName, from: Vector2, v: Vector2, damage: float, reach: float) -> void:
	if kind == &"rocket":
		WeaponFX.rocket(from, v, reach, _exclude(), damage, player.peer_id)
	else:
		WeaponFX.grenade(from, v, _exclude(), damage, player.peer_id)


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
	if reloading:
		var p: float = 1.0 - _reload_left / _reload_time
		var s := sin(clampf(p * 1.15, 0.0, 1.0) * PI)
		reload_rot = s * 0.75
		reload_off = Vector2(-2.0, 3.0) * s

	# Swap: pops in from below with a small overshoot.
	var e := _swap
	var pop := 1.0 + 2.7 * pow(e - 1.0, 3.0) + 1.7 * pow(e - 1.0, 2.0)   # ease-out back
	var swap_off := Vector2(-4.0, 10.0) * (1.0 - pop)
	var swap_rot := 0.9 * (1.0 - pop)

	gun.position = Vector2(hold_distance - _kick, 0) + bob + breathe + reload_off + swap_off
	gun.rotation = -_kick_rot + reload_rot + swap_rot
	gun.scale = Vector2.ONE * gun_scale * data.scale * lerpf(0.7, 1.0, clampf(pop, 0.0, 1.2))
	muzzle.position = gun.transform * (data.muzzle - data.grip)
	# Hands keep the character pixel size whatever the gun scale is.
	var hand_scale := Vector2.ONE * player.visual_scale * hand_size / maxf(gun.scale.x, 0.01)
	_hand_main.scale = hand_scale
	_hand_support.scale = hand_scale
	_hand_main.position = Vector2(0.0, 2.8)
	# Reloading: the support hand goes down to the magazine and back.
	var reach := 0.0
	if reloading:
		reach = sin(clampf((1.0 - _reload_left / _reload_time) * 1.15, 0.0, 1.0) * PI)
	_hand_support.position = _support_base.lerp(Vector2(_support_base.x * 0.5, 7.0), reach)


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
