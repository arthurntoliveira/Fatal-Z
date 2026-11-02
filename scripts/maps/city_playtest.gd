extends Node2D
## Run scene: the city, the player and a stage (Game.stage) played by the
## Stage Director. The stage-selection / loadout menus start it through Game;
## running this scene on its own uses the last stage and loadout.
##
## The player is a direct child of this scene (so it is not lost when the map
## is regenerated). On start it is moved into City/World so it is Y-sorted
## together with buildings and props (walking behind / in front of them), and
## placed at the start of the stage (StageData: a building and an offset, or a
## position).
##
## The Stage Director, the run HUD and the falling ash are created here.

const DirectorScript := preload("res://scripts/stages/stage_director.gd")
const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const AshFallScript := preload("res://scripts/maps/ash_fall.gd")

@export var player_path: NodePath = ^"Player"
@export var world_path: NodePath = ^"City/World"


func _ready() -> void:
	if Game.stage == null:
		Game.stage = StageCatalog.all()[0]
	var player := get_node_or_null(player_path) as Node2D
	var world := get_node_or_null(world_path)
	if player and world:
		player.reparent.call_deferred(world)
		_place_at_start.call_deferred(player)
	var director := Node.new()
	director.name = "StageDirector"
	director.set_script(DirectorScript)
	add_child(director)
	var hud := CanvasLayer.new()
	hud.name = "GameHUD"
	hud.layer = 10
	hud.set_script(GameHudScript)
	add_child(hud)
	if world:
		var ash := Node2D.new()
		ash.name = "AshFall"
		ash.set_script(AshFallScript)
		world.add_child(ash)
	# The Mystery Box spawn marks belong to the old prototype: keep them hidden.
	get_tree().call_group(&"mystery_box_spawns", &"hide_mark")
	_fade_in()


func _place_at_start(player: Node2D) -> void:
	var stage := Game.stage
	var pos := stage.start_position
	if stage.start_building != "":
		var building := find_child(stage.start_building, true, false) as Node2D
		if building:
			pos = building.global_position + stage.start_offset
	player.global_position = pos
	var cam := player.get_node_or_null(^"Camera") as Camera2D
	if cam:
		cam.reset_smoothing()


## Out of the dark into the night.
func _fade_in() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var t := create_tween()
	t.tween_interval(0.2)
	t.tween_property(black, "color:a", 0.0, 1.4)
	t.tween_callback(layer.queue_free)
