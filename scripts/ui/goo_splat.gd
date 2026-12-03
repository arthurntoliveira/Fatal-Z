class_name GooSplat
extends Control
## Spitter goo on the screen: a direct hit covers the view with thick green
## goo, so the player cannot see the street. It stays nearly opaque for
## Tuning.SPIT_SCREEN_HOLD seconds, then runs down and thins out until it is
## gone at Tuning.SPIT_SCREEN_TIME. It is drawn under the HUD (health, ammo
## and prompts stay readable), over the world. The HUD owns one (group
## "goo_splat"); ZombieSpit calls splat() on this copy's player's screen.

const GOO := Color(0.36, 0.55, 0.06)
const GOO_DARK := Color(0.16, 0.27, 0.02)
const GOO_LIGHT := Color(0.62, 0.82, 0.22)
## Screen pixels per goo "pixel" (it is drawn chunky, like the rest of the art).
const CELL := 8.0

## [center (px), radius (px), drip length (px), how fast it slides down]
var _blobs: Array = []
var _t := 0.0
## The goo is painted solid into one group, and the group is drawn see-through
## as a whole: where blobs overlap it does not get any thicker.
var _group := CanvasGroup.new()
var _canvas := Node2D.new()


func _ready() -> void:
	add_to_group(&"goo_splat")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_child(_group)
	_group.add_child(_canvas)
	_canvas.draw.connect(_paint)


## A direct hit: the screen is covered again (fresh goo over the old).
func splat() -> void:
	var view := get_viewport_rect().size
	_t = 0.0
	_blobs.clear()
	# Big blobs on a jittered grid over the whole view: together they leave
	# only small gaps (fewer and smaller with less SPIT_SCREEN_COVER).
	var cols := 4
	var rows := 3
	var cell := Vector2(view.x / cols, view.y / rows)
	var radius := cell.length() * 0.62 * Tuning.SPIT_SCREEN_COVER
	for y in rows:
		for x in cols:
			var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * cell + Vector2(randf_range(-0.2, 0.2) * cell.x, randf_range(-0.2, 0.2) * cell.y)
			_blobs.append([c, radius * randf_range(0.85, 1.1), randf_range(60.0, 180.0), randf_range(20.0, 60.0)])
	# A few smaller splashes over the seams.
	for k in 6:
		var c := Vector2(randf() * view.x, randf() * view.y)
		_blobs.append([c, radius * randf_range(0.3, 0.5), randf_range(30.0, 120.0), randf_range(30.0, 80.0)])
	visible = true
	_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _t >= Tuning.SPIT_SCREEN_TIME:
		visible = false
		_blobs.clear()
		return
	_redraw()


func _redraw() -> void:
	_group.self_modulate.a = amount()
	_canvas.queue_redraw()


## How opaque the goo is now: held, then thinning out to nothing.
func amount() -> float:
	if not visible:
		return 0.0
	var hold := minf(Tuning.SPIT_SCREEN_HOLD, Tuning.SPIT_SCREEN_TIME)
	if _t <= hold:
		return Tuning.SPIT_SCREEN_ALPHA
	var k := clampf((_t - hold) / maxf(Tuning.SPIT_SCREEN_TIME - hold, 0.01), 0.0, 1.0)
	return Tuning.SPIT_SCREEN_ALPHA * (1.0 - k * k * (3.0 - 2.0 * k))


func _paint() -> void:
	if amount() <= 0.0:
		return
	var a := 1.0
	# After the hold the goo runs down the screen and the blobs shrink, so the
	# view comes back bit by bit.
	var run := maxf(_t - Tuning.SPIT_SCREEN_HOLD, 0.0)
	var shrink := 1.0 - 0.45 * clampf(run / maxf(Tuning.SPIT_SCREEN_TIME - Tuning.SPIT_SCREEN_HOLD, 0.01), 0.0, 1.0)
	for b in _blobs:
		var c: Vector2 = (b[0] as Vector2) + Vector2(0, float(b[3]) * run)
		_disc(c, float(b[1]) * shrink + CELL, Color(GOO_DARK, a))
	for b in _blobs:
		var c: Vector2 = (b[0] as Vector2) + Vector2(0, float(b[3]) * run)
		var r: float = float(b[1]) * shrink
		_disc(c, r, Color(GOO, a))
		_disc(c + Vector2(-r * 0.35, -r * 0.4), r * 0.18, Color(GOO_LIGHT, a * 0.7))
		# Drips running down from the bottom of the blob.
		var drip: float = float(b[2]) * minf(_t / 1.2, 1.0) + float(b[3]) * run * 0.5
		for i in 3:
			var x := c.x + (i - 1) * r * 0.5
			var top := c.y + r * 0.75
			var h := roundf(drip * (0.5 + 0.3 * i) / CELL) * CELL
			_canvas.draw_rect(Rect2(_snap(Vector2(x, top)), Vector2(CELL * 2.0, h)), Color(GOO, a))
			_canvas.draw_rect(Rect2(_snap(Vector2(x - CELL * 0.5, top + h)), Vector2(CELL * 3.0, CELL * 2.0)), Color(GOO_DARK, a))


## A chunky disc made of CELL rows.
func _disc(c: Vector2, r: float, col: Color) -> void:
	var n := ceili(r / CELL)
	for y in range(-n, n + 1):
		var w := roundf(sqrt(maxf(float(n * n - y * y), 0.0)))
		_canvas.draw_rect(Rect2(_snap(c + Vector2(-w * CELL, y * CELL)), Vector2((w * 2.0 + 1.0) * CELL, CELL)), col)


func _snap(p: Vector2) -> Vector2:
	return (p / CELL).floor() * CELL
