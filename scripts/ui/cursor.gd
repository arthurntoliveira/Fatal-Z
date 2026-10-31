extends CanvasLayer
## Mira do jogo (cursor animado), adaptada do protótipo. Registrada como
## autoload "Cursor": chame Cursor.pulse() ou Cursor.set_reload_progress(...).
##
## - Esconde o cursor do sistema e o prende dentro da janela.
## - A animação toca uma vez a cada pulse() (no protótipo: a cada disparo).
## - Anel de recarga em volta da mira (set_reload_progress).
## Para trocar a mira: abra scenes/ui/cursor.tscn e escolha em "crosshair".

const SHEET: Texture2D = preload("res://assets/ui/cursor/crosshairs.png")
const FRAME_SIZE := Vector2i(64, 64)
## Quadros de cada mira (uma mira por linha do sprite sheet).
const FRAME_COUNTS: Array[int] = [3, 3, 6, 4, 5, 3, 4, 3, 5]

## Mira usada no jogo inteiro (na ordem das linhas do sprite sheet).
@export_enum("Cruz pequena", "Três pontos", "Cruz grande", "Pontos em cruz", "Setas < · >",
		"Círculo grande", "Anel com ponto", "X", "Colchetes [ · ]") var crosshair: int = 0:
	set = set_crosshair
@export var fps: float = 10.0
## Escala da mira. O protótipo rodava a 640x360; este projeto roda a 1280x720,
## então 2x mantém o mesmo tamanho na tela.
@export var cursor_scale: float = 2.0

@export_group("Anel de recarga")
@export var reload_ring_radius: float = 22.0
@export var reload_ring_width: float = 3.0
@export var reload_ring_color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var reload_ring_background: Color = Color(0.0, 0.0, 0.0, 0.5)

var _reload_progress := -1.0 ## -1 = sem recarga

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var reload_ring: Node2D = $ReloadRing


func _ready() -> void:
	# Continua desenhando a mira com o jogo pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Esconde o cursor do sistema e o prende dentro da janela do jogo.
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	sprite.sprite_frames = _build_frames()
	sprite.scale = Vector2.ONE * cursor_scale
	sprite.animation_finished.connect(sprite.stop)
	reload_ring.draw.connect(_draw_reload_ring)
	set_crosshair(crosshair)


func _process(_delta: float) -> void:
	# Arredonda para o pixel: a mira não "borra" entre dois pixels.
	sprite.position = get_viewport().get_mouse_position().round()
	reload_ring.position = sprite.position


## Toca a animação da mira uma vez (chamar a cada disparo).
func pulse() -> void:
	# O quadro 0 é a mira em repouso; começa no 1 para a resposta ser imediata.
	sprite.play()
	sprite.frame = 1


## Progresso da recarga em volta da mira: 0..1; negativo esconde o anel.
func set_reload_progress(progress: float) -> void:
	_reload_progress = progress
	reload_ring.queue_redraw()


func _draw_reload_ring() -> void:
	if _reload_progress < 0.0:
		return
	reload_ring.draw_arc(Vector2.ZERO, reload_ring_radius, 0.0, TAU, 48,
		reload_ring_background, reload_ring_width, true)
	# Começa no topo e enche no sentido horário.
	var end_angle := -PI / 2.0 + TAU * clampf(_reload_progress, 0.0, 1.0)
	reload_ring.draw_arc(Vector2.ZERO, reload_ring_radius, -PI / 2.0, end_angle, 48,
		reload_ring_color, reload_ring_width, true)


func _notification(what: int) -> void:
	# Fora do foco o sistema mostra o próprio cursor; evita uma mira "parada" na tela.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		visible = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		visible = true


func set_crosshair(index: int) -> void:
	crosshair = clampi(index, 0, FRAME_COUNTS.size() - 1)
	if is_node_ready():
		sprite.animation = _animation_name(crosshair)
		sprite.stop()


func _build_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for row in FRAME_COUNTS.size():
		var animation := _animation_name(row)
		frames.add_animation(animation)
		frames.set_animation_speed(animation, fps)
		frames.set_animation_loop(animation, false)
		for column in FRAME_COUNTS[row]:
			var atlas := AtlasTexture.new()
			atlas.atlas = SHEET
			atlas.region = Rect2(Vector2(column, row) * Vector2(FRAME_SIZE), FRAME_SIZE)
			frames.add_frame(animation, atlas)
	return frames


func _animation_name(index: int) -> StringName:
	return StringName("crosshair_%d" % index)
