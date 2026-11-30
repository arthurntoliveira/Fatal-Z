extends MenuScreen
## Solo game setup: pick the MAP (A / D), see its record (best round and
## score), then START. The game has one difficulty (see Difficulty).
## The map picture is a prop of the city.

const Props := preload("res://scripts/maps/city_props.gd")
const ROWS := ["MAP", "START", "BACK"]

var _maps: Array[MapData] = []


func _setup() -> void:
	_maps = MapCatalog.all()
	if Game.map == null or not (Game.map in _maps):
		Game.map = _maps[0]
	set_header("SOLO", "HOW LONG CAN YOU LAST?",
		"W / S  select      A / D  change      ENTER  start      ESC  back")
	row = ROWS.find("START")


func _row_count() -> int:
	return ROWS.size()


func _row_label(i: int) -> String:
	return ROWS[i]


func _row_value(i: int) -> String:
	match ROWS[i]:
		"MAP":
			return Game.map.title
	return ""


func _on_change(i: int, step: int) -> void:
	match ROWS[i]:
		"MAP":
			var at := _maps.find(Game.map)
			Game.map = _maps[posmod(at + step, _maps.size())]


func _on_accept(i: int) -> void:
	match ROWS[i]:
		"MAP":
			_change(i, 1)
		"START":
			_start()
		"BACK":
			_on_back()


func _on_back() -> void:
	leave_to(Game.MENU_SCENE)


func _start() -> void:
	if _leaving:
		return
	_leaving = true
	fade(0.0, 1.0, 0.5)
	get_tree().create_timer(0.55).timeout.connect(Game.start_game.bind(Game.map))


# --- Details --------------------------------------------------------------------------

func _refresh_detail() -> void:
	var m := Game.map
	var d: Array = Props.PROPS.get(m.preview_prop, [])
	if not d.is_empty():
		show_icon(load(Props.sheet_path(d[0])), d[1], Vector2(396, 90))
		detail_icon.modulate = Color.WHITE
	detail_title.text = m.title
	detail_text.text = "%s\n%s\n\nRECORD\n%s" % [m.subtitle.to_upper(), m.description, _record(m)]


## Best round and score on a map.
func _record(m: MapData) -> String:
	var b := Game.best_for(m.id)
	if b.is_empty():
		return "NONE YET"
	return "ROUND %d   ·   SCORE %s" % [int(b.round), thousands(int(b.score))]
