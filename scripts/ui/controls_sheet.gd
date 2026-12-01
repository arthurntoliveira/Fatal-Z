class_name ControlsSheet
extends HBoxContainer
## The game's controls, with the keys drawn as keys: the game on the left,
## the menus on the right. The only place the controls are listed (the
## screens themselves show no key hints): the CONTROLS screen of the main
## menu and CONTROLS in the pause menu.

const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const BLOOD := Color(0.74, 0.08, 0.06)

const GAME := [
	["MOVE", ["W", "A", "S", "D"]],
	["AIM", ["MOUSE"]],
	["SHOOT", ["LEFT CLICK"]],
	["ZOOM IN", ["HOLD RIGHT CLICK"]],
	["SLIDE", ["SPACE"]],
	["RELOAD", ["R"]],
	["RIFLE BUTT", ["V"]],
	["SWITCH GUN", ["Q", "E", "WHEEL"]],
	["BUY / USE", ["F"]],
	["REVIVE", ["HOLD F"]],
	["PAUSE", ["ESC"]],
]
const MENUS := [
	["SELECT", ["W", "S"]],
	["CHANGE", ["A", "D"]],
	["CONFIRM", ["ENTER"]],
	["BACK", ["ESC"]],
]


func _init() -> void:
	add_theme_constant_override("separation", 90)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column("IN THE GAME", GAME))
	var right := _column("MENUS", MENUS)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	right.add_child(gap)
	var mouse := _label(20, BONE_DIM)
	mouse.text = "OR THE MOUSE: POINT AND CLICK.\nRIGHT CLICK GOES BACK."
	right.add_child(mouse)
	add_child(right)


func _column(title: String, rows: Array) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := _label(20, BLOOD.lightened(0.2))
	head.text = title
	col.add_child(head)
	for r in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var what := _label(20, BONE_DIM)
		what.text = r[0]
		what.custom_minimum_size.x = 150
		line.add_child(what)
		for k in r[1]:
			line.add_child(key_cap(k))
		col.add_child(line)
	return col


## A keyboard key: a dark cap with a worn rim, thicker at the bottom.
static func key_cap(text: String) -> PanelContainer:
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
	var l := _label(20, BONE)
	l.text = text
	cap.add_child(l)
	return cap


static func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 4
	ls.outline_color = Color(0.02, 0.02, 0.04, 0.9)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
