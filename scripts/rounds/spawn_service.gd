class_name SpawnService
extends Node
## Brings zombies into the city (used by the Round Director): where they come
## from, the warning before they step out, and the navigation mesh they walk on.
##
## - A dark doorway around one of the players (ZombieDoors) in an open area of the
##   map (MapAreas: not behind a barricade still standing), not too close,
##   not too far, not used a moment ago; street ends and manholes count less.
##   When no door is free, a spot on the ground where one crawls out.
## - A pair of glowing eyes in the doorway first, then the zombie steps out.
## - The navigation mesh is baked from the map collisions in the background,
##   over the play area of the map.
## - Zombies left far behind are told to hurry (they run, and pop up closer if
##   very far), so the action never thins out.
##
## Runs on the host only (the other copies see the eyes through the Round
## Director, eyes_shown).
##
## In group "spawn_service" (zombies ask it for points on the navmesh).

signal spawned(zombie: Zombie)
## Eyes in a doorway (for the other copies): where, how long, big, sound
## volume (NAN = silent).
signal eyes_shown(pos: Vector2, duration: float, big: bool, sound: float)

## Doors closer or farther than this (from the player) are not used.
@export var spawn_near: float = 260.0
@export var spawn_far: float = 820.0
## Seconds the eyes glow in the doorway before the zombie steps out.
@export var telegraph_time: float = 0.6
## Zombies farther than this from the player get hurried along.
@export var straggler_distance: float = 1000.0

var pending := 0
var nav_ready := false

var _doors: Array[Dictionary] = []
var _door_last_used := {}
var _anchor: Player
var _straggler_t := 0.0
var _bounds := Rect2(96, 288, 5568, 3840)
var _city: Node
var _nav_region: NavigationRegion2D


func _ready() -> void:
	add_to_group(&"spawn_service")


func setup(city: Node, bounds: Rect2) -> void:
	_bounds = bounds
	_city = city
	if city == null:
		return
	_doors = ZombieDoors.collect(city.get_node_or_null(^"World/Buildings"))
	for m in get_tree().get_nodes_in_group(&"zombie_spawns"):
		var p: Vector2 = (m as Node2D).global_position
		_doors.append({"foot": p, "exit": p + Vector2(0, 14), "up": 0.0, "width": 20.0, "manhole": true})
	# Only the doorways of this map (the zombie must step out inside it).
	var inside := _bounds.grow(-24.0)
	_doors = _doors.filter(func(d: Dictionary) -> bool: return inside.has_point(d.exit))
	_bake_navigation(city)


func _process(delta: float) -> void:
	_straggler_t -= delta
	if _straggler_t > 0.0 or NetGame.instance == null:
		return
	_straggler_t = 3.0
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var near := NetGame.instance.nearest_standing((z as Node2D).global_position)
		if near and (z as Node2D).global_position.distance_to(near.global_position) > straggler_distance:
			z.call(&"hurry")


## A player on their feet to bring the next zombie near (null = nobody).
func _pick_anchor() -> Player:
	if NetGame.instance == null:
		return null
	var standing := NetGame.instance.standing_players()
	if standing.is_empty():
		return null
	return standing.pick_random()


## Starts a spawn (eyes in a doorway, then the zombie). setup: Callable that
## receives the new Zombie before it enters the tree (Zombie.setup()).
## False if there was nowhere to spawn.
func spawn(kind: String, setup_zombie: Callable, mini_boss := false) -> bool:
	_anchor = _pick_anchor()
	if _anchor == null:
		return false
	var door := _pick_door()
	if door.is_empty():
		return false
	pending += 1
	var eyes := DoorEyes.new()
	eyes.position = door.foot - Vector2(0, float(door.up) + 33.0 * float(ZombieCatalog.get_type(kind).scale) / 1.75)
	eyes.duration = telegraph_time
	eyes.big = kind == "tank" or mini_boss
	if mini_boss:
		eyes.position.y -= 7.0
	WeaponFX.overlay.add_child(eyes)
	var volume := -16.0 if kind != "tank" else -9.0
	Sfx.play_at(&"spawn", door.exit, volume + 9.0, 1.0 if kind != "tank" else 0.7)
	eyes_shown.emit(eyes.position, telegraph_time, eyes.big, volume)
	if door.has("ground"):
		WeaponFX.dust(door.foot, Vector2.UP, 5, 0.4)
	get_tree().create_timer(telegraph_time, false).timeout.connect(_spawn_now.bind(kind, door, setup_zombie))
	return true


## The boss crawls out of the ground at a distance from the player, with a long
## warning.
func spawn_boss(kind: String, setup_zombie: Callable, warning := 1.6) -> void:
	_anchor = _pick_anchor()
	if _anchor == null:
		return
	var p := open_point_near(_anchor.global_position, 300.0)
	show_eyes(p - Vector2(0, 68), warning, true)
	eyes_shown.emit(p - Vector2(0, 68), warning, true, NAN)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.4)
	pending += 1
	var door := {"foot": p, "exit": p + Vector2(0, 10), "up": 0.0, "ground": true}
	get_tree().create_timer(warning, false).timeout.connect(_spawn_now.bind(kind, door, setup_zombie))


func _spawn_now(kind: String, door: Dictionary, setup_zombie: Callable) -> void:
	pending -= 1
	var world := WeaponFX.world()
	if world == null or _pick_anchor() == null:
		return
	var z := Zombie.new()
	z.kind = kind
	setup_zombie.call(z, door)
	world.add_child(z)
	spawned.emit(z)


func _pick_door() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	var p := _anchor.global_position
	# Where the horde already is, around the player: new ones favor the other
	# side, so a player holding one direction gets company from behind.
	var horde := _horde_side(p)
	if horde.length() > 0.55 and randf() < 0.3:
		var behind := _ground_spot(p, (-horde).angle())
		if not behind.is_empty():
			return behind
	var options: Array[Dictionary] = []
	var weights: Array[float] = []
	for i in _doors.size():
		var d: Dictionary = _doors[i]
		var dist := p.distance_to(d.exit)
		if dist < spawn_near or dist > spawn_far:
			continue
		if now - float(_door_last_used.get(i, -10.0)) < 1.0 or not is_open(d.exit):
			continue
		d["index"] = i
		options.append(d)
		var toward: Vector2 = ((d.exit as Vector2) - p).normalized()
		var side: float = 1.0 + 1.6 * horde.length() * (1.0 - toward.dot(horde.normalized())) / 2.0
		weights.append((1.0 if dist < 650.0 else 0.5) * (0.35 if d.has("manhole") else 1.0) * side)
	if not options.is_empty():
		var total := 0.0
		for w in weights:
			total += w
		var r := randf() * total
		for k in options.size():
			r -= weights[k]
			if r <= 0.0:
				_door_last_used[options[k].index] = now
				return options[k]
		return options[-1]
	for attempt in 8:
		var q := on_navmesh(p + Vector2.from_angle(randf() * TAU) * randf_range(spawn_near, spawn_near * 1.8))
		if q.distance_to(p) > 200.0 and is_open(q):
			return {"foot": q, "exit": q + Vector2(0, 6), "up": 0.0, "ground": true}
	return {}


## The average direction from p to the zombies near it (length 0..1: how
## much they are all on one side).
func _horde_side(p: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var d: Vector2 = (z as Node2D).global_position - p
		if d.length_squared() < 900.0 * 900.0 and d.length_squared() > 1.0:
			sum += d.normalized()
			n += 1
	return sum / n if n >= 3 else Vector2.ZERO


## A spot where one claws out of the ground around angle (behind or beside
## the player), on walkable ground in an open area; {} if none.
func _ground_spot(p: Vector2, angle: float) -> Dictionary:
	for attempt in 6:
		var a := angle + randf_range(-0.9, 0.9)
		var q := on_navmesh(p + Vector2.from_angle(a) * randf_range(spawn_near, spawn_near * 1.4))
		if q.distance_to(p) > 200.0 and is_open(q):
			return {"foot": q, "exit": q + Vector2(0, 6), "up": 0.0, "ground": true}
	return {}


## Closest walkable point (the point itself until the navmesh is ready).
func on_navmesh(q: Vector2) -> Vector2:
	if not nav_ready:
		return q.clamp(_bounds.position + Vector2(24, 24), _bounds.end - Vector2(24, 24))
	return NavigationServer2D.map_get_closest_point(get_viewport().get_world_2d().navigation_map, q)


## True when the point is in an open area of the map (see MapAreas).
func is_open(q: Vector2) -> bool:
	var areas := get_tree().get_first_node_in_group(&"map_areas") as MapAreas
	return areas == null or areas.is_open(q)


## A walkable point about `distance` away from `center`, in an open area (the
## center itself when none is found).
func open_point_near(center: Vector2, distance: float) -> Vector2:
	for attempt in 12:
		var q := on_navmesh(center + Vector2.from_angle(randf() * TAU) * distance * randf_range(0.8, 1.2))
		if is_open(q) and q.distance_to(center) > distance * 0.5:
			return q
	return on_navmesh(center)


## Bakes the navigation mesh again (a barricade was cleared).
func rebake() -> void:
	if is_instance_valid(_city):
		_bake_navigation(_city)


# --- Navigation ----------------------------------------------------------------------

## Builds the walkable area from the map collisions (in the background, so the
## game does not freeze). Until it is ready zombies walk straight at the player.
func _bake_navigation(city: Node) -> void:
	var poly := NavigationPolygon.new()
	# Clearance for the feet of the bigger zombies (and the player) at corners.
	poly.agent_radius = 16.0
	poly.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	poly.parsed_collision_mask = 1
	# Play area of the map (inside the walls and the edge fog), in world px.
	poly.add_outline(PackedVector2Array([
		_bounds.position, Vector2(_bounds.end.x, _bounds.position.y), _bounds.end,
		Vector2(_bounds.position.x, _bounds.end.y)]))
	var source := NavigationMeshSourceGeometryData2D.new()
	NavigationServer2D.parse_source_geometry_data(poly, source, city)
	NavigationServer2D.bake_from_source_geometry_data_async(poly, source,
		_on_navigation_baked.bind(poly, city))


func _on_navigation_baked(poly: NavigationPolygon, city: Node) -> void:
	if not is_instance_valid(city):
		return
	# A newer bake replaces the old mesh.
	if is_instance_valid(_nav_region):
		_nav_region.queue_free()
	var region := NavigationRegion2D.new()
	region.name = "ZombieNavigation"
	region.navigation_polygon = poly
	city.add_child.call_deferred(region)
	_nav_region = region
	nav_ready = true


## Glowing eyes at pos (the warning before a zombie steps out).
static func show_eyes(pos: Vector2, duration: float, big: bool) -> void:
	var eyes := DoorEyes.new()
	eyes.position = pos
	eyes.duration = duration
	eyes.big = big
	WeaponFX.overlay.add_child(eyes)


## Two glowing eyes in a doorway: the warning before a zombie steps out.
class DoorEyes extends Node2D:
	var duration := 0.8
	var big := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration + 0.1:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := _t / duration
		# Fade in, a blink in the middle, then a quick flare as it steps out.
		var a := smoothstep(0.0, 0.35, k) * (0.15 if absf(k - 0.6) < 0.05 else 1.0)
		if k > 1.0:
			a = 1.0 - (k - 1.0) * 10.0
		var gap := 7.0 if big else 5.0
		var s := 2.0
		for side in [-1.0, 1.0]:
			var p := Vector2(side * gap / 2.0 - s / 2.0, 0.0).round()
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(s + 4, s + 4)), Color(1.0, 0.1, 0.05, 0.18 * a))
			draw_rect(Rect2(p, Vector2(s, s)), Color(1.0, 0.25, 0.15, a))
