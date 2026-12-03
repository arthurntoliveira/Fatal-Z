class_name ZombieSpit
extends Node2D
## Spitter goo: a glowing glob lobbed in an arc that bursts into a pool of acid.
## The pool burns and slows the player while they stand in it. In multiplayer
## both fly and lie on every copy, and each one only hurts its own player.
##
## ZombieSpit.launch(from, to) throws a glob; ZombieSpit.pool(pos) makes a pool
## directly (the spitter leaves one when it dies). A glob that lands right on
## the player leaves them reeking (Player.make_stink()): the zombies near
## them smell it. Pool time, slow and the direct-hit numbers are in Tuning
## (SPIT_*, STENCH_*).

const GOO := Color(0.64, 0.68, 0.2)
const GOO_DARK := Color(0.2, 0.25, 0.06)
const GOO_LIGHT := Color(0.86, 0.9, 0.46)
const DIRECT_DAMAGE := 12.0

var start := Vector2.ZERO
var target := Vector2.ZERO
var _flight := 0.7
var _arc := 40.0
var _t := 0.0
var _trail: Array[Vector2] = []

static var _glob: Texture2D


static func launch(from: Vector2, to: Vector2) -> void:
	var s := ZombieSpit.new()
	s.start = from
	s.target = to
	WeaponFX.overlay.add_child(s)


## Seconds a glob flies over a distance (the spitter aims with it).
static func flight_time(dist: float) -> float:
	return clampf(dist / 380.0, 0.35, 0.85)


## This copy's player (acid only burns the player of the copy it is on, so
## every player is burned once, by their own copy).
static func local_player() -> Player:
	if NetGame.instance:
		return NetGame.instance.local_player
	return null


static func pool(pos: Vector2, size := 1.0) -> void:
	var d := WeaponFX.decals()
	if d == null:
		return
	var p := AcidPool.new()
	p.size = size
	d.add_child(p)
	p.global_position = pos


func _ready() -> void:
	if _glob == null:
		_glob = PixelArt.disc(3, GOO, GOO_DARK, GOO_LIGHT)
	var dist := start.distance_to(target)
	_flight = ZombieSpit.flight_time(dist)
	_arc = 26.0 + dist * 0.14


func _process(delta: float) -> void:
	_t += delta / _flight
	if _t >= 1.0:
		_burst()
		return
	_trail.push_front(_air_pos())
	if _trail.size() > 7:
		_trail.pop_back()
	queue_redraw()


func _ground_pos() -> Vector2:
	return start.lerp(target, _t)


func _air_pos() -> Vector2:
	return _ground_pos() - Vector2(0, sin(_t * PI) * _arc)


func _burst() -> void:
	WeaponFX.blood(target + Vector2(0, -4), Vector2.UP, GOO, 14, 0.8)
	WeaponFX.flash_light(target, 0.9, 1.4, Color(0.7, 1.0, 0.25), 0.25)
	# Each copy checks its own player (the glob flies on every copy).
	var player := ZombieSpit.local_player()
	if player and player.is_standing() and player.global_position.distance_to(target) < Tuning.SPIT_DIRECT_RADIUS:
		# Only when the hit lands (a slide's invulnerability dodges the goo too).
		if player.take_damage(DIRECT_DAMAGE, (player.global_position - start).normalized()):
			player.make_stink()
	pool(target)
	queue_free()


func _draw() -> void:
	# Ground shadow under the glob.
	var g := PixelArt.snap(_ground_pos())
	draw_rect(Rect2(g - Vector2(4, 2), Vector2(8, 4)), Color(0, 0, 0, 0.3))
	# Dripping trail: pixels that shrink and fade.
	for i in _trail.size():
		var k := 1.0 - float(i) / _trail.size()
		var s := 4.0 if k > 0.5 else 2.0
		draw_rect(Rect2(PixelArt.snap(_trail[i]) - Vector2(s, s) / 2.0, Vector2(s, s)), Color(GOO, 0.7 * k))
	# Glob.
	var p := PixelArt.snap(_air_pos())
	draw_texture(_glob, p - _glob.get_size() / 2.0)


## Acid pool on the ground: a lumpy dark-rimmed puddle with popping bubbles and
## a faint green glow. Hurts and slows the player inside it.
class AcidPool extends Node2D:
	const LIFE := Tuning.SPIT_POOL_LIFE
	const RADIUS := 26.0
	const TICK_DAMAGE := 4.0

	var size := 1.0
	var _t := 0.0
	var _tex: Texture2D
	var _bubbles: Array = []      # [pos, age, max size]
	var _bubble_t := 0.0
	var _light: PointLight2D

	func _ready() -> void:
		_tex = PixelArt.puddle(int(15.0 * size), ZombieSpit.GOO, ZombieSpit.GOO_DARK, ZombieSpit.GOO_LIGHT, randi())
		_light = PointLight2D.new()
		_light.texture = WeaponFX.light_texture()
		_light.color = Color(0.65, 1.0, 0.2)
		_light.energy = 0.0
		_light.texture_scale = 0.9 * size
		add_child(_light)

	func _process(delta: float) -> void:
		_t += delta
		if _t >= LIFE:
			queue_free()
			return
		var grow := minf(_t / 0.2, 1.0)
		var fade := clampf((LIFE - _t) / 0.9, 0.0, 1.0)
		scale = Vector2.ONE * (0.4 + 0.6 * grow)
		modulate.a = fade
		_light.energy = 0.45 * fade * (0.85 + 0.15 * sin(_t * 6.0))
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble_t = randf_range(0.08, 0.2)
			var a := randf() * TAU
			var r := randf() * RADIUS * size * 0.65
			_bubbles.append([Vector2(cos(a) * r, sin(a) * r * 0.55), 0.0, randf_range(1.5, 3.2)])
		for b in _bubbles:
			b[1] += delta
		_bubbles = _bubbles.filter(func(b: Array) -> bool: return b[1] < 0.45)
		_hurt_player()
		queue_redraw()

	func _hurt_player() -> void:
		var player := ZombieSpit.local_player()
		if player == null or not player.is_standing() or _t > LIFE - 0.6:
			return
		var d := player.global_position - global_position
		var r := RADIUS * size * 0.85
		if (d.x * d.x) / (r * r) + (d.y * d.y) / (r * r * 0.3) <= 1.0:
			player.apply_slow(Tuning.SPIT_SLOW_FACTOR, Tuning.SPIT_SLOW_LINGER)
			player.take_damage(TICK_DAMAGE, Vector2.ZERO, &"acid")

	func _draw() -> void:
		draw_texture(_tex, (-_tex.get_size() / 2.0).round(), Color(1, 1, 1, 0.9))
		for b in _bubbles:
			var k: float = b[1] / 0.45
			var c := PixelArt.snap(b[0])
			var r := 2.0 if k < 0.5 else 4.0
			var col := Color(ZombieSpit.GOO_LIGHT, 1.0 - k * 0.6)
			if k < 0.8:
				# Bubble: a tiny pixel ring that grows.
				for o in [Vector2(-r, 0), Vector2(r, 0), Vector2(0, -r), Vector2(0, r)]:
					draw_rect(Rect2(c + o - Vector2.ONE, Vector2(2, 2)), col)
			else:
				# Pop: two specks.
				draw_rect(Rect2(c + Vector2(-6, -2), Vector2(2, 2)), col)
				draw_rect(Rect2(c + Vector2(4, -2), Vector2(2, 2)), col)
