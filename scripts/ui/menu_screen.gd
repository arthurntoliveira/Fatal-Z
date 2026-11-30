class_name MenuScreen
extends Control
## Base of every menu screen, so they all look and behave the same:
##
## - Background: near-black, edges that pulse red with a heartbeat (dithered
##   shader), falling ash and a heart monitor trace (Pulse: a fixed heart
##   rate, purely visual).
## - Header: title + subtitle on the left; the player (account) name on the
##   right. Best runs are shown per mode (solo, multiplayer) in the panels.
## - A list of rows (left) and a detail panel (right).
## - Controls: W/S or arrows choose a row, A/D or arrows change its value,
##   Enter / F accepts, Esc or right click goes back. Mouse: hover selects,
##   left click accepts (or changes the value), right click changes it back.
##
## Screens extend this and override the _row_* / _on_* methods.

const INK := Color(0.02, 0.02, 0.04, 0.92)
const BLOOD := Color(0.74, 0.08, 0.06)
const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const RUST := Color(0.86, 0.47, 0.18)
const LOCKED := Color(0.45, 0.43, 0.41)
const GOLD := Color(1.0, 0.8, 0.4)

var row := 0
var _keys: Array[Label] = []
var _values: Array[Label] = []
var _list: VBoxContainer
var _title: Label
var _subtitle: Label
var _profile: Label
var _hint: Label
var _notice: Label
var _notice_tween: Tween
var _panel: PanelContainer
var detail_icon: TextureRect
var detail_title: Label
var detail_text: Label
var _ecg: Control
var _pulse_mat: ShaderMaterial
var _leaving := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_layout()
	_setup()
	_rebuild_rows()
	_refresh()
	fade(1.0, 0.0, 0.5)


func _process(_delta: float) -> void:
	_ecg.queue_redraw()
	_pulse_mat.set_shader_parameter(&"intensity", 0.08 + 0.2 * Pulse.heartbeat())
	for i in _keys.size():
		var s := 1.0 + (0.04 * Pulse.heartbeat() if i == row else 0.0)
		_keys[i].scale = Vector2(s, s)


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


## Fills the detail panel for the selected row.
func _refresh_detail() -> void:
	pass


# --- Helpers for screens -----------------------------------------------------------

func set_header(title: String, subtitle: String, hint: String) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_hint.text = hint


func select(i: int) -> void:
	if _row_count() == 0:
		return
	var before := row
	row = posmod(i, _row_count())
	if row != before and not _leaving:
		Sfx.play(&"ui_move", 0.0, 1.0, 0.0)
	_refresh()


## Rebuild the rows (after the number of rows changes).
func _rebuild_rows() -> void:
	for c in _list.get_children():
		c.queue_free()
	_keys.clear()
	_values.clear()
	for i in _row_count():
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 16)
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		r.mouse_entered.connect(select.bind(i))
		r.gui_input.connect(_row_input.bind(i))
		var key := label(40, BONE_DIM)
		key.custom_minimum_size.x = 250
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(key)
		var value := label(40, BONE)
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(value)
		_list.add_child(r)
		_keys.append(key)
		_values.append(value)
	row = clampi(row, 0, maxi(_row_count() - 1, 0))


func _refresh() -> void:
	_profile.text = String(Save.data.player_name).to_upper()
	for i in _keys.size():
		var on := i == row
		var value := _row_value(i)
		_keys[i].text = ("> " if on else "  ") + _row_label(i)
		_keys[i].label_settings.font_color = RUST if on else BONE_DIM
		_values[i].text = ("<  %s  >" % value) if (on and value != "" and _row_changeable(i)) else value
		var c := _row_value_color(i)
		_values[i].label_settings.font_color = c if on else c.darkened(0.3)
	detail_icon.visible = false
	_refresh_detail()


func _change(i: int, step: int) -> void:
	if not _row_changeable(i):
		return
	_on_change(i, step)
	Sfx.play(&"ui_move", 0.0, 1.15 if step > 0 else 0.9, 0.0)
	_refresh()
	if i < _values.size():
		_values[i].pivot_offset = Vector2(0, _values[i].size.y / 2.0)
		_values[i].scale = Vector2(1.12, 1.12)
		create_tween().tween_property(_values[i], "scale", Vector2.ONE, 0.12)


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
			_on_back()
	get_viewport().set_input_as_handled()


## Shows a weapon (catalog index) in the detail panel, at a whole-number zoom.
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


## Fades to black and changes scene.
func leave_to(scene: String) -> void:
	if _leaving:
		return
	_leaving = true
	fade(0.0, 1.0, 0.35)
	# Through a method of this screen: if something else changes the scene
	# first (multiplayer: the host starts the game), this one is gone and the
	# timer does nothing.
	get_tree().create_timer(0.38).timeout.connect(_go_to.bind(scene))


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


# --- Build -------------------------------------------------------------------------

func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var pulse := ColorRect.new()
	pulse.set_anchors_preset(Control.PRESET_FULL_RECT)
	pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulse_mat = ShaderMaterial.new()
	_pulse_mat.shader = preload("res://assets/shaders/edge_pulse.gdshader")
	_pulse_mat.set_shader_parameter(&"tint", Color(0.45, 0.03, 0.03))
	_pulse_mat.set_shader_parameter(&"inner", 0.5)
	pulse.material = _pulse_mat
	add_child(pulse)
	var ash := CPUParticles2D.new()
	var img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	ash.texture = ImageTexture.create_from_image(img)
	ash.amount = 70
	ash.lifetime = 9.0
	ash.preprocess = 9.0
	ash.position = Vector2(640, 300)
	ash.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ash.emission_rect_extents = Vector2(700, 420)
	ash.direction = Vector2(0.4, 1.0)
	ash.spread = 25.0
	ash.gravity = Vector2(4, 8)
	ash.initial_velocity_min = 8.0
	ash.initial_velocity_max = 22.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.7, 0.68, 0.66, 0.0))
	ramp.add_point(0.2, Color(0.7, 0.68, 0.66, 0.4))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.7, 0.68, 0.66, 0.0))
	ash.color_ramp = ramp
	add_child(ash)
	_ecg = Control.new()
	_ecg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ecg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ecg.draw.connect(_draw_ecg)
	add_child(_ecg)


func _build_layout() -> void:
	_title = label(80, BLOOD)
	_title.position = Vector2(60, 26)
	add_child(_title)
	_subtitle = label(30, BONE)
	_subtitle.position = Vector2(66, 118)
	add_child(_subtitle)
	_profile = label(20, BONE)
	_profile.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_profile.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_profile.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_profile.offset_right = -40
	_profile.offset_top = 30
	add_child(_profile)
	_list = VBoxContainer.new()
	_list.position = Vector2(66, 190)
	_list.add_theme_constant_override("separation", 4)
	add_child(_list)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = INK
	style.border_color = BONE_DIM
	style.set_border_width_all(4)
	style.set_content_margin_all(22)
	style.anti_aliasing = false
	_panel.add_theme_stylebox_override("panel", style)
	_panel.position = Vector2(780, 190)
	_panel.custom_minimum_size = Vector2(440, 300)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	detail_icon = TextureRect.new()
	detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	detail_icon.stretch_mode = TextureRect.STRETCH_SCALE
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(detail_icon)
	detail_title = label(40, RUST)
	box.add_child(detail_title)
	detail_text = label(20, BONE)
	detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_text.custom_minimum_size = Vector2(396, 0)
	box.add_child(detail_text)
	_notice = label(30, BONE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.offset_bottom = -70
	_notice.modulate.a = 0.0
	add_child(_notice)
	_hint = label(20, BONE_DIM)
	_hint.position = Vector2(66, 676)
	add_child(_hint)


## Detail panel visibility (screens without details hide it).
func show_panel(on: bool) -> void:
	_panel.visible = on


## Heart monitor across the bottom of the screen, its spike on every heartbeat.
func _draw_ecg() -> void:
	var w := size.x
	var mid := 610.0
	var spb := Pulse.period()
	var now := Pulse.now()
	var cell := 4.0
	var steps := int(w / cell)
	var dt := spb * 6.0 / steps
	var head := floorf(now / dt) * dt
	var prev := Vector2(-1, -1)
	for i in steps + 1:
		var t := head - (steps - i) * dt
		var rel := fposmod(t / spb + 0.5, 1.0) - 0.5
		var v := exp(-pow(rel / 0.025, 2.0)) - 0.35 * exp(-pow((rel - 0.05) / 0.02, 2.0)) \
			+ 0.12 * exp(-pow((rel + 0.18) / 0.05, 2.0)) + 0.2 * exp(-pow((rel - 0.28) / 0.06, 2.0))
		var p := Vector2(i * cell, roundf((mid - v * 60.0) / cell) * cell)
		var a := lerpf(0.05, 0.8, pow(float(i) / steps, 1.5))
		if prev.x >= 0.0:
			_ecg.draw_line(prev, p, Color(BLOOD, a * 0.35), cell * 3.0)
			_ecg.draw_line(prev, p, Color(BLOOD.lerp(BONE, 0.3), a), cell)
		prev = p
	var hb := Pulse.heartbeat()
	var s := cell * 2.0 + roundf(hb * 2.0) * cell
	_ecg.draw_rect(Rect2(prev - Vector2(s, s) / 2.0, Vector2(s, s)), BONE.lerp(Color.WHITE, hb))


## 12345 -> "12,345".
## A best run (Game.best_for / best_run) as one line: round and score.
static func run_text(run: Dictionary) -> String:
	if run.is_empty():
		return "NONE YET"
	return "ROUND %d   ·   SCORE %s" % [int(run.round), thousands(int(run.score))]


static func thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out
