class_name SyringeFX
extends Node2D
## Raise a colored syringe, inject into the other arm, press the plunger,
## then lower it. Drawn at the character's original pixel scale.

var progress := 0.0
var color := Color.WHITE


func pose(value: float, facing: float, pixel_scale: float, tint: Color) -> void:
	progress = clampf(value, 0.0, 1.0)
	color = tint
	scale = Vector2(-1.0 if facing < 0.0 else 1.0, 1.0) * pixel_scale
	visible = true
	queue_redraw()


func _draw() -> void:
	var raise := smoothstep(0.0, 0.3, progress)
	var lower := smoothstep(0.78, 1.0, progress)
	var reach := raise * (1.0 - lower)
	var hand := Vector2(14, -5).lerp(Vector2(5, -14), reach).round()
	var arm := Vector2(-4, -13)
	var skin := Color("8b433b")
	var edge := Color("311d28")
	draw_line(Vector2(-6, -12), arm, edge, 5.0)
	draw_line(Vector2(-6, -12), arm, skin, 3.0)
	draw_line(Vector2(5, -11), hand, edge, 5.0)
	draw_line(Vector2(5, -11), hand, skin, 3.0)
	draw_set_transform(hand, -0.12 * reach)
	# Needle points toward the exposed arm; liquid drains as the plunger moves.
	draw_line(Vector2(-10, 0), Vector2(-7, 0), Color("d9e6e9"), 1.0)
	draw_rect(Rect2(-7, -3, 9, 6), edge)
	draw_rect(Rect2(-6, -2, 7, 4), Color("c5e2dc"))
	var dose := 1.0 - smoothstep(0.4, 0.73, progress)
	draw_rect(Rect2(-6, -1, maxf(1.0, 6.0 * dose), 2), color)
	draw_line(Vector2(-4, -2), Vector2(-4, -1), edge)
	draw_line(Vector2(-2, -2), Vector2(-2, -1), edge)
	var piston := 4.0 - smoothstep(0.4, 0.73, progress) * 3.0
	draw_line(Vector2(1, 0), Vector2(piston, 0), Color("d9e6e9"), 2.0)
	draw_rect(Rect2(piston, -3, 2, 6), color.lightened(0.3))
	draw_rect(Rect2(0, 2, 4, 3), edge)
	draw_rect(Rect2(1, 2, 3, 2), skin)
	draw_set_transform(Vector2.ZERO)
