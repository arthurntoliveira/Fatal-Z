extends MenuScreen
## SETTINGS (main menu, and the pause menu during a game): the window, the
## volumes, the mouse sensitivity and, on two pages of their own, the keys.
## Every change is applied and saved at once (Settings autoload).
##
## Keys: ENTER or a click on a key row, then the new key or mouse button;
## ESC cancels. A key that another action has swaps places with it.

## Emitted when it closes over the game (embedded).
signal closed

const MAIN := ["DISPLAY", "RESOLUTION", "VSYNC", "MASTER VOLUME", "GAME SOUNDS", "INTERFACE",
	"MOUSE SENSITIVITY", "KEYS", "BACK"]
## Key rows on each page of keys.
const KEYS_PER_PAGE := 7

## 0: video, sound, mouse. 1 and 2: the keys.
var _page := 0
## The action waiting for its new key (&"" = none).
var _capturing := &""


func _setup() -> void:
	_set_page(0)


func _set_page(p: int) -> void:
	_page = p
	_capturing = &""
	if _page == 0:
		set_header("SETTINGS", "VIDEO, SOUND AND MOUSE")
	else:
		set_header("KEYS", "PAGE %d OF 2" % _page)
	_rebuild_rows()


## What each row of this page is: ["set", name], ["key", action] or ["nav", name].
func _rows() -> Array:
	var out := []
	if _page == 0:
		for name in MAIN:
			out.append(["nav" if name in ["KEYS", "BACK"] else "set", name])
		return out
	var first := (_page - 1) * KEYS_PER_PAGE
	for k in range(first, mini(first + KEYS_PER_PAGE, Settings.ACTIONS.size())):
		out.append(["key", Settings.ACTIONS[k][0]])
	out.append(["nav", "MORE KEYS" if _page == 1 else "RESET ALL KEYS"])
	out.append(["nav", "BACK"])
	return out


func _row_count() -> int:
	return _rows().size()


func _row_label(i: int) -> String:
	var r: Array = _rows()[i]
	return Settings.action_title(r[1]) if r[0] == "key" else String(r[1])


func _row_value(i: int) -> String:
	var r: Array = _rows()[i]
	if r[0] == "key":
		return "PRESS A KEY" if _capturing == r[1] else Settings.key_name(r[1])
	if r[0] != "set":
		return ""
	match r[1]:
		"DISPLAY":
			return "FULLSCREEN" if Settings.fullscreen else "WINDOW"
		"RESOLUTION":
			if Settings.window_is_embedded():
				return "EDITOR"
			if Settings.fullscreen:
				return "SCREEN"
			return "%d x %d" % [Settings.window_size.x, Settings.window_size.y]
		"VSYNC":
			return "ON" if Settings.vsync else "OFF"
		"MASTER VOLUME":
			return "%d%%" % Settings.volume_master
		"GAME SOUNDS":
			return "%d%%" % Settings.volume_game
		"INTERFACE":
			return "%d%%" % Settings.volume_ui
		"MOUSE SENSITIVITY":
			return "%d%%" % roundi(Settings.mouse_sensitivity * 100.0)
	return ""


func _row_changeable(i: int) -> bool:
	var r: Array = _rows()[i]
	if r[0] != "set":
		return false
	return not (r[1] == "RESOLUTION" and (Settings.fullscreen or Settings.window_is_embedded()
		or Settings.sizes().size() < 2))


func _row_value_color(i: int) -> Color:
	var r: Array = _rows()[i]
	if r[0] == "key" and _capturing == r[1]:
		return GOLD
	if r[0] == "set" and not _row_changeable(i):
		return BONE_DIM
	return BONE


func _on_change(i: int, step: int) -> void:
	match _rows()[i][1]:
		"DISPLAY":
			Settings.fullscreen = not Settings.fullscreen
		"RESOLUTION":
			var sizes := Settings.sizes()
			var at := maxi(sizes.find(Settings.window_size), 0)
			Settings.window_size = sizes[posmod(at + step, sizes.size())]
		"VSYNC":
			Settings.vsync = not Settings.vsync
		"MASTER VOLUME":
			Settings.volume_master = clampi(Settings.volume_master + step * Settings.VOLUME_STEP, 0, 100)
		"GAME SOUNDS":
			Settings.volume_game = clampi(Settings.volume_game + step * Settings.VOLUME_STEP, 0, 100)
		"INTERFACE":
			Settings.volume_ui = clampi(Settings.volume_ui + step * Settings.VOLUME_STEP, 0, 100)
		"MOUSE SENSITIVITY":
			Settings.mouse_sensitivity = clampf(snappedf(Settings.mouse_sensitivity + step * Settings.SENS_STEP,
				Settings.SENS_STEP), Settings.SENS_MIN, Settings.SENS_MAX)
	Settings.commit()


func _on_accept(i: int) -> void:
	var r: Array = _rows()[i]
	match r[0]:
		"set":
			_change(i, 1)
		"key":
			_capturing = r[1]
			_refresh()
		"nav":
			match r[1]:
				"KEYS":
					_set_page(1)
					select(0)
				"MORE KEYS":
					_set_page(2)
					select(0)
				"RESET ALL KEYS":
					Settings.reset_keys()
					_refresh()
					notify("KEYS RESET", GOLD)
				"BACK":
					_on_back()


func _on_back() -> void:
	if _capturing != &"":
		_capturing = &""
		_refresh()
	elif _page == 2:
		_set_page(1)
		select(KEYS_PER_PAGE)
	elif _page == 1:
		_set_page(0)
		select(MAIN.find("KEYS"))
	elif embedded:
		closed.emit()
		queue_free()
	else:
		leave_to(Game.MENU_SCENE)


## While a key row waits: the next key or mouse button is its new key.
func _input(event: InputEvent) -> void:
	if _capturing == &"" or not is_visible_in_tree():
		return
	var e: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			Sfx.play(&"ui_back", 0.0, 1.0, 0.0)
			_on_back()
			return
		e = event
	elif event is InputEventMouseButton and event.pressed and Settings._usable(event):
		e = event
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		# Releases, the wheel, the pad: nothing, and nothing else gets them.
		get_viewport().set_input_as_handled()
		return
	else:
		return
	get_viewport().set_input_as_handled()
	var action := _capturing
	_capturing = &""
	var swapped := Settings.bind(action, e)
	Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
	_refresh()
	if swapped != &"":
		notify("%s IS NOW %s" % [Settings.action_title(swapped), Settings.key_name(swapped)], BONE)


func _refresh_detail() -> void:
	if _row_count() == 0:
		return
	var r: Array = _rows()[row]
	detail_title.text = _row_label(row)
	if r[0] == "key":
		detail_text.text = "Press ENTER or click, then the new key or mouse button.\nESC cancels.\n\nA key another action already uses swaps places with it."
		return
	match r[1]:
		"DISPLAY":
			detail_text.text = "A window, or the whole screen."
		"RESOLUTION":
			if Settings.window_is_embedded():
				detail_text.text = "The game runs inside the editor's Game tab, which sets the size.\nTo choose it, turn off Embed Game on Next Play there, or run the exported game."
			elif Settings.fullscreen:
				detail_text.text = "Fullscreen uses the screen's own size."
			elif Settings.sizes().size() < 2:
				detail_text.text = "This screen only has room for this size. Fullscreen uses all of it."
			else:
				detail_text.text = "Size of the window. The game shows the same view at any size, only bigger."
		"VSYNC":
			detail_text.text = "Holds the frame rate to the screen's, so the picture never tears.\nOFF: a little less delay."
		"MASTER VOLUME":
			detail_text.text = "Every sound of the game."
		"GAME SOUNDS":
			detail_text.text = "Guns, zombies and the city."
		"INTERFACE":
			detail_text.text = "Menus, points and the heartbeat."
		"MOUSE SENSITIVITY":
			detail_text.text = "How far the crosshair goes for the same move of the mouse.\n100%: as the system moves the cursor."
		"KEYS":
			detail_text.text = "Choose the keys of the game."
		"MORE KEYS":
			detail_text.text = "The guns, buying and the squad."
		"RESET ALL KEYS":
			detail_text.text = "Every key back to the game's own."
		"BACK":
			detail_text.text = "Everything is saved already."
