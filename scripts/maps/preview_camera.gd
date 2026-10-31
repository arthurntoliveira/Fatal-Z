extends Camera2D
## Câmera livre só para inspecionar o mapa (não é a câmera do jogador).
## WASD / setas: mover   |   Roda do mouse ou Q/E: zoom   |   Shift: mais rápido
## Botão do meio do mouse: arrastar

@export var pan_speed: float = 900.0
@export var min_zoom: float = 0.25
@export var max_zoom: float = 3.0

var _dragging := false


func _ready() -> void:
	# Usa os limites definidos no próprio mapa, se existirem.
	var tl := get_node_or_null(^"../City/Markers/CameraLimitTopLeft") as Node2D
	var br := get_node_or_null(^"../City/Markers/CameraLimitBottomRight") as Node2D
	if tl and br:
		limit_left = int(tl.global_position.x)
		limit_top = int(tl.global_position.y)
		limit_right = int(br.global_position.x)
		limit_bottom = int(br.global_position.y)
	var spawn := get_node_or_null(^"../City/Markers/PlayerSpawn") as Node2D
	if spawn:
		position = spawn.global_position


func _process(delta: float) -> void:
	var dir := Vector2(
		Input.get_axis(&"ui_left", &"ui_right"),
		Input.get_axis(&"ui_up", &"ui_down"))
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	if Input.is_physical_key_pressed(KEY_W): dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S): dir.y += 1
	var speed := pan_speed * (2.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	position += dir.limit_length(1.0) * speed * delta / zoom.x
	if Input.is_physical_key_pressed(KEY_Q): _zoom_by(1.0 - delta * 1.5)
	if Input.is_physical_key_pressed(KEY_E): _zoom_by(1.0 + delta * 1.5)
	_clamp_to_limits()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom_by(1.1)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom_by(1.0 / 1.1)
			MOUSE_BUTTON_MIDDLE: _dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		position -= event.relative / zoom.x


func _zoom_by(f: float) -> void:
	var z := clampf(zoom.x * f, min_zoom, max_zoom)
	zoom = Vector2(z, z)


func _clamp_to_limits() -> void:
	var half := get_viewport_rect().size * 0.5 / zoom.x
	var lo := Vector2(limit_left, limit_top) + half
	var hi := Vector2(limit_right, limit_bottom) - half
	position.x = clampf(position.x, minf(lo.x, hi.x), maxf(lo.x, hi.x))
	position.y = clampf(position.y, minf(lo.y, hi.y), maxf(lo.y, hi.y))
