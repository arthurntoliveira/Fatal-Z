extends MenuScreen
## Credits: the people and the assets behind Fatal Z.

const CREDITS := [
	["GAME DESIGN AND DIRECTION", "Arthur Oliveira"],
	["DEVELOPMENT", "Arthur Oliveira"],
	["FONT", "Jersey 10 by The Soft Type Project Authors (SIL Open Font License)"],
	["ENGINE", "Godot Engine 4.7"],
	["THANKS", "Everyone who survives one more round"],
]


func _setup() -> void:
	set_header("CREDITS", "THE PEOPLE WHO KEPT THE LIGHTS ON")
	show_panel(false)
	_list.position.y = 610.0
	var box := VBoxContainer.new()
	box.position = Vector2(LEFT, 196)
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	for c in CREDITS:
		var role := label(20, BLOOD.lightened(0.15))
		role.text = c[0]
		box.add_child(role)
		var who := label(30, BONE)
		who.text = c[1]
		box.add_child(who)


func _row_count() -> int:
	return 1


func _row_label(_i: int) -> String:
	return "BACK"


func _on_accept(_i: int) -> void:
	_on_back()


func _on_back() -> void:
	leave_to(Game.MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept") \
			or event.is_action_pressed(&"interact") \
			or (event is InputEventMouseButton and event.pressed):
		get_viewport().set_input_as_handled()
		_on_back()
