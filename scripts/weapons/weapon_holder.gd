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
## Test controls: LMB shoot, R reload, mouse wheel or Q / E switch weapon
## (all guns in res://assets/guns/ are available).

signal weapon_changed(data: Dictionary)
signal ammo_changed(ammo: int, magazine: int)
signal reload_changed(reloading: bool)

## Extra multiplier on top of each gun's own scale (see WeaponCatalog "length").
@export var gun_scale: float = 1.0
## Distance from the shoulder to the hand, in world px.
@export var hold_distance: float = 5.0
@export var start_weapon: int = 0
@export var swap_time: float = 0.26
## Hand pixel size relative to the character pixels (1 = same density).
@export var hand_size: float = 0.8

var data: Dictionary
var index := 0
var reloading := false

var _ammo := {}            # weapon index -> rounds in the magazine
var _cooldown := 0.0
var _reload_left := 0.0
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
	equip(start_weapon)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"next_weapon"):
		equip(index + 1)
	elif event.is_action_pressed(&"previous_weapon"):
		equip(index - 1)
	elif event.is_action_pressed(&"reload"):
		reload()


func _process(delta: float) -> void:
	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	_semi_buffer = maxf(_semi_buffer - delta, 0.0)
	if Input.is_action_just_pressed(&"shoot"):
		_semi_buffer = 0.15
	_update_reload(delta)
	_update_pending_shell(delta)

	var wants: bool = Input.is_action_pressed(&"shoot") if data.auto else _semi_buffer > 0.0
	if wants and _cooldown <= 0.0 and not reloading and _swap > 0.7:
		if _ammo[index] > 0:
			_semi_buffer = 0.0
			_fire()
		elif Input.is_action_just_pressed(&"shoot") or data.auto:
			reload()
	_animate(delta)


# --- Inventory ------------------------------------------------------------------------

func equip(i: int) -> void:
	_cancel_reload()
	index = posmod(i, WeaponCatalog.count())
	data = WeaponCatalog.get_weapon(index)
	if not _ammo.has(index):
		_ammo[index] = data.mag
	gun.texture = data.texture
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
	ammo_changed.emit(_ammo[index], data.mag)


func reload() -> void:
	if reloading or _ammo[index] >= data.mag:
		return
	reloading = true
	_reload_left = data.reload
	reload_changed.emit(true)


func _cancel_reload() -> void:
	if reloading:
		reloading = false
		Cursor.set_reload_progress(-1.0)
		reload_changed.emit(false)


func _update_reload(delta: float) -> void:
	if not reloading:
		return
	_reload_left -= delta
	Cursor.set_reload_progress(1.0 - _reload_left / data.reload)
	if _reload_left <= 0.0:
		reloading = false
		_ammo[index] = data.mag
		Cursor.set_reload_progress(-1.0)
		_kick = 2.5      # magazine "clack"
		reload_changed.emit(false)
		ammo_changed.emit(_ammo[index], data.mag)


# --- Firing ------------------------------------------------------------------------------

func _fire() -> void:
	_ammo[index] -= 1
	_cooldown = 1.0 / data.rate
	var from := muzzle.global_position
	var to_mouse := get_global_mouse_position() - from
	# Bullets go where the aim line points (unless the cursor is on the gun).
	var base := to_mouse.normalized() if to_mouse.length() > 40.0 else Vector2.from_angle(global_rotation)
	var exclude: Array[RID] = [player.get_rid()]

	match String(data.fire):
		"hitscan":
			var space := get_world_2d().direct_space_state
			for i in int(data.pellets):
				var dir := base.rotated(deg_to_rad(randf_range(-0.5, 0.5) * data.spread))
				var reach: float = data.range * (randf_range(0.8, 1.0) if data.pellets > 1 else 1.0)
				var q := PhysicsRayQueryParameters2D.create(from, from + dir * reach, WeaponFX.WORLD_MASK, exclude)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					WeaponFX.tracer(from, from + dir * reach, data.tracer, false)
				else:
					WeaponFX.tracer(from, hit.position, data.tracer, true, hit.normal)
		"rocket":
			WeaponFX.rocket(from, base, data.range, exclude)
		"grenade":
			var target := from + to_mouse.limit_length(data.range)
			WeaponFX.grenade(from, target, exclude)

	var big: bool = data.type in ["shotgun", "sawed_off", "sniper", "rocket", "revolver"]
	WeaponFX.muzzle_flash(from, base.angle(), gun_scale * clampf(data.scale * 1.4, 0.7, 1.1), big, muzzle)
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
	ammo_changed.emit(_ammo[index], data.mag)
	if _ammo[index] == 0:
		get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
			if _ammo.get(index, 1) == 0:
				reload())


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
		var p: float = 1.0 - _reload_left / data.reload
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
		reach = sin(clampf((1.0 - _reload_left / data.reload) * 1.15, 0.0, 1.0) * PI)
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
