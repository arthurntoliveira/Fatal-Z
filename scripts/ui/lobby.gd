extends MenuScreen
## Multiplayer lobby: the players in the session, the MAP and the DIFFICULTY
## (the host picks them) and START (host). The others wait for the host.
## Leaving the lobby leaves the session (the host closes it for everyone).

var _rows: Array = []


func _setup() -> void:
	if not Net.in_session():
		Game.go.call_deferred(Game.MULTI_SCENE)
		return
	set_header("LOBBY", "HOSTED BY %s" % _host_name(),
		"W / S  select      A / D  change      ENTER  confirm      ESC  leave" if Net.is_host()
		else "WAITING FOR THE HOST TO START      ESC  leave")
	_rows = ["MAP", "DIFFICULTY", "START", "LEAVE"] if Net.is_host() else ["MAP", "DIFFICULTY", "LEAVE"]
	row = 2 if Net.is_host() else 0
	Net.players_changed.connect(_on_players_changed)
	Net.settings_changed.connect(_refresh)
	_check_autostart.call_deferred()


func _host_name() -> String:
	return String(Net.players.get(1, {"name": "?"}).name) if not Net.players.is_empty() else "?"


func _on_players_changed() -> void:
	set_header("LOBBY", "HOSTED BY %s" % _host_name(), _hint_text())
	_refresh()
	_check_autostart()


func _hint_text() -> String:
	return "W / S  select      A / D  change      ENTER  confirm      ESC  leave" if Net.is_host() \
		else "WAITING FOR THE HOST TO START      ESC  leave"


## Command line testing: --mp-autostart=N starts when N players are in.
func _check_autostart() -> void:
	var n := int(Net.arg("mp-autostart", "0"))
	if Net.is_host() and n > 0 and Net.players.size() >= n and not _leaving:
		_start()


func _row_count() -> int:
	return _rows.size()


func _row_label(i: int) -> String:
	return _rows[i]


func _row_value(i: int) -> String:
	match _rows[i]:
		"MAP":
			var m := MapCatalog.get_map(Net.map_id)
			return m.title if m else Net.map_id
		"DIFFICULTY":
			return String(Difficulty.get_level(Net.difficulty).name)
	return ""


func _row_changeable(i: int) -> bool:
	return Net.is_host() and _row_value(i) != ""


func _row_value_color(_i: int) -> Color:
	return BONE if Net.is_host() else BONE_DIM


func _on_change(i: int, step: int) -> void:
	match _rows[i]:
		"MAP":
			var maps := MapCatalog.all()
			var at := 0
			for k in maps.size():
				if maps[k].id == Net.map_id:
					at = k
			var m: MapData = maps[posmod(at + step, maps.size())]
			Game.map = m
			Net.set_settings(m.id, Net.difficulty)
		"DIFFICULTY":
			var d := posmod(Net.difficulty + step, Difficulty.count())
			Save.data.difficulty = d
			Save.save()
			Net.set_settings(Net.map_id, d)


func _on_accept(i: int) -> void:
	match _rows[i]:
		"MAP", "DIFFICULTY":
			_change(i, 1)
		"START":
			_start()
		"LEAVE":
			_on_back()


func _on_back() -> void:
	Net.leave()
	leave_to(Game.MULTI_SCENE)


func _start() -> void:
	if _leaving or not Net.is_host():
		return
	_leaving = true
	fade(0.0, 1.0, 0.5)
	get_tree().create_timer(0.55).timeout.connect(_start_now)


func _start_now() -> void:
	if is_inside_tree() and Net.in_session():
		Net.start_game()


func _refresh_detail() -> void:
	var lines := ""
	var ids := Net.ids()
	for id in ids:
		var tag := ""
		if id == 1:
			tag = "   HOST"
		if id == Net.local_id():
			tag += "   (YOU)"
		lines += "\n  %s%s" % [Net.player_name(id), tag]
	for k in Net.MAX_PLAYERS - ids.size():
		lines += "\n  -"
	detail_title.text = "PLAYERS  %d / %d" % [ids.size(), Net.MAX_PLAYERS]
	var text := lines.substr(1)
	if Net.is_host():
		var ips := Net.local_ips()
		if not ips.is_empty():
			text += "\n\nYOUR ADDRESS%s\n  %s" % ["ES" if ips.size() > 1 else "", "\n  ".join(ips)]
		text += "\n\nPoints are each player's own. A fallen player can be revived: hold F next to them."
	else:
		text += "\n\nWaiting for the host to start the game."
	detail_text.text = text
