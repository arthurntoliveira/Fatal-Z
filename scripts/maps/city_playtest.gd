extends Node2D
## Test scene: map + player.
## The player is a direct child of this scene (so it is not lost when the map
## is regenerated). On start it is moved into City/World so it is Y-sorted
## together with buildings and props (walking behind / in front of them).

@export var player_path: NodePath = ^"Player"
@export var world_path: NodePath = ^"City/World"


func _ready() -> void:
	var player := get_node_or_null(player_path)
	var world := get_node_or_null(world_path)
	if player and world:
		player.reparent.call_deferred(world)
