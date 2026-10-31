extends Node2D
## Cena de teste: mapa + player.
## O player fica como filho direto desta cena (assim ele não some quando o
## mapa é gerado de novo). Ao iniciar, ele é movido para dentro de City/World
## para ser ordenado por Y junto com prédios e props (passar por trás/frente).

@export var player_path: NodePath = ^"Player"
@export var world_path: NodePath = ^"City/World"


func _ready() -> void:
	var player := get_node_or_null(player_path)
	var world := get_node_or_null(world_path)
	if player and world:
		player.reparent.call_deferred(world)
