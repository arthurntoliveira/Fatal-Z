extends Node
## The player's settings, registered as the "Settings" autoload: the window
## (mode, size, vsync), the volumes, the mouse sensitivity and the keys.
## Stored in user://settings.cfg, apart from the player profile (Save), and
## applied when the game starts. The SETTINGS screen (scripts/ui/settings_menu.gd)
## changes them; set() applies and saves at once.
##
## Keys: every action below has one main key or mouse button, the one the
## player can change. The other inputs of the action stay as they are (the
## arrows for moving, the mouse wheel for the guns, the gamepad). The texts
## that name a key (HUD prompts, the CONTROLS sheet) ask key_name().

signal changed

const PATH := "user://settings.cfg"
## Where they are kept (tests use a file of their own).
var path := PATH

## The actions the player can change, in the order of the SETTINGS screen,
## with the name shown for each.
const ACTIONS := [
	[&"move_up", "MOVE UP"], [&"move_down", "MOVE DOWN"], [&"move_left", "MOVE LEFT"],
	[&"move_right", "MOVE RIGHT"], [&"shoot", "SHOOT"], [&"aim", "ZOOM IN"], [&"slide", "SLIDE"],
	[&"reload", "RELOAD"], [&"melee", "RIFLE BUTT"], [&"next_weapon", "NEXT GUN"],
	[&"previous_weapon", "PREVIOUS GUN"], [&"interact", "BUY / USE"],
	[&"request_buy", "ASK THE SQUAD"], [&"accept_request", "PAY FOR A MATE"],
]
## Window sizes offered (only the ones that fit the screen are shown).
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160)]
## The game is drawn at this size and scaled up to the window.
const BASE := Vector2i(1280, 720)
## Mouse sensitivity range and step (1.0 = as the system moves the cursor).
const SENS_MIN := 0.5
const SENS_MAX := 2.0
const SENS_STEP := 0.1
## Volume step (percent).
const VOLUME_STEP := 10

var fullscreen := false
var window_size := BASE
var vsync := true
## Volumes, 0..100: everything, the game's sounds (World and Far buses), and
## the interface (UI bus: menus, points, heartbeat).
var volume_master := 100
var volume_game := 100
var volume_ui := 100
var mouse_sensitivity := 1.0
## action -> the main key or button the player chose (only the changed ones).
var keys := {}

## The project's own main input of each action, before any change.
var _defaults := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Interactor.add_actions()
	for a in ACTIONS:
		var e := _main_event(a[0])
		if e:
			_defaults[a[0]] = e.duplicate()
	load_settings()
	apply_keys()
	if DisplayServer.get_name() != "headless":
		apply_window()
	# The buses are made by Sfx, which starts after this.
	apply_audio.call_deferred()


# --- Load / save ---------------------------------------------------------------------

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	var s: Variant = cfg.get_value("video", "window_size", window_size)
	if s is Vector2i and s in SIZES:
		window_size = s
	vsync = bool(cfg.get_value("video", "vsync", vsync))
	volume_master = _volume(cfg.get_value("audio", "master", volume_master))
	volume_game = _volume(cfg.get_value("audio", "game", volume_game))
	volume_ui = _volume(cfg.get_value("audio", "ui", volume_ui))
	mouse_sensitivity = clampf(snappedf(float(cfg.get_value("mouse", "sensitivity", 1.0)), SENS_STEP),
		SENS_MIN, SENS_MAX)
	keys.clear()
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			var e: Variant = cfg.get_value("keys", action)
			if _defaults.has(StringName(action)) and _usable(e):
				keys[StringName(action)] = e


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "window_size", window_size)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("audio", "master", volume_master)
	cfg.set_value("audio", "game", volume_game)
	cfg.set_value("audio", "ui", volume_ui)
	cfg.set_value("mouse", "sensitivity", mouse_sensitivity)
	for action in keys:
		cfg.set_value("keys", String(action), keys[action])
	cfg.save(path)


func _volume(v: Variant) -> int:
	return clampi(int(v), 0, 100)


## Applies everything and saves (after a change on the SETTINGS screen).
func commit() -> void:
	apply_keys()
	apply_audio()
	if DisplayServer.get_name() != "headless":
		apply_window()
	save_settings()
	changed.emit()


# --- Window ------------------------------------------------------------------------

## The window sizes that fit this screen, taskbar and title bar included
## (always at least the base one; the whole screen is FULLSCREEN).
func sizes() -> Array:
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	screen.y -= 40
	var out := []
	for s: Vector2i in SIZES:
		if s == BASE or (s.x <= screen.x and s.y <= screen.y):
			out.append(s)
	return out


## Run from the editor with the game embedded in its Game tab (F5, Godot
## 4.4+), the window belongs to the editor: the game asks for a size and the
## tab keeps its own. The size can only be chosen in a window of its own.
func window_is_embedded() -> bool:
	return Engine.is_embedded_in_editor()


func apply_window() -> void:
	var win := get_window()
	if fullscreen:
		win.mode = Window.MODE_FULLSCREEN
	else:
		if win.mode != Window.MODE_WINDOWED:
			win.mode = Window.MODE_WINDOWED
		var size: Vector2i = window_size if window_size in sizes() else BASE
		if win.size != size:
			win.size = size
			var screen := DisplayServer.window_get_current_screen()
			var area := DisplayServer.screen_get_usable_rect(screen)
			win.position = area.position + (area.size - size) / 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	_fit_scale.call_deferred()


## The game always shows the same part of the world, only bigger: whole
## pixels when the window is a whole multiple of 1280x720, otherwise the
## nearest fit (at 1920x1080, x1.5).
func _fit_scale() -> void:
	var win := get_window()
	var s := win.size
	var whole := s.x % BASE.x == 0 and s.y % BASE.y == 0 and s.x / BASE.x == s.y / BASE.y
	win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if whole \
		else Window.CONTENT_SCALE_STRETCH_FRACTIONAL


# --- Audio -------------------------------------------------------------------------

func apply_audio() -> void:
	_bus_volume(&"Master", volume_master)
	_bus_volume(&"World", volume_game)
	_bus_volume(&"Far", volume_game)
	_bus_volume(&"UI", volume_ui)


func _bus_volume(bus: StringName, percent: int) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, percent <= 0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(percent / 100.0, 0.0001)))


# --- Keys --------------------------------------------------------------------------

## The changeable input of an action: its first key, or its first mouse
## button that is not the wheel.
func _main_event(action: StringName) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for e in InputMap.action_get_events(action):
		if _usable(e):
			return e
	return null


## A key or a mouse button (not the wheel) can be an action's main input.
func _usable(e: Variant) -> bool:
	if e is InputEventKey:
		return (e as InputEventKey).physical_keycode != KEY_NONE or (e as InputEventKey).keycode != KEY_NONE
	if e is InputEventMouseButton:
		return not ((e as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP,
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT])
	return false


## Puts every action's chosen key in place of its main one (or back to the
## project's own, for the actions that were not changed).
func apply_keys() -> void:
	for action in _defaults:
		var old := _main_event(action)
		var want: InputEvent = keys.get(action, _defaults[action])
		if old and _same(old, want):
			continue
		var events := InputMap.action_get_events(action)
		var at := events.find(old) if old else 0
		InputMap.action_erase_events(action)
		if old:
			events.remove_at(at)
		events.insert(clampi(at, 0, events.size()), _clean(want))
		for e in events:
			InputMap.action_add_event(action, e)


## The main input of an action is now `event`. If another action had that
## same input, the two swap (no key ends up doing two things): returns that
## other action (&"" if none).
func bind(action: StringName, event: InputEvent) -> StringName:
	var e := _clean(event)
	var before := _main_event(action)
	var swapped := &""
	for other in _defaults:
		if other == action:
			continue
		var theirs := _main_event(other)
		if theirs and _same(theirs, e):
			keys[other] = before.duplicate() if before else _defaults[other]
			swapped = other
	keys[action] = e
	_tidy()
	commit()
	return swapped


## The name of an action on the SETTINGS screen.
func action_title(action: StringName) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[1]
	return String(action).to_upper()


## Every key back to the game's own.
func reset_keys() -> void:
	keys.clear()
	commit()


## Drops choices that are just the project's own key.
func _tidy() -> void:
	for action in keys.keys():
		if _same(keys[action], _defaults[action]):
			keys.erase(action)


## A plain copy of a key or button press (no modifiers, no position).
func _clean(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var k := InputEventKey.new()
		var src := event as InputEventKey
		k.physical_keycode = src.physical_keycode if src.physical_keycode != KEY_NONE else src.keycode
		return k
	var b := InputEventMouseButton.new()
	b.button_index = (event as InputEventMouseButton).button_index
	return b


func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return _code(a) == _code(b)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false


func _code(k: InputEventKey) -> Key:
	return k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode


## The name of an action's main key, as printed on it ("F", "SPACE",
## "LEFT CLICK"). Letters follow the player's keyboard layout.
func key_name(action: StringName) -> String:
	return event_name(_main_event(action))


func event_name(e: InputEvent) -> String:
	if e is InputEventKey:
		var code := _code(e)
		var shown := KEY_NONE
		if DisplayServer.get_name() != "headless":
			shown = DisplayServer.keyboard_get_keycode_from_physical(code)
		var text := OS.get_keycode_string(shown if shown != KEY_NONE else code)
		return text.to_upper() if text != "" else "?"
	if e is InputEventMouseButton:
		match (e as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "LEFT CLICK"
			MOUSE_BUTTON_RIGHT: return "RIGHT CLICK"
			MOUSE_BUTTON_MIDDLE: return "MIDDLE CLICK"
			MOUSE_BUTTON_XBUTTON1: return "MOUSE 4"
			MOUSE_BUTTON_XBUTTON2: return "MOUSE 5"
		return "MOUSE %d" % (e as InputEventMouseButton).button_index
	return "NONE"
