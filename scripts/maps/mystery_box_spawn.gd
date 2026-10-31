@tool
class_name MysteryBoxSpawn
extends Marker2D
## Marca um possível local de spawn da Mystery Box.
## Ainda não existe modelo da caixa: o nó desenha só a área (2x1 tiles)
## onde ela vai aparecer. Não tem gameplay.

## Identificador único do local (ex.: "box_praca").
@export var spot_id: StringName = &""
## Nome legível do ponto de interesse.
@export var display_name: String = ""
## Local onde a caixa aparece no início da partida.
@export var is_initial_spawn: bool = false


func _ready() -> void:
	add_to_group(&"mystery_box_spawns", true)
