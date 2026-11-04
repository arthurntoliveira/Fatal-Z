class_name MapAreas
extends Node
## The areas of a map and the barricades between them (MapData.areas and
## MapData.barricades). The game starts with only the first area open; buying
## a barricade opens the area behind it.
##
## What only happens in open areas:
## - zombies come out of the doorways there (SpawnService);
## - the Mystery Box moves only to spots there;
## - stragglers and the mini-boss pop up there.
## A barricade whose areas are all open (reached another way) comes down by
## itself.
## A map without areas is open everywhere.
##
## In group "map_areas".

signal area_opened(id: String)

## {id, name, rect (world px)}; the first one is where the game starts.
var areas: Array = []
var barricades: Array[Barricade] = []

var _open := {}


func _ready() -> void:
	add_to_group(&"map_areas")


## Builds the barricades of the map into the world (City/World).
func setup(map: MapData, world: Node) -> void:
	areas = map.areas
	if not areas.is_empty():
		_open[String(areas[0].id)] = true
	for i in map.barricades.size():
		var e: Dictionary = map.barricades[i]
		var b := Barricade.new()
		b.name = "Barricade%d" % i
		b.from = e.get("from", Vector2.ZERO)
		b.to = e.get("to", Vector2.ZERO)
		b.price = int(e.get("price", 1000))
		b.areas = e.get("areas", [])
		b.layout_seed = i
		world.add_child(b)
		barricades.append(b)


func is_area_open(id: String) -> bool:
	return areas.is_empty() or _open.has(id)


## True when the point is inside an open area (or the map has no areas).
func is_open(p: Vector2) -> bool:
	if areas.is_empty():
		return true
	for a in areas:
		if _open.has(String(a.id)) and Rect2(a.rect).has_point(p):
			return true
	return false


func area_name(id: String) -> String:
	for a in areas:
		if String(a.id) == id:
			return String(a.get("name", id))
	return id


## The area a point is in ({} when none).
func area_at(p: Vector2) -> Dictionary:
	for a in areas:
		if Rect2(a.rect).has_point(p):
			return a
	return {}


func open_area(id: String) -> void:
	if _open.has(id):
		return
	_open[id] = true
	area_opened.emit(id)
	# The areas form loops (e.g. the residential block can be reached through
	# the factory or the plaza): a barricade with every side already open
	# guards nothing and could no longer be bought, so it comes down for free.
	for b in barricades:
		if is_instance_valid(b) and not b.cleared and b.areas.all(func(a: Variant) -> bool: return is_area_open(String(a))):
			b.clear(b.interact_point(), false)
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	if director:
		director.notice.emit("%s IS OPEN" % area_name(id), Color(1.0, 0.8, 0.4))
		if director.spawner:
			director.spawner.rebake()
