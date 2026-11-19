@tool
extends Node2D
## Ground pickups use the same two-pixel grid as the generator.

@export var part: CityPower.Part = CityPower.Part.FUSE:
	set(value):
		part = value
		queue_redraw()

const OUTLINE := Color("272d2c")
const STEEL := Color("adada0")
const BRASS := Color("d1a85e")


func _ready() -> void:
	add_to_group(&"generator_parts")
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")


func interact_point() -> Vector2:
	return global_position


func interact_radius() -> float:
	return 46.0


func interact_prompt() -> Dictionary:
	if not visible or not NetGame.instance or part in NetGame.instance.power.collected:
		return {}
	return {"text": "TAKE %s / GENERATOR PART" % CityPower.PART_NAMES[part]}


func interact(actor: Player) -> void:
	var hub := NetGame.instance
	if hub and hub.power.can_use(actor, interact_point(), interact_radius()):
		hub.power.collect(part)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	draw_rect(Rect2(-8, -1, 17, 3), Color(0.08, 0.07, 0.06, 0.48))
	match part:
		CityPower.Part.FUSE:
			draw_rect(Rect2(-9, -6, 18, 6), OUTLINE)
			draw_rect(Rect2(-6, -5, 12, 4), Color("659294"))
			draw_line(Vector2(-5, -3), Vector2(5, -3), Color("eace89"), 1.0)
			for x in [-9, 6]:
				draw_rect(Rect2(x, -7, 4, 8), BRASS)
				draw_rect(Rect2(x, -7, 3, 2), Color("eee1b9"))
		CityPower.Part.WIRING:
			for x in [-6, -2, 2]:
				draw_rect(Rect2(x, -7, 8, 7), OUTLINE, false, 2)
				draw_rect(Rect2(x, -8, 8, 7), Color("ad6845"), false, 1)
			draw_rect(Rect2(-2, -9, 3, 10), Color("6e8274"))
			draw_rect(Rect2(8, -4, 4, 2), BRASS)
		CityPower.Part.BELT:
			var loop := PackedVector2Array([Vector2(-9, -3), Vector2(-5, -8), Vector2(4, -9),
				Vector2(9, -5), Vector2(6, -1), Vector2(-4, 0), Vector2(-9, -3)])
			draw_polyline(loop, OUTLINE, 3)
			draw_polyline(loop, Color("8e806a"), 1)
			for x in [-3, 0, 3]:
				draw_rect(Rect2(x, -8, 1, 2), STEEL)
		CityPower.Part.FILTER:
			draw_rect(Rect2(-3, -12, 5, 3), BRASS)
			draw_rect(Rect2(-6, -10, 12, 10), OUTLINE)
			draw_rect(Rect2(-5, -9, 10, 7), Color("b2794e"))
			for x in [-4, -1, 2]:
				draw_rect(Rect2(x, -8, 1, 6), Color("e0c49b"))
			draw_rect(Rect2(-6, -2, 12, 2), STEEL)
	# A small warm glint marks salvage even when the street lights are off.
	draw_line(Vector2(9, -12), Vector2(13, -12), BRASS, 1)
	draw_line(Vector2(11, -14), Vector2(11, -10), Color("ffedb6"), 1)
