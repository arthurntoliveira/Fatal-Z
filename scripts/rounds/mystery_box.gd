class_name MysteryBox
extends Node2D
## The Mystery Box (CoD Zombies): pay Arsenal.BOX_PRICE points and it spins
## through the weapons, then offers a random one (Arsenal.roll_box()) for a
## few seconds; press F to take it. Taking a gun with both hands full drops
## the gun in the hands.
##
## - The weapons flash by faster and then slower, then the pick shows up.
## - After a few rolls the box may show a bear instead: the points come back,
##   the box laughs, flies off and shows up at another of the map's spots
##   (MysteryBoxSpawn markers, MapData.box_spots) in an open area.
## - A pillar of light (ArenaFX.Beacon) marks where it is from afar.
##
## In groups "interactables" (see Interactor) and "mystery_box".

enum State { IDLE, ROLLING, OFFER, LEAVING, AWAY }

const PAINT := Color(0.55, 0.9, 0.86)
const CELL := 2.0
const ROLL_TIME := 3.6
const OFFER_TIME := 11.0
## Rolls before the bear can show up, and its chance per roll after that.
const SAFE_ROLLS := 4
const BEAR_CHANCE := 0.2
const AWAY_TIME := 7.0
const RADIUS := 64.0
## "?" glyph, 5x7 art pixels.
const GLYPH := [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]
## Pixel bear, 9x9 ("#" fur, "+" dark, "o" muzzle).
const BEAR := ["##.....##", "#+#####+#", ".#######.", ".#+###+#.", ".##ooo##.",
	"..#o+o#..", "..#####..", ".###.###.", ".##...##."]

var spots: Array[Node2D] = []
var spot := 0
var state := State.IDLE
var weapon := -1

var _uses := 0
var _t := 0.0
var _flip_left := 0.0
var _shown := -1
var _bear := false
var _lid := 0.0
var _icon: Sprite2D
var _glyph: Node2D
var _light: PointLight2D
var _beacon: Node2D


func _ready() -> void:
	add_to_group(&"interactables")
	add_to_group(&"mystery_box")
	_light = PointLight2D.new()
	_light.texture = WeaponFX.light_texture()
	_light.texture_scale = 0.4
	_light.color = PAINT
	_light.energy = 0.4
	_light.position = Vector2(0, -34)
	add_child(_light)
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_glyph = Node2D.new()
	_glyph.material = unshaded
	_glyph.draw.connect(_draw_glyph)
	add_child(_glyph)
	_icon = Sprite2D.new()
	_icon.material = unshaded
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.visible = false
	add_child(_icon)
	_move_to(spot)


func _process(delta: float) -> void:
	_t += delta
	var open := state == State.ROLLING or state == State.OFFER or (state == State.LEAVING and _t < 1.6)
	_lid = move_toward(_lid, 1.0 if open else 0.0, delta * 5.0)
	_light.energy = (0.3 + 0.2 * Pulse.heartbeat()) + _lid * 0.7
	match state:
		State.ROLLING:
			_flip_left -= delta
			if _flip_left <= 0.0 and _t < ROLL_TIME:
				_flip_left = lerpf(0.06, 0.32, pow(_t / ROLL_TIME, 2.0))
				_shown = Arsenal.random_weapon(_shown)
				_show_weapon(_shown)
				Sfx.play(&"box_tick", -8.0, 1.0, 0.1)
			_icon.position = Vector2(0, lerpf(-34.0, -82.0, minf(_t / 0.6, 1.0)))
			if _t >= ROLL_TIME:
				_reveal()
		State.OFFER:
			# The gun sinks back into the box; it blinks before it is gone.
			_icon.position = Vector2(0, lerpf(-82.0, -40.0, _t / OFFER_TIME))
			_icon.visible = not (_t > OFFER_TIME - 3.0 and fmod(_t, 0.3) < 0.12)
			if _t >= OFFER_TIME:
				_close()
		State.LEAVING:
			if _t >= 1.6 and _t - delta < 1.6:
				_fly_away()
		State.AWAY:
			if _t >= AWAY_TIME:
				_come_back()
	queue_redraw()
	_glyph.queue_redraw()


## The spin ends: a weapon, or the bear.
func _reveal() -> void:
	if state != State.ROLLING:
		return
	_t = 0.0
	if _bear:
		state = State.LEAVING
		_icon.visible = false
		Sfx.play(&"box_laugh", 0.0, 1.0, 0.0)
		var director := _director()
		if director:
			director.refund(Arsenal.BOX_PRICE)
			director.notice.emit("BYE BYE", Color(0.86, 0.47, 0.18))
		return
	var holder := _holder()
	weapon = Arsenal.roll_box(holder.slots if holder else [])
	_show_weapon(weapon)
	state = State.OFFER
	Sfx.play(&"ui_buy", 0.0, 1.2, 0.0)
	WeaponFX.sparks(global_position + Vector2(0, -80), Vector2.UP, 10, 160.0, 0.25, PAINT)


# --- Interactable ---------------------------------------------------------------------

func interact_point() -> Vector2:
	return global_position + Vector2(0, 8)


func interact_radius() -> float:
	return RADIUS


func interact_prompt() -> Dictionary:
	match state:
		State.IDLE:
			return {"text": "ROLL THE MYSTERY BOX", "price": Arsenal.BOX_PRICE}
		State.OFFER:
			return {"text": "TAKE %s" % String(WeaponCatalog.get_weapon(weapon).name).to_upper(), "price": 0}
	return {}


func interact() -> void:
	match state:
		State.IDLE:
			var director := _director()
			if director == null or not director.spend(Arsenal.BOX_PRICE):
				Sfx.play(&"ui_error", 0.0, 1.0, 0.0)
				return
			_roll()
		State.OFFER:
			var holder := _holder()
			if holder:
				holder.give_weapon(weapon)
				Sfx.play(&"reload", 0.0, 1.0, 0.0)
			_close()


func _roll() -> void:
	_uses += 1
	Game.stats.boxes = int(Game.stats.get("boxes", 0)) + 1
	_bear = _uses > SAFE_ROLLS and not _move_options().is_empty() and randf() < BEAR_CHANCE
	state = State.ROLLING
	_t = 0.0
	_flip_left = 0.0
	_icon.visible = true
	Sfx.play(&"box_open", 0.0, 1.0, 0.0)


func _close() -> void:
	state = State.IDLE
	weapon = -1
	_icon.visible = false
	_t = 0.0


# --- Moving -----------------------------------------------------------------------------

func _fly_away() -> void:
	if is_instance_valid(_beacon):
		_beacon.queue_free()
	var t := create_tween()
	t.tween_property(self, "position:y", position.y - 90.0, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 1.6)
	t.tween_callback(func() -> void:
		state = State.AWAY
		_t = 0.0
		visible = false)
	WeaponFX.dust(global_position, Vector2.UP, 10, 0.5)


## Other spots the box can move to: only in open areas (not behind a
## barricade still standing).
func _move_options() -> Array:
	var areas := get_tree().get_first_node_in_group(&"map_areas") as MapAreas
	var options := []
	for i in spots.size():
		if i != spot and (areas == null or areas.is_open(spots[i].global_position)):
			options.append(i)
	return options


func _come_back() -> void:
	var options := _move_options()
	_move_to(options.pick_random() if not options.is_empty() else spot)
	_uses = 0
	_close()
	visible = true
	modulate.a = 1.0
	WeaponFX.flash_light(global_position + Vector2(0, -30), 2.5, 3.0, PAINT, 0.5)
	WeaponFX.dust(global_position, Vector2.UP, 12, 0.5)
	var director := _director()
	if director:
		director.notice.emit("THE MYSTERY BOX HAS MOVED", PAINT)


func _move_to(i: int) -> void:
	spot = i
	if spots.is_empty():
		return
	global_position = spots[spot].global_position + Vector2(0, 10)
	if is_instance_valid(_beacon):
		_beacon.queue_free()
	_beacon = ArenaFX.Beacon.new()
	_beacon.position = Vector2(0, -24)
	add_child(_beacon)


# --- Drawing ----------------------------------------------------------------------------

func _show_weapon(i: int) -> void:
	var d := WeaponCatalog.get_weapon(i)
	var atlas := AtlasTexture.new()
	atlas.atlas = d.texture
	atlas.region = Rect2(d.used)
	_icon.texture = atlas
	_icon.scale = Vector2.ONE * clampf(float(d.scale) * 2.4, 0.75, 3.0)
	_icon.visible = true


## The box: a dark wooden chest with metal bands, seen from above and in front.
func _draw() -> void:
	var w := 84.0
	var front := 24.0
	var top := 16.0
	var wood := Color(0.17, 0.1, 0.06)
	var plank := Color(0.24, 0.15, 0.08)
	var band := Color(0.33, 0.31, 0.28)
	var ink := Color(0.03, 0.02, 0.02)
	# Shadow.
	draw_rect(Rect2(-w / 2.0 - 2, -4, w + 4, 8), Color(0, 0, 0, 0.35))
	# Front face.
	draw_rect(Rect2(-w / 2.0 - 2, -front - 2, w + 4, front + 2), ink)
	draw_rect(Rect2(-w / 2.0, -front, w, front), wood)
	for k in 3:
		draw_rect(Rect2(-w / 2.0, -front + 2 + k * 6, w, 2), plank)
	for x in [-w / 2.0 + 6, w / 2.0 - 10]:
		draw_rect(Rect2(x, -front, 4, front), band)
	# Lid: closed it is the top of the box; open it stands up behind it.
	var lid_h := lerpf(top, 6.0, _lid)
	var lid_y := -front - lid_h - _lid * 18.0
	if _lid > 0.05:
		# The inside glows.
		draw_rect(Rect2(-w / 2.0, -front - top, w, top), Color(0.08, 0.06, 0.05))
		draw_rect(Rect2(-w / 2.0 + 4, -front - top + 2, w - 8, top - 4), Color(PAINT, 0.35 * _lid))
	draw_rect(Rect2(-w / 2.0 - 2, lid_y - 2, w + 4, lid_h + 4), ink)
	draw_rect(Rect2(-w / 2.0, lid_y, w, lid_h), plank if _lid < 0.5 else wood)
	draw_rect(Rect2(-w / 2.0, lid_y, w, 2), Color(0.38, 0.25, 0.15))
	for x in [-w / 2.0 + 6, w / 2.0 - 10]:
		draw_rect(Rect2(x, lid_y, 4, lid_h), band)


## The "?" on the front glows (unshaded) and throbs; the bear
## stands in the box when it is about to leave.
func _draw_glyph() -> void:
	var hb := Pulse.heartbeat()
	var a := 0.7 + 0.3 * hb
	var origin := Vector2(-5.0, -20.0)
	for y in GLYPH.size():
		for x in 5:
			if GLYPH[y][x] == "#":
				_glyph.draw_rect(Rect2(origin + Vector2(x, y) * CELL, Vector2(CELL, CELL)), Color(PAINT.lightened(0.3 * hb), a))
	if state == State.LEAVING and _t < 1.6:
		var bo := Vector2(-9.0, -96.0 + minf(_t, 0.4) * 40.0)
		for y in BEAR.size():
			for x in 9:
				var c: String = BEAR[y][x]
				var col := Color(0.55, 0.36, 0.2) if c == "#" else (Color(0.12, 0.07, 0.04) if c == "+" else Color(0.85, 0.7, 0.5))
				if c != ".":
					_glyph.draw_rect(Rect2(bo + Vector2(x, y) * CELL, Vector2(CELL, CELL)), col)


func _director() -> RoundDirector:
	return get_tree().get_first_node_in_group(&"round_director") as RoundDirector


func _holder() -> WeaponHolder:
	var player := get_tree().get_first_node_in_group(&"player")
	return player.get_node_or_null(^"AimPivot") as WeaponHolder if player else null
