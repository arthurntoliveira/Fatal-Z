class_name PaperNote
extends PanelContainer
## A scrap of paper taped up on the right of the menus (the detail panel):
## old, stained paper with a torn bottom edge and a strip of tape, drawn on
## the art-pixel grid (2 screen px) like everything else. The paper is
## generated once per size and kept.

const ART := 2
const PAPER := Color(0.79, 0.75, 0.65)
const TAPE := Color(0.86, 0.82, 0.66, 0.78)

static var _cache := {}

var _tex: ImageTexture
var _seed := 7


func _init() -> void:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.content_margin_top = 34
	box.content_margin_bottom = 38
	add_theme_stylebox_override("panel", box)
	resized.connect(_on_resized)


func _on_resized() -> void:
	_tex = paper(Vector2i(size), _seed)
	queue_redraw()


func _draw() -> void:
	if _tex:
		draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	# A strip of tape holding it up, over the top edge.
	var tape := Rect2(roundf(size.x / 2.0 / ART) * ART - 56, -12, 112, 28)
	for y in range(0, int(tape.size.y), ART):
		for x in range(0, int(tape.size.x), ART):
			var edge := x < 4 or x >= tape.size.x - 4
			if edge and _hash(x / ART + y * 31) % 3 == 0:
				continue
			var c := TAPE.darkened(0.06 if _hash(x * 7 + y) % 5 == 0 else 0.0)
			draw_rect(Rect2(tape.position + Vector2(x, y), Vector2(ART, ART)), c)


## Paper of size px: stained, darker at the edges, torn at the bottom.
static func paper(px: Vector2i, seed_value: int) -> ImageTexture:
	var w := maxi(px.x / ART, 1)
	var h := maxi(px.y / ART, 1)
	var key := "%d:%d:%d" % [w, h, seed_value]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fiber := FastNoiseLite.new()
	fiber.seed = seed_value
	fiber.frequency = 0.09
	var blot := FastNoiseLite.new()
	blot.seed = seed_value + 11
	blot.frequency = 0.035
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# A coffee ring and a few dark specks.
	var ring_at := Vector2(w * 0.78, h * 0.72)
	var ring_r := minf(w, h) * 0.16
	for y in h:
		for x in w:
			# Torn bottom edge.
			var tear := h - 1 - int((fiber.get_noise_1d(x * 2.3) * 0.5 + 0.5) * 5.0)
			if y > tear:
				continue
			var c := PAPER
			var f := fiber.get_noise_2d(x, y * 0.35)
			c = c.darkened(0.05 + f * 0.05)
			var b := blot.get_noise_2d(x, y)
			if b > 0.42:
				c = c.darkened(0.06 if b < 0.55 else 0.11)
			var edge := mini(mini(x, w - 1 - x), mini(y, tear - y))
			if edge < 2:
				c = c.darkened(0.2)
			elif edge < 5 and ((x + y) % 2 == 0):
				c = c.darkened(0.08)
			var d := Vector2(x, y).distance_to(ring_at)
			if absf(d - ring_r) < 1.2 and fiber.get_noise_2d(x * 3.0, y * 3.0) > -0.2:
				c = c.lerp(Color(0.48, 0.33, 0.2), 0.35)
			if rng.randf() < 0.0025:
				c = c.lerp(Color(0.25, 0.04, 0.03), 0.6)
			img.set_pixel(x, y, c)
	var big := img.duplicate() as Image
	big.resize(w * ART, h * ART, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(big)
	_cache[key] = tex
	return tex


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ ((n * 19349663) >> 3)
	return absi(x) & 0x7fffffff
