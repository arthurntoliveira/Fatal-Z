extends MenuScreen
## First launch: asks the player's name (saved in the profile), then opens the
## main menu. If a profile already exists it goes straight to the menu.

const MAX_LENGTH := 16

var _field: LineEdit
var _done := false


func _setup() -> void:
	if Save.has_profile():
		_done = true
		Game.go.call_deferred(Game.MENU_SCENE)
		return
	set_header("FATAL Z", "HOW LONG CAN YOU LAST?", "TYPE YOUR NAME      ENTER  confirm")
	show_panel(false)
	var lore := label(30, BONE_DIM)
	lore.text = "On his way to a vacation, an accident put him in a coma.\nHe woke up in a hospital, and the world had ended.\n\nWhat was his name?"
	lore.position = Vector2(66, 200)
	add_child(lore)
	_field = LineEdit.new()
	_field.max_length = MAX_LENGTH
	_field.placeholder_text = "NAME"
	_field.position = Vector2(66, 400)
	_field.custom_minimum_size = Vector2(520, 70)
	_field.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_field.add_theme_font_size_override("font_size", 50)
	_field.add_theme_color_override("font_color", BONE)
	_field.add_theme_color_override("font_placeholder_color", Color(BONE_DIM, 0.5))
	_field.add_theme_color_override("caret_color", BLOOD)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = BLOOD
	box.set_border_width_all(4)
	box.set_content_margin_all(12)
	box.anti_aliasing = false
	_field.add_theme_stylebox_override("normal", box)
	_field.add_theme_stylebox_override("focus", box)
	_field.text_submitted.connect(_submit)
	add_child(_field)
	_field.grab_focus.call_deferred()


func _submit(text: String) -> void:
	var name := text.strip_edges().left(MAX_LENGTH)
	if name == "":
		notify("TYPE A NAME", BLOOD)
		return
	_done = true
	Save.data.player_name = name
	Save.save()
	leave_to(Game.MENU_SCENE)


func _refresh() -> void:
	if _done and not is_instance_valid(_field):
		return
	super._refresh()
