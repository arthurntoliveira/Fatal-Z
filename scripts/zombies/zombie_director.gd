class_name ZombieDirector
extends Node
## Rounds and spawning (CoD Zombies style).
##
## Each round sends a set number of zombies; when all of them are dead there
## is a short break and the next round starts with more, tougher and faster
## zombies. New types join over the rounds: leapers from round 2, spitters
## from round 3 and tanks from round 4.
##
## Zombies come out of the dark doorways around the player (ZombieDoors):
## a pair of eyes lights up in the doorway, then the zombie steps out. When no
## door is in range, the street ends and manholes (group zombie_spawns) are used.
##
## Also bakes the navigation mesh for the map at startup (in the background)
## and keeps the score (points × Frenzy multiplier).
##
## Debug: F1 walker, F2 tank, F3 leaper, F4 spitter spawn at a nearby door.

signal round_started(number: int)
signal round_cleared(number: int)
signal points_changed(total: int, delta: int)

enum Phase { BREAK, SPAWNING, OVER }

@export var city_path: NodePath = ^"../City"
@export var first_round_delay: float = 3.0
@export var round_break: float = 9.0
@export var max_alive: int = 24
## Doors closer or farther than this (from the player) are not used.
@export var spawn_near: float = 260.0
@export var spawn_far: float = 820.0
## Seconds the eyes glow in the doorway before the zombie steps out.
@export var telegraph_time: float = 0.8
@export var debug_keys: bool = true

var round_number := 0
var points := 0
var alive := 0
var phase := Phase.BREAK

var _queue: Array[String] = []
var _pending := 0
var _spawn_t := 0.0
var _break_t := 0.0
var _doors: Array[Dictionary] = []
var _door_last_used := {}
var _player: Player
var _hp_mult := 1.0
var _speed_mult := 1.0
var _sprinter_chance := 0.0


func _ready() -> void:
	add_to_group(&"zombie_director")
	_break_t = first_round_delay
	# The player is moved into the map on the first frame (city_playtest.gd).
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player:
		_player.died.connect(_on_player_died)
	var city := get_node_or_null(city_path)
	if city:
		_doors = ZombieDoors.collect(city.get_node_or_null(^"World/Buildings"))
		for m in get_tree().get_nodes_in_group(&"zombie_spawns"):
			var p: Vector2 = (m as Node2D).global_position
			_doors.append({"foot": p, "exit": p + Vector2(0, 14), "up": 0.0, "width": 20.0, "manhole": true})
		_bake_navigation(city)


func _process(delta: float) -> void:
	match phase:
		Phase.BREAK:
			_break_t -= delta
			if _break_t <= 0.0:
				_start_round(round_number + 1)
		Phase.SPAWNING:
			if _queue.is_empty() and alive == 0 and _pending == 0:
				phase = Phase.BREAK
				_break_t = round_break
				round_cleared.emit(round_number)
				return
			_spawn_t -= delta
			if _spawn_t <= 0.0 and not _queue.is_empty() and alive + _pending < max_alive:
				_spawn_t = maxf(0.45, 1.8 - 0.1 * round_number) * randf_range(0.7, 1.3)
				var kind: String = _queue.pop_front()
				if not _spawn(kind):
					_queue.push_front(kind)


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var kinds := {KEY_F1: "walker", KEY_F2: "tank", KEY_F3: "leaper", KEY_F4: "spitter"}
	var key: int = (event as InputEventKey).physical_keycode
	if kinds.has(key):
		_spawn(kinds[key], true)


# --- Rounds --------------------------------------------------------------------------

func _start_round(n: int) -> void:
	round_number = n
	phase = Phase.SPAWNING
	_spawn_t = 0.5
	var m := float(n - 1)
	var total := int(6.0 + 2.6 * m + 0.22 * m * m)
	var tanks := 0 if n < 4 else mini(1 + int((n - 4) / 3.0), 4)
	var leapers := 0 if n < 2 else int(total * clampf(0.12 + 0.02 * n, 0.0, 0.3))
	var spitters := 0 if n < 3 else int(total * clampf(0.1 + 0.015 * n, 0.0, 0.25))
	var walkers := maxi(total - tanks - leapers - spitters, 1)
	_queue.clear()
	for i in walkers:
		_queue.append("walker")
	for i in leapers:
		_queue.append("leaper")
	for i in spitters:
		_queue.append("spitter")
	_queue.shuffle()
	# Tanks show up in the second half of the round.
	for i in tanks:
		_queue.insert(randi_range(int(_queue.size() / 2.0), _queue.size()), "tank")
	_hp_mult = 1.0 + 0.32 * m
	_speed_mult = minf(1.0 + 0.05 * m, 1.6)
	_sprinter_chance = clampf((n - 2) * 0.08, 0.0, 0.5)
	round_started.emit(n)


func _on_player_died() -> void:
	phase = Phase.OVER


# --- Spawning ----------------------------------------------------------------------

## Starts a spawn: eyes glow in a doorway, then the zombie steps out.
func _spawn(kind: String, debug := false) -> bool:
	if _player == null or _player.is_dead() or (phase == Phase.OVER and not debug):
		return false
	var door := _pick_door()
	if door.is_empty():
		return false
	_pending += 1
	var speed_mult := _speed_mult
	if kind == "walker" and randf() < _sprinter_chance:
		speed_mult *= 1.75
	var eyes := DoorEyes.new()
	eyes.position = door.foot - Vector2(0, float(door.up) + 33.0 * float(ZombieCatalog.get_type(kind).scale) / 1.75)
	eyes.duration = telegraph_time
	eyes.big = kind == "tank"
	WeaponFX.overlay.add_child(eyes)
	get_tree().create_timer(telegraph_time, false).timeout.connect(
		_spawn_now.bind(kind, door, speed_mult))
	return true


func _spawn_now(kind: String, door: Dictionary, speed_mult: float) -> void:
	_pending -= 1
	var world := WeaponFX.world()
	if world == null:
		return
	var z := Zombie.new()
	z.setup(kind, _hp_mult, speed_mult, door)
	z.hurt.connect(_on_zombie_hurt)
	z.died.connect(_on_zombie_died)
	world.add_child(z)
	alive += 1


## A door around the player: not too close (no spawning in your face), not
## too far, not used a moment ago. Mid-range doors are preferred.
func _pick_door() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	var p := _player.global_position
	for widen in [1.0, 1.6, 2.6]:
		var options: Array[Dictionary] = []
		var weights: Array[float] = []
		for i in _doors.size():
			var d: Dictionary = _doors[i]
			var dist := p.distance_to(d.exit)
			if dist < spawn_near / widen or dist > spawn_far * widen:
				continue
			if now - float(_door_last_used.get(i, -10.0)) < 1.2:
				continue
			var w := 1.0 if dist < 650.0 else 0.5
			if d.has("manhole"):
				w *= 0.35   # doors first: the windows of the city
			options.append(d)
			weights.append(w)
			d["index"] = i
		if options.is_empty():
			continue
		var total := 0.0
		for w in weights:
			total += w
		var r := randf() * total
		for k in options.size():
			r -= weights[k]
			if r <= 0.0:
				_door_last_used[options[k].index] = now
				return options[k]
		_door_last_used[options[-1].index] = now
		return options[-1]
	return {}


# --- Score -------------------------------------------------------------------------

func _on_zombie_hurt(_z: Zombie, _damage: float, _grade: Beat.Grade) -> void:
	_add_points(10)


func _on_zombie_died(z: Zombie) -> void:
	alive -= 1
	_add_points(int(z.stats.points))


func _add_points(base: int) -> void:
	var delta := base * Frenzy.multiplier()
	points += delta
	points_changed.emit(points, delta)


# --- Navigation ----------------------------------------------------------------------

## Builds the walkable area from the map collisions (in the background, so the
## game does not freeze). Until it is ready zombies walk straight at the player.
func _bake_navigation(city: Node) -> void:
	var poly := NavigationPolygon.new()
	poly.agent_radius = 10.0
	poly.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	poly.parsed_collision_mask = 1
	# Playable area (inside the barricades / edge fog), in world px.
	poly.add_outline(PackedVector2Array([
		Vector2(96, 288), Vector2(5664, 288), Vector2(5664, 4128), Vector2(96, 4128)]))
	var source := NavigationMeshSourceGeometryData2D.new()
	NavigationServer2D.parse_source_geometry_data(poly, source, city)
	NavigationServer2D.bake_from_source_geometry_data_async(poly, source,
		_on_navigation_baked.bind(poly, city))


func _on_navigation_baked(poly: NavigationPolygon, city: Node) -> void:
	var region := NavigationRegion2D.new()
	region.name = "ZombieNavigation"
	region.navigation_polygon = poly
	city.add_child.call_deferred(region)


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
