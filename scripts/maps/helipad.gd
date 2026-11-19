@tool
extends Node2D
## The hospital helipad, painted on the ground on the city's two-pixel grid
## (seen from above at the map's slant, so the circle is squashed).
##
## Nobody has kept it up: the concrete is stained with oil and cracked, the
## yellow ring has worn away in places and the H is chipped, with flakes gone
## down to the concrete. Generated once from fixed seeds (the same every run).

## Half width and half height of the pad, in art pixels (2 world px each).
@export var radius := Vector2(62, 39):
	set(value):
		radius = value
		_texture = null
		queue_redraw()

const CONCRETE := Color("55575b")
const CONCRETE_DARK := Color("4b4d51")
const CONCRETE_LIGHT := Color("5f6165")
const OIL := Color("3c3e42")
const CRACK := Color("2b2c30")
const RING := Color("958644")
const RING_DARK := Color("7a6e3c")
const PAINT := Color("a6a193")
const PAINT_DIRTY := Color("8e8a7e")

var _texture: ImageTexture


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	if _texture == null:
		_texture = _paint()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	draw_texture(_texture, -Vector2(radius.x + 1, radius.y + 1))


func _paint() -> ImageTexture:
	var w := int(radius.x) * 2 + 2
	var h := int(radius.y) * 2 + 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7723
	var stains: Array[Vector3] = []
	for i in 3:
		stains.append(Vector3(rng.randf_range(-0.6, 0.6) * radius.x, rng.randf_range(-0.5, 0.5) * radius.y,
			rng.randf_range(6.0, 10.0)))
	var flakes: Array[Vector3] = []
	for i in 8:
		flakes.append(Vector3(rng.randf_range(-22, 22), rng.randf_range(-15, 15), rng.randf_range(0.8, 2.2)))
	var hh := radius.y / 39.0 * 20.0         # size of the H
	for y in h:
		for x in w:
			var p := Vector2(x - radius.x - 0.5, y - radius.y - 0.5)
			var e := (p / radius).length()        # 1 at the edge of the pad
			var n := _noise(x, y)
			if e > 1.0 or (e > 0.97 and n < (e - 0.97) * 30.0):
				continue                          # worn, uneven rim
			var c := CONCRETE
			if n < 0.18:
				c = CONCRETE_DARK
			elif n > 0.9:
				c = CONCRETE_LIGHT
			for s in stains:
				# Soft blots: solid in the middle, a dithered fringe around.
				var d := Vector2(p.x - s.x, (p.y - s.y) * 1.4).length() / s.z
				if d < 0.7 or (d < 1.0 and _noise(x / 2, y / 2) > (d - 0.7) / 0.3):
					c = c.lerp(OIL, 0.75)
			# The yellow ring, a little inside the rim, worn through in places.
			if absf(e - 0.86) < 0.035 and _noise(x / 4, y / 4) > 0.22 and n > 0.12:
				c = RING if n > 0.3 else RING_DARK
			# The H.
			var in_h := (absf(p.x) >= hh * 0.65 and absf(p.x) <= hh and absf(p.y) <= hh * 0.7) \
				or (absf(p.x) < hh * 0.65 and absf(p.y) <= hh * 0.12)
			if in_h:
				var gone := false
				for f in flakes:
					if Vector2(p.x - f.x, p.y - f.y).length() < f.z + n * 0.8:
						gone = true
				if not gone and n > 0.06:
					c = PAINT_DIRTY if n < 0.25 else PAINT
			img.set_pixel(x, y, c)
	# Two cracks run across the slab.
	for k in 2:
		var at := Vector2(rng.randf_range(-0.7, -0.2) * radius.x, rng.randf_range(-0.6, 0.6) * radius.y)
		var dir := Vector2.from_angle(rng.randf_range(-0.5, 0.5))
		for i in int(radius.x * 1.2):
			dir = dir.rotated(rng.randf_range(-0.25, 0.25))
			at += dir
			var px := Vector2i(at + radius + Vector2.ONE * 0.5)
			if px.x < 0 or px.y < 0 or px.x >= w or px.y >= h or img.get_pixel(px.x, px.y).a == 0.0:
				break
			img.set_pixel(px.x, px.y, CRACK)
	return ImageTexture.create_from_image(img)


static func _noise(x: int, y: int) -> float:
	return float(absi(hash(x * 73856093 ^ y * 19349663)) % 1000) / 1000.0
