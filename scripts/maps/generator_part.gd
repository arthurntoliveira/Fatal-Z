@tool
extends Node2D
## Ground pickups use the same two-pixel grid as the generator.
## They bob a pixel over their shadow with a twinkling glint and a faint
## pulsing ring, so they can be found in the dark; taking one (collect_fx(),
## on every copy) lifts a fading copy of it off the ground with a few sparks.

@export var part: CityPower.Part = CityPower.Part.FUSE:
	set(value):
		part = value
		queue_redraw()

const OUTLINE := Color("272d2c")
const STEEL := Color("adada0")
const BRASS := Color("d1a85e")
const GLINT := Color("ffedb6")

var _t := 0.0


func _ready() -> void:
	add_to_group(&"generator_parts")
	_t = randf() * 10.0
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()


## Taken: a copy of the part rises and fades, with warm sparks.
func collect_fx() -> void:
	var ghost := Node2D.new()
	ghost.material = material
	ghost.texture_filter = texture_filter
	ghost.position = position
	var which := part
	ghost.draw.connect(func() -> void:
		ghost.draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
		paint(ghost, which, 0.0))
	get_parent().add_child(ghost)
	var t := ghost.create_tween().set_parallel(true)
	t.tween_property(ghost, "position:y", position.y - 30.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(ghost, "scale", Vector2.ONE * 1.25, 0.45)
	t.tween_property(ghost, "modulate:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(ghost.queue_free)
	WeaponFX.sparks(global_position + Vector2(0, -10), Vector2.UP, 9, 90.0, 0.4, GLINT)
	WeaponFX.flash_light(global_position, 1.0, 1.0, BRASS, 0.35)


func interact_point() -> Vector2:
	return global_position


func interact_radius() -> float:
	return 46.0


func interact_prompt() -> Dictionary:
	if not visible or not NetGame.instance or part in NetGame.instance.power.collected:
		return {}
	return {"text": "TAKE THE %s  ·  GENERATOR PART" % CityPower.PART_NAMES[part]}


func interact(actor: Player) -> void:
	var hub := NetGame.instance
	if hub and hub.power.can_use(actor, interact_point(), interact_radius()):
		hub.power.collect(part)


func _draw() -> void:
	# A faint ring pulses on the ground around it.
	var pulse := fposmod(_t * 0.6, 1.0)
	if not Engine.is_editor_hint():
		PixelArt.ring(self, Vector2(0, -2), 14.0 + pulse * 14.0, Color(BRASS, (1.0 - pulse) * 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	draw_rect(Rect2(-8, -1, 17, 3), Color(0.08, 0.07, 0.06, 0.48))
	# Bobs a pixel over its shadow.
	var lift := -1.0 if fposmod(_t, 1.4) < 0.7 else 0.0
	paint(self, part, lift)
	# A small warm glint marks salvage even when the street lights are off;
	# every few seconds it flares into a star.
	var flare := maxf(0.0, 1.0 - absf(fposmod(_t, 2.2) - 0.3) / 0.3)
	var g := Vector2(11, -12 + lift)
	var arm := 2.0 + roundf(flare * 2.0)
	draw_line(g + Vector2(-arm, 0), g + Vector2(arm, 0), BRASS.lerp(GLINT, flare), 1)
	draw_line(g + Vector2(0, -arm), g + Vector2(0, arm), GLINT, 1)


## The part itself, in art pixels (2 world px), raised by lift.
static func paint(item: CanvasItem, which: int, lift: float) -> void:
	var r := func(x: float, y: float, w: float, h: float, c: Color, filled := true, width := -1.0) -> void:
		item.draw_rect(Rect2(x, y + lift, w, h), c, filled, width)
	match which:
		CityPower.Part.FUSE:
			r.call(-9, -6, 18, 6, OUTLINE)
			r.call(-6, -5, 12, 4, Color("659294"))
			item.draw_line(Vector2(-5, -3 + lift), Vector2(5, -3 + lift), Color("eace89"), 1.0)
			for x in [-9, 6]:
				r.call(x, -7, 4, 8, BRASS)
				r.call(x, -7, 3, 2, Color("eee1b9"))
		CityPower.Part.WIRING:
			for x in [-6, -2, 2]:
				r.call(x, -7, 8, 7, OUTLINE, false, 2)
				r.call(x, -8, 8, 7, Color("ad6845"), false, 1)
			r.call(-2, -9, 3, 10, Color("6e8274"))
			r.call(8, -4, 4, 2, BRASS)
		CityPower.Part.BELT:
			var loop := PackedVector2Array()
			for v in [Vector2(-9, -3), Vector2(-5, -8), Vector2(4, -9), Vector2(9, -5),
					Vector2(6, -1), Vector2(-4, 0), Vector2(-9, -3)]:
				loop.append(v + Vector2(0, lift))
			item.draw_polyline(loop, OUTLINE, 3)
			item.draw_polyline(loop, Color("8e806a"), 1)
			for x in [-3, 0, 3]:
				r.call(x, -8, 1, 2, STEEL)
		CityPower.Part.FILTER:
			r.call(-3, -12, 5, 3, BRASS)
			r.call(-6, -10, 12, 10, OUTLINE)
			r.call(-5, -9, 10, 7, Color("b2794e"))
			for x in [-4, -1, 2]:
				r.call(x, -8, 1, 6, Color("e0c49b"))
			r.call(-6, -2, 12, 2, STEEL)
