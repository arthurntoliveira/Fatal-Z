extends MenuScreen
## Main menu: SOLO (map and difficulty, then the game), MULTIPLAYER (not in
## the game yet), CREDITS, QUIT. The player name sits in the top right corner
## (MenuScreen header); QUIT shows the lifetime stats.

const ITEMS := ["SOLO", "MULTIPLAYER", "CREDITS", "QUIT"]


func _setup() -> void:
	set_header("FATAL BEAT", "EVERY BEAT IS YOUR LAST", "W / S  select      ENTER  open      ESC  quit")


func _row_count() -> int:
	return ITEMS.size()


func _row_label(i: int) -> String:
	return ITEMS[i]


func _row_value(i: int) -> String:
	return "SOON" if ITEMS[i] == "MULTIPLAYER" else ""


func _row_changeable(_i: int) -> bool:
	return false


func _row_value_color(_i: int) -> Color:
	return LOCKED


func _on_accept(i: int) -> void:
	match ITEMS[i]:
		"SOLO":
			leave_to(Game.SOLO_SCENE)
		"MULTIPLAYER":
			notify("MULTIPLAYER IS COMING SOON", RUST)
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
			detail_text.text = "Pick a map and a difficulty, then hold out against the horde for as many rounds as you can.\n\nBuy weapons off the walls, try your luck at the Mystery Box and clear the barricades to open the city: every 10 rounds, THE HEADLINER takes the stage.\n\nBEST ROUND  %d" % int(life.best_round)
		"MULTIPLAYER":
			detail_title.text = "MULTIPLAYER"
			detail_text.text = "Survive the night together.\n\nNot in the game yet: coming in a future update."
		"CREDITS":
			detail_title.text = "CREDITS"
			detail_text.text = "The people behind Fatal Beat."
		"QUIT":
			detail_title.text = String(Save.data.player_name).to_upper()
			detail_text.text = "GAMES  %d\nBEST ROUND  %d\nROUNDS SURVIVED  %d\nZOMBIES KILLED  %d\nTIME PLAYED  %s" % [
				int(life.games), int(life.best_round), int(life.rounds), int(life.kills), clock(float(life.play_time))]
