class_name MenuScreen
extends Control
## Base of every menu screen, so they all look and behave the same:
##
## - Behind: the city at night (MenuBackdrop, shared by all the menus).
## - Header: the game's name over the screen title on the left (the big logo
##   on the first screens, show_logo()), the player name on a dog tag on the
##   right.
## - Rows on the left: the selected one sits on a stroke of red paint that
##   slides and wipes to it; a value that changes shows arrows (click them,
##   or A / D).
## - A scrap of paper taped on the right (PaperNote): the detail of the row.
## - The key hints at the bottom, drawn as keys; ENTER and ESC can be clicked.
## - Controls: W/S or arrows choose a row, A/D or arrows change its value,
##   Enter / F accepts, Esc or right click goes back. Mouse: hover selects,
##   left click accepts (or changes the value), right click changes it back.
##
## Moving between menus fades the menu, not the city behind it.
## Screens extend this and override the _row_* / _on_* methods.

const INK := Color(0.02, 0.02, 0.04, 0.92)
const BLOOD := Color(0.74, 0.08, 0.06)
const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const RUST := Color(0.86, 0.47, 0.18)
const LOCKED := Color(0.45, 0.43, 0.41)
const GOLD := Color(1.0, 0.8, 0.4)
## Ink on the paper notes.
const PEN := Color(0.16, 0.13, 0.11)
const RED_PEN := Color(0.6, 0.07, 0.05)
## Left edge of the header and the rows.
const LEFT := 80.0
## Keys of the hints that can be clicked.
const CLICK_KEYS := ["ESC", "ENTER"]

var row := 0
var _keys: Array[Label] = []
var _values: Array[Label] = []
var _arrows: Array = []
var _list: VBoxContainer
var _marker: Control
var _mark_y := -1.0
var _mark_w := 0.0
var _brand: Label
var _title: Label
var _subtitle: Label
var _logo: Control
var _drips: Array = []
var _profile: Label
var _hints: HBoxContainer
var _notice: Label
var _notice_tween: Tween
var _panel: PaperNote
var detail_icon: TextureRect
var detail_title: Label
var detail_text: Label
var _leaving := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	MenuBackdrop.ensure(get_tree())
	_build_layout()
	_setup()
	_rebuild_rows()
	_refresh()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35)


func _process(delta: float) -> void:
	_update_marker(delta)
	if _logo:
		_logo.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		select(row - 1)
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		select(row + 1)
	elif event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		_change(row, -1)
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		_change(row, 1)
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept"):
		Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
		_on_accept(row)
	elif event.is_action_pressed(&"ui_cancel"):
		Sfx.play(&"ui_back", 0.0, 1.0, 0.0)
		_on_back()
	else:
		return
	get_viewport().set_input_as_handled()


# --- To override -----------------------------------------------------------------

## Title, subtitle, hint, extra widgets.
func _setup() -> void:
	pass


func _row_count() -> int:
	return 0


func _row_label(_i: int) -> String:
	return ""


## Value shown next to the label ("" = none). Rows with values can be changed
## with A/D.
func _row_value(_i: int) -> String:
	return ""


## Whether A/D change this row (rows with a value, by default).
func _row_changeable(i: int) -> bool:
	return _row_value(i) != ""


## Color of the value (e.g. locked items).
func _row_value_color(_i: int) -> Color:
	return BONE


func _on_change(_i: int, _step: int) -> void:
	pass


func _on_accept(_i: int) -> void:
	pass


func _on_back() -> void:
	pass


## A key of the hints was clicked: ESC goes back, ENTER accepts the row.
func _on_hint(key: String) -> void:
	if key == "ESC":
		Sfx.play(&"ui_back", 0.0, 1.0, 0.0)
		_on_back()
	elif key == "ENTER" and _row_count() > 0:
		Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
		_on_accept(row)


## Fills the detail panel for the selected row.
func _refresh_detail() -> void:
	pass


# --- Helpers for screens -----------------------------------------------------------

## Screen title, the line under it and the key hints ("KEY  action" pairs
## split by wide gaps, e.g. "W / S  select      ESC  back").
func set_header(title: String, subtitle: String, hint: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_set_hints(hint)


## The big FATAL Z logo instead of the screen title (first screens).
func show_logo() -> void:
	_brand.visible = false
	_title.visible = false
	_logo = Control.new()
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.position = Vector2(LEFT - 4, 0)
	add_child(_logo)
	var font := get_theme_default_font()
	var base_y := 128.0
	var fatal := label(100, BONE)
	fatal.text = "FATAL"
	fatal.position = Vector2(0, base_y - font.get_ascent(100))
	_logo.add_child(fatal)
	var fatal_w := font.get_string_size("FATAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	var z := label(160, BLOOD)
	z.text = "Z"
	var z_x := roundf(fatal_w + 18.0)
	z.position = Vector2(z_x, base_y - font.get_ascent(160))
	_logo.add_child(z)
	var z_w := font.get_string_size("Z", HORIZONTAL_ALIGNMENT_LEFT, -1, 160).x
	# Blood running down off the bottom bar of the Z, growing slowly.
	for i in 4:
		_drips.append({"x": roundf((z_x + 14 + (i + randf() * 0.6) * (z_w - 34) / 4.0) / 2.0) * 2.0,
			"y": base_y - 18.0, "len": randf_range(10.0, 22.0), "max": randf_range(22.0, 50.0),
			"speed": randf_range(0.8, 2.4), "w": 4.0 if i % 2 == 0 else 6.0})
	# Drawn over the letters (claw marks cut into the Z).
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_logo.bind(over, Rect2(z_x, base_y - 112.0, z_w, 112.0)))
	_logo.add_child(over)
	_logo = over
	_subtitle.position = Vector2(LEFT, base_y + 30.0)
	_subtitle.label_settings.font_size = 30
	_subtitle.label_settings.font_color = BONE
	_list.position.y = 260.0


func select(i: int) -> void:
	if _row_count() == 0:
		return
	var before := row
	row = posmod(i, _row_count())
	if row != before and not _leaving:
		Sfx.play(&"ui_move", 0.0, 1.0, 0.1)
		_mark_w *= 0.3
	_refresh()


## Rebuild the rows (after the number of rows changes).
func _rebuild_rows() -> void:
	for c in _list.get_children():
		c.queue_free()
	_keys.clear()
	_values.clear()
	_arrows.clear()
	for i in _row_count():
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 10)
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		r.mouse_entered.connect(select.bind(i))
		r.gui_input.connect(_row_input.bind(i))
		var key := label(40, BONE_DIM)
		key.custom_minimum_size.x = 270
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(key)
		var left := _arrow(i, -1)
		r.add_child(left)
		var value := label(40, BONE)
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(value)
		var right := _arrow(i, 1)
		r.add_child(right)
		_list.add_child(r)
		_keys.append(key)
		_values.append(value)
		_arrows.append([left, right])
	row = clampi(row, 0, maxi(_row_count() - 1, 0))
	_marker.visible = _row_count() > 0


func _refresh() -> void:
	_profile.text = String(Save.data.player_name).to_upper()
	_profile.get_parent().visible = _profile.text != ""
	for i in _keys.size():
		var on := i == row
		var value := _row_value(i)
		_keys[i].text = _row_label(i)
		_keys[i].label_settings.font_color = BONE if on else BONE_DIM
		_values[i].text = value
		var c := _row_value_color(i)
		_values[i].label_settings.font_color = c if on else c.darkened(0.3)
		var arrows_on := on and value != "" and _row_changeable(i)
		for a: Control in _arrows[i]:
			a.modulate.a = 1.0 if arrows_on else 0.0
			a.mouse_filter = Control.MOUSE_FILTER_STOP if arrows_on else Control.MOUSE_FILTER_IGNORE
	detail_icon.visible = false
	_refresh_detail()


func _change(i: int, step: int) -> void:
	if not _row_changeable(i):
		return
	_on_change(i, step)
	Sfx.play(&"ui_move", 2.0, 1.2 if step > 0 else 0.85, 0.0)
	_refresh()
	if i < _values.size():
		_values[i].pivot_offset = Vector2(0, _values[i].size.y / 2.0)
		_values[i].scale = Vector2(1.12, 1.12)
		create_tween().tween_property(_values[i], "scale", Vector2.ONE, 0.12)
		var a: Control = _arrows[i][0 if step < 0 else 1]
		a.position.x += step * 6.0
		create_tween().tween_property(a, "position:x", a.position.x - step * 6.0, 0.12)


func _row_input(event: InputEvent, i: int) -> void:
	if _leaving or not (event is InputEventMouseButton) or not event.pressed:
		return
	select(i)
	if event.button_index == MOUSE_BUTTON_LEFT:
		if _row_changeable(i):
			_change(i, 1)
		else:
			Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
			_on_accept(i)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		if _row_changeable(i):
			_change(i, -1)
		else:
			Sfx.play(&"ui_back", 0.0, 1.0, 0.0)
			_on_back()
	get_viewport().set_input_as_handled()


## Shows a picture (a region of a sheet) on the note, at a whole-number zoom.
func show_icon(tex: Texture2D, region: Rect2, max_size := Vector2(320, 100)) -> void:
	var icon := AtlasTexture.new()
	icon.atlas = tex
	icon.region = region
	var zoom := maxf(1.0, minf(floorf(max_size.x / region.size.x), floorf(max_size.y / region.size.y)))
	detail_icon.texture = icon
	detail_icon.custom_minimum_size = region.size * zoom
	detail_icon.visible = true


func notify(text: String, color := BONE) -> void:
	if color == BLOOD:
		Sfx.play(&"ui_error", 0.0, 1.0, 0.0)
	elif color == GOLD:
		Sfx.play(&"ui_buy", 0.0, 1.0, 0.0)
	_notice.text = text
	_notice.label_settings.font_color = color
	_notice.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.6)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.5)


## Fades the menu out (the city stays) and changes scene.
func leave_to(scene: String) -> void:
	if _leaving:
		return
	_leaving = true
	create_tween().tween_property(self, "modulate:a", 0.0, 0.25)
	# Through a method of this screen: if something else changes the scene
	# first (multiplayer: the host starts the game), this one is gone and the
	# timer does nothing.
	get_tree().create_timer(0.28).timeout.connect(_go_to.bind(scene))


func _go_to(scene: String) -> void:
	if is_inside_tree():
		Game.go(scene)


func label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.outline_color = Color(0.02, 0.02, 0.04, 0.9)
	l.label_settings = ls
	return l


## Ink on paper: no outline.
func pen_label(size: int, color: Color) -> Label:
	var l := label(size, color)
	l.label_settings.outline_size = 0
	return l


## A text field in the style of the menus (a dark slot with a worn rim).
func make_field(font_size: int) -> LineEdit:
	var f := LineEdit.new()
	f.add_theme_font_size_override("font_size", font_size)
	f.add_theme_color_override("font_color", BONE)
	f.add_theme_color_override("font_placeholder_color", Color(BONE_DIM, 0.45))
	f.add_theme_color_override("caret_color", BLOOD)
	f.add_theme_color_override("selection_color", Color(BLOOD, 0.5))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.04, 0.05, 0.92)
	box.border_color = BONE_DIM
	box.set_border_width_all(2)
	box.border_width_bottom = 6
	box.set_content_margin_all(12)
	box.anti_aliasing = false
	var focus := box.duplicate() as StyleBoxFlat
	focus.border_color = BLOOD
	f.add_theme_stylebox_override("normal", box)
	f.add_theme_stylebox_override("focus", focus)
	f.text_changed.connect(func(_t: String) -> void: Sfx.play(&"ui_type", -2.0, 1.0, 0.15))
	return f


## Fades to black (into the game).
func fade(from: float, to: float, time: float) -> void:
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, from)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	var t := create_tween()
	t.tween_property(black, "color:a", to, time)
	if to < from:
		t.tween_callback(black.queue_free)


static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]


## A best run (Game.best_for / best_run) as one line: round and score.
static func run_text(run: Dictionary) -> String:
	if run.is_empty():
		return "NONE YET"
	return "ROUND %d   ·   SCORE %s" % [int(run.round), thousands(int(run.score))]


## 12345 -> "12,345".
static func thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- Build -------------------------------------------------------------------------

func _build_layout() -> void:
	_brand = label(20, BLOOD)
	_brand.text = "FATAL Z"
	_brand.position = Vector2(LEFT, 30)
	add_child(_brand)
	_title = label(80, BONE)
	_title.position = Vector2(LEFT - 4, 40)
	add_child(_title)
	_subtitle = label(20, BONE_DIM)
	_subtitle.position = Vector2(LEFT, 132)
	add_child(_subtitle)
	# The player's name on a dog tag, top right.
	var who := HBoxContainer.new()
	who.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	who.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	who.offset_right = -40
	who.offset_top = 30
	who.add_theme_constant_override("separation", 10)
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(who)
	var tag := Control.new()
	tag.custom_minimum_size = Vector2(16, 26)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.draw.connect(_draw_tag.bind(tag))
	who.add_child(tag)
	_profile = label(20, BONE)
	who.add_child(_profile)
	_marker = Control.new()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)
	add_child(_marker)
	_list = VBoxContainer.new()
	_list.position = Vector2(LEFT, 196)
	_list.add_theme_constant_override("separation", 2)
	add_child(_list)
	_panel = PaperNote.new()
	_panel.position = Vector2(792, 184)
	_panel.custom_minimum_size = Vector2(428, 250)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	detail_icon = TextureRect.new()
	detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	detail_icon.stretch_mode = TextureRect.STRETCH_SCALE
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(detail_icon)
	detail_title = pen_label(40, RED_PEN)
	box.add_child(detail_title)
	detail_text = pen_label(20, PEN)
	detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_text.custom_minimum_size = Vector2(368, 0)
	box.add_child(detail_text)
	_notice = label(30, BONE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.offset_bottom = -84
	_notice.modulate.a = 0.0
	add_child(_notice)
	_hints = HBoxContainer.new()
	_hints.position = Vector2(LEFT, 664)
	_hints.add_theme_constant_override("separation", 26)
	add_child(_hints)


## Detail panel visibility (screens without details hide it).
func show_panel(on: bool) -> void:
	_panel.visible = on


## Clickable arrow beside a value (dir -1 left, 1 right).
func _arrow(i: int, dir: int) -> Control:
	var a := Control.new()
	a.custom_minimum_size = Vector2(16, 44)
	a.modulate.a = 0.0
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	a.mouse_entered.connect(select.bind(i))
	a.gui_input.connect(func(event: InputEvent) -> void:
		if _leaving or not (event is InputEventMouseButton) or not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			select(i)
			_change(i, dir)
			a.get_viewport().set_input_as_handled())
	a.draw.connect(func() -> void:
		var cy := roundf(a.size.y / 2.0 / 2.0) * 2.0
		for j in 5:
			var half := 4 - j
			var x := 2.0 + (j if dir > 0 else 4 - j) * 2.0
			a.draw_rect(Rect2(x, cy - half * 2.0 - 1.0, 2.0, half * 4.0 + 2.0), RUST))
	return a


## Hints: "KEY  action" pairs drawn as a key and a word.
func _set_hints(hint: String) -> void:
	for c in _hints.get_children():
		c.queue_free()
	var parts := RegEx.create_from_string("\\s{3,}").sub(hint, "\t", true).split("\t", false)
	for part in parts:
		var kv := part.split("  ", false, 1)
		if kv.size() == 2:
			_hints.add_child(_key_hint(kv[0].strip_edges(), kv[1].strip_edges()))
		else:
			var l := label(20, BONE_DIM)
			l.text = part.strip_edges()
			_hints.add_child(l)


func _key_hint(key: String, action: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.09, 0.09, 0.95)
	style.border_color = BONE_DIM
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	style.anti_aliasing = false
	cap.add_theme_stylebox_override("panel", style)
	var k := label(20, BONE)
	k.text = key
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_child(k)
	box.add_child(cap)
	var act := label(20, BONE_DIM)
	act.text = action.to_upper()
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(act)
	if key in CLICK_KEYS:
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box.mouse_entered.connect(func() -> void:
			style.border_color = RUST
			act.label_settings.font_color = BONE)
		box.mouse_exited.connect(func() -> void:
			style.border_color = BONE_DIM
			act.label_settings.font_color = BONE_DIM)
		box.gui_input.connect(func(event: InputEvent) -> void:
			if _leaving or not (event is InputEventMouseButton) or not event.pressed \
					or event.button_index != MOUSE_BUTTON_LEFT:
				return
			box.get_viewport().set_input_as_handled()
			_on_hint(key))
	else:
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## Slides the paint stroke to the selected row and wipes it to its width.
func _update_marker(delta: float) -> void:
	if _keys.is_empty() or row >= _keys.size():
		return
	var r := _keys[row].get_parent() as Control
	if r == null or r.size.y <= 0.0:
		return
	var font := _keys[row].get_theme_font(&"font")
	var text_w := font.get_string_size(_keys[row].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var target_y := _list.position.y + r.position.y
	var target_w := text_w + 56.0
	if _mark_y < 0.0:
		_mark_y = target_y
	_mark_y = lerpf(_mark_y, target_y, 1.0 - exp(-delta * 24.0))
	_mark_w = lerpf(_mark_w, target_w, 1.0 - exp(-delta * 14.0))
	_marker.position = Vector2(LEFT - 20.0, roundf(_mark_y / 2.0) * 2.0)
	_marker.size = Vector2(roundf(_mark_w / 2.0) * 2.0, roundf(r.size.y / 2.0) * 2.0)
	_marker.queue_redraw()


## A stroke of red paint with ragged edges, on the 2 px grid.
func _draw_marker() -> void:
	var w := int(_marker.size.x)
	var h := int(_marker.size.y)
	if w < 4 or h < 12:
		return
	for x in range(0, w, 2):
		var k := _hash(x / 2 + row * 131)
		var top := 6 + (k % 3) * 2
		var bot := 6 + ((k >> 4) % 3) * 2
		var tail := w - x
		if tail < 16:
			top += (16 - tail) / 4 * 2
			bot += (16 - tail) / 4 * 2
		if x < 4:
			top += 2
			bot += 2
		var c := BLOOD.darkened(0.3) if k % 9 == 0 else BLOOD
		_marker.draw_rect(Rect2(x, top, 2, maxi(h - top - bot, 0)), c)
		if k % 23 == 0 and tail > 16:
			_marker.draw_rect(Rect2(x, h - bot, 2, 2 + (k % 3) * 2), BLOOD.darkened(0.15))


## The Z of the logo: three claw marks torn through it, blood running off it.
func _draw_logo(item: Control, z: Rect2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var cut := Color(0.02, 0.02, 0.04)
	for i in 3:
		var off := i * 14.0
		var a := Vector2(z.position.x + z.size.x * 0.5 + off, z.position.y + 18)
		var b := Vector2(z.position.x + z.size.x * 0.12 + off, z.position.y + z.size.y - 26)
		PixelArt.line(item, a, b, cut, 2.0, 3)
	for d in _drips:
		var grow := float(d.len) + fmod(t * float(d.speed), float(d.max))
		var h := roundf(grow / 2.0) * 2.0
		item.draw_rect(Rect2(d.x, d.y, d.w, h), BLOOD)
		item.draw_rect(Rect2(d.x - 2.0, d.y + h - 2.0, d.w + 4.0, 6.0), BLOOD)
		item.draw_rect(Rect2(d.x, d.y + h + 4.0, d.w, 2.0), BLOOD.darkened(0.3))


## A small dog tag on its chain.
func _draw_tag(tag: Control) -> void:
	for y in range(0, 6, 2):
		tag.draw_rect(Rect2(7, y, 2, 2), BONE_DIM.darkened(0.2))
	tag.draw_rect(Rect2(2, 6, 12, 18), BONE_DIM.darkened(0.35))
	tag.draw_rect(Rect2(4, 8, 8, 14), BONE_DIM)
	tag.draw_rect(Rect2(6, 8, 4, 2), BONE_DIM.darkened(0.35))
	tag.draw_rect(Rect2(5, 14, 6, 2), BONE_DIM.darkened(0.2))
	tag.draw_rect(Rect2(5, 18, 4, 2), BONE_DIM.darkened(0.2))


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ ((n * 19349663) >> 3)
	return absi(x) & 0x7fffffff
