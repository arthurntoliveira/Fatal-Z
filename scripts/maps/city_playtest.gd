extends Node2D
## Game scene of the Zombies mode: the city, the players and a map (Game.map)
## played by the Round Director. The solo menu and the multiplayer lobby
## start it through Game; running this scene on its own uses the last map.
##
## The players (one per player in the session; one in solo, see NetGame) are
## created in City/World, so they are Y-sorted together with buildings and
## props (walking behind / in front of them), around the start of the map
## (MapData: a building and an offset, or a position). The Player in this
## scene is only a stand-in for the editor and is removed.
##
## The map closes off its part of the city (invisible walls on MapData.bounds,
## with the edge fog moved onto them), its areas and the barricades between
## them (MapAreas), its Mystery Box and its wall
## weapons. The Round Director, the interaction finder, the HUD and the
## falling ash are created here.

const DirectorScript := preload("res://scripts/rounds/round_director.gd")
const GameHudScript := preload("res://scripts/ui/game_hud.gd")
const AshFallScript := preload("res://scripts/maps/ash_fall.gd")

@export var player_path: NodePath = ^"Player"
@export var world_path: NodePath = ^"City/World"
@export var city_path: NodePath = ^"City"

## The full playable city (inside the barricades and the edge fog), world px.
const CITY_AREA := Rect2(96, 288, 5568, 3840)
## Origin of the EdgeFog rectangle in the city (see build_city.gd).
const FOG_ORIGIN := Vector2(-288, -288)


func _ready() -> void:
	if Game.map == null:
		Game.map = MapCatalog.all()[0]
	var map := Game.map
	var stand_in := get_node_or_null(player_path)
	if stand_in:
		remove_child(stand_in)
		stand_in.queue_free()
	var world := get_node_or_null(world_path)
	var hub := NetGame.new()
	hub.name = "NetGame"
	add_child(hub)
	hub.power.changed.connect(_refresh_power.bind(hub.power))
	_refresh_power(hub.power)
	if world:
		_spawn_players.call_deferred(hub, world)
	_close_off(map.bounds)
	var areas := MapAreas.new()
	areas.name = "MapAreas"
	add_child(areas)
	if world:
		areas.setup(map, world)
	_setup_box_spots(map)
	_add_wall_buys(map)
	var director := Node.new()
	director.name = "RoundDirector"
	director.set_script(DirectorScript)
	add_child(director)
	var interactor := Interactor.new()
	interactor.name = "Interactor"
	add_child(interactor)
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
	_fade_in()


func _refresh_power(grid: CityPower) -> void:
	var on := grid.stage == CityPower.Stage.ONLINE
	get_tree().set_group(&"grid_lights", &"enabled", on)
	get_tree().call_group(&"perk_spots", &"set_powered", on)
	get_tree().call_group(&"weapon_upgrade_machines", &"set_powered", on)
	for part in get_tree().get_nodes_in_group(&"generator_parts"):
		part.visible = part.part not in grid.collected
	for annex in get_tree().get_nodes_in_group(&"power_annex"):
		annex.get_node("UtilityWall").set_power_stage(grid.stage)
		annex.get_node("DieselGenerator/ExhaustPoint/Smoke").emitting = on


func _spawn_players(hub: NetGame, world: Node) -> void:
	var map := Game.map
	var pos := map.start_position
	if map.start_building != "":
		var building := find_child(map.start_building, true, false) as Node2D
		if building:
			pos = building.global_position + map.start_offset
	hub.spawn_players(world, pos)
	var me := hub.local_player
	if me:
		_limit_camera(me, map.bounds)
		var cam := me.get_node_or_null(^"Camera") as Camera2D
		if cam:
			cam.reset_smoothing()
	hub.scene_ready()


## Invisible walls on the sides of the map that are inside the city, and the
## edge fog moved onto the map edges.
func _close_off(bounds: Rect2) -> void:
	var city := get_node_or_null(city_path)
	if city == null:
		return
	var body := StaticBody2D.new()
	body.name = "MapWalls"
	var thick := 96.0
	var walls := [
		Rect2(bounds.position.x - thick, bounds.position.y - thick, bounds.size.x + thick * 2.0, thick),
		Rect2(bounds.position.x - thick, bounds.end.y, bounds.size.x + thick * 2.0, thick),
		Rect2(bounds.position.x - thick, bounds.position.y, thick, bounds.size.y),
		Rect2(bounds.end.x, bounds.position.y, thick, bounds.size.y),
	]
	for r: Rect2 in walls:
		# The city edges already have their own walls.
		if not CITY_AREA.grow(-8.0).intersects(r):
			continue
		var cs := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = r.size
		cs.shape = shape
		cs.position = r.get_center()
		body.add_child(cs)
	city.add_child(body)
	var fog := city.get_node_or_null(^"FX/EdgeFog") as ColorRect
	if fog and fog.material is ShaderMaterial:
		(fog.material as ShaderMaterial).set_shader_parameter(&"play_rect",
			Vector4(bounds.position.x - FOG_ORIGIN.x, bounds.position.y - FOG_ORIGIN.y, bounds.size.x, bounds.size.y))


## The camera stays inside the map (a little of the fog shows at the edges).
func _limit_camera(player: Node, bounds: Rect2) -> void:
	var cam := player.get_node_or_null(^"Camera") as Camera2D
	if cam:
		var view := bounds.grow(160.0)
		cam.limit_left = maxi(cam.limit_left, int(view.position.x))
		cam.limit_top = maxi(cam.limit_top, int(view.position.y))
		cam.limit_right = mini(cam.limit_right, int(view.end.x))
		cam.limit_bottom = mini(cam.limit_bottom, int(view.end.y))


## The Mystery Box starts at the first spot of the map; spots of other maps
## are hidden.
func _setup_box_spots(map: MapData) -> void:
	var spots: Array[Node2D] = []
	for id in map.box_spots:
		for s in get_tree().get_nodes_in_group(&"mystery_box_spawns"):
			if String(s.get(&"spot_id")) == String(id):
				spots.append(s as Node2D)
	for s in get_tree().get_nodes_in_group(&"mystery_box_spawns"):
		if not (s in spots):
			s.call(&"hide_mark")
	if spots.is_empty():
		push_warning("Map %s has no Mystery Box spots." % map.id)
		return
	var box := MysteryBox.new()
	box.name = "MysteryBox"
	box.spots = spots
	var world := get_node_or_null(world_path)
	if world:
		world.add_child.call_deferred(box)


func _add_wall_buys(map: MapData) -> void:
	for k in map.wall_buys.size():
		var entry: Dictionary = map.wall_buys[k]
		var building := find_child(String(entry.get("building", "")), true, false) as Sprite2D
		if building == null:
			push_warning("Wall weapon: no building %s." % entry.get("building", ""))
			continue
		var w := WallBuy.place(building, int(entry.get("weapon", 0)), float(entry.get("at", 0.5)),
			int(entry.get("price", 500)), float(entry.get("up", WallBuy.HEIGHT)), float(entry.get("size", 1.0)))
		# Same name on every copy (multiplayer: the host is asked to use it by path).
		w.name = "WallBuy%d" % k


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
