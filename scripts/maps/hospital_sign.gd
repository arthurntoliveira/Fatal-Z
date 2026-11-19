@tool
extends Node2D
## The red cross painted on the hospital roof, in the building's own art
## pixels (this node is a child of the building sprite, so it shares its
## scale and draws with it).
##
## Years of weather on it: faded, grimy paint chipped at the edges, flakes
## gone down to the roof, rain streaks and a crack running through. It is lit
## by the night like the roof around it. A neon tube runs around the cross:
## dead until the city power comes back (CityPower), then it flickers on when
## the power-on wave reaches it and keeps sputtering, with one broken section.

const SIZE := 36
const PAINT := Color("a9a293")
const PAINT_DIRTY := Color("8f897c")
const PAINT_LIGHT := Color("bab3a2")
const STREAK := Color("807a6f")
const RED := Color("7f332e")
const RED_LIGHT := Color("94403a")
const RED_DARK := Color("672a27")
const CRACK := Color("2a262e")
const TUBE_DEAD := Color("3a2c30")
const TUBE_CLIP := Color("1d191e")
const TUBE_LIT := Color("ff6a52")
const TUBE_HALO := Color(1.0, 0.24, 0.18, 0.35)
## The tube around the cross (corners, in image pixels).
const TUBE := [Vector2i(11, 2), Vector2i(23, 2), Vector2i(23, 11), Vector2i(32, 11),
	Vector2i(32, 23), Vector2i(23, 23), Vector2i(23, 32), Vector2i(11, 32),
	Vector2i(11, 23), Vector2i(2, 23), Vector2i(2, 11), Vector2i(11, 11), Vector2i(11, 2)]
## Segments of TUBE that never light (index of the first corner) and the one
## that sputters on its own.
const BROKEN_SEGMENT := 4
const LOOSE_SEGMENT := 8

static var _texture: ImageTexture

var _t := 0.0
var _boot := INF
var _powered := false
var _key := ""
var _tube: Node2D
var _glow: PointLight2D


func _ready() -> void:
	_tube = Node2D.new()
	_tube.name = "Tube"
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_tube.material = unshaded
	_tube.draw.connect(_draw_lit_tube)
	add_child(_tube)
	_glow = PointLight2D.new()
	_glow.name = "Glow"
	_glow.texture = preload("res://scenes/maps/fx/light_radial.tres")
	_glow.texture_scale = 0.45   # doubled by the building scale
	_glow.color = Color(1.0, 0.28, 0.2)
	_glow.energy = 0.6
	_glow.enabled = false
	add_child(_glow)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	_boot += delta
	var on := NetGame.instance != null and NetGame.instance.power.stage == CityPower.Stage.ONLINE
	if on and not _powered:
		_boot = -CityPower.wave_delay(get_tree(), global_position)
	_powered = on
	var key := "%s%s" % [_lit(), _loose_lit()]
	if key != _key:
		_key = key
		_glow.enabled = _lit()
		_glow.energy = 0.6 if _loose_lit() else 0.45
		_tube.queue_redraw()


## The tube is on: after the wave got here, with short blackouts now and then.
func _lit() -> bool:
	if not _powered or not CityPower.boot_lit(_boot, 31):
		return false
	var k := fposmod(_t, 6.7)
	return not (k < 0.08 or (k > 0.2 and k < 0.26))


func _loose_lit() -> bool:
	return _lit() and absi(hash(int(_t * 9.0))) % 100 < 70


func _draw() -> void:
	if _texture == null:
		_texture = _paint()
	var origin := Vector2(-SIZE / 2.0, -SIZE / 2.0)
	draw_texture(_texture, origin)
	# The dead tube and its clips are always there, lit by the night.
	for i in TUBE.size() - 1:
		_tube_line(self, origin, i, TUBE_DEAD)
	for i in TUBE.size() - 1:
		var a: Vector2i = TUBE[i]
		var b: Vector2i = TUBE[i + 1]
		var mid := Vector2(a + b) / 2.0
		draw_rect(Rect2(origin + mid.floor(), Vector2.ONE), TUBE_CLIP)


func _draw_lit_tube() -> void:
	if not _lit():
		return
	var origin := Vector2(-SIZE / 2.0, -SIZE / 2.0)
	for i in TUBE.size() - 1:
		if i == BROKEN_SEGMENT or (i == LOOSE_SEGMENT and not _loose_lit()):
			continue
		var a := origin + Vector2(TUBE[i]) + Vector2(0.5, 0.5)
		var b := origin + Vector2(TUBE[i + 1]) + Vector2(0.5, 0.5)
		_tube.draw_line(a, b, TUBE_HALO, 3.0)
	for i in TUBE.size() - 1:
		if i == BROKEN_SEGMENT or (i == LOOSE_SEGMENT and not _loose_lit()):
			continue
		_tube_line(_tube, origin, i, TUBE_LIT)


func _tube_line(item: CanvasItem, origin: Vector2, i: int, color: Color) -> void:
	var a: Vector2i = TUBE[i]
	var b: Vector2i = TUBE[i + 1]
	var r := Rect2i(a, Vector2i.ONE).merge(Rect2i(b, Vector2i.ONE))
	item.draw_rect(Rect2(origin + Vector2(r.position), Vector2(r.size)), color)


## The weathered paint, generated once: chipped square, cross, flakes down to
## the roof (transparent), rain streaks and a crack.
static func _paint() -> ImageTexture:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5311
	var flakes: Array[Vector3] = []
	for i in 9:
		flakes.append(Vector3(rng.randf_range(2, 33), rng.randf_range(2, 33), rng.randf_range(1.0, 2.6)))
	# Two bigger patches where the paint has come off in sheets.
	flakes.append(Vector3(29, 6, 3.6))
	flakes.append(Vector3(5, 30, 3.2))
	var crack: Array[Vector2i] = []
	var cy := 8.0
	for x in range(1, SIZE - 1):
		cy += rng.randf_range(-0.6, 1.1)
		crack.append(Vector2i(x, int(cy)))
	for y in SIZE:
		for x in SIZE:
			var edge := mini(mini(x - 2, 33 - x), mini(y - 2, 33 - y))
			if edge < 0:
				continue
			var n := _noise(x, y)
			if edge == 0 and n < 0.4:
				continue                        # chipped edge
			var c := PAINT
			if n < 0.16:
				c = PAINT_DIRTY
			elif n > 0.93:
				c = PAINT_LIGHT
			var in_cross := (x >= 13 and x <= 21 and y >= 4 and y <= 30) \
				or (y >= 13 and y <= 21 and x >= 4 and x <= 30)
			if in_cross:
				c = RED
				if n < 0.2:
					c = RED_DARK
				elif (x == 13 or y == 4 or (y == 13 and (x < 13 or x > 21)) or (x == 4 and y >= 13)) and n > 0.3:
					c = RED_LIGHT
			# Rain streaks run down from the lower half.
			if y > 20 and _noise(x, 0) < 0.3 and _noise(x, y / 3) < 0.7:
				c = c.lerp(STREAK, 0.5)
			var gone := false
			for f in flakes:
				var d := Vector2(x + 0.5 - f.x, y + 0.5 - f.y).length() / f.z
				if d < 0.75 or (d < 1.0 and n < 0.55):
					gone = true
			if gone:
				continue
			img.set_pixel(x, y, c)
	for p in crack:
		img.set_pixel(p.x, p.y, Color(CRACK, 0.9))
		if _noise(p.x, p.y) < 0.35:
			img.set_pixel(p.x, mini(p.y + 1, SIZE - 1), Color(CRACK, 0.6))
	return ImageTexture.create_from_image(img)


static func _noise(x: int, y: int) -> float:
	return float(absi(hash(x * 73856093 ^ y * 19349663)) % 1000) / 1000.0
