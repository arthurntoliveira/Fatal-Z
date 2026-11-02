extends Node2D
## Beat marks around the crosshair (child of the Cursor autoload).
##
## Two pixel-art chevrons slide in from the sides and land on the crosshair
## exactly on each beat. They brighten inside the hit window, flash when they
## land and pick up the Frenzy color; from RUSH up they leave echo trails.
## Judged actions burst a pixel diamond around the crosshair and show a short
## word (PERFECT / GOOD / EARLY / LATE).
##
## Everything is drawn on the crosshair pixel grid (2 screen px per art px) so
## it matches the pixel art.

const INK := Color(0.02, 0.02, 0.04, 0.9)
const MISS_GREY := Color(0.55, 0.53, 0.5)

## Art pixel size in screen px (same as the crosshair scale).
@export var pixel: float = 2.0
## Space between the crosshair edge and the tip of a landed mark (screen px).
@export var gap: float = 6.0
## How far the marks travel before landing (screen px).
@export var travel: float = 60.0
## How long the landing flash lasts.
@export var land_time: float = 0.14

var _chevron: Texture2D        # points right (">"), left-hand mark
var _chevron_flip: Texture2D   # points left ("<"), right-hand mark
var _target_radius := 16.0    # crosshair half width (screen px)
var land_distance := 30.0     # mark center when it lands
var start_distance := 90.0
var _bursts: Array = []      # [age, life, color, max radius]
var _word: Label
var _word_tween: Tween
var _dim := 0.0              # marks dim briefly after a miss
var _shake := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_chevron = _make_chevron(false)
	_chevron_flip = _make_chevron(true)
	set_target_radius(_target_radius)
	_word = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 20
	ls.outline_size = 4
	ls.outline_color = INK
	_word.label_settings = ls
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word.modulate.a = 0.0
	add_child(_word)
	Beat.judged.connect(_on_judged)


func _process(delta: float) -> void:
	_dim = maxf(_dim - delta * 4.0, 0.0)
	_shake = maxf(_shake - delta * 6.0, 0.0)
	for b in _bursts:
		b[0] += delta
	_bursts = _bursts.filter(func(b: Array) -> bool: return b[0] < b[1])
	queue_redraw()


## Fits the marks around a crosshair of this half width (screen px): the
## landed tips stop 'gap' px outside it, so they frame it instead of covering it.
func set_target_radius(radius: float) -> void:
	_target_radius = radius
	var half_mark := (_chevron.get_width() if _chevron else 8) * pixel / 2.0
	land_distance = roundf((radius + gap + half_mark) / pixel) * pixel
	start_distance = land_distance + travel


## Horizontal jitter used by the crosshair after a miss.
func shake_offset() -> Vector2:
	if _shake <= 0.0:
		return Vector2.ZERO
	return Vector2(roundf(sin(Time.get_ticks_msec() * 0.09) * 3.0 * _shake) * pixel, 0.0)


func _draw() -> void:
	var spb := Beat.seconds_per_beat()
	var since := Beat.since_beat()
	var p := since / spb                       # 0 on a beat → 1 at the next
	var to_next := spb - since
	var tint := Frenzy.color()
	var level := Frenzy.level()
	var in_window := to_next <= Beat.good_window
	var center := shake_offset()

	# Faint landing posts: where the marks hit.
	var post := Color(tint, 0.18 + 0.1 * level)
	for side in [-1.0, 1.0]:
		_rect(center + Vector2(side * land_distance, 0.0), Vector2(1, 3), post)

	# Incoming marks (linear, so the timing is readable).
	var alpha := smoothstep(0.0, 0.3, p) * (1.0 - _dim * 0.7)
	var core := tint.lerp(Color(1.0, 0.97, 0.9), 0.65) if in_window else tint
	var d := lerpf(start_distance, land_distance, p)
	if Frenzy.tier >= 1:
		# Echo trail behind each mark (longer on higher tiers).
		var echoes := mini(Frenzy.tier, 3)
		for e in range(echoes, 0, -1):
			var back := e * (6.0 + 2.0 * Frenzy.tier)
			_marks(center, minf(d + back, start_distance), Color(tint, alpha * 0.32 / e))
	_marks(center, d, Color(core, alpha))

	# Landing flash right after the beat: marks pop out a little and fade.
	if since < land_time:
		var k := 1.0 - since / land_time
		var flash := tint.lerp(Color.WHITE, 0.5)
		_marks(center, land_distance + (1.0 - k) * pixel * 3.0, Color(flash, k), 1.0 + 0.25 * k)

	# Judgement bursts: expanding pixel diamonds.
	for b in _bursts:
		var t: float = b[0] / b[1]
		var r: float = _target_radius + lerpf(2.0, b[3], 1.0 - pow(1.0 - t, 3.0))
		r = roundf(r / pixel) * pixel
		var c: Color = b[2]
		var pts := PackedVector2Array([
			center + Vector2(0, -r), center + Vector2(r, 0),
			center + Vector2(0, r), center + Vector2(-r, 0), center + Vector2(0, -r)])
		draw_polyline(pts, Color(INK, (1.0 - t) * 0.6), pixel * 2.0, false)
		draw_polyline(pts, Color(c, 1.0 - t), pixel, false)


## Draws the left/right pair of chevrons at distance d, pointing inward.
func _marks(center: Vector2, d: float, color: Color, size := 1.0) -> void:
	if color.a <= 0.01:
		return
	var tex_size := _chevron.get_size() * pixel * size
	for side in [-1.0, 1.0]:
		var pos := center + Vector2(side * d, 0.0)
		# Snap to the art pixel grid.
		pos = (pos / pixel).round() * pixel
		# Separate mirrored texture: a negative rect size would shift the mark.
		draw_texture_rect(_chevron_flip if side > 0.0 else _chevron, Rect2(pos - tex_size / 2.0, tex_size), false, color)


func _rect(pos: Vector2, size_px: Vector2, color: Color) -> void:
	var s := size_px * pixel
	var p := ((pos - s / 2.0) / pixel).round() * pixel
	draw_rect(Rect2(p - Vector2(pixel, pixel), s + Vector2(pixel, pixel) * 2.0), Color(INK, color.a))
	draw_rect(Rect2(p, s), color)


func _on_judged(grade: Beat.Grade, offset: float) -> void:
	var tint := Frenzy.color()
	match grade:
		Beat.Grade.PERFECT:
			_bursts.append([0.0, 0.32, tint.lerp(Color.WHITE, 0.35), 30.0])
			_bursts.append([0.0, 0.22, Color(1.0, 0.97, 0.9), 16.0])
			_show_word("PERFECT", tint.lerp(Color.WHITE, 0.3), 1.25)
		Beat.Grade.GOOD:
			_bursts.append([0.0, 0.26, tint, 20.0])
			_show_word("GOOD", tint, 1.0)
		Beat.Grade.MISS:
			_dim = 1.0
			_shake = 1.0
			_show_word("EARLY" if offset < 0.0 else "LATE", MISS_GREY, 0.85)


func _show_word(text: String, color: Color, size: float) -> void:
	_word.text = text
	_word.label_settings.font_color = color
	_word.reset_size()
	_word.pivot_offset = _word.size / 2.0
	_word.position = Vector2(-_word.size.x / 2.0, -_target_radius - 28.0 - _word.size.y / 2.0).round()
	_word.scale = Vector2.ONE * size * 1.4
	_word.modulate.a = 1.0
	if _word_tween:
		_word_tween.kill()
	_word_tween = create_tween().set_parallel()
	_word_tween.tween_property(_word, "scale", Vector2.ONE * size, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_word_tween.tween_property(_word, "position:y", _word.position.y - 12.0, 0.5).set_ease(Tween.EASE_OUT)
	_word_tween.tween_property(_word, "modulate:a", 0.0, 0.25).set_delay(0.28)


## Chevron pointing right (or left if flipped), 2 art px thick, with a dark
## outline (pixel art).
func _make_chevron(flipped: bool) -> Texture2D:
	var w := 7
	var h := 11
	var core := {}
	for y in range(1, h - 1):
		var x := 1 + (4 - absi(y - 5))
		core[Vector2i(x, y)] = true
		core[Vector2i(x + 1, y)] = true
	var img := Image.create(w + 1, h, false, Image.FORMAT_RGBA8)
	for p in core:
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var q: Vector2i = p + Vector2i(ox, oy)
				if q.x >= 0 and q.y >= 0 and q.x <= w and q.y < h and not core.has(q):
					img.set_pixelv(q, INK)
	for p in core:
		img.set_pixelv(p, Color.WHITE)
	if flipped:
		img.flip_x()
	return ImageTexture.create_from_image(img)
