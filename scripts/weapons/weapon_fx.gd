extends Node
## Weapon visual effects, registered as the "WeaponFX" autoload.
##
## Bright effects (muzzle flash, tracers, sparks, fire) are drawn on an
## overlay CanvasLayer that follows the camera, so the night tint does not dim
## them. Physical effects (dust, smoke, casings, scorch marks) live in the map
## and are lit by the scene. Real PointLight2D flashes light up the
## surroundings on every shot and explosion.

const OVERLAY_LAYER := 1
const SCREEN_LAYER := 3
const MAX_CASINGS := 120
const WORLD_MASK := 1
## Zombie hurtboxes (Area2D, see zombie.gd).
const ENEMY_MASK := 4
const MAX_SPLATS := 90
## Default tracer glow.
const TRACER_GLOW := Color(1.0, 0.7, 0.3)
const ALIEN_COLOR := Color(0.72, 0.32, 1.0)
const ALIEN_CORE := Color(0.98, 0.76, 1.0)

var overlay: CanvasLayer
var _flash_textures: Array[Texture2D] = []
var _light_texture: GradientTexture2D
var _puff: Texture2D
var _scorch: Texture2D
var _additive := CanvasItemMaterial.new()
var _casings: Array = []
var _world: Node
var _decals: Node
var _punch_rect: ColorRect
var _flash_rect: ColorRect
var _punch := 0.0
var _flash_tween: Tween
var _splats: Array = []
var _splat_textures: Array[Texture2D] = []
var _drop: Texture2D


func _ready() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = OVERLAY_LAYER
	overlay.follow_viewport_enabled = true
	add_child(overlay)
	# Screen-space layer for the impact punch (above the world, below the
	# vignette, aim line, HUD and crosshair, which stay crisp).
	var screen := CanvasLayer.new()
	screen.layer = SCREEN_LAYER
	add_child(screen)
	_punch_rect = ColorRect.new()
	_punch_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_punch_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/screen_punch.gdshader")
	_punch_rect.material = mat
	_punch_rect.visible = false
	screen.add_child(_punch_rect)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.material = _additive
	screen.add_child(_flash_rect)

	_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 3:
		_flash_textures.append(_make_flash_texture(rng))
	_light_texture = GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_light_texture.gradient = g
	_light_texture.fill = GradientTexture2D.FILL_RADIAL
	_light_texture.fill_from = Vector2(0.5, 0.5)
	_light_texture.fill_to = Vector2(1.0, 0.5)
	_light_texture.width = 128
	_light_texture.height = 128
	_puff = PixelArt.puff(16, 11)
	_scorch = PixelArt.puff(84, 23, 11)
	# Blood splats: small, medium and large (two variants each).
	for size in [8, 12, 16]:
		for i in 2:
			_splat_textures.append(_make_splat_texture(size, 101 + size * 7 + i * 17))
	var drop := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	drop.fill(Color.WHITE)
	_drop = ImageTexture.create_from_image(drop)


# --- Scene layers --------------------------------------------------------------

## Y-sorted world node of the map (casings), or the current scene.
func world() -> Node:
	if not is_instance_valid(_world):
		var scene := get_tree().current_scene
		_world = scene.find_child("World", true, false) if scene else null
		if _world == null:
			_world = scene
	return _world


## Ground decal layer of the map (scorch marks), or the current scene.
func decals() -> Node:
	if not is_instance_valid(_decals):
		var scene := get_tree().current_scene
		_decals = scene.find_child("Decals", true, false) if scene else null
		if _decals == null:
			_decals = scene
	return _decals


# --- Hits ------------------------------------------------------------------------

## Ray against the world and the zombie hurtboxes. Returns the nearest hit
## (empty if none); a zombie hit carries the zombie under "zombie".
func cast(from: Vector2, to: Vector2, exclude: Array[RID], enemies := true) -> Dictionary:
	var space := get_viewport().get_world_2d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, WORLD_MASK, exclude))
	if not enemies:
		return hit
	var q := PhysicsRayQueryParameters2D.create(from, to, ENEMY_MASK, exclude)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var e := space.intersect_ray(q)
	if e.is_empty():
		return hit
	if not hit.is_empty() and from.distance_squared_to(hit.position) < from.distance_squared_to(e.position):
		return hit
	var owner_node: Node = (e.collider as Node).get_parent() if e.collider else null
	if owner_node and owner_node.has_method(&"take_hit"):
		e["zombie"] = owner_node
		return e
	return hit


## Blood spray: pixel droplets thrown along dir (lit by the scene, drawn
## over the characters so it is not hidden behind the body that bleeds).
func blood(pos: Vector2, dir: Vector2, color: Color, amount := 10, force := 1.0) -> void:
	var p := _particles(_drop, amount, 0.45)
	p.direction = dir if dir != Vector2.ZERO else Vector2.UP
	p.spread = 38.0
	p.initial_velocity_min = 50.0 * force
	p.initial_velocity_max = 190.0 * force
	p.damping_min = 260.0
	p.damping_max = 420.0
	p.gravity = Vector2(0, 140)
	p.angle_max = 0.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	p.scale_amount_curve = null
	var ramp := Gradient.new()
	ramp.set_color(0, color.lightened(0.15))
	ramp.set_color(1, Color(color.darkened(0.3), 0.0))
	ramp.add_point(0.7, color)
	p.color_ramp = ramp
	p.z_index = 1
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spawn_world(p, pos)


## Pixel-art blood splat on the ground (fades after a while).
func blood_splat(pos: Vector2, size: float, color: Color) -> void:
	var d := decals()
	if d == null:
		return
	var s := Sprite2D.new()
	# Pick the texture by size and keep scale 1, so its pixels match the art.
	var tier := 0 if size < 0.7 else (1 if size < 1.1 else 2)
	s.texture = _splat_textures[tier * 2 + randi() % 2]
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.modulate = Color(color.darkened(0.15), 0.9)
	# Quarter turns and flips only, so the pixels stay on the grid.
	s.rotation = (randi() % 4) * PI / 2.0
	s.scale = Vector2(1.0 if randf() < 0.5 else -1.0, 1.0)
	d.add_child(s)
	s.global_position = pos.round()
	var t := s.create_tween()
	t.tween_interval(30.0)
	t.tween_property(s, "modulate:a", 0.0, 5.0)
	t.tween_callback(s.queue_free)
	_splats = _splats.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	_splats.append(s)
	while _splats.size() > MAX_SPLATS:
		var old: Variant = _splats.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()


## Claw swipe across a target (three quick streaks).
func slash(pos: Vector2, dir: Vector2, color := Color(1.0, 0.85, 0.8)) -> void:
	var s := Slash.new()
	s.position = pos
	s.dir = dir if dir != Vector2.ZERO else Vector2.RIGHT
	s.color = color
	overlay.add_child(s)


## Rifle-butt swing trail: a pale arc sweeping around pos, from the side of
## the aim given by spin (1 / -1) over to just past the aim.
func melee_swing(pos: Vector2, aim: Vector2, spin: float) -> void:
	var s := MeleeSwing.new()
	s.position = pos
	s.aim = aim.angle()
	s.spin = spin
	overlay.add_child(s)


# --- Shots ------------------------------------------------------------------------

## Muzzle flash sprite + a short burst of real light. follow = the muzzle
## node, so the flash stays on the barrel while the gun recoils.
func muzzle_flash(pos: Vector2, angle: float, size: float, big := false, follow: Node2D = null) -> void:
	var s := Flash.new()
	s.follow = follow
	s.angle_offset = angle - (follow.global_rotation if follow else 0.0)
	s.texture = _flash_textures.pick_random()
	s.centered = false
	s.offset = Vector2(0, -s.texture.get_height() / 2.0)
	s.material = _additive
	s.position = pos
	s.rotation = angle
	var k := size * randf_range(0.85, 1.2) * (1.5 if big else 1.0)
	s.scale = Vector2(k, k * (1.0 if randf() < 0.5 else -1.0))
	overlay.add_child(s)
	var t := s.create_tween()
	t.tween_interval(0.035)
	t.tween_property(s, "modulate:a", 0.0, 0.03)
	t.tween_callback(s.queue_free)
	flash_light(pos, 1.6 if big else 1.2, 2.6 if big else 1.9, Color(1.0, 0.78, 0.45), 0.09)


## Soft radial texture used by the temporary lights.
func light_texture() -> Texture2D:
	return _light_texture


## Temporary PointLight2D in the world.
func flash_light(pos: Vector2, energy: float, radius_scale: float, color: Color, time: float) -> void:
	var w := world()
	if w == null:
		return
	var l := PointLight2D.new()
	l.texture = _light_texture
	l.texture_scale = radius_scale
	l.color = color
	l.energy = energy
	l.global_position = pos
	w.add_child(l)
	l.global_position = pos
	var t := l.create_tween()
	t.tween_property(l, "energy", 0.0, time).set_ease(Tween.EASE_OUT)
	t.tween_callback(l.queue_free)


## Fast bullet tracer from 'from' to 'to'; hit = spawn an impact at the end.
func tracer(from: Vector2, to: Vector2, width: float, hit: bool, normal := Vector2.ZERO, glow := TRACER_GLOW) -> void:
	var tracer_node := Tracer.new()
	tracer_node.glow = glow
	tracer_node.a = from
	tracer_node.b = to
	tracer_node.width = width
	tracer_node.hit = hit
	tracer_node.normal = normal
	tracer_node.material = _additive
	overlay.add_child(tracer_node)


## Instant energy beam with a bright core; ray-cast damage is still handled
## by WeaponHolder, including shotgun spread and penetration.
func laser(from: Vector2, to: Vector2, width: float, hit := false, normal := Vector2.ZERO) -> void:
	var beam := LaserBeam.new()
	beam.a = from
	beam.b = to
	beam.width = maxf(width, 1.5)
	beam.material = _additive
	overlay.add_child(beam)
	if hit:
		sparks(to, normal, 5, 100.0, 0.18, ALIEN_COLOR)


func laser_muzzle(pos: Vector2, angle: float, big := false) -> void:
	laser(pos, pos + Vector2.from_angle(angle) * (30.0 if big else 18.0), 3.0 if big else 2.0)
	flash_light(pos, 1.5 if big else 0.9, 1.7, ALIEN_COLOR, 0.1)


## Bullet impact: sparks bouncing off the surface + a small dust puff.
func impact(pos: Vector2, normal: Vector2) -> void:
	sparks(pos, normal, 7, 160.0, 0.18)
	dust(pos, normal, 6, 0.4)


## additive: false over fire (added over orange they burn out to lime green).
func sparks(pos: Vector2, dir: Vector2, amount: int, speed: float, life: float, color := Color(1.0, 0.8, 0.4),
		additive := true) -> void:
	var sp := Sparks.new()
	sp.position = pos
	if additive:
		sp.material = _additive
	sp.color = color
	for i in amount:
		var d := dir.rotated(randf_range(-1.1, 1.1)) if dir != Vector2.ZERO else Vector2.from_angle(randf() * TAU)
		sp.add(d * speed * randf_range(0.4, 1.0), life * randf_range(0.6, 1.0))
	overlay.add_child(sp)


## Dust thrown out along the ground all around pos, as far as radius: what a
## blast, a slam or a shove kicks up (lit by the scene, no glowing ring).
func dust_ring(pos: Vector2, radius: float, alpha := 0.5, amount := 24) -> void:
	var p := _particles(_puff, amount, 0.6)
	p.direction = Vector2.RIGHT
	p.spread = 180.0
	p.initial_velocity_min = radius * 2.2
	p.initial_velocity_max = radius * 3.0
	p.damping_min = radius * 3.2
	p.damping_max = radius * 4.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	# Gray-brown grit: reads on dark asphalt and on lit concrete alike.
	p.color_ramp = _fade(Color(0.46, 0.43, 0.39, minf(alpha * 1.5, 0.9)))
	_spawn_world(p, pos)


## Chunks thrown up into the air that fall back (asphalt, wood, goo).
func debris(pos: Vector2, color: Color, amount: int, force := 1.6) -> void:
	blood(pos, Vector2(-1, -1).normalized(), color, amount / 2, force)
	blood(pos, Vector2(1, -1).normalized(), color, amount - amount / 2, force)


## Screen punch: chromatic aberration burst (0..1) + optional additive flash.
func screen_punch(amount: float, flash := Color(0, 0, 0, 0)) -> void:
	_punch = maxf(_punch, amount)
	if flash.a > 0.0:
		if _flash_tween:
			_flash_tween.kill()
		_flash_rect.color = flash
		_flash_tween = create_tween()
		_flash_tween.tween_property(_flash_rect, "color:a", 0.0, 0.22).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _punch <= 0.0:
		return
	_punch = maxf(_punch - delta * 3.2, 0.0)
	_punch_rect.visible = _punch > 0.0
	(_punch_rect.material as ShaderMaterial).set_shader_parameter(&"amount", _punch * _punch)


## Lit gun smoke drifting up from the muzzle after a shot.
func muzzle_smoke(pos: Vector2, dir: Vector2, amount: int) -> void:
	var p := _particles(_puff, amount, 0.9)
	p.direction = dir
	p.spread = 25.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 35.0
	p.damping_min = 20.0
	p.damping_max = 40.0
	p.gravity = Vector2(0, -22)
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.5
	p.color_ramp = _fade(Color(0.78, 0.76, 0.72, 0.35))
	_spawn_world(p, pos)


## Lit dust puff in the world.
func dust(pos: Vector2, dir: Vector2, amount: int, alpha: float) -> void:
	var p := _particles(_puff, amount, 0.5)
	p.direction = dir if dir != Vector2.ZERO else Vector2.UP
	p.spread = 60.0
	p.initial_velocity_min = 15.0
	p.initial_velocity_max = 55.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.6
	p.color_ramp = _fade(Color(0.72, 0.68, 0.62, alpha))
	_spawn_world(p, pos)


## Ejected casing (brass) or shotgun shell, bouncing on the ground.
func casing(pos: Vector2, dir: Vector2, shell := false) -> void:
	var w := world()
	if w == null:
		return
	var c := Casing.new()
	c.shell = shell
	c.velocity = dir * randf_range(60.0, 110.0)
	c.z_velocity = randf_range(70.0, 120.0)
	c.spin = randf_range(-22.0, 22.0)
	w.add_child(c)
	c.global_position = pos + Vector2(0, 14)
	c.height = 14.0
	# Casings free themselves after resting; drop those before trimming the list
	# (a freed instance cannot be assigned to a typed variable).
	_casings = _casings.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	_casings.append(c)
	while _casings.size() > MAX_CASINGS:
		var old: Variant = _casings.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()


## An empty magazine dropped from a gun during a reload ("mag": a slim one,
## "box": the LMG's ammo box): falls from the gun, bounces once or twice on
## the street and lies there a while, like the casings.
func magazine(pos: Vector2, dir: Vector2, kind := "mag") -> void:
	var w := world()
	if w == null:
		return
	var c := Casing.new()
	c.kind = kind
	c.velocity = dir * randf_range(15.0, 35.0)
	c.z_velocity = randf_range(10.0, 40.0)
	c.spin = randf_range(-6.0, 6.0)
	w.add_child(c)
	c.global_position = pos + Vector2(0, 14)
	c.height = 14.0
	_casings = _casings.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	_casings.append(c)


# --- Explosives -----------------------------------------------------------------

## by: peer id of the player who fired it (gets the points; see explosion()).
func rocket(from: Vector2, dir: Vector2, max_range: float, exclude: Array[RID], damage := 320.0, by := 0, alien := false) -> void:
	var r := Rocket.new()
	r.alien = alien
	r.damage = damage
	r.by = by
	r.position = from
	r.velocity = dir * 260.0
	r.dir = dir
	r.max_range = max_range
	r.exclude = exclude
	overlay.add_child(r)
	# Smoke trail lives in the world (lit by the scene).
	var smoke := _particles(_puff, 30 if alien else 60, 0.9)
	smoke.one_shot = false
	smoke.explosiveness = 0.0
	smoke.emitting = true
	smoke.spread = 25.0
	smoke.initial_velocity_min = 5.0
	smoke.initial_velocity_max = 20.0
	smoke.scale_amount_min = 0.35
	smoke.scale_amount_max = 0.7
	smoke.color_ramp = _fade(Color(ALIEN_COLOR, 0.4) if alien else Color(0.72, 0.7, 0.66, 0.6))
	_spawn_world(smoke, from, false)
	r.smoke = smoke
	# Exhaust light: lights the smoke trail and the ground as it flies.
	var w := world()
	if w:
		var l := PointLight2D.new()
		l.texture = _light_texture
		l.texture_scale = 1.4
		l.color = ALIEN_COLOR if alien else Color(1.0, 0.65, 0.3)
		l.energy = 1.4
		w.add_child(l)
		l.global_position = from
		r.light = l


func grenade(from: Vector2, to: Vector2, exclude: Array[RID], damage := 150.0, by := 0, alien := false) -> void:
	var g := Grenade.new()
	g.alien = alien
	g.damage = damage
	g.by = by
	g.start = from
	g.target = to
	g.exclude = exclude
	overlay.add_child(g)


## Explosion: light, fireball, smoke, the ground kicked up, debris, embers,
## scorch mark, shake.
## damage: at the center of the blast (falls off toward the edge). Only the
## host hurts the zombies (every copy plays the blast); by = peer id of the
## player whose explosive it was.
func explosion(pos: Vector2, radius: float, damage := 250.0, by := 0, alien := false) -> void:
	if alien:
		_plasma_explosion(pos, radius, damage, by)
		return
	var near := 1.0
	if NetGame.instance and is_instance_valid(NetGame.instance.local_player):
		near = 1.0 - clampf((NetGame.instance.local_player.global_position.distance_to(pos) - 250.0) / 900.0, 0.0, 0.85)
	Sfx.play_at(&"explosion", pos)
	if Net.is_host():
		get_tree().call_group(&"zombies", &"explosion_hit", pos, radius, damage, by)
	_friendly_blast(pos, radius, damage, by)
	flash_light(pos, 2.2, radius / 24.0, Color(1.0, 0.58, 0.26), 0.5)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.55 * near)
	get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.04)
	screen_punch(0.3 * near)
	# Fireball (bright, overlay).
	# Normal blending keeps the fire colors readable over brightly lit ground.
	# Tongues of flame that burn out fast into black smoke, not one big
	# orange blob: many small puffs, quick to darken.
	var fire := _particles(_puff, 40, 0.42)
	fire.spread = 180.0
	fire.initial_velocity_min = radius * 0.5
	fire.initial_velocity_max = radius * 1.8
	fire.damping_min = radius * 2.8
	fire.damping_max = radius * 4.2
	fire.scale_amount_min = 0.7
	fire.scale_amount_max = 1.7
	var ramp := Gradient.new()
	# Saturated from the start: the filmic tonemap turns pure white into gray
	# (and a pale yellow into green). Orange, then straight to sooty black,
	# thinning out: never a brick-brown phase (it read as a flat mud stain).
	ramp.set_color(0, Color(1.0, 0.62, 0.25, 1.0))
	ramp.add_point(0.16, Color(1.0, 0.5, 0.12, 1.0))
	ramp.add_point(0.3, Color(0.92, 0.3, 0.07, 0.9))
	ramp.add_point(0.4, Color(0.14, 0.11, 0.1, 0.62))
	ramp.add_point(0.7, Color(0.08, 0.07, 0.07, 0.3))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.06, 0.05, 0.05, 0.0))
	fire.color_ramp = ramp
	overlay.add_child(fire)
	fire.global_position = pos
	_auto_free(fire)
	# A short, uneven heat over the fireball (not a white disc).
	var glow := _particles(_puff, 9, 0.22)
	glow.material = _additive
	glow.spread = 180.0
	glow.initial_velocity_min = radius * 0.5
	glow.initial_velocity_max = radius * 1.4
	glow.scale_amount_min = 0.8
	glow.scale_amount_max = 1.8
	# Deep orange and light: a paler glow, added over the fire, burns out to
	# gray-green.
	glow.color_ramp = _fade(Color(1.0, 0.42, 0.12, 0.26))
	overlay.add_child(glow)
	glow.global_position = pos
	_auto_free(glow)
	# Smoke (lit, world).
	var smoke := _particles(_puff, 26, 1.8)
	smoke.spread = 180.0
	smoke.initial_velocity_min = 20.0
	smoke.initial_velocity_max = radius * 0.9
	smoke.damping_min = 30.0
	smoke.damping_max = 60.0
	smoke.gravity = Vector2(0, -14)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.4
	smoke.color_ramp = _fade(Color(0.22, 0.2, 0.2, 0.75))
	# Starts after the flash, so the smoke is not lit up by it.
	get_tree().create_timer(0.16, false).timeout.connect(_spawn_world.bind(smoke, pos))
	# The ground kicked up all around, chunks of it flying, a few embers.
	dust_ring(pos, radius, 0.55, 28)
	debris(pos, Color(0.2, 0.18, 0.17), 16, 2.2)
	sparks(pos, Vector2.ZERO, 10, radius * 2.6, 0.3, Color(1.0, 0.62, 0.28), false)
	# Scorch mark on the ground.
	var d := decals()
	if d:
		var s := Sprite2D.new()
		s.texture = _scorch
		s.modulate = Color(0.03, 0.025, 0.025, 0.7)
		s.rotation = randf() * TAU
		s.scale = Vector2.ONE * radius / 100.0
		d.add_child(s)
		s.global_position = pos
		var t := s.create_tween()
		t.tween_interval(25.0)
		t.tween_property(s, "modulate:a", 0.0, 4.0)
		t.tween_callback(s.queue_free)


# --- Helpers ----------------------------------------------------------------------

## Friendly fire (multiplayer): a teammate's explosion hurts this copy's
## player a little (Tuning.FRIENDLY_FIRE_EXPLOSION_MULT), falling off with the
## distance like the damage to zombies. The blast plays on every copy, so
## each one checks only its own player.
func _friendly_blast(pos: Vector2, radius: float, damage: float, by: int) -> void:
	if not NetGame.online() or NetGame.instance == null or by == 0 or by == Net.local_id() \
			or Tuning.FRIENDLY_FIRE_EXPLOSION_MULT <= 0.0:
		return
	var me := NetGame.instance.local_player
	if not is_instance_valid(me) or not me.is_standing():
		return
	var reach := radius * 1.35
	var d := me.global_position.distance_to(pos)
	if d > reach:
		return
	var f := 1.0 - d / reach
	var dir := (me.global_position - pos).normalized() if d > 1.0 else Vector2.UP
	me.take_damage(damage * (0.35 + 0.65 * f) * Tuning.FRIENDLY_FIRE_EXPLOSION_MULT, dir, &"friendly")


func _plasma_explosion(pos: Vector2, radius: float, damage: float, by: int) -> void:
	Sfx.play_at(&"laser_heavy", pos, 1.0, 0.6)
	if Net.is_host():
		get_tree().call_group(&"zombies", &"explosion_hit", pos, radius, damage, by)
	_friendly_blast(pos, radius, damage, by)
	flash_light(pos, 2.2, radius / 24.0, ALIEN_COLOR, 0.42)
	# Living matter bursting: goo thrown everywhere, spores in the air.
	debris(pos, ALIEN_COLOR.darkened(0.35), 18, 1.8)
	dust_ring(pos, radius * 0.8, 0.3, 16)
	var cloud := _particles(_puff, 26, 0.55)
	cloud.material = _additive
	cloud.spread = 180.0
	cloud.initial_velocity_min = radius * 0.4
	cloud.initial_velocity_max = radius * 1.6
	cloud.damping_min = radius * 2.0
	cloud.damping_max = radius * 3.0
	cloud.scale_amount_min = 0.7
	cloud.scale_amount_max = 1.8
	cloud.color_ramp = _fade(Color(ALIEN_COLOR, 0.8))
	overlay.add_child(cloud)
	cloud.global_position = pos
	_auto_free(cloud)
	sparks(pos, Vector2.ZERO, 18, radius * 2.4, 0.35, ALIEN_CORE)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.35)

func _particles(tex: Texture2D, amount: int, life: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.damping_min = 60.0
	p.damping_max = 120.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.6))
	grow.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = grow
	return p


func _spawn_world(p: CPUParticles2D, pos: Vector2, auto_free := true) -> void:
	var w := world()
	if w == null:
		return
	w.add_child(p)
	p.global_position = pos
	p.emitting = true
	if auto_free:
		_auto_free(p)


func _auto_free(p: CPUParticles2D) -> void:
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.2, false).timeout.connect(p.queue_free)


func _fade(c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c)
	g.add_point(0.2, c)
	g.set_color(g.get_point_count() - 1, Color(c, 0.0))
	return g


## Pixel-art muzzle flash pointing right (origin at the left middle).
func _make_flash_texture(rng: RandomNumberGenerator) -> Texture2D:
	var w := 14
	var h := 9
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cy := (h - 1) / 2.0
	var spikes := [rng.randf_range(-0.9, -0.4), rng.randf_range(0.4, 0.9)]
	for y in h:
		for x in w:
			var dx := float(x) / w
			var dy := absf(y - cy) / (h / 2.0)
			# Core bulb near the muzzle + tapering forward cone.
			var cone := (1.0 - dx) * 0.9
			var v := 0.0
			if dy < cone * (0.65 + 0.35 * sin(dx * 9.0 + rng.randf() * 0.6)):
				v = 1.0 - dx * 0.9 - dy * 0.5
			# Diagonal spikes.
			for s in spikes:
				var sy: float = cy + s * x * 0.55
				if absf(y - sy) < 0.6 and x < w * 0.65:
					v = maxf(v, 0.75 - dx)
			if v <= 0.05:
				continue
			var c: Color
			if v > 0.7:
				c = Color(1.0, 1.0, 0.9)
			elif v > 0.45:
				c = Color(1.0, 0.86, 0.4)
			else:
				c = Color(1.0, 0.52, 0.15)
			img.set_pixel(x, y, Color(c, clampf(v * 1.6, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Pixel-art blood splat (white, tinted by the caller): a lumpy pool with
## a few droplets around it.
func _make_splat_texture(size: int, seed_value: int) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var c := Vector2(size, size) / 2.0
	var lobes: Array[Vector3] = []
	for i in 5:
		var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, size * 0.16)
		lobes.append(Vector3(c.x + off.x, c.y + off.y, rng.randf_range(size * 0.1, size * 0.21)))
	for i in 4:
		var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(size * 0.3, size * 0.45)
		lobes.append(Vector3(c.x + off.x, c.y + off.y, 0.75))
	for y in size:
		for x in size:
			var best := 0.0
			for l in lobes:
				best = maxf(best, 1.0 - Vector2(x + 0.5 - l.x, y + 0.5 - l.y).length() / l.z)
			if best <= 0.0:
				continue
			# Two tones: darker, thicker middle and a lighter rim.
			var v := 0.78 if best > 0.35 else 1.0
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.resize(size * 2, size * 2, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


# --- Effect nodes ------------------------------------------------------------------

class LaserBeam extends Node2D:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var width := 2.0
	var _age := 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= 0.14:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := clampf(_age / 0.14, 0.0, 1.0)
		var alpha := 1.0 - k
		# The beam thins out as it fades, around a hot core.
		var w := width * (1.0 - 0.45 * k)
		draw_line(a, b, Color(ALIEN_COLOR, alpha * 0.13), w * 6.0)
		draw_line(a, b, Color(ALIEN_COLOR, alpha * 0.65), w * 2.5)
		draw_line(a, b, Color(ALIEN_CORE, alpha), maxf(w * 0.7, 1.0))
		# A strand of energy coils around it, running toward the target.
		var length := a.distance_to(b)
		if length < 12.0:
			return
		var along := (b - a) / length
		var side := along.orthogonal()
		var coil := PackedVector2Array()
		var steps := clampi(int(length / 6.0), 2, 160)
		for i in steps + 1:
			var d := length * i / steps
			var swing := sin(d * 0.22 - _age * 70.0) * w * 1.4 * minf(d / 10.0, 1.0)
			coil.append(a + along * d + side * swing)
		draw_polyline(coil, Color(ALIEN_CORE, alpha * 0.55), 1.0)
		# Glowing ends, on the pixel grid like the other effects.
		var start := roundf(w * 1.6)
		var end := roundf(w * 2.0 * (1.0 + k))
		draw_rect(Rect2(PixelArt.snap(a) - Vector2.ONE * start, Vector2.ONE * start * 2.0), Color(ALIEN_COLOR, alpha * 0.4))
		draw_rect(Rect2(PixelArt.snap(b) - Vector2.ONE * end, Vector2.ONE * end * 2.0), Color(ALIEN_CORE, alpha * 0.5))

## Bright streak that travels from a to b.
class Tracer extends Node2D:
	const SPEED := 3400.0
	const LENGTH := 70.0
	var a: Vector2
	var b: Vector2
	var width := 2.0
	var hit := false
	var glow := Color(1.0, 0.7, 0.3)
	var normal := Vector2.ZERO
	var _head := 0.0
	var _total := 0.0
	var _impacted := false

	func _ready() -> void:
		_total = a.distance_to(b)

	func _process(delta: float) -> void:
		_head += SPEED * delta
		if _head >= _total and not _impacted:
			_impacted = true
			if hit:
				WeaponFX.impact(b, normal)
		if _head - LENGTH >= _total:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		if _total <= 0.0:
			return
		var dir := (b - a) / _total
		var h := minf(_head, _total)
		var t := clampf(_head - LENGTH, 0.0, _total)
		if h <= t:
			return
		# Pixel streak: a wide faint glow and a bright core on the art pixel grid.
		var thick := 2 if width >= 2.5 else 1
		PixelArt.line(self, a + dir * t, a + dir * h, Color(glow, 0.22), PixelArt.FX_PIXEL, thick + 1)
		PixelArt.line(self, a + dir * lerpf(t, h, 0.4), a + dir * h, Color(1.0, 0.93, 0.7, 0.95), PixelArt.FX_PIXEL, thick)


## Short-lived bright sparks.
class Sparks extends Node2D:
	var color := Color(1.0, 0.8, 0.4)
	var _p: Array = []   # [pos, vel, life, max_life]

	func add(vel: Vector2, life: float) -> void:
		_p.append([Vector2.ZERO, vel, life, life])

	func _process(delta: float) -> void:
		var alive := false
		for s in _p:
			if s[2] <= 0.0:
				continue
			s[2] -= delta
			s[0] += s[1] * delta
			s[1] *= exp(-6.0 * delta)
			alive = true
		if not alive:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		for s in _p:
			if s[2] <= 0.0:
				continue
			var k: float = s[2] / s[3]
			PixelArt.line(self, s[0], s[0] - s[1] * 0.025, Color(color, k))


## Bullet casing / shell with a fake height, bouncing and resting on the ground.
class Casing extends Node2D:
	var shell := false
	## "" a casing or shell; "mag" / "box" an empty magazine.
	var kind := ""
	var velocity := Vector2.ZERO
	var z_velocity := 0.0
	var height := 0.0
	var spin := 0.0
	var _angle := randf() * TAU
	var _rest := 0.0
	var _resting := false

	func _process(delta: float) -> void:
		if not _resting:
			z_velocity -= 520.0 * delta
			height += z_velocity * delta
			position += velocity * delta
			_angle += spin * delta
			if height <= 0.0:
				height = 0.0
				if absf(z_velocity) < 45.0:
					_resting = true
				z_velocity = -z_velocity * 0.38
				velocity *= 0.55
				spin *= 0.6
			queue_redraw()
		else:
			_rest += delta
			if _rest > 8.0:
				modulate.a = 1.0 - (_rest - 8.0) / 2.0
				if _rest > 10.0:
					queue_free()

	func _draw() -> void:
		var size := Vector2(4.0, 2.0) if not shell else Vector2(5.0, 2.6)
		draw_set_transform(Vector2(0, -height), _angle, Vector2.ONE)
		if kind == "mag":
			# A slim steel magazine: dark body, a lighter edge, the brass lip.
			draw_rect(Rect2(-2, -4, 4, 8), Color(0.08, 0.08, 0.09))
			draw_rect(Rect2(-1, -3, 2, 6), Color(0.24, 0.25, 0.27))
			draw_rect(Rect2(-1, -3, 1, 6), Color(0.36, 0.37, 0.39))
			draw_rect(Rect2(-1, -4, 2, 1), Color(0.75, 0.6, 0.3))
			return
		if kind == "box":
			# The LMG's ammo box: olive drab, a strap, a stencil mark.
			draw_rect(Rect2(-5, -4, 10, 8), Color(0.08, 0.09, 0.07))
			draw_rect(Rect2(-4, -3, 8, 6), Color(0.3, 0.33, 0.22))
			draw_rect(Rect2(-4, -3, 8, 1), Color(0.42, 0.45, 0.31))
			draw_rect(Rect2(-1, -3, 2, 6), Color(0.2, 0.22, 0.15))
			return
		if shell:
			draw_rect(Rect2(-size / 2.0, size), Color(0.62, 0.12, 0.1))
			draw_rect(Rect2(Vector2(-size.x / 2.0, -size.y / 2.0), Vector2(1.6, size.y)), Color(0.85, 0.68, 0.3))
		else:
			draw_rect(Rect2(-size / 2.0, size), Color(0.92, 0.74, 0.32))
			draw_rect(Rect2(Vector2(-size.x / 2.0, -size.y / 2.0), Vector2(size.x, 0.8)), Color(1.0, 0.9, 0.55))


## Rocket: accelerates, leaves a smoke trail and explodes on contact / at range.
class Rocket extends Node2D:
	var alien := false
	var velocity := Vector2.ZERO
	var dir := Vector2.RIGHT
	var max_range := 1400.0
	var exclude: Array[RID] = []
	var damage := 320.0
	var by := 0
	var smoke: CPUParticles2D
	var light: PointLight2D
	var _travel := 0.0

	func _process(delta: float) -> void:
		velocity = velocity.move_toward(dir * 1100.0, 2400.0 * delta)
		var step := velocity * delta
		var hit := WeaponFX.cast(position, position + step, exclude)
		_travel += step.length()
		if not hit.is_empty() or _travel >= max_range:
			_explode(hit.position if not hit.is_empty() else position + step)
			return
		position += step
		rotation = dir.angle()
		if is_instance_valid(smoke):
			smoke.global_position = position - dir * 8.0
		if is_instance_valid(light):
			light.global_position = position - dir * 6.0
		queue_redraw()

	func _explode(at: Vector2) -> void:
		if is_instance_valid(light):
			light.queue_free()
		if is_instance_valid(smoke):
			smoke.emitting = false
			smoke.get_tree().create_timer(smoke.lifetime + 0.2, false).timeout.connect(smoke.queue_free)
		WeaponFX.explosion(at, 110.0, damage, by, alien)
		queue_free()

	func _draw() -> void:
		if alien:
			draw_line(Vector2(-34, 0), Vector2(6, 0), Color(ALIEN_COLOR, 0.3), 10.0)
			draw_line(Vector2(-25, 0), Vector2(6, 0), ALIEN_COLOR, 5.0)
			draw_line(Vector2(-12, 0), Vector2(6, 0), ALIEN_CORE, 2.0)
			return
		draw_rect(Rect2(-6, -1.5, 9, 3), Color(0.35, 0.36, 0.3))
		draw_rect(Rect2(3, -1.5, 2, 3), Color(0.6, 0.15, 0.1))
		var f := randf_range(5.0, 11.0)
		draw_line(Vector2(-6, 0), Vector2(-6 - f, 0), Color(1.0, 0.75, 0.3, 0.9), 3.0)
		draw_line(Vector2(-6, 0), Vector2(-6 - f * 0.5, 0), Color(1.0, 1.0, 0.85), 1.5)


## Lobbed grenade: arcs to the target, explodes there (or on a wall).
class Grenade extends Node2D:
	var alien := false
	var start: Vector2
	var target: Vector2
	var exclude: Array[RID] = []
	var damage := 150.0
	var by := 0
	var _t := 0.0
	var _dur := 0.5
	var _ground := Vector2.ZERO
	var _blink := 0.0

	func _ready() -> void:
		_dur = clampf(start.distance_to(target) / 650.0, 0.25, 0.85)
		_ground = start

	func _process(delta: float) -> void:
		_t += delta / _dur
		var next := start.lerp(target, minf(_t, 1.0))
		var hit := WeaponFX.cast(_ground, next, exclude, false)
		if not hit.is_empty():
			WeaponFX.explosion(hit.position, 95.0, damage, by, alien)
			queue_free()
			return
		_ground = next
		_blink += delta
		if _t >= 1.0:
			WeaponFX.explosion(_ground, 95.0, damage, by, alien)
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var h := sin(_t * PI) * 38.0
		var g := PixelArt.snap(_ground)
		draw_rect(Rect2(g - Vector2(4, 2), Vector2(8, 4)), Color(0, 0, 0, 0.35))
		var p := PixelArt.snap(_ground - Vector2(0, h))
		if alien:
			var direction := (target - start).normalized()
			draw_line(p - direction * 28.0, p, Color(ALIEN_COLOR, 0.3), 9.0)
			draw_line(p - direction * 18.0, p, ALIEN_COLOR, 5.0)
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), ALIEN_CORE)
			return
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.08, 0.09, 0.07))
		draw_rect(Rect2(p - Vector2(2, 4), Vector2(4, 8)), Color(0.28, 0.3, 0.22))
		draw_rect(Rect2(p - Vector2(4, 2), Vector2(8, 4)), Color(0.28, 0.3, 0.22))
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(2, 2)), Color(0.5, 0.55, 0.4))
		if fmod(_blink, 0.16) < 0.08:
			draw_rect(Rect2(p + Vector2(0, -4), Vector2(2, 2)), Color(1.0, 0.3, 0.2))


## Muzzle flash sprite that sticks to the muzzle during its short life.
class Flash extends Sprite2D:
	var follow: Node2D
	var angle_offset := 0.0

	func _process(_delta: float) -> void:
		if is_instance_valid(follow):
			global_position = follow.global_position
			rotation = follow.global_rotation + angle_offset


## Claw swipe: three parallel streaks that cut across quickly and fade.
class Slash extends Node2D:
	var dir := Vector2.RIGHT
	var color := Color(1.0, 0.85, 0.8)
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta / 0.2
		if _t >= 1.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var side := dir.orthogonal()
		var reach := minf(_t * 2.2, 1.0)
		var a := 1.0 - maxf(_t - 0.35, 0.0) / 0.65
		for i in 3:
			var o := side * (i - 1) * 5.0
			var from := -dir * 12.0 + side * 10.0 + o
			var to := dir * 12.0 - side * 10.0 + o
			var end := from.lerp(to, reach)
			PixelArt.line(self, from, end, Color(0.45, 0.02, 0.02, a * 0.85), PixelArt.FX_PIXEL, 2)
			PixelArt.line(self, from, end, Color(color, a))


class MeleeSwing extends Node2D:
	const LIFE := 0.2
	const RADIUS := 30.0
	## Where the arc starts and ends, relative to the aim (radians, times spin).
	const FROM := 1.75
	const TO := -0.4
	## Trail length behind the head (radians).
	const TRAIL := 1.5
	var aim := 0.0
	var spin := 1.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta / LIFE
		if _t >= 1.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		# The head sweeps fast (done by 60% of the life), the trail fades out.
		var head_k := 1.0 - pow(1.0 - minf(_t / 0.6, 1.0), 3.0)
		var head := lerpf(FROM, TO, head_k)
		var tail := minf(head + TRAIL * minf(_t * 3.0, 1.0), FROM)
		var fade := 1.0 - smoothstep(0.45, 1.0, _t)
		var steps := 10
		for i in steps:
			var k0 := float(i) / steps
			var k1 := float(i + 1) / steps
			var a0 := aim + spin * lerpf(tail, head, k0)
			var a1 := aim + spin * lerpf(tail, head, k1)
			# Thicker and brighter toward the head; the outer edge bulges out.
			var r0 := RADIUS + 3.0 * k0
			var r1 := RADIUS + 3.0 * k1
			var p0 := Vector2.from_angle(a0) * r0
			var p1 := Vector2.from_angle(a1) * r1
			var alpha := fade * (0.1 + 0.5 * k1)
			PixelArt.line(self, p0 * 0.86, p1 * 0.86, Color(0.55, 0.6, 0.7, alpha * 0.45), PixelArt.FX_PIXEL, 2 if k1 > 0.5 else 1)
			PixelArt.line(self, p0, p1, Color(1.0, 0.98, 0.92, alpha), PixelArt.FX_PIXEL, 2 if k1 > 0.7 else 1)
