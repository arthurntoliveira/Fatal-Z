@tool
class_name MysteryBoxSpawn
extends Marker2D
## Marks a possible Mystery Box spawn location.
## The spot is a worn, ghostly paint mark on the ground (a broken dashed
## frame with a "?"), slowly pulsing, with a few motes drifting up out of it.
## The Mystery Box (scripts/rounds/mystery_box.gd) sits on one of the spots
## of the map; the marks show where else it may go.

## Unique id of the spot (e.g. "box_plaza").
@export var spot_id: StringName = &""
## Human-readable name of the point of interest.
@export var display_name: String = ""
## Spot where the box appears at the start of a match.
@export var is_initial_spawn: bool = false

const PAINT := Color(0.55, 0.9, 0.86)
const CELL := 2.0               # one art pixel in world px
const HALF := Vector2(48, 24)   # 2x1 tiles
## "?" glyph, 5x7 art pixels.
const GLYPH := [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]

var _t := 0.0
var _mark: Node2D


func _ready() -> void:
	add_to_group(&"mystery_box_spawns", true)
	# Paint glows faintly in the dark (not darkened by the night tint).
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	# The mark lies on the ground: in game it moves to the map decal layer, so
	# characters walk over it instead of behind it.
	_mark = Node2D.new()
	_mark.name = "Mark"
	_mark.material = mat
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	if not Engine.is_editor_hint():
		_add_motes(mat)
		_move_mark_to_ground.call_deferred()


func _move_mark_to_ground() -> void:
	var scene := get_tree().current_scene
	var decals := scene.find_child("Decals", true, false) if scene else null
	if decals:
		_mark.reparent(decals)


## Hides the mark and its motes (spots that belong to another map).
func hide_mark() -> void:
	visible = false
	if is_instance_valid(_mark):
		_mark.visible = false


func _exit_tree() -> void:
	if is_instance_valid(_mark) and _mark.get_parent() != self:
		_mark.queue_free()


func _process(delta: float) -> void:
	_t += delta
	if is_instance_valid(_mark):
		_mark.queue_redraw()


func _draw_mark() -> void:
	var a := 0.72 + 0.16 * sin(_t * 1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Broken dashed frame: dashes of 3 pixels, worn away here and there.
	var w := int(HALF.x * 2.0 / CELL)
	var h := int(HALF.y * 2.0 / CELL)
	for i in w:
		for edge in [0, h - 1]:
			if i % 5 < 3 and rng.randf() > 0.12:
				_px(Vector2(i, edge), Color(PAINT, a * rng.randf_range(0.6, 1.0)))
	for j in h:
		for edge in [0, w - 1]:
			if j % 5 < 3 and rng.randf() > 0.12:
				_px(Vector2(edge, j), Color(PAINT, a * rng.randf_range(0.6, 1.0)))
	# Solid corner brackets.
	for c in [Vector2(0, 0), Vector2(w - 1, 0), Vector2(0, h - 1), Vector2(w - 1, h - 1)]:
		var sx := 1.0 if c.x == 0 else -1.0
		var sy := 1.0 if c.y == 0 else -1.0
		for k in 4:
			_px(c + Vector2(sx * k, 0), Color(PAINT, a * 1.3))
			_px(c + Vector2(0, sy * k), Color(PAINT, a * 1.3))
	# "?" painted in the middle, 2x2 art pixels per glyph pixel, with drips.
	var origin := Vector2(w / 2.0 - 5.0, h / 2.0 - 7.0).floor()
	# Dark backing first (one pixel down-right), so the sign reads on lit ground.
	for pass_index in 2:
		var offset := Vector2.ONE if pass_index == 0 else Vector2.ZERO
		var col := Color(0.02, 0.05, 0.06, 0.6) if pass_index == 0 else Color(PAINT.lightened(0.35), a * 1.4)
		for y in GLYPH.size():
			for x in 5:
				if GLYPH[y][x] == "#":
					for oy in 2:
						for ox in 2:
							_px(origin + offset + Vector2(x * 2 + ox, y * 2 + oy), col)
	_px(origin + Vector2(4, 14), Color(PAINT, a * 0.9))
	_px(origin + Vector2(4, 15), Color(PAINT, a * 0.5))
	_px(origin + Vector2(7, 8), Color(PAINT, a * 0.7))


func _px(cell: Vector2, color: Color) -> void:
	_mark.draw_rect(Rect2(cell * CELL - HALF, Vector2(CELL, CELL)), Color(color, clampf(color.a, 0.0, 1.0)))


## A few pale motes rising from the mark.
func _add_motes(mat: Material) -> void:
	var p := CPUParticles2D.new()
	p.name = "Motes"
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	p.texture = ImageTexture.create_from_image(img)
	p.amount = 10
	p.lifetime = 2.8
	p.preprocess = 2.8
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = HALF * 0.9
	p.direction = Vector2.UP
	p.spread = 15.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 12.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(PAINT, 0.0))
	ramp.add_point(0.3, Color(PAINT, 0.7))
	ramp.set_color(ramp.get_point_count() - 1, Color(PAINT, 0.0))
	p.color_ramp = ramp
	p.material = mat
	add_child(p)
