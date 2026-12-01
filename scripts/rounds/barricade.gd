class_name Barricade
extends Node2D
## A barricade between two areas of a map (the buyable doors of CoD
## Zombies): a line of junk piled across the street (concrete blocks,
## sandbags, barbed wire, wrecked cars, barrels, crates, rubble: the city's
## own prop art) with a solid wall along it. Walk up to it from the open side
## and press F to buy it: the pile collapses from where it was bought, the
## wall goes away and the area on the other side opens (MapAreas). When both
## sides end up open through other barricades, it comes down by itself.
##
## Built from MapData.barricades by MapAreas. It is a child of City/World
## (Y-sorted, so the junk sorts with the player and the zombies), and its wall
## is a static collider, so the navigation mesh routes the zombies around it
## until it is cleared (then the mesh is baked again).

const Props := preload("res://scripts/maps/city_props.gd")
## Junk the line is made of, in order (repeats). [prop id, scale]
const JUNK := [
	["concrete_block", 1.0], ["sandbag_a", 1.0], ["barbed_a", 1.25], ["crates_a", 1.0],
	["car_wreck_blue", 1.25], ["sandbags_pile", 1.0], ["barrels_blue", 1.0], ["rubble_h", 1.0],
	["sign_warn", 1.5], ["pallets_a", 1.0], ["barbed_d", 1.25], ["concrete_block", 1.0],
	["car_flip", 1.25], ["crates_b", 1.0], ["rubble_j", 1.0], ["barrels_mix", 1.0],
	["sandbag_c", 1.0], ["barbed_b", 1.25],
]
## Distance between two pieces of junk along the line, world px.
const STEP := 62.0
## Thickness of the wall (world px) and how near the player must be to buy it.
const THICKNESS := 56.0
const RADIUS := 72.0

## Ends of the line (world px), the price, and the two areas it separates.
var from := Vector2.ZERO
var to := Vector2.ZERO
var price := 1000
var areas: Array = []
## Seed of the junk layout (the same barricade looks the same every game).
var layout_seed := 0
var cleared := false

var _body: StaticBody2D
var _pieces: Array[Sprite2D] = []
var _built := false


func _ready() -> void:
	y_sort_enabled = true
	add_to_group(&"interactables")
	add_to_group(&"barricades")
	_body = StaticBody2D.new()
	_body.name = "Wall"
	var shape := RectangleShape2D.new()
	shape.size = Vector2(from.distance_to(to), THICKNESS)
	var cs := CollisionShape2D.new()
	cs.shape = shape
	_body.add_child(cs)
	_body.position = (from + to) / 2.0
	_body.rotation = (to - from).angle()
	add_child(_body)


func _physics_process(_delta: float) -> void:
	# The junk is laid on the first physics frame, when the city colliders can
	# be queried: no junk over buildings or props already in the way.
	if not _built:
		_built = true
		_lay_junk()
		set_physics_process(false)


func _lay_junk() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + layout_seed
	var space := get_world_2d().direct_space_state
	var probe := RectangleShape2D.new()
	probe.size = Vector2(28, 10)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = 1
	query.exclude = [_body.get_rid()]
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var count := int(length / STEP)
	var k := rng.randi() % JUNK.size()
	for i in count + 1:
		var p := from + dir * minf(i * STEP + STEP * 0.5, length)
		p += dir.orthogonal() * rng.randf_range(-8.0, 8.0)
		p = p.round()
		query.transform = Transform2D(0.0, p + Vector2(0, -8))
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var piece := _piece(JUNK[k % JUNK.size()], rng)
		k += 1 + (rng.randi() % 2)
		if piece == null:
			continue
		piece.position = p
		add_child(piece)
		_pieces.append(piece)


func _piece(entry: Array, rng: RandomNumberGenerator) -> Sprite2D:
	var d: Array = Props.PROPS.get(String(entry[0]), [])
	if d.is_empty():
		return null
	var r: Rect2 = d[1]
	var s := Sprite2D.new()
	s.texture = load("res://assets/maps/generated/props_%s.res" % String(d[0]).to_lower())
	s.region_enabled = true
	s.region_rect = r
	s.centered = false
	s.offset = Vector2(-roundf(r.size.x / 2.0), -r.size.y)
	s.scale = Vector2.ONE * float(entry[1])
	s.flip_h = rng.randf() < 0.5
	return s


# --- Interactable ---------------------------------------------------------------------

## The point of the line closest to this copy's player (the line is long).
func interact_point() -> Vector2:
	var player := NetGame.instance.local_player if NetGame.instance else null
	return closest_to(player)


func closest_to(player: Node2D) -> Vector2:
	if not is_instance_valid(player):
		return from
	return Geometry2D.get_closest_point_to_segment(player.global_position, from, to)


func interact_radius() -> float:
	return RADIUS


func interact_prompt() -> Dictionary:
	if cleared:
		return {}
	var map_areas := _areas()
	if map_areas == null:
		return {}
	var locked := ""
	var reachable := false
	for id in areas:
		if map_areas.is_area_open(String(id)):
			reachable = true
		else:
			locked = map_areas.area_name(String(id))
	if not reachable or locked == "":
		return {}
	return {"text": "CLEAR THE BARRICADE  ·  %s" % locked, "price": price}


## Host: actor pays to clear it; it comes down on every copy.
func interact(actor: Player) -> void:
	if cleared:
		return
	var hub := NetGame.instance
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	if director == null or hub == null or not director.spend(price, actor.peer_id):
		if hub:
			hub.to_owner(actor, &"feedback", [&"ui_error"])
		return
	hub.to_owner(actor, &"feedback", [&"ui_buy"])
	hub.to_owner(actor, &"add_stat", ["barricades", 1])
	var at := closest_to(actor)
	clear(at)
	if NetGame.online():
		_net_clear.rpc(at)


@rpc("authority", "call_remote", "reliable")
func _net_clear(at: Vector2) -> void:
	clear(at)


## Takes the barricade down, starting from `at`, and opens the areas.
## bought = false: it comes down by itself (MapAreas, both sides already
## open): no stats, no shake and no sound.
func clear(at: Vector2, bought := true) -> void:
	if cleared:
		return
	cleared = true
	# Out of the tree right away, so the navigation bake below no longer sees it.
	remove_child(_body)
	_body.queue_free()
	if bought:
		get_tree().call_group(&"player_camera", &"add_trauma", 0.35)
		Sfx.play_at(&"barricade_crash", at)
	for piece in _pieces:
		var delay := minf(piece.global_position.distance_to(at) * 0.0012, 1.6)
		var t := piece.create_tween()
		t.tween_interval(delay)
		t.tween_callback(_crumble.bind(piece, bought))
		t.tween_property(piece, "position:y", piece.position.y - 14.0, 0.12).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(piece, "modulate:a", 0.0, 0.45)
		t.tween_callback(piece.queue_free)
	get_tree().create_timer(1.8, false).timeout.connect(queue_free)
	var map_areas := _areas()
	if map_areas:
		for id in areas:
			map_areas.open_area(String(id))


func _crumble(piece: Sprite2D, loud: bool) -> void:
	WeaponFX.dust(piece.global_position, Vector2.UP, 6, 0.5)
	if loud and randf() < 0.4:
		Sfx.play_at(&"rubble", piece.global_position, 0.0, randf_range(0.85, 1.2))


func _areas() -> MapAreas:
	return get_tree().get_first_node_in_group(&"map_areas") as MapAreas
