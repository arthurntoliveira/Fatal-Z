extends MenuScreen
## Solo game setup: pick the MAP and the DIFFICULTY (A / D), see the records
## on that map at every difficulty (best round and score), then START.
## The map picture is a prop of the city.

const Props := preload("res://scripts/maps/city_props.gd")
const ROWS := ["MAP", "DIFFICULTY", "START", "BACK"]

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
		"DIFFICULTY":
			return Game.difficulty_data().name
	return ""


func _on_change(i: int, step: int) -> void:
	match ROWS[i]:
		"MAP":
			var at := _maps.find(Game.map)
			Game.map = _maps[posmod(at + step, _maps.size())]
		"DIFFICULTY":
			Game.difficulty = posmod(Game.difficulty + step, Difficulty.count())


func _on_accept(i: int) -> void:
	match ROWS[i]:
		"MAP", "DIFFICULTY":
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
	if ROWS[row] == "DIFFICULTY":
		_difficulty_detail()
	else:
		_map_detail()


func _map_detail() -> void:
	var m := Game.map
	var d: Array = Props.PROPS.get(m.preview_prop, [])
	if not d.is_empty():
		show_icon(load(Props.sheet_path(d[0])), d[1], Vector2(396, 90))
		detail_icon.modulate = Color.WHITE
	detail_title.text = m.title
	detail_text.text = "%s\n%s\n\nRECORDS%s" % [m.subtitle.to_upper(), m.description, _records(m)]


func _difficulty_detail() -> void:
	var d := Game.difficulty_data()
	detail_title.text = String(d.name)
	detail_text.text = "%s\n\nZOMBIE HEALTH  x%.2f\nDAMAGE TAKEN  x%.2f\nHORDE SIZE  x%.2f\nZOMBIE SPEED  x%.2f\nSCORE  x%.2f\n\nRECORDS ON %s%s" % [
		d.about, d.enemy_hp, d.enemy_damage, d.enemy_count, d.enemy_speed, d.score, Game.map.title, _records(Game.map)]


## Best round and score on a map at every difficulty (the selected one marked).
func _records(m: MapData) -> String:
	var out := ""
	for i in Difficulty.count():
		var b := Game.best_for(m.id, i)
		var mark := ">" if i == Game.difficulty else "  "
		var level := String(Difficulty.get_level(i).name)
		if b.is_empty():
			out += "\n%s %s   -" % [mark, level]
		else:
			out += "\n%s %s   ROUND %d   ·   SCORE %s" % [mark, level, int(b.round), thousands(int(b.score))]
	return out
