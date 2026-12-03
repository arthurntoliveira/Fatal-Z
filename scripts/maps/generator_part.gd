@tool
extends Node2D
## A generator part lying on the ground, waiting to be taken (CityPower).
##
## Pixel art like the props of the city: a sprite built once per part on the
## art-pixel grid (2 world px), with a dark outline, three shaded tones lit
## from the top left (dithered where they meet), dirt and wear.
##
## It has to read as "take me" at first sight, apart from the clutter of the
## city, so it is marked in the objective's gold: a warm light of its own
## that breathes, a gold rim around the sprite, a gold chalk circle on the
## ground (brighter when a player is near), and the light sliding along an
## edge of its metal every second or so.
## Taking one (collect_fx(), on every copy) lifts a fading copy off the ground.

@export var part: CityPower.Part = CityPower.Part.FUSE:
	set(value):
		part = value
		queue_redraw()

const ART := 2.0
const OUTLINE := Color(0.1, 0.09, 0.09)
## The objective's gold (as the HUD's GENERATOR PARTS line).
const GOLD := Color(1.0, 0.8, 0.4)
const CHALK := Color(1.0, 0.86, 0.52)
const GLINT := Color(1.0, 0.96, 0.84)
## One breath of the light and the rim (seconds).
const BREATH := 1.4
## Chalk circle on the ground (art px radii) and how close a player has to be
## for it to brighten (world px).
const RING := Vector2(17, 7)
const NEAR := 110.0

static var _sprites := {}
static var _rims := {}

var _t := 0.0
var _near := 0.0
var _chalk: Node2D
var _glint: Node2D
var _light: PointLight2D


func _ready() -> void:
	add_to_group(&"generator_parts")
	_t = randf() * 10.0
	# Chalk and glint ignore the night (like the chalked wall weapons); the
	# part itself is lit by the scene.
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_chalk = Node2D.new()
	_chalk.material = unshaded
	_chalk.show_behind_parent = true
	_chalk.draw.connect(_draw_chalk)
	add_child(_chalk)
	_glint = Node2D.new()
	_glint.material = unshaded
	_glint.draw.connect(_draw_glint)
	add_child(_glint)
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")
		# Its own warm light: the part is seen at night, not just its marks.
		_light = PointLight2D.new()
		_light.texture = WeaponFX.light_texture()
		_light.texture_scale = 0.4
		_light.color = GOLD
		_light.position = Vector2(0, -sprite(part).get_height() * ART * 0.5)
		add_child(_light)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var player := NetGame.instance.local_player if (not Engine.is_editor_hint() and NetGame.instance) else null
	var near := is_instance_valid(player) and player.global_position.distance_to(global_position) < NEAR
	_near = move_toward(_near, 1.0 if near else 0.0, delta * 3.0)
	if _light:
		_light.energy = 0.75 + 0.45 * _breath()
	_chalk.queue_redraw()
	_glint.queue_redraw()


## 0..1, slow and smooth.
func _breath() -> float:
	return 0.5 + 0.5 * sin(_t * TAU / BREATH)


## Taken: a copy of the part rises and fades, a little dust where it lay.
func collect_fx() -> void:
	var ghost := Sprite2D.new()
	var tex := sprite(part)
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.scale = Vector2(ART, ART)
	ghost.centered = false
	ghost.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height())
	ghost.position = position
	get_parent().add_child(ghost)
	var t := ghost.create_tween().set_parallel(true)
	t.tween_property(ghost, "position:y", position.y - 30.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(ghost, "scale", Vector2.ONE * ART * 1.2, 0.45)
	t.tween_property(ghost, "modulate:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(ghost.queue_free)
	WeaponFX.dust(global_position, Vector2.UP, 4, 0.4)


func interact_point() -> Vector2:
	return global_position


func interact_radius() -> float:
	return 46.0


func interact_prompt() -> Dictionary:
	if not visible or not NetGame.instance or part in NetGame.instance.power.collected:
		return {}
	return {"text": "TAKE THE %s  ·  GENERATOR PART" % CityPower.PART_NAMES[part]}


func interact(actor: Player) -> void:
	var hub := NetGame.instance
	if hub and hub.power.can_use(actor, interact_point(), interact_radius()):
		hub.power.collect(part)


# --- Drawing -------------------------------------------------------------------------

func _draw() -> void:
	var tex := sprite(part)
	var w := tex.get_width()
	var h := tex.get_height()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(ART, ART))
	# Its shadow on the ground, dithered.
	for y in 3:
		for x in range(-w / 2 - 1, w / 2 + 1):
			if (x + y) % 2 == 0 and absf(x) < w / 2.0 + 1.0 - y:
				draw_rect(Rect2(x, -2 + y, 1, 1), Color(0.03, 0.03, 0.04, 0.5))
	draw_texture(tex, Vector2(-w / 2, -h))


## A rough chalk circle on the ground around the part: one continuous
## hand-drawn stroke, a little lopsided, worn through in a few places.
func _draw_chalk() -> void:
	var a := 0.55 + 0.15 * _breath() + 0.3 * _near
	var steps := 220
	var last := Vector2(INF, INF)
	for i in steps:
		# Worn gaps: a few short stretches of the stroke are missing.
		if _hash(i / 11 + part * 31) % 6 == 0:
			continue
		var ang := TAU * i / steps
		var wobble := 1.0 + 0.07 * sin(ang * 3.0 + part) + 0.03 * sin(ang * 7.0)
		var p := (Vector2(cos(ang) * RING.x, sin(ang) * RING.y - 1.0) * wobble).round()
		if p == last:
			continue
		last = p
		var c := Color(CHALK, a * (0.75 if _hash(i + part * 7) % 4 == 0 else 1.0))
		_chalk.draw_rect(Rect2(p * ART, Vector2(ART, ART)), c)
	# The stroke overshoots where it was closed.
	for i in 4:
		var ang := -0.5 + i * 0.09
		var p := Vector2(cos(ang) * (RING.x + 1.0), sin(ang) * (RING.y + 0.5) - 1.0)
		_chalk.draw_rect(Rect2(p.round() * ART, Vector2(ART, ART)), Color(CHALK, a * 0.8))


## A gold rim just outside its dark outline, breathing; and every second or
## so the light slides along an edge of the metal.
func _draw_glint() -> void:
	var rim := rim_texture(part)
	_glint.draw_set_transform(Vector2.ZERO, 0.0, Vector2(ART, ART))
	_glint.draw_texture(rim, Vector2(-rim.get_width() / 2, -rim.get_height() + 1),
		Color(1, 1, 1, 0.55 + 0.45 * _breath()))
	_glint.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var period := 1.6
	var k := fposmod(_t + part * 0.7, period)
	if k > 0.3:
		return
	var f := 1.0 - absf(k - 0.15) / 0.15
	var tex := sprite(part)
	var spot: Vector2 = _spec(part)
	var at := (Vector2(-tex.get_width() / 2, -tex.get_height()) + spot) * ART
	# The light slides along the metal edge: two pixels running across it
	# (no star-shaped twinkle).
	var run := roundf((k / 0.3) * 4.0 - 2.0)
	var c := Color(GLINT, 0.4 + 0.5 * f)
	_glint.draw_rect(Rect2(at + Vector2(run * ART, 0), Vector2(ART * 2.0, ART)), c)


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ ((n * 19349663) >> 3)
	return absi(x) & 0x7fffffff


# --- The sprites -----------------------------------------------------------------------
## Each part is made of layers painted in order: a mask (which art pixels it
## covers), three tones and how they fall (edge light, or the bands of a
## cylinder lying down or standing up). Then details, dirt, and the outline
## around everything.

## Where the light catches the metal (art px in the sprite).
static func _spec(which: int) -> Vector2:
	match which:
		CityPower.Part.FUSE:
			return Vector2(19, 3)
		CityPower.Part.WIRING:
			return Vector2(22, 7)
		CityPower.Part.BELT:
			return Vector2(5, 3)
	return Vector2(5, 5)


static func sprite(which: int) -> ImageTexture:
	if _sprites.has(which):
		return _sprites[which]
	var spec := _design(which)
	var size: Vector2i = spec.size
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211 + which
	for layer in spec.layers:
		var mask: Callable = layer.mask
		for y in size.y:
			for x in size.x:
				if not mask.call(x, y):
					continue
				img.set_pixel(x, y, _tone(layer, mask, x, y))
	for d in spec.get("details", []):
		img.set_pixel(d[0], d[1], d[2])
	# Dirt and wear on the painted pixels.
	for y in size.y:
		for x in size.x:
			var c := img.get_pixel(x, y)
			# Not on light labels or ceramic: specks there read as faces.
			if c.a > 0.5 and c.get_luminance() < 0.62 and rng.randf() < float(spec.get("dirt", 0.06)):
				img.set_pixel(x, y, c.darkened(0.16))
	# Dark outline around the whole shape (holes included).
	var out := img.duplicate() as Image
	for y in size.y:
		for x in size.x:
			if img.get_pixel(x, y).a > 0.5:
				continue
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + n
				if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and img.get_pixel(q.x, q.y).a > 0.5:
					out.set_pixel(x, y, OUTLINE)
					break
	var tex := ImageTexture.create_from_image(out)
	_sprites[which] = tex
	return tex


## One art pixel of rim all around the sprite (outline included), white, to
## be tinted gold: one pixel larger on every side than the sprite.
static func rim_texture(which: int) -> ImageTexture:
	if _rims.has(which):
		return _rims[which]
	var src := sprite(which).get_image()
	var w := src.get_width()
	var h := src.get_height()
	var img := Image.create(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	for y in h + 2:
		for x in w + 2:
			var sx := x - 1
			var sy := y - 1
			if sx >= 0 and sy >= 0 and sx < w and sy < h and src.get_pixel(sx, sy).a > 0.5:
				continue
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(sx, sy) + n
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and src.get_pixel(q.x, q.y).a > 0.5:
					img.set_pixel(x, y, Color(GOLD, 1.0))
					break
	var tex := ImageTexture.create_from_image(img)
	_rims[which] = tex
	return tex


## The tone of a layer pixel: light from the top left.
static func _tone(layer: Dictionary, mask: Callable, x: int, y: int) -> Color:
	var base: Color = layer.base
	var hi: Color = layer.hi
	var lo: Color = layer.lo
	match String(layer.get("shade", "edge")):
		"hcyl", "vcyl":
			# A cylinder: a band of light near the top (lying) or left (standing).
			var along := y if layer.shade == "hcyl" else x
			var a := along
			var b := along
			while mask.call(x if layer.shade == "hcyl" else a - 1, a - 1 if layer.shade == "hcyl" else y):
				a -= 1
			while mask.call(x if layer.shade == "hcyl" else b + 1, b + 1 if layer.shade == "hcyl" else y):
				b += 1
			var r := float(along - a) / maxf(float(b - a), 1.0)
			if r < 0.22:
				return hi
			if r < 0.36:
				return hi if (x + y) % 2 == 0 else base
			if r > 0.8:
				return lo
			if r > 0.66:
				return lo if (x + y) % 2 == 0 else base
			return base
	# Edge light: lit where the shape faces up or left, shaded down or right.
	if not mask.call(x, y - 1) or not mask.call(x - 1, y):
		return hi
	if not mask.call(x, y + 1) or not mask.call(x + 1, y):
		return lo
	return base


static func _box(x0: int, y0: int, x1: int, y1: int) -> Callable:
	return func(x: int, y: int) -> bool: return x >= x0 and x <= x1 and y >= y0 and y <= y1


static func _ring(cx: float, cy: float, rx: float, ry: float, t: float) -> Callable:
	return func(x: int, y: int) -> bool:
		var o := pow((x - cx) / rx, 2.0) + pow((y - cy) / ry, 2.0)
		var i := pow((x - cx) / maxf(rx - t, 0.5), 2.0) + pow((y - cy) / maxf(ry - t, 0.5), 2.0)
		return o <= 1.0 and i > 1.0


static func _layer(mask: Callable, base: Color, hi: Color, lo: Color, shade := "edge") -> Dictionary:
	return {"mask": mask, "base": base, "hi": hi, "lo": lo, "shade": shade}


static func _design(which: int) -> Dictionary:
	var brass := [Color(0.72, 0.54, 0.27), Color(0.93, 0.77, 0.42), Color(0.45, 0.31, 0.14)]
	var steel := [Color(0.6, 0.61, 0.6), Color(0.84, 0.85, 0.82), Color(0.36, 0.37, 0.37)]
	var ink := Color(0.24, 0.21, 0.19)
	match which:
		CityPower.Part.FUSE:
			# An industrial cartridge fuse: ceramic body, red rating band,
			# brass caps and steel blades, lying on its side.
			# The printed rating: one line of tiny type on each side of the band.
			var details := []
			for x in [7, 9, 14, 16]:
				details.append([x, 6, Color(0.5, 0.45, 0.4)])
			return {"size": Vector2i(24, 12), "dirt": 0.05, "layers": [
				_layer(_box(0, 5, 23, 7), steel[0], steel[1], steel[2]),
				_layer(_box(6, 3, 17, 9), Color(0.8, 0.76, 0.66), Color(0.94, 0.91, 0.82), Color(0.55, 0.51, 0.44), "hcyl"),
				_layer(_box(10, 3, 12, 9), Color(0.62, 0.13, 0.1), Color(0.8, 0.24, 0.17), Color(0.4, 0.07, 0.05), "hcyl"),
				_layer(_box(3, 2, 5, 10), brass[0], brass[1], brass[2], "hcyl"),
				_layer(_box(18, 2, 20, 10), brass[0], brass[1], brass[2], "hcyl"),
			], "details": details}
		CityPower.Part.WIRING:
			# A wiring loom coiled on the ground, seen from above: turns of
			# gray sheath one inside the other, a wrap of black tape across
			# them, and the loose ends of the wires (red, yellow, blue) with
			# bare copper tips.
			var sheath := [Color(0.4, 0.42, 0.44), Color(0.62, 0.64, 0.66), Color(0.22, 0.23, 0.25)]
			var details := []
			for e in [[5, Color(0.66, 0.15, 0.1)], [7, Color(0.82, 0.66, 0.2)], [9, Color(0.22, 0.4, 0.66)]]:
				for x in range(18, 22):
					details.append([x, e[0], e[1]])
				details.append([22, e[0], brass[1]])
			return {"size": Vector2i(24, 14), "dirt": 0.04, "layers": [
				_layer(_ring(9.5, 7.0, 9.5, 6.0, 2.2), sheath[0], sheath[1], sheath[2]),
				_layer(_ring(9.5, 7.0, 5.6, 3.4, 2.2), sheath[0], sheath[1], sheath[2]),
				_layer(_box(12, 1, 13, 12), Color(0.13, 0.13, 0.15), Color(0.3, 0.3, 0.34), Color(0.06, 0.06, 0.07)),
			], "details": details}
		CityPower.Part.BELT:
			# A rubber drive belt lying flat: ridges along it, the maker's mark
			# half worn off.
			var details := []
			# The ridges catch the light across the near side of the loop.
			for x in range(3, 21, 2):
				var y := 10 if x > 5 and x < 18 else 9
				details.append([x, y, Color(0.5, 0.48, 0.44)])
			# The maker's mark on the far side, half worn off.
			for x in [8, 9, 10, 12, 14, 15]:
				details.append([x, 1, Color(0.72, 0.68, 0.58)])
			return {"size": Vector2i(24, 13), "dirt": 0.03, "layers": [
				_layer(_ring(11.5, 6.5, 11.5, 6.0, 2.6), Color(0.21, 0.19, 0.18), Color(0.42, 0.4, 0.37), Color(0.08, 0.08, 0.08)),
			], "details": details}
	# FILTER: a fuel filter canister standing up: painted can, a label, a
	# threaded brass neck, steel rims, rust.
	# The label: the red stripe of the brand.
	var details := []
	for x in range(4, 12):
		details.append([x, 9, Color(0.62, 0.13, 0.1)])
	for p in [[11, 6], [10, 13], [4, 12], [11, 12]]:
		details.append([p[0], p[1], Color(0.42, 0.22, 0.1)])
	return {"size": Vector2i(16, 17), "dirt": 0.07, "layers": [
		_layer(_box(3, 4, 12, 15), Color(0.68, 0.27, 0.12), Color(0.88, 0.47, 0.24), Color(0.42, 0.14, 0.07), "vcyl"),
		_layer(_box(3, 8, 12, 11), Color(0.84, 0.79, 0.65), Color(0.95, 0.92, 0.8), Color(0.6, 0.55, 0.44), "vcyl"),
		_layer(_box(4, 3, 11, 4), steel[0], steel[1], steel[2], "vcyl"),
		_layer(_box(3, 15, 12, 16), steel[0], steel[1], steel[2], "vcyl"),
		_layer(_box(6, 0, 9, 2), brass[0], brass[1], brass[2], "vcyl"),
	], "details": details}
