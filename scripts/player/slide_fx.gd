extends Node2D
## Efeitos visuais do slide do player (só visual, não afeta a movimentação):
##
## - Explosão de poeira na arrancada e uma nuvem menor no fim.
## - Rastro contínuo de poeira saindo dos pés durante o slide.
## - Fantasmas (afterimages) do personagem em tom azul-aço, que somem rápido.
## - Marca de arrasto no chão, que vai desbotando.
##
## A poeira e a marca recebem a luz da cena (escuras na noite, claras sob os
## postes); os fantasmas brilham um pouco (ignoram a luz), como no protótipo.
## Fica antes do Sprite na árvore: tudo é desenhado por baixo do personagem.

## Cor dos fantasmas (protótipo: STEEL com alfa 0.45).
@export var ghost_color: Color = Color(0.55, 0.72, 1.0, 0.42)
@export var ghost_interval: float = 0.035
@export var ghost_life: float = 0.22
## Cor da poeira (asfalto / concreto).
@export var dust_color: Color = Color(0.78, 0.74, 0.68, 0.7)
## Marca de arrasto.
@export var skid_color: Color = Color(0.06, 0.05, 0.05, 0.2)
@export var skid_width: float = 9.0
@export var skid_fade_time: float = 1.4

var _sprite: AnimatedSprite2D
var _trail: CPUParticles2D
var _burst: CPUParticles2D
var _ghost_material := CanvasItemMaterial.new()
var _ghost_left := 0.0
var _skid: Line2D
var _active := false
var _decals: Node


func _ready() -> void:
	_sprite = get_parent().get_node(^"Sprite") as AnimatedSprite2D
	_ghost_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var puff := _make_puff_texture()
	_trail = _make_particles(puff)
	_trail.amount = 64
	_trail.lifetime = 0.45
	_trail.emitting = false
	add_child(_trail)
	_burst = _make_particles(puff)
	_burst.amount = 30
	_burst.lifetime = 0.55
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	_burst.emitting = false
	add_child(_burst)


## Arrancada do slide. chained = encadeado no meio de outro slide.
func start(direction: Vector2, chained: bool) -> void:
	_active = true
	_ghost_left = 0.0
	var feet := _feet()
	# Poeira levantada para trás e para os lados.
	_burst.global_position = feet
	_burst.direction = -direction
	_burst.spread = 70.0
	_burst.initial_velocity_min = 50.0
	_burst.initial_velocity_max = 150.0 if chained else 120.0
	_burst.restart()
	_trail.direction = -direction
	_trail.emitting = true
	_start_skid(feet)


## Chamado a cada quadro de física enquanto desliza.
func update(direction: Vector2, delta: float) -> void:
	if not _active:
		return
	var feet := _feet()
	_trail.global_position = feet
	_trail.direction = -direction
	if _skid:
		_skid.add_point(feet)
	_ghost_left -= delta
	if _ghost_left <= 0.0:
		_ghost_left = ghost_interval
		_spawn_ghost()


func stop(direction: Vector2) -> void:
	if not _active:
		return
	_active = false
	_trail.emitting = false
	# Nuvem menor na parada, para a frente (o corpo "freia" na poeira).
	_burst.global_position = _feet()
	_burst.direction = direction
	_burst.spread = 100.0
	_burst.initial_velocity_min = 20.0
	_burst.initial_velocity_max = 60.0
	_burst.restart()
	_end_skid()


func _feet() -> Vector2:
	return get_parent().global_position + Vector2(0, -3)


func _spawn_ghost() -> void:
	var frames := _sprite.sprite_frames
	if frames == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = frames.get_frame_texture(_sprite.animation, _sprite.frame)
	ghost.top_level = true
	ghost.centered = _sprite.centered
	ghost.offset = _sprite.offset
	ghost.flip_h = _sprite.flip_h
	ghost.material = _ghost_material
	ghost.modulate = ghost_color
	add_child(ghost)
	ghost.global_transform = _sprite.global_transform
	var t := ghost.create_tween().set_parallel()
	t.tween_property(ghost, "modulate:a", 0.0, ghost_life).set_ease(Tween.EASE_OUT)
	t.tween_property(ghost, "scale", ghost.scale * 0.92, ghost_life)
	t.chain().tween_callback(ghost.queue_free)


func _start_skid(at: Vector2) -> void:
	_end_skid()
	_skid = Line2D.new()
	_skid.top_level = true
	_skid.width = skid_width
	_skid.default_color = skid_color
	_skid.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_skid.end_cap_mode = Line2D.LINE_CAP_ROUND
	_skid.joint_mode = Line2D.LINE_JOINT_ROUND
	_skid.antialiased = true
	# Começa fina, engrossa e afina de novo no fim.
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.2))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.45))
	_skid.width_curve = curve
	# Vai para a camada de decals do mapa (no chão, por baixo de tudo).
	_skid_layer().add_child(_skid)
	_skid.global_position = Vector2.ZERO
	_skid.add_point(at)


func _skid_layer() -> Node:
	if not is_instance_valid(_decals):
		var scene := get_tree().current_scene
		_decals = scene.find_child("Decals", true, false) if scene else null
	return _decals if _decals else self


func _end_skid() -> void:
	if _skid == null:
		return
	var line := _skid
	_skid = null
	if line.get_point_count() < 3:
		line.queue_free()
		return
	var t := line.create_tween()
	t.tween_interval(0.3)
	t.tween_property(line, "modulate:a", 0.0, skid_fade_time)
	t.tween_callback(line.queue_free)


func _make_particles(texture: Texture2D) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = texture
	p.local_coords = false
	p.top_level = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 6.0
	p.spread = 40.0
	p.gravity = Vector2(0, -18)   # a poeira sobe um pouco
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 70.0
	p.damping_min = 90.0
	p.damping_max = 160.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.25
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, dust_color)
	fade.set_color(1, Color(dust_color, 0.0))
	fade.add_point(0.15, dust_color)
	p.color_ramp = fade
	return p


## Textura de nuvem de poeira: círculo macio, um pouco irregular.
func _make_puff_texture() -> Texture2D:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blobs: Array[Vector3] = []
	for i in 5:
		var off := Vector2.ZERO if i == 0 else Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
		blobs.append(Vector3(size / 2.0 + off.x, size / 2.0 + off.y, rng.randf_range(6.0, 10.0)))
	for y in size:
		for x in size:
			var a := 0.0
			for b in blobs:
				var d := Vector2(x + 0.5 - b.x, y + 0.5 - b.y).length() / b.z
				a = maxf(a, clampf(1.0 - d, 0.0, 1.0))
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	return ImageTexture.create_from_image(img)
