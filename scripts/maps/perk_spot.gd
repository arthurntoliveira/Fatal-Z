@tool
class_name PerkSpot
extends Marker2D
## Marca o local de uma futura máquina de Perk.
## Por enquanto a máquina de refrigerante preta serve só de marcador visual.
## Não tem gameplay: só guarda os dados do local para uso futuro.

## Identificador único do local (ex.: "perk_posto").
@export var spot_id: StringName = &""
## Nome legível do ponto de interesse.
@export var display_name: String = ""
## Cor do brilho que identifica o local no cenário.
@export var glow_color: Color = Color(1.0, 0.3, 0.3):
	set(value):
		glow_color = value
		_apply_color()


func _ready() -> void:
	add_to_group(&"perk_spots", true)
	_apply_color()


func _apply_color() -> void:
	if not is_node_ready():
		return
	var glow := get_node_or_null(^"Glow") as PointLight2D
	if glow:
		glow.color = glow_color
	var halo := get_node_or_null(^"FloorHalo") as PointLight2D
	if halo:
		halo.color = glow_color
