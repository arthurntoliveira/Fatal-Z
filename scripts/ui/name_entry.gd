extends MenuScreen
## First launch: the story typed out line by line, then the hero's name on
## his hospital wristband (saved in the profile), then the main menu. If a
## profile already exists it goes straight to the menu.

const MAX_LENGTH := 16
const LORE := "On his way to a vacation, an accident put him in a coma.\nHe woke up in a hospital, and the world had ended.\n\nWhat was his name?"
## Seconds per letter, and the pause at the end of a line.
const TYPE_TIME := 0.035
const LINE_PAUSE := 0.45
## Hospital wristband: plastic, the print on it.
const BAND := Color(0.85, 0.87, 0.86)
const BAND_SHADE := Color(0.68, 0.71, 0.71)

var _field: LineEdit
var _lore: Label
var _band: Control
var _done := false


func _setup() -> void:
	if Save.has_profile():
		_done = true
		Game.go.call_deferred(Game.MENU_SCENE)
		return
	set_header("", "")
	show_logo()
	show_panel(false)
	_lore = label(30, BONE)
	_lore.text = LORE
	_lore.visible_characters = 0
	_lore.position = Vector2(LEFT, 250)
	add_child(_lore)
	_band = Control.new()
	_band.position = Vector2(LEFT, 470)
	_band.custom_minimum_size = Vector2(600, 84)
	_band.size = _band.custom_minimum_size
	_band.draw.connect(_draw_band)
	_band.modulate.a = 0.0
	add_child(_band)
	var tag := pen_label(20, PEN.lerp(BAND, 0.35))
	tag.text = "PATIENT"
	tag.position = Vector2(40, 12)
	_band.add_child(tag)
	_field = LineEdit.new()
	_field.max_length = MAX_LENGTH
	_field.placeholder_text = "NAME"
	_field.position = Vector2(34, 28)
	_field.custom_minimum_size = Vector2(380, 50)
	_field.add_theme_font_size_override("font_size", 40)
	_field.add_theme_color_override("font_color", PEN)
	_field.add_theme_color_override("font_placeholder_color", Color(PEN, 0.3))
	_field.add_theme_color_override("caret_color", RED_PEN)
	_field.add_theme_color_override("selection_color", Color(RED_PEN, 0.35))
	var clear := StyleBoxEmpty.new()
	clear.content_margin_left = 6
	_field.add_theme_stylebox_override("normal", clear)
	_field.add_theme_stylebox_override("focus", clear)
	_field.text_submitted.connect(_submit)
	_field.text_changed.connect(func(_t: String) -> void: Sfx.play(&"ui_type", -2.0, 1.0, 0.15))
	_band.add_child(_field)
	_band.add_child(_wake_button())
	_field.grab_focus.call_deferred()
	_type_lore()


## WAKE UP, on the band: a click does what ENTER does in the field.
func _wake_button() -> Label:
	var b := label(30, BONE)
	b.text = "WAKE UP"
	b.position = Vector2(_band.size.x + 20, 18)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	var paint := StyleBoxFlat.new()
	paint.bg_color = BLOOD
	paint.content_margin_left = 18
	paint.content_margin_right = 18
	paint.content_margin_top = 4
	paint.content_margin_bottom = 6
	paint.anti_aliasing = false
	b.add_theme_stylebox_override("normal", paint)
	b.mouse_entered.connect(func() -> void:
		paint.bg_color = BLOOD.lightened(0.15)
		Sfx.play(&"ui_move", 0.0, 1.0, 0.1))
	b.mouse_exited.connect(func() -> void: paint.bg_color = BLOOD)
	b.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			_submit(_field.text))
	return b


## Types the story out by the clock (not by frames), a key sound per letter
## and a pause at each line; the wristband shows up after.
func _type_lore() -> void:
	await get_tree().create_timer(0.6).timeout
	var shown := 0
	var due := 0.0
	var start := Time.get_ticks_msec() / 1000.0
	while shown < LORE.length():
		if not is_inside_tree() or _done:
			return
		var now := Time.get_ticks_msec() / 1000.0 - start
		var typed := false
		while shown < LORE.length() and due <= now:
			var ch := LORE[shown]
			shown += 1
			due += LINE_PAUSE if ch == "\n" else TYPE_TIME
			typed = typed or (ch != " " and ch != "\n")
		_lore.visible_characters = shown
		if typed:
			Sfx.play(&"ui_type", -6.0, 1.0, 0.2)
		await get_tree().process_frame
	if is_inside_tree():
		create_tween().tween_property(_band, "modulate:a", 1.0, 0.4)


## The wristband: a plastic strap with a snap, the name slot and a barcode.
func _draw_band() -> void:
	var w := _band.size.x
	var h := _band.size.y
	_band.draw_rect(Rect2(0, 6, w, h - 12), BAND_SHADE)
	_band.draw_rect(Rect2(2, 4, w - 4, h - 10), BAND)
	_band.draw_rect(Rect2(2, h - 10, w - 4, 4), BAND_SHADE)
	# The snap at the left end.
	_band.draw_rect(Rect2(10, h / 2.0 - 8, 16, 16), BAND_SHADE)
	_band.draw_rect(Rect2(14, h / 2.0 - 4, 8, 8), BAND.lightened(0.3))
	# Red stripe: hospital band.
	_band.draw_rect(Rect2(30, 4, 2, h - 10), RED_PEN)
	# Barcode at the right end.
	var x := w - 150.0
	var k := 3
	while x < w - 16.0:
		k = (k * 37 + 11) % 97
		var bar := 2.0 if k % 3 else 4.0
		_band.draw_rect(Rect2(x, 16, bar, h - 36), PEN)
		x += bar + (2.0 if k % 2 else 4.0)


func _submit(text: String) -> void:
	if _done:
		return
	var name := text.strip_edges().left(MAX_LENGTH)
	if name == "":
		notify("TYPE A NAME", BLOOD)
		return
	_done = true
	Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
	Save.data.player_name = name
	Save.save()
	leave_to(Game.MENU_SCENE)


func _refresh() -> void:
	if _done and not is_instance_valid(_field):
		return
	super._refresh()
