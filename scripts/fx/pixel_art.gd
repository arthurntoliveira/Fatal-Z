class_name PixelArt
extends RefCounted
## Pixel-art texture generators shared by every effect, so smoke, dust, fire,
## shadows and goo all match the hand-drawn sprites: flat tones (no smooth
## gradients), hard edges, dithered rims and the same pixel size as the art.
##
## The art is drawn at about 2 world px per art pixel (sprites at scale 1.75-2),
## so textures are generated at "art resolution" and enlarged ×2 with nearest
## filtering: one texture pixel = one art pixel at scale 1.
##
## Effects drawn in code use FX_PIXEL as their grid (see snap()).

## Size of one art pixel in world px.
const FX_PIXEL := 2.0
const BAYER4: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## Ordered-dither threshold (0..1) for a pixel.
static func bayer(x: int, y: int) -> float:
	return (BAYER4[(x & 3) + (y & 3) * 4] + 0.5) / 16.0


## Snaps a position to the effect pixel grid.
static func snap(p: Vector2, cell := FX_PIXEL) -> Vector2:
	return (p / cell).round() * cell


## Lumpy cloud in three flat tones with a dithered rim (white; tint it with
## modulate / color ramps). Used for smoke, dust, fire and scorch marks.
static func puff(size: int, seed_value: int, lobes := 5, upscale := 2) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var c := Vector2(size, size) / 2.0
	var blobs: Array[Vector3] = []
	for i in lobes:
		var off := Vector2.ZERO if i == 0 else Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, size * 0.2)
		blobs.append(Vector3(c.x + off.x, c.y + off.y, rng.randf_range(size * 0.2, size * 0.32)))
	for y in size:
		for x in size:
			var v := 0.0
			for b in blobs:
				v = maxf(v, 1.0 - Vector2(x + 0.5 - b.x, y + 0.5 - b.y).length() / b.z)
			var a := 0.0
			if v > 0.5:
				a = 1.0
			elif v > 0.22:
				a = 0.7
			elif v > 0.0 and v * 4.5 > bayer(x, y):
				a = 0.4
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return _finish(img, upscale)


## Ground shadow: a flat ellipse with a lighter, dithered outer ring.
static func shadow(w: int, h: int, upscale := 2) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := Vector2((x + 0.5 - w / 2.0) / (w / 2.0), (y + 0.5 - h / 2.0) / (h / 2.0)).length()
			if d < 0.62:
				img.set_pixel(x, y, Color(1, 1, 1, 1.0))
			elif d < 1.0 and (d < 0.84 or bayer(x, y) > 0.5):
				img.set_pixel(x, y, Color(1, 1, 1, 0.55))
	return _finish(img, upscale)


## Round blob with a dark rim, a body color and a highlight (goo glob, etc.).
static func disc(radius: int, body: Color, rim: Color, highlight: Color, upscale := 2) -> ImageTexture:
	var s := radius * 2 + 2
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s, s) / 2.0
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d > radius + 0.5:
				continue
			var col := rim if d > radius - 0.7 else body
			if Vector2(x + 0.5, y + 0.5).distance_to(c + Vector2(-radius * 0.35, -radius * 0.35)) < radius * 0.35:
				col = highlight
			img.set_pixel(x, y, col)
	return _finish(img, upscale)


## Irregular puddle (top-down ellipse) in two tones with a dark rim and a few
## highlight pixels. radius in art pixels.
static func puddle(radius: int, body: Color, rim: Color, highlight: Color, seed_value: int, upscale := 2) -> ImageTexture:
	var w := radius * 2 + 4
	var h := int(radius * 1.2) + 4
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := rng.randf() * TAU
	var c := Vector2(w, h) / 2.0
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5 - c.x, (y + 0.5 - c.y) / 0.55)
			var a := p.angle()
			var r := radius * (0.8 + 0.14 * sin(a * 3.0 + phase) + 0.06 * sin(a * 7.0 + phase * 2.0))
			var d := p.length()
			if d > r:
				continue
			var col := rim if d > r - 1.6 else body
			if d < r - 1.6 and rng.randf() < 0.04:
				col = highlight
			img.set_pixel(x, y, col)
	return _finish(img, upscale)


## Pixel line from a to b on a grid of 'cell' px (one square per cell). Draws
## on 'item'. Used for sparks, claw marks and tracer-like streaks.
static func line(item: CanvasItem, a: Vector2, b: Vector2, color: Color, cell := FX_PIXEL, thickness := 1) -> void:
	var steps := maxi(int(a.distance_to(b) / cell), 1)
	var last := Vector2(INF, INF)
	var size := Vector2.ONE * cell * thickness
	for i in steps + 1:
		var p := snap(a.lerp(b, float(i) / steps), cell)
		if p == last:
			continue
		last = p
		item.draw_rect(Rect2(p - size / 2.0, size), color)


## Pixel ring (circle outline) made of squares on the grid.
static func ring(item: CanvasItem, center: Vector2, radius: float, color: Color, cell := FX_PIXEL, thickness := 1) -> void:
	var count := maxi(int(TAU * radius / cell), 8)
	var last := Vector2(INF, INF)
	var size := Vector2.ONE * cell * thickness
	for i in count:
		var p := snap(center + Vector2.from_angle(TAU * i / count) * radius, cell)
		if p == last:
			continue
		last = p
		item.draw_rect(Rect2(p - size / 2.0, size), color)


static func _finish(img: Image, upscale: int) -> ImageTexture:
	if upscale > 1:
		img.resize(img.get_width() * upscale, img.get_height() * upscale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
