extends MenuScreen
## Main menu: SOLO (the map, then the game), MULTIPLAYER (host or
## join a game on the local network, see Net), CREDITS, QUIT. The player name
## sits in the top right corner (MenuScreen header). SOLO and MULTIPLAYER show
## the best run of their mode; QUIT shows the lifetime stats.

const ITEMS := ["SOLO", "MULTIPLAYER", "CREDITS", "QUIT"]


func _setup() -> void:
	set_header("FATAL Z", "HOW LONG CAN YOU LAST?", "W / S  select      ENTER  open      ESC  quit")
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
			detail_text.text = "Pick a map, then hold out against the horde for as many rounds as you can.\n\nBuy weapons off the walls, try your luck at the Mystery Box and clear the barricades to open the city: every 10 rounds, PATIENT ZERO rises.\n\nBEST RUN\n%s" % run_text(Game.best_run(Game.SOLO))
		"MULTIPLAYER":
			detail_title.text = "MULTIPLAYER"
			detail_text.text = "Survive the night together: up to %d players on the same network (LAN, or Radmin VPN over the internet).\n\nHost a game or join one, then hold out side by side. Points are each player's own; hold F next to a fallen friend to revive them.\n\nBEST RUN\n%s" % [Net.MAX_PLAYERS, run_text(Game.best_run(Game.MULTIPLAYER))]
		"CREDITS":
			detail_title.text = "CREDITS"
			detail_text.text = "The people behind Fatal Z."
		"QUIT":
			detail_title.text = String(Save.data.player_name).to_upper()
			detail_text.text = "GAMES  %d\nBEST ROUND  %d\nROUNDS SURVIVED  %d\nZOMBIES KILLED  %d\nTIME PLAYED  %s" % [
				int(life.games), int(life.best_round), int(life.rounds), int(life.kills), clock(float(life.play_time))]
