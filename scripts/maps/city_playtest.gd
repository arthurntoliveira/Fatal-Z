extends Node2D
## Test scene: map + player + zombies.
## The player is a direct child of this scene (so it is not lost when the map
## is regenerated). On start it is moved into City/World so it is Y-sorted
## together with buildings and props (walking behind / in front of them).
##
## The zombie director (rounds and spawning), the game HUD and the falling ash
## are created here when the scene does not have them yet.

const DirectorScript := preload("res://scripts/zombies/zombie_director.gd")
const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const AshFallScript := preload("res://scripts/maps/ash_fall.gd")

@export var player_path: NodePath = ^"Player"
@export var world_path: NodePath = ^"City/World"


func _ready() -> void:
	var player := get_node_or_null(player_path)
	var world := get_node_or_null(world_path)
	if player and world:
		player.reparent.call_deferred(world)
	if not has_node(^"ZombieDirector"):
		var director := Node.new()
		director.name = "ZombieDirector"
		director.set_script(DirectorScript)
		add_child(director)
	if not has_node(^"GameHUD"):
		var hud := CanvasLayer.new()
		hud.name = "GameHUD"
		hud.layer = 10
		hud.set_script(GameHudScript)
		add_child(hud)
	if world and not world.has_node(^"AshFall"):
		var ash := Node2D.new()
		ash.name = "AshFall"
		ash.set_script(AshFallScript)
		world.add_child(ash)
