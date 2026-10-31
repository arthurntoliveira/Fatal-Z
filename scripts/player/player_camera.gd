extends Camera2D
## Câmera do player, com o mesmo comportamento do protótipo:
##
## - Presa ao player (sem atraso/suavização de posição).
## - Avança na direção da mira (look-ahead): uma fração da distância do centro
##   da tela até o cursor, limitada a um máximo, com aproximação exponencial.
##   Usa a posição do mouse NA TELA (não no mundo) para não se realimentar.
## - Tremor de tela por "trauma": add_trauma(0..1); força = trauma²,
##   o trauma cai sozinho com o tempo.
##
## Os valores são os do protótipo convertidos para a escala deste projeto
## (o player aqui é 2x maior em pixels de mundo).
## Para tremer a tela de qualquer lugar:
##   get_tree().call_group(&"player_camera", &"add_trauma", 0.3)

@export_group("Look-ahead")
## Fração da distância até o cursor que a câmera avança.
@export var look_ahead: float = 0.25
## Avanço máximo, em pixels de mundo (protótipo: 36 com o player 2x menor).
@export var look_ahead_max: float = 72.0
## Velocidade com que a câmera alcança o alvo (maior = mais rápida).
@export var look_ahead_speed: float = 6.0

@export_group("Tremor")
## Deslocamento máximo, em pixels de mundo, com trauma = 1.
@export var max_shake_offset: float = 12.0
## Trauma perdido por segundo.
@export var shake_decay: float = 2.5
## Frequência do ruído do tremor. O protótipo sorteava uma posição nova a cada
## quadro; aqui o ruído contínuo dá o mesmo "chacoalhão" sem pulos secos.
@export var shake_frequency: float = 28.0

## Quando verdadeiro, a câmera volta para o centro do player (ex.: morte).
var hold_center := false

var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _noise_t := 0.0


func _ready() -> void:
	add_to_group(&"player_camera")
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE


func _process(delta: float) -> void:
	_update_look_ahead(delta)
	_update_shake(delta)


func _update_look_ahead(delta: float) -> void:
	var viewport := get_viewport()
	var from_center := viewport.get_mouse_position() - viewport.get_visible_rect().size / 2.0
	var target := (from_center / zoom * look_ahead).limit_length(look_ahead_max)
	if hold_center:
		target = Vector2.ZERO
	position = position.lerp(target, 1.0 - exp(-look_ahead_speed * delta))


func _update_shake(delta: float) -> void:
	if _trauma <= 0.0:
		if offset != Vector2.ZERO:
			offset = Vector2.ZERO
		return
	_trauma = maxf(_trauma - shake_decay * delta, 0.0)
	_noise_t += delta * shake_frequency
	# trauma² deixa os tremores pequenos sutis e os grandes fortes.
	var strength := _trauma * _trauma * max_shake_offset
	offset = Vector2(_noise.get_noise_2d(_noise_t, 0.0), _noise.get_noise_2d(0.0, _noise_t + 100.0)) \
		* strength


## Adiciona tremor (0..1). Os valores do protótipo: tiro ~0.08, golpe 0.35,
## explosão 0.6.
func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)
