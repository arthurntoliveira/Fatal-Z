extends Node
## SETTINGS: keys (change, swap, reset, saved and loaded back, the names the
## HUD and the CONTROLS sheet show), volumes on the buses, the mouse
## sensitivity math and the settings screen itself (main menu and pause).
## Uses a settings file of its own: the player's are not touched.

var passed := 0
var failed := 0


func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _ready() -> void:
	Settings.path = "user://settings_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	await get_tree().process_frame
	_check_keys()
	_check_save_load()
	_check_audio()
	_check_sensitivity()
	await _check_screen()
	await _check_pause()
	Settings.reset_keys()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("SETTINGS CHECKS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.pressed = true
	return k


func _presses(action: StringName, code: Key) -> bool:
	return InputMap.action_has_event(action, _key(code))


func _check_keys() -> void:
	check(Settings.key_name(&"interact") == "F", "BUY / USE starts on F")
	check(Settings.key_name(&"shoot") == "LEFT CLICK", "SHOOT starts on the left click")
	check(Settings.key_name(&"request_buy") == "T", "The buy request keys are there from the start")
	Settings.bind(&"interact", _key(KEY_G))
	check(_presses(&"interact", KEY_G) and not _presses(&"interact", KEY_F), "F to G: G buys, F does not")
	check(Settings.key_name(&"interact") == "G", "The name follows the new key")
	var pad := false
	for e in InputMap.action_get_events(&"interact"):
		pad = pad or e is InputEventJoypadButton
	check(pad, "The gamepad button stays")
	# Taking a key another action has: they swap.
	var swapped := Settings.bind(&"reload", _key(KEY_G))
	check(swapped == &"interact", "G was BUY / USE's")
	check(_presses(&"reload", KEY_G) and _presses(&"interact", KEY_R), "Reload and buy swap keys")
	# Moving keeps the arrows.
	Settings.bind(&"move_up", _key(KEY_I))
	check(_presses(&"move_up", KEY_I) and _presses(&"move_up", KEY_UP) and not _presses(&"move_up", KEY_W),
		"Up on I, the arrow still works")
	# A mouse button for an action.
	var side := InputEventMouseButton.new()
	side.button_index = MOUSE_BUTTON_XBUTTON1
	Settings.bind(&"melee", side)
	check(Settings.key_name(&"melee") == "MOUSE 4", "Rifle butt on a side button")
	var wheel := false
	for e in InputMap.action_get_events(&"next_weapon"):
		wheel = wheel or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_WHEEL_DOWN)
	check(wheel and Settings.key_name(&"next_weapon") == "E", "Next gun: E is its key, the wheel stays")
	# The texts that name keys.
	var sheet := ControlsSheet.game_rows()
	var shown := ""
	for r in sheet:
		if r[0] == "RELOAD":
			shown = r[1][0]
	check(shown == "G", "The CONTROLS sheet shows the new key")
	var menu := ControlsSheet.menu_rows()
	check(menu[0][1][0] == "I", "...also for the menus")


func _check_save_load() -> void:
	Settings.volume_game = 40
	Settings.mouse_sensitivity = 1.5
	Settings.vsync = false
	Settings.commit()
	# Forget it all, then read the file back.
	Settings.keys.clear()
	Settings.volume_game = 100
	Settings.mouse_sensitivity = 1.0
	Settings.vsync = true
	Settings.apply_keys()
	check(_presses(&"interact", KEY_F) and _presses(&"reload", KEY_R), "Keys back to the game's own")
	Settings.load_settings()
	Settings.apply_keys()
	check(_presses(&"reload", KEY_G) and _presses(&"interact", KEY_R) and _presses(&"move_up", KEY_I),
		"Keys loaded from the file")
	check(Settings.volume_game == 40 and is_equal_approx(Settings.mouse_sensitivity, 1.5) and not Settings.vsync,
		"Volume, sensitivity and vsync loaded from the file")
	# A broken file: defaults kept, nothing breaks.
	var f := FileAccess.open(Settings.path, FileAccess.WRITE)
	f.store_string("[audio]\nmaster=\"loud\"\n[keys]\ninteract=42\nnope=1\n[mouse]\nsensitivity=99.0\n")
	f.close()
	Settings.load_settings()
	check(Settings.keys.is_empty() and Settings.volume_master == 0 and Settings.mouse_sensitivity == Settings.SENS_MAX,
		"A broken file is read safely")
	Settings.volume_master = 100
	Settings.volume_game = 100
	Settings.mouse_sensitivity = 1.0
	Settings.vsync = true
	Settings.reset_keys()
	check(_presses(&"interact", KEY_F) and Settings.key_name(&"move_up") == "W", "RESET ALL KEYS")


func _check_audio() -> void:
	Settings.volume_game = 50
	Settings.volume_ui = 0
	Settings.apply_audio()
	var world := AudioServer.get_bus_index(&"World")
	var ui := AudioServer.get_bus_index(&"UI")
	check(world >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(world), linear_to_db(0.5)),
		"Game sounds at 50%")
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Far")), linear_to_db(0.5)),
		"...the far sounds too")
	check(ui >= 0 and AudioServer.is_bus_mute(ui), "Interface at 0% is silent")
	Settings.volume_game = 100
	Settings.volume_ui = 100
	Settings.apply_audio()
	check(not AudioServer.is_bus_mute(ui) and is_zero_approx(AudioServer.get_bus_volume_db(world)), "Back to 100%")


func _check_sensitivity() -> void:
	var view := Vector2(1280, 720)
	var cursor := Cursor as Node
	check(cursor.sensitive_move(Vector2(100, 100), Vector2(110, 100), 1.0, view) == Vector2(110, 100),
		"100%: the cursor is left alone")
	check(cursor.sensitive_move(Vector2(100, 100), Vector2(110, 100), 2.0, view) == Vector2(120, 100),
		"200%: twice as far")
	check(cursor.sensitive_move(Vector2(100, 100), Vector2(110, 90), 0.5, view) == Vector2(105, 95),
		"50%: half as far")
	check(cursor.sensitive_move(Vector2(1270, 10), Vector2(1279, 0), 2.0, view) == Vector2(1279, 0),
		"Kept on the screen")
	# After putting it back, the move made by that is not counted again.
	var at: Vector2 = cursor.sensitive_move(Vector2(100, 100), Vector2(110, 100), 2.0, view)
	check(cursor.sensitive_move(at, at, 2.0, view) == at, "Putting it back is not a move")


func _check_screen() -> void:
	var screen: MenuScreen = load(Game.SETTINGS_SCENE).instantiate()
	add_child(screen)
	await get_tree().process_frame
	check(screen._row_count() == 9 and screen._row_label(0) == "DISPLAY", "Settings page")
	var sens: int = screen._rows().find(["set", "MOUSE SENSITIVITY"])
	screen._change(sens, 1)
	check(is_equal_approx(Settings.mouse_sensitivity, 1.1) and screen._row_value(sens) == "110%",
		"Sensitivity goes up by 10%")
	screen._change(sens, -1)
	var vol: int = screen._rows().find(["set", "MASTER VOLUME"])
	screen._change(vol, 1)
	check(Settings.volume_master == 100, "Volume stops at 100%")
	screen._change(vol, -1)
	check(Settings.volume_master == 90, "Volume down by 10%")
	screen._change(vol, 1)
	# Into the keys.
	screen._on_accept(screen._rows().find(["nav", "KEYS"]))
	check(screen._page == 1 and screen._row_label(0) == "MOVE UP" and screen._row_count() == 9, "Keys, page 1")
	var reload: int = screen._rows().find(["key", &"slide"])
	screen._on_accept(reload)
	check(screen._row_value(reload) == "PRESS A KEY", "Waiting for a key")
	screen._input(_key(KEY_K))
	check(screen._capturing == &"" and Settings.key_name(&"slide") == "K", "The pressed key is the slide's now")
	screen._on_accept(reload)
	screen._input(_key(KEY_ESCAPE))
	check(screen._capturing == &"" and Settings.key_name(&"slide") == "K", "ESC cancels, the key stays")
	screen._on_accept(screen._rows().find(["nav", "MORE KEYS"]))
	check(screen._page == 2 and screen._row_count() == 9, "Keys, page 2")
	screen._on_accept(screen._rows().find(["nav", "RESET ALL KEYS"]))
	check(Settings.key_name(&"slide") == "SPACE", "Reset from the screen")
	screen._on_back()
	screen._on_back()
	check(screen._page == 0, "Back to the settings page")
	screen.queue_free()


func _check_pause() -> void:
	# Over the game: the pause menu opens it, BACK closes it.
	var game: Node = load(Game.RUN_SCENE).instantiate()
	add_child(game)
	for i in 20:
		await get_tree().process_frame
	var hud_node: Node = null
	for n in game.find_children("*", "CanvasLayer", true, false):
		if n.has_method(&"_set_paused"):
			hud_node = n
	check(hud_node != null, "The game's HUD is up")
	if hud_node == null:
		return
	hud_node._set_paused(true)
	hud_node._pause_select(hud_node._pause_items().find("SETTINGS"))
	hud_node._pause_accept()
	await get_tree().process_frame
	check(is_instance_valid(hud_node._settings_view) and not hud_node._pause_list.visible, "SETTINGS opens over the pause")
	var view: MenuScreen = hud_node._settings_view
	check(view.embedded, "...over the game, not as a scene")
	view._on_back()
	await get_tree().process_frame
	check(hud_node._settings_view == null and hud_node._pause_list.visible, "BACK goes back to the pause menu")
	hud_node._set_paused(false)
	get_tree().paused = false
	game.queue_free()
	await get_tree().process_frame
