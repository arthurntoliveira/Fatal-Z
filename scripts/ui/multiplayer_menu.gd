extends MenuScreen
## MULTIPLAYER: host a game on this computer, or join one. Games open on the
## local network (or a virtual LAN like Radmin VPN) show up in the list by
## themselves; JOIN BY IP connects to an address typed by hand (the host's
## Radmin address, 26.x.x.x). See Net.

const MAX_IP := 15

var _rows: Array = []      # ["host"], ["ip"], ["game", ip], ["back"]
var _field: LineEdit
var _connecting := false


func _setup() -> void:
	set_header("MULTIPLAYER", "SURVIVE THE NIGHT TOGETHER",
		"W / S  select      ENTER  open      ESC  back")
	Net.leave()
	Net.browse()
	Net.games_changed.connect(_on_games_changed)
	Net.joined.connect(_on_joined)
	Net.session_ended.connect(_on_session_ended)
	_build_rows()
	_build_field()
	if Net.last_error != "":
		notify.call_deferred(Net.last_error, BLOOD)
		Net.last_error = ""
	_auto.call_deferred()


func _exit_tree() -> void:
	Net.stop_browsing()


## Command line testing: --mp-host / --mp-join=IP (once).
func _auto() -> void:
	if Net.arg("mp-host") != "" and not Net.has_meta(&"auto_done"):
		Net.set_meta(&"auto_done", true)
		_host()
	elif Net.arg("mp-join") != "" and not Net.has_meta(&"auto_done"):
		Net.set_meta(&"auto_done", true)
		_join(Net.arg("mp-join"))


func _build_rows() -> void:
	_rows = [["host"], ["ip"]]
	var ips := Net.games.keys()
	ips.sort()
	for ip in ips:
		_rows.append(["game", ip])
	_rows.append(["back"])


func _on_games_changed() -> void:
	var selected: Array = _rows[row] if row < _rows.size() else []
	_build_rows()
	_rebuild_rows()
	var again := _rows.find(selected)
	row = again if again >= 0 else clampi(row, 0, _rows.size() - 1)
	_refresh()


func _row_count() -> int:
	return _rows.size()


func _row_label(i: int) -> String:
	match String(_rows[i][0]):
		"host":
			return "HOST A GAME"
		"ip":
			return "JOIN BY IP"
		"game":
			return "JOIN  %s" % String(Net.games[_rows[i][1]].name)
	return "BACK"


func _row_value(i: int) -> String:
	match String(_rows[i][0]):
		"ip":
			var ip := String(Save.data.get("last_ip", ""))
			return ip if ip != "" else "TYPE"
		"game":
			var g: Dictionary = Net.games[_rows[i][1]]
			if bool(g.playing):
				return "PLAYING"
			return "%d / %d" % [int(g.players), int(g.max)]
	return ""


func _row_changeable(_i: int) -> bool:
	return false


func _row_value_color(i: int) -> Color:
	if String(_rows[i][0]) == "game":
		var g: Dictionary = Net.games[_rows[i][1]]
		return LOCKED if bool(g.playing) or int(g.players) >= int(g.max) else GOLD
	return BONE_DIM


func _on_accept(i: int) -> void:
	if _connecting:
		return
	match String(_rows[i][0]):
		"host":
			_host()
		"ip":
			_open_field()
		"game":
			var g: Dictionary = Net.games[_rows[i][1]]
			if bool(g.playing):
				notify("THAT GAME HAS ALREADY STARTED", BLOOD)
			elif int(g.players) >= int(g.max):
				notify("THAT GAME IS FULL", BLOOD)
			else:
				_join(String(g.ip))
		"back":
			_on_back()


func _on_back() -> void:
	if _connecting:
		_connecting = false
		Net.leave()
		Net.browse()
		notify("CANCELED", BONE_DIM)
		return
	leave_to(Game.MENU_SCENE)


func _host() -> void:
	var err := Net.host()
	if err != "":
		notify(err, BLOOD)
		return
	leave_to(Game.LOBBY_SCENE)


func _join(ip: String) -> void:
	var err := Net.join(ip)
	if err != "":
		notify(err, BLOOD)
		Net.browse()
		return
	_connecting = true
	notify("CONNECTING TO %s..." % ip, BONE)
	_refresh()


func _on_joined() -> void:
	_connecting = false
	leave_to(Game.LOBBY_SCENE)


func _on_session_ended(reason: String) -> void:
	_connecting = false
	Net.last_error = ""
	notify(reason, BLOOD)
	Net.browse()
	_refresh()


# --- Typing an address -----------------------------------------------------------------

func _build_field() -> void:
	_field = LineEdit.new()
	_field.max_length = MAX_IP
	_field.placeholder_text = "26.123.45.67"
	_field.position = Vector2(66, 560)
	_field.custom_minimum_size = Vector2(520, 64)
	_field.add_theme_font_size_override("font_size", 40)
	_field.add_theme_color_override("font_color", BONE)
	_field.add_theme_color_override("font_placeholder_color", Color(BONE_DIM, 0.5))
	_field.add_theme_color_override("caret_color", BLOOD)
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = BLOOD
	box.set_border_width_all(4)
	box.set_content_margin_all(10)
	box.anti_aliasing = false
	_field.add_theme_stylebox_override("normal", box)
	_field.add_theme_stylebox_override("focus", box)
	_field.text_submitted.connect(_on_ip_submitted)
	_field.gui_input.connect(_on_field_input)
	_field.visible = false
	add_child(_field)


func _open_field() -> void:
	_field.text = String(Save.data.get("last_ip", ""))
	_field.visible = true
	_field.grab_focus()
	_field.caret_column = _field.text.length()
	set_header("MULTIPLAYER", "SURVIVE THE NIGHT TOGETHER", "TYPE THE HOST ADDRESS      ENTER  join      ESC  cancel")


func _close_field() -> void:
	_field.visible = false
	_field.release_focus()
	set_header("MULTIPLAYER", "SURVIVE THE NIGHT TOGETHER", "W / S  select      ENTER  open      ESC  back")


func _on_field_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_close_field()
		get_viewport().set_input_as_handled()


func _on_ip_submitted(text: String) -> void:
	var ip := text.strip_edges()
	if not ip.is_valid_ip_address():
		notify("NOT A VALID IP ADDRESS", BLOOD)
		return
	Save.data.last_ip = ip
	Save.save()
	_close_field()
	_join(ip)


func _unhandled_input(event: InputEvent) -> void:
	if _field and _field.visible:
		return
	super._unhandled_input(event)


# --- Details ------------------------------------------------------------------------------

func _refresh_detail() -> void:
	if row >= _rows.size():
		return
	match String(_rows[row][0]):
		"host":
			detail_title.text = "HOST A GAME"
			var ips := Net.local_ips()
			var lines := ""
			for ip in ips:
				lines += "\n  %s%s" % [ip, "   (RADMIN)" if ip.begins_with("26.") else ""]
			detail_text.text = "Open a game on this computer for up to %d players. Your friends find it in their list, or join by typing one of your addresses:\n%s\n\nPlaying over the internet? Everyone joins the same network in Radmin VPN first." % [
				Net.MAX_PLAYERS, lines if lines != "" else "\n  (no network found)"]
		"ip":
			detail_title.text = "JOIN BY IP"
			detail_text.text = "Type the address of the host.\n\nOver Radmin VPN it is the address Radmin shows next to the host's name (26.x.x.x).\n\nThe host's game must be open in the lobby."
		"game":
			var g: Dictionary = Net.games[_rows[row][1]]
			detail_title.text = String(g.name)
			detail_text.text = "MAP  %s\nPLAYERS  %d / %d\nADDRESS  %s\n\n%s" % [String(g.map), int(g.players), int(g.max), String(g.ip),
				"Already playing: wait for the next game." if bool(g.playing) else "In the lobby. ENTER to join."]
		"back":
			detail_title.text = "MULTIPLAYER"
			var found := Net.games.size()
			detail_text.text = ("%d GAME%s FOUND ON THE NETWORK" % [found, "" if found == 1 else "S"]) if found > 0 \
				else "Looking for games on the network...\n\nNo game found yet. Is the host in the lobby, and on the same network (or Radmin network)?"
