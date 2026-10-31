class_name Player
extends CharacterBody2D
## Movimentação do player (top-down, 8 direções) + mira pelo mouse + slide.
## Sem combate, vida ou outras mecânicas por enquanto.
##
## Mira (como no protótipo): o personagem sempre olha para o cursor e o pivô
## da arma (AimPivot) gira 360° apontando para ele. A linha de mira sai do
## Muzzle; a câmera avança na direção da mira (ver player_camera.gd).
##
## Slide (como no protótipo, sem cargas/recarga): dispara na direção das
## teclas, começa rápido e vai perdendo velocidade até voltar a correr.
## Pode ser encadeado no meio de outro slide: muda a direção e acelera.
## Durante o slide o corpo olha para onde desliza. Efeitos em slide_fx.gd.
##
## Controles: WASD ou setas; mouse para mirar; Espaço para o slide.

enum State { MOVE, SLIDE }

## Velocidade máxima em px/s (1 tile = 48 px).
@export var max_speed: float = 240.0
## Aceleração e frenagem em px/s². Valores altos = resposta mais "seca".
@export var acceleration: float = 2400.0
@export var friction: float = 3000.0
## Escala do sprite (o desenho original tem 32x32 px). Definida: 1.75.
@export_range(0.5, 4.0, 0.25) var visual_scale: float = 1.75:
	set(value):
		visual_scale = value
		_apply_scale()
## Distância do ombro (AimPivot) até a ponta da arma (Muzzle), em px do
## desenho original (é multiplicada pela escala). Protótipo: 12 px.
@export var muzzle_distance: float = 13.7
## Se verdadeiro, começa no Marker "PlayerSpawn" do mapa (grupo player_spawn).
@export var use_map_spawn: bool = true

## Valores do protótipo multiplicados por 1.6 (a corrida aqui é 240 contra 150
## lá), então o slide tem a mesma duração e a mesma sensação.
@export_group("Slide")
## Velocidade inicial do slide.
@export var slide_speed: float = 528.0
## Velocidade extra ao encadear um slide no outro.
@export var slide_chain_bonus: float = 80.0
@export var slide_max_speed: float = 736.0
## Desaceleração durante o slide.
@export var slide_friction: float = 832.0
## O slide termina abaixo desta velocidade.
@export var slide_min_speed: float = 240.0
## Inclinação do corpo para trás durante o slide (radianos).
@export var slide_lean: float = 0.35
## Tempo, após o slide, em que is_stylish() continua verdadeiro.
@export var slide_bonus_grace: float = 0.3

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shape: CollisionShape2D = $Collision
@onready var camera: Camera2D = $Camera
@onready var aim_pivot: Node2D = $AimPivot
@onready var muzzle: Marker2D = $AimPivot/Muzzle
@onready var slide_fx: Node2D = $SlideFX

var state: State = State.MOVE
## Direção da mira (do player até o cursor), normalizada.
var aim_direction := Vector2.LEFT

var _base_shape_size := Vector2.ZERO
var _slide_direction := Vector2.ZERO
var _since_slide := INF ## tempo desde o fim do último slide
var _squash := Vector2.ONE ## deformação do sprite (arrancada/parada)
var _squash_tween: Tween


func _ready() -> void:
	_base_shape_size = (shape.shape as RectangleShape2D).size
	shape.shape = shape.shape.duplicate()
	_apply_scale()
	if use_map_spawn:
		var spawn := get_tree().get_first_node_in_group(&"player_spawn") as Node2D
		if spawn:
			global_position = spawn.global_position
	_setup_camera_limits()
	camera.reset_smoothing()
	sprite.play(&"idle")


func _physics_process(delta: float) -> void:
	var input := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var wants_slide := Input.is_action_just_pressed(&"slide") and input != Vector2.ZERO

	match state:
		State.MOVE:
			_since_slide += delta
			if wants_slide:
				_start_slide(input)
			else:
				_move_state(input, delta)
		State.SLIDE:
			# Encadear: um slide novo no meio do outro muda a direção e acelera.
			if wants_slide:
				_start_slide(input)
			else:
				_slide_state(delta)

	move_and_slide()
	_update_aim()
	_update_animation(input)


func _process(_delta: float) -> void:
	# Também atualiza por quadro: a mira acompanha o mouse sem atraso.
	_update_aim()


func _move_state(input: Vector2, delta: float) -> void:
	if input != Vector2.ZERO:
		velocity = velocity.move_toward(input * max_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


func _start_slide(direction: Vector2) -> void:
	var chained := state == State.SLIDE
	_slide_direction = direction
	state = State.SLIDE
	var start_speed := maxf(slide_speed, velocity.length())
	if chained:
		start_speed += slide_chain_bonus
	velocity = _slide_direction * minf(start_speed, slide_max_speed)
	slide_fx.start(_slide_direction, chained)
	# Arrancada: o corpo estica na horizontal e "afunda" um pouco.
	_play_squash(Vector2(1.16, 0.86), 0.22)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.08)


func _slide_state(delta: float) -> void:
	# velocity.length() já reflete batidas em paredes do move_and_slide anterior.
	var current_speed := velocity.length() - slide_friction * delta
	if current_speed <= slide_min_speed:
		_end_slide()
		return
	velocity = _slide_direction * current_speed
	slide_fx.update(_slide_direction, delta)


func _end_slide() -> void:
	state = State.MOVE
	_since_slide = 0.0
	slide_fx.stop(_slide_direction)
	# Parada: o corpo "levanta" com um pequeno quique.
	_play_squash(Vector2(0.93, 1.07), 0.2)


func _play_squash(from: Vector2, duration: float) -> void:
	if _squash_tween:
		_squash_tween.kill()
	_squash = from
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_aim() -> void:
	var to_mouse := aim_pivot.get_global_mouse_position() - aim_pivot.global_position
	if to_mouse.length_squared() < 1.0:
		return
	aim_direction = to_mouse.normalized()
	aim_pivot.rotation = to_mouse.angle()
	# Mirando para a esquerda, espelha para a arma não ficar de cabeça para baixo.
	aim_pivot.scale.y = -1.0 if to_mouse.x < 0.0 else 1.0
	# Mirando para cima, a arma fica atrás do corpo.
	aim_pivot.z_index = -1 if aim_direction.y < -0.5 else 0


func _update_animation(input: Vector2) -> void:
	sprite.scale = Vector2.ONE * visual_scale * _squash
	sprite.rotation = 0.0
	match state:
		State.MOVE:
			# Sempre olha para onde está mirando.
			_face(aim_direction.x)
			if input != Vector2.ZERO or velocity.length() > 10.0:
				sprite.play(&"run")
			else:
				sprite.play(&"idle")
		State.SLIDE:
			# Olha para onde desliza, com o corpo inclinado para trás (gira nos pés).
			var facing := _face(_slide_direction.x)
			sprite.play(&"run")
			sprite.pause()
			sprite.rotation = -slide_lean * facing


## Vira o sprite para o lado de x e retorna 1 (direita) ou -1 (esquerda).
func _face(x: float) -> float:
	# O desenho original olha para a ESQUERDA: espelha quando x aponta para a direita.
	if x != 0.0:
		sprite.flip_h = x > 0.0
	return 1.0 if sprite.flip_h else -1.0


func is_sliding() -> bool:
	return state == State.SLIDE


## Slide em andamento ou acabou de terminar (para bônus futuros de dano/pontos).
func is_stylish() -> bool:
	return is_sliding() or _since_slide <= slide_bonus_grace


func _apply_scale() -> void:
	if not is_node_ready():
		return
	sprite.scale = Vector2(visual_scale, visual_scale)
	(shape.shape as RectangleShape2D).size = _base_shape_size * visual_scale
	shape.position = Vector2(0, -_base_shape_size.y * visual_scale / 2.0)
	# Ombro no centro do desenho (o sprite tem offset de -16 px do original).
	aim_pivot.position = Vector2(0, -16.0 * visual_scale)
	muzzle.position = Vector2(muzzle_distance * visual_scale, 0)


func _setup_camera_limits() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var tl := scene.find_child("CameraLimitTopLeft", true, false) as Node2D
	var br := scene.find_child("CameraLimitBottomRight", true, false) as Node2D
	if tl and br:
		camera.limit_left = int(tl.global_position.x)
		camera.limit_top = int(tl.global_position.y)
		camera.limit_right = int(br.global_position.x)
		camera.limit_bottom = int(br.global_position.y)
