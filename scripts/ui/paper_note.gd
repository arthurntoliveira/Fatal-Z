class_name PaperNote
extends PanelContainer
## The detail panel of the menus: a patient chart on a hospital clipboard
## (the hero woke up in one), drawn on the art-pixel grid (2 screen px) like
## everything else.
##
## - The board: worn hardboard with grain, a steel clip with its wire lever at
##   the top and the shadow it throws on the sheet.
## - The sheet: old paper folded once (a crease across it), a dog-eared
##   corner, a bloody thumbprint, a red margin line and a printed header.
## - Ruled lines run under the text, lined up with its lines (attach()), and
##   the title is underlined by hand in red.
## The board and the sheet are generated once per size and kept.

const ART := 2
## Sheet inside the board (art px): left, top, right and bottom insets.
const SHEET := Rect2i(4, 7, 5, 5)
## Dog-eared corner (art px).
const EAR := 7
## Red margin line, art px from the left of the board.
const MARGIN_X := 15
const PAPER := Color(0.8, 0.76, 0.66)
const BOARD := Color(0.4, 0.28, 0.17)
const RULE := Color(0.42, 0.52, 0.66, 0.42)
const RED_LINE := Color(0.72, 0.24, 0.2, 0.7)
const PRINT := Color(0.38, 0.4, 0.46)
const UNDERLINE := Color(0.6, 0.07, 0.05)
const STEEL := Color(0.56, 0.59, 0.61)
const STEEL_LIGHT := Color(0.8, 0.82, 0.82)
const STEEL_DARK := Color(0.33, 0.35, 0.38)
const STEEL_INK := Color(0.1, 0.1, 0.12)

static var _cache := {}

var _tex: ImageTexture
var _seed := 7
var _title: Label
var _text: Label
var _photo: Control
## Drawn over the content (the tape on the photo).
var _over: Control


func _init() -> void:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = MARGIN_X * ART + 14
	box.content_margin_right = 30
	box.content_margin_top = 56
	box.content_margin_bottom = 34
	add_theme_stylebox_override("panel", box)
	resized.connect(_on_resized)


## The title and the text on the sheet: lines and underline follow them. A
## picture (photo) is shown as a photo taped onto the chart.
func attach(title: Label, text: Label, photo: Control = null) -> void:
	_title = title
	_text = text
	_photo = photo
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_tape)
	add_child(_over)
	for l in [title, text, photo]:
		if l:
			l.item_rect_changed.connect(_redraw_all)
			l.visibility_changed.connect(_redraw_all)


func _redraw_all() -> void:
	queue_redraw()
	if _over:
		_over.queue_redraw()


func _on_resized() -> void:
	_tex = board(Vector2i(size), _seed)
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	# The whole clipboard throws a shadow on the wall.
	draw_rect(Rect2(Vector2(ART * 3, ART * 3), size), Color(0.0, 0.0, 0.0, 0.45))
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	_draw_rules()
	_draw_print()
	_draw_underline()
	_draw_photo()
	_draw_clip()
	if _over:
		_over.queue_redraw()


func _sheet_px() -> Rect2:
	var w := floorf(size.x / ART)
	var h := floorf(size.y / ART)
	return Rect2(SHEET.position.x * ART, SHEET.position.y * ART,
		(w - SHEET.position.x - SHEET.size.x) * ART, (h - SHEET.position.y - SHEET.size.y) * ART)


## Ruled lines under each line of the text, down to the bottom of the sheet
## (short of the dog-ear).
func _draw_rules() -> void:
	if _text == null or not _text.is_visible_in_tree():
		return
	var sheet := _sheet_px()
	var font := _text.get_theme_font(&"font")
	var fs := _text.label_settings.font_size
	var lh := font.get_height(fs) + _text.label_settings.line_spacing
	var top := _text.get_global_rect().position.y - global_position.y
	var y := top + font.get_ascent(fs) + 4.0
	while y < sheet.end.y - ART * 2:
		var ry := roundf(y / ART) * ART
		var end := sheet.end.x - ART
		var from_bottom := (sheet.end.y - ART - ry) / ART
		if from_bottom < EAR:
			end -= (EAR - from_bottom) * ART
		draw_rect(Rect2(sheet.position.x + ART, ry, end - sheet.position.x - ART, ART), RULE)
		y += lh


## The printed header of the chart.
func _draw_print() -> void:
	var font := get_theme_default_font()
	var sheet := _sheet_px()
	var y := sheet.position.y + 28.0
	draw_string(font, Vector2(MARGIN_X * ART + 14, y), "PATIENT CHART", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, PRINT)
	draw_string(font, Vector2(sheet.end.x - 74, y), "WARD 3", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, PRINT)
	draw_rect(Rect2(sheet.position.x + ART, y + 6.0, sheet.size.x - ART * 2, ART), Color(PRINT, 0.5))


## Underlined in red pen: one quick stroke, a little crooked, with a hook.
func _draw_underline() -> void:
	if _title == null or _title.text == "" or not _title.is_visible_in_tree():
		return
	var font := _title.get_theme_font(&"font")
	var fs := _title.label_settings.font_size
	var w := font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := _title.get_global_rect()
	var at := r.position - global_position
	var base := roundf((at.y + font.get_ascent(fs) + 6.0) / ART) * ART
	var n := int((w + 10.0) / ART)
	for i in n:
		var x := roundf(at.x / ART) * ART - ART + i * ART
		var dy := 0.0
		if i > n * 0.55:
			dy = ART       # the stroke drops a pixel past the middle
		if i >= n - 2:
			dy = -ART * (i - n + 3)   # and flicks up at the end
		draw_rect(Rect2(x, base + dy, ART, ART), UNDERLINE)
		if i % 7 != 3 and i < n - 3:
			draw_rect(Rect2(x, base + dy + ART, ART, ART), Color(UNDERLINE, 0.55))


## Behind the picture: the white border of a photo and its shadow (the tape
## over its corners is drawn on top, _draw_tape()).
func _draw_photo() -> void:
	if _photo == null or not _photo.is_visible_in_tree() or _photo.size.x < 4.0:
		return
	var r := Rect2(_photo.get_global_rect().position - global_position, _photo.size)
	var frame := r.grow(ART * 3)
	draw_rect(Rect2(frame.position + Vector2(ART * 2, ART * 2), frame.size), Color(0.0, 0.0, 0.0, 0.25))
	draw_rect(frame, Color(0.93, 0.91, 0.85))
	draw_rect(Rect2(frame.position.x, frame.end.y - ART, frame.size.x, ART), Color(0.78, 0.76, 0.7))
	draw_rect(r, Color(0.12, 0.13, 0.15))


## Two strips of tape across the top corners of the photo.
func _draw_tape() -> void:
	if _photo == null or not _photo.is_visible_in_tree() or _photo.size.x < 4.0:
		return
	var r := Rect2(_photo.get_global_rect().position - _over.global_position, _photo.size).grow(ART * 3)
	var tape := Color(0.74, 0.69, 0.52, 0.88)
	for side in [-1, 1]:
		var corner := r.position if side < 0 else Vector2(r.end.x, r.position.y)
		# A diagonal strip, stepped on the art-pixel grid.
		for k in 9:
			var p := corner + Vector2((k - 4) * ART * side * -1.0, (k - 4) * ART) + Vector2(-ART * 2, -ART)
			var c := tape.darkened(0.08) if k % 4 == 0 else tape
			_over.draw_rect(Rect2(p.round(), Vector2(ART * 5, ART * 2)), c)


## The steel clip at the top, its wire lever and its shadow on the sheet.
func _draw_clip() -> void:
	var cx := roundf(size.x / 2.0 / ART) * ART + ART * 6
	var hw := 58.0
	var sheet_top := SHEET.position.y * ART
	draw_rect(Rect2(cx - hw + 4, sheet_top + 8, hw * 2 - 8, ART * 2), Color(0.0, 0.0, 0.0, 0.3))
	# The wire lever, its shadow first.
	for pass_i in 2:
		var off := Vector2(0, ART) if pass_i == 0 else Vector2.ZERO
		var c := STEEL_INK if pass_i == 0 else STEEL_LIGHT
		draw_rect(Rect2(Vector2(cx - 28, -20) + off, Vector2(56, ART)), c)
		draw_rect(Rect2(Vector2(cx - 32, -18) + off, Vector2(ART * 2, ART)), c)
		draw_rect(Rect2(Vector2(cx + 28, -18) + off, Vector2(ART * 2, ART)), c)
		draw_rect(Rect2(Vector2(cx - 34, -16) + off, Vector2(ART, 12)), c)
		draw_rect(Rect2(Vector2(cx + 32, -16) + off, Vector2(ART, 12)), c)
	# The plate: rounded ends, a light top, a dark lip at the bottom.
	draw_rect(Rect2(cx - hw, -4, hw * 2, 26), STEEL_INK)
	draw_rect(Rect2(cx - hw - ART, -2, ART, 22), STEEL_INK)
	draw_rect(Rect2(cx + hw, -2, ART, 22), STEEL_INK)
	draw_rect(Rect2(cx - hw, -2, hw * 2, 20), STEEL)
	draw_rect(Rect2(cx - hw, -2, hw * 2, ART), STEEL_LIGHT)
	draw_rect(Rect2(cx - hw, 0, ART, 16), STEEL_LIGHT.darkened(0.1))
	draw_rect(Rect2(cx - hw, 14, hw * 2, ART), STEEL_DARK)
	draw_rect(Rect2(cx - hw, 16, hw * 2, ART), STEEL_DARK.darkened(0.3))
	draw_rect(Rect2(cx - hw, 18, hw * 2, ART), STEEL_INK)
	# Ridges pressed into it, two rivets and spots of rust.
	for x in range(-20, 22, 8):
		draw_rect(Rect2(cx + x, 3, ART, 8), STEEL_DARK)
		draw_rect(Rect2(cx + x + ART, 3, ART, 8), STEEL_LIGHT.darkened(0.05))
	for x in [-hw + 8, hw - 14]:
		draw_rect(Rect2(cx + x, 4, 6, 6), STEEL_INK)
		draw_rect(Rect2(cx + x, 4, 4, 4), STEEL_DARK)
		draw_rect(Rect2(cx + x, 4, ART, ART), STEEL_LIGHT)
	draw_rect(Rect2(cx + 30, 10, 6, ART), Color(0.52, 0.32, 0.2))
	draw_rect(Rect2(cx + 32, 8, ART, ART), Color(0.46, 0.27, 0.16))
	draw_rect(Rect2(cx - 40, 12, 4, ART), Color(0.5, 0.31, 0.19))

## Board and sheet for a panel of px screen pixels.
static func board(px: Vector2i, seed_value: int) -> ImageTexture:
	var w := maxi(px.x / ART, 1)
	var h := maxi(px.y / ART, 1)
	var key := "%d:%d:%d" % [w, h, seed_value]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var grain := FastNoiseLite.new()
	grain.seed = seed_value
	grain.frequency = 0.08
	var blot := FastNoiseLite.new()
	blot.seed = seed_value + 11
	blot.frequency = 0.04
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var x0 := SHEET.position.x
	var y0 := SHEET.position.y
	var x1 := w - 1 - SHEET.size.x
	var y1 := h - 1 - SHEET.size.y
	var crease := y0 + int((y1 - y0) * 0.44)
	var print_at := Vector2(x0 + 9, y1 - 12)
	for y in h:
		for x in w:
			# The board: rounded off at the corners, dark rim, light top edge.
			var corner := (x == 0 or x == w - 1) and (y == 0 or y == h - 1)
			if corner:
				continue
			var c := BOARD.darkened(grain.get_noise_2d(x * 0.12, y * 1.4) * 0.12 + 0.02)
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				c = Color(0.13, 0.08, 0.05)
			elif y == 1:
				c = c.lightened(0.14)
			elif x == 1:
				c = c.lightened(0.07)
			elif y == h - 2 or x == w - 2:
				c = c.darkened(0.2)
			# The sheet's shadow on the board.
			var shadow := (x == x1 + 1 and y > y0 and y <= y1 + 1) or (y == y1 + 1 and x > x0 and x <= x1 + 1)
			var ear := (x1 - x) + (y1 - y)
			var in_sheet := x >= x0 and x <= x1 and y >= y0 and y <= y1
			if in_sheet and ear < EAR:
				in_sheet = false
				shadow = ear >= EAR - 2
			if shadow:
				c = c.darkened(0.4)
			if not in_sheet:
				img.set_pixel(x, y, c)
				continue
			if x >= x1 - EAR and y >= y1 - EAR:
				# The folded-over corner: the back of the sheet.
				c = PAPER.darkened(0.14)
				if ear == EAR or x == x1 - EAR or y == y1 - EAR:
					c = PAPER.darkened(0.3)
				img.set_pixel(x, y, c)
				continue
			c = PAPER.darkened(0.05 + grain.get_noise_2d(x, y * 0.35) * 0.05)
			var b := blot.get_noise_2d(x, y)
			if b > 0.42:
				c = c.darkened(0.06 if b < 0.55 else 0.1)
			var edge := mini(mini(x - x0, x1 - x), mini(y - y0, y1 - y))
			if edge == 0:
				c = c.darkened(0.16)
			elif edge < 4 and (x + y) % 2 == 0:
				c = c.darkened(0.06)
			# Folded once: a crease across the sheet.
			if y == crease:
				c = c.darkened(0.09)
			elif y == crease + 1:
				c = c.lightened(0.05)
			if x == MARGIN_X and y > y0 + 1 and y < y1:
				c = c.lerp(Color(RED_LINE, 1.0), RED_LINE.a)
			# A bloody thumbprint near the bottom corner.
			var d := (Vector2(x, y) - print_at) / Vector2(3.5, 4.5)
			var dl := d.length()
			if dl < 1.0 and fmod(dl * 4.0 + d.x * 0.6, 1.0) < 0.55:
				c = c.lerp(Color(0.42, 0.07, 0.05), 0.62 * (1.0 - dl * 0.3))
			if rng.randf() < 0.002:
				c = c.lerp(Color(0.3, 0.06, 0.04), 0.5)
			img.set_pixel(x, y, c)
	var big := img.duplicate() as Image
	big.resize(w * ART, h * ART, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(big)
	_cache[key] = tex
	return tex
