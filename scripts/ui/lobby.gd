extends MenuScreen
## Multiplayer lobby: the players in the session and whether they are ready,
## the MAP (the host picks it), READY and LEAVE. When everyone is ready the
## game starts after a short countdown (Net.START_DELAY, run by the host).
## Players who pick PLAY AGAIN after a game come back here already ready.
## Leaving the lobby leaves the session (the host closes it for everyone).

const ROWS := ["MAP", "READY", "LEAVE"]

var _counting := -1


func _setup() -> void:
	if not Net.in_session():
		Game.go.call_deferred(Game.MULTI_SCENE)
		return
	set_header("LOBBY", "HOSTED BY %s" % _host_name(), _status_text())
	row = 1
	Net.players_changed.connect(_on_players_changed)
	Net.settings_changed.connect(_refresh)
	_check_autostart.call_deferred()


func _process(delta: float) -> void:
	super._process(delta)
	# The countdown, one tick per second.
	var left := ceili(Net.start_in) if Net.start_in > 0.0 else -1
	if left != _counting:
		_counting = left
		if left > 0:
			Sfx.play(&"box_tick", 4.0, 0.7 if left > 1 else 1.0, 0.0)
		_on_players_changed()


func _host_name() -> String:
	return String(Net.players.get(1, {"name": "?"}).name) if not Net.players.is_empty() else "?"


func _on_players_changed() -> void:
	if not is_inside_tree() or not Net.in_session():
		return
	set_header("LOBBY", "HOSTED BY %s" % _host_name(), _status_text())
	_status.label_settings.font_color = GOLD if Net.start_in > 0.0 else BONE_DIM
	_status.label_settings.font_size = 30 if Net.start_in > 0.0 else 20
	_refresh()
	_check_autostart()


## What the lobby is waiting for, at the bottom of the screen.
func _status_text() -> String:
	if Net.start_in > 0.0:
		return "STARTING IN %d" % ceili(Net.start_in)
	var waiting: Array[String] = []
	for id in Net.ids():
		if not Net.is_ready(id):
			waiting.append(Net.player_name(id))
	if waiting.is_empty():
		return ""
	return "WAITING FOR %s" % ", ".join(waiting)


## Command line testing: --mp-autostart=N starts when N players are in.
func _check_autostart() -> void:
	var n := int(Net.arg("mp-autostart", "0"))
	if Net.is_host() and n > 0 and Net.players.size() >= n and not _leaving:
		_leaving = true
		fade(0.0, 1.0, 0.5)
		get_tree().create_timer(0.55).timeout.connect(func() -> void:
			if is_inside_tree() and Net.in_session():
				Net.start_game())


func _row_count() -> int:
	return ROWS.size()


func _row_label(i: int) -> String:
	return ROWS[i]


func _row_value(i: int) -> String:
	match ROWS[i]:
		"MAP":
			var m := MapCatalog.get_map(Net.map_id)
			return m.title if m else Net.map_id
		"READY":
			return "YES" if Net.is_ready(Net.local_id()) else "NO"
	return ""


func _row_changeable(i: int) -> bool:
	match ROWS[i]:
		"MAP":
			return Net.is_host()
		"READY":
			return true
	return false


func _row_value_color(i: int) -> Color:
	match ROWS[i]:
		"READY":
			return GOLD if Net.is_ready(Net.local_id()) else BONE
		"MAP":
			return BONE if Net.is_host() else BONE_DIM
	return BONE


func _on_change(i: int, step: int) -> void:
	match ROWS[i]:
		"MAP":
			var maps := MapCatalog.all()
			var at := 0
			for k in maps.size():
				if maps[k].id == Net.map_id:
					at = k
			var m: MapData = maps[posmod(at + step, maps.size())]
			Game.map = m
			Net.set_settings(m.id)
		"READY":
			Net.set_ready(not Net.is_ready(Net.local_id()))


func _on_accept(i: int) -> void:
	match ROWS[i]:
		"MAP", "READY":
			_change(i, 1)
		"LEAVE":
			_on_back()


func _on_back() -> void:
	Net.leave()
	leave_to(Game.MULTI_SCENE)


func _refresh_detail() -> void:
	var lines := ""
	var ids := Net.ids()
	for id in ids:
		var who := Net.player_name(id)
		if id == 1:
			who += "  (HOST)"
		if id == Net.local_id():
			who += "  (YOU)"
		lines += "\n%s%s" % [who, "   ·   READY" if Net.is_ready(id) else ""]
	for k in Net.MAX_PLAYERS - ids.size():
		lines += "\n-"
	detail_title.text = "PLAYERS  %d / %d" % [ids.size(), Net.MAX_PLAYERS]
	var text := lines.substr(1)
	if Net.is_host():
		var ips := Net.local_ips()
		if not ips.is_empty():
			text += "\n\nYOUR ADDRESS%s\n%s" % ["ES" if ips.size() > 1 else "", "\n".join(ips)]
	text += "\n\nThe game starts when everyone is ready."
	detail_text.text = text
