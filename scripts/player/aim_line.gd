extends Node2D
## Linha tracejada da ponta da arma (Muzzle) até o cursor, indicando a mira.
## O comportamento é o do protótipo: começa um pouco à frente do cano, vai até
## o cursor e é cortada na borda da tela.
##
## Melhorias desta versão: é desenhada na TELA (fica dentro de um CanvasLayer),
## então fica nítida em qualquer zoom e não escurece com a noite/neblina.
## Os traços também somem aos poucos perto do cursor.

@export var color: Color = Color(1.0, 1.0, 1.0, 0.6)
## Espessura e tamanho dos traços, em pixels de tela (base 1280x720).
@export var width: float = 2.0
@export var dash_length: float = 10.0
@export var gap_length: float = 8.0
## Distância (px de tela) da ponta do cano onde a linha começa.
@export var start_offset: float = 6.0
## Opacidade do último traço (perto do cursor), relativa à cor.
@export_range(0.0, 1.0) var end_fade: float = 0.35
## Origem da linha (o Muzzle da arma). Vazio = não desenha.
@export var muzzle: Node2D


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Arma escondida (ex.: morte) = sem linha.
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
		draw_line(origin + direction * d, origin + direction * d2, c, width, true)
		d += step


## Distância de origin até a borda da tela na direção dada.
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
