extends Node2D
## Dashed line from the gun tip (Muzzle) to the cursor, showing where you aim.
## Same behavior as the prototype: starts slightly ahead of the barrel, goes to
## the cursor and is clipped at the screen edge.
##
## Improvements in this version: it is drawn in SCREEN space (inside a CanvasLayer),
## so it stays crisp at any zoom and is not darkened by the night tint / fog.
## The dashes also fade out near the cursor. Dashes are drawn as pixel squares
## on a 2 px grid (same as the crosshair pixels).

@export var color: Color = Color(1.0, 1.0, 1.0, 0.6)
## Dash width and length, in screen pixels (1280x720 base).
@export var width: float = 2.0
@export var dash_length: float = 10.0
@export var gap_length: float = 8.0
## Distance (screen px) from the barrel tip where the line starts.
@export var start_offset: float = 6.0
## Opacity of the last dash (near the cursor), relative to the color.
@export_range(0.0, 1.0) var end_fade: float = 0.35
## Line origin (the gun Muzzle). Empty = nothing is drawn.
@export var muzzle: Node2D


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Hidden gun (e.g. death) = no line.
	if muzzle == null or not muzzle.is_visible_in_tree():
		return
	var origin := muzzle.get_global_transform_with_canvas().origin
	var target := get_viewport().get_mouse_position() - origin
	var distance := target.length()
	if distance <= start_offset:
		return
	var direction := target / distance
	var end_distance := minf(distance, _distance_to_view_edge(origin, direction))
	if end_distance <= start_offset:
		return

	var step := dash_length + gap_length
	var d := start_offset
	while d < end_distance:
		var d2 := minf(d + dash_length, end_distance)
		var t := (d - start_offset) / maxf(end_distance - start_offset, 1.0)
		var c := Color(color, color.a * lerpf(1.0, end_fade, t))
		PixelArt.line(self, origin + direction * d, origin + direction * d2, c, width)
		d += step


## Distance from origin to the screen edge in the given direction.
func _distance_to_view_edge(origin: Vector2, direction: Vector2) -> float:
	var view := get_viewport().get_visible_rect()
	var result := INF
	if direction.x > 0.0:
		result = minf(result, (view.end.x - origin.x) / direction.x)
	elif direction.x < 0.0:
		result = minf(result, (view.position.x - origin.x) / direction.x)
	if direction.y > 0.0:
		result = minf(result, (view.end.y - origin.y) / direction.y)
	elif direction.y < 0.0:
		result = minf(result, (view.position.y - origin.y) / direction.y)
	return result
