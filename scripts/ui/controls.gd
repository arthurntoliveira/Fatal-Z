extends MenuScreen
## CONTROLS (main menu): every key of the game and of the menus, drawn as
## keys (ControlsSheet). The screens themselves show no key hints.


func _setup() -> void:
	set_header("CONTROLS", "KEYBOARD AND MOUSE")
	show_panel(false)
	var sheet := ControlsSheet.new()
	sheet.position = Vector2(LEFT, 190)
	add_child(sheet)
	_list.position.y = 610.0


func _row_count() -> int:
	return 1


func _row_label(_i: int) -> String:
	return "BACK"


func _on_accept(_i: int) -> void:
	_on_back()


func _on_back() -> void:
	leave_to(Game.MENU_SCENE)
