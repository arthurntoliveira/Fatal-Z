extends MenuScreen
## Main menu: SOLO (the map, then the game), MULTIPLAYER (host or
## join a game on the local network, see Net), CONTROLS, SETTINGS, CREDITS, QUIT. The player name
## sits in the top right corner (MenuScreen header). SOLO and MULTIPLAYER show
## the best run of their mode; QUIT shows the lifetime stats.

const ITEMS := ["SOLO", "MULTIPLAYER", "CONTROLS", "SETTINGS", "CREDITS", "QUIT"]


func _setup() -> void:
	set_header("FATAL Z", "HOW LONG CAN YOU LAST?")
	show_logo()
	# Command line testing (see Net): straight to the multiplayer screen.
	if (Net.arg("mp-host") != "" or Net.arg("mp-join") != "") and not Net.has_meta(&"auto_done"):
		Game.go.call_deferred(Game.MULTI_SCENE)


func _row_count() -> int:
	return ITEMS.size()


func _row_label(i: int) -> String:
	return ITEMS[i]


func _row_value(i: int) -> String:
	return "LAN" if ITEMS[i] == "MULTIPLAYER" else ""


func _row_changeable(_i: int) -> bool:
	return false


func _row_value_color(_i: int) -> Color:
	return BONE_DIM


func _on_accept(i: int) -> void:
	match ITEMS[i]:
		"SOLO":
			leave_to(Game.SOLO_SCENE)
		"MULTIPLAYER":
			leave_to(Game.MULTI_SCENE)
		"CONTROLS":
			leave_to(Game.CONTROLS_SCENE)
		"SETTINGS":
			leave_to(Game.SETTINGS_SCENE)
		"CREDITS":
			leave_to(Game.CREDITS_SCENE)
		"QUIT":
			_quit()


func _on_back() -> void:
	_quit()


func _quit() -> void:
	Save.save()
	get_tree().quit()


func _refresh_detail() -> void:
	var life: Dictionary = Save.data.lifetime
	match ITEMS[row]:
		"SOLO":
			detail_title.text = "SOLO"
			detail_text.text = "Just you, a pistol and 500 points.\nOpen the city one barricade at a time.\nEvery 10 rounds, PATIENT ZERO rises.\n\nBEST RUN\n%s" % run_text(Game.best_run(Game.SOLO))
		"MULTIPLAYER":
			detail_title.text = "MULTIPLAYER"
			detail_text.text = "Up to %d survivors on one network (LAN or Radmin VPN).\nPoints are your own.\nHold %s over a fallen friend to get them up.\n\nBEST RUN\n%s" % [Net.MAX_PLAYERS, Settings.key_name(&"interact"), run_text(Game.best_run(Game.MULTIPLAYER))]
		"CONTROLS":
			detail_title.text = "CONTROLS"
			detail_text.text = "Every key of the game and of the menus.\nAlso in the pause menu, during a game."
		"SETTINGS":
			detail_title.text = "SETTINGS"
			detail_text.text = "Screen, sound, mouse and keys.\nAlso in the pause menu, during a game."
		"CREDITS":
			detail_title.text = "CREDITS"
			detail_text.text = "The people who kept the lights on."
		"QUIT":
			detail_title.text = String(Save.data.player_name).to_upper()
			detail_text.text = "GAMES  %d\nBEST ROUND  %d\nROUNDS SURVIVED  %d\nZOMBIES KILLED  %d\nTIME PLAYED  %s" % [
				int(life.games), int(life.best_round), int(life.rounds), int(life.kills), clock(float(life.play_time))]
