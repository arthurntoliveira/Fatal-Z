extends MenuScreen
## Main menu: PLAY (stage selection), ARSENAL (weapons and perks), CREDITS,
## QUIT. Shows the player, the Fragments and the lifetime stats.

const ITEMS := ["PLAY", "ARSENAL", "CREDITS", "QUIT"]


func _setup() -> void:
	set_header("FATAL BEAT", "EVERY BEAT IS YOUR LAST", "W / S  select      ENTER  open      ESC  quit")


func _row_count() -> int:
	return ITEMS.size()


func _row_label(i: int) -> String:
	return ITEMS[i]


func _on_accept(i: int) -> void:
	match ITEMS[i]:
		"PLAY":
			leave_to(Game.STAGES_SCENE)
		"ARSENAL":
			leave_to(Game.ARSENAL_SCENE)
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
		"PLAY":
			var cleared := 0
			for s in StageCatalog.all():
				if Unlocks.stage_completed(s.id):
					cleared += 1
			detail_title.text = "PLAY"
			detail_text.text = "Pick a stage, gear up and fight to the song.\n\nSTAGES CLEARED  %d / %d" % [
				cleared, StageCatalog.all().size()]
		"ARSENAL":
			detail_title.text = "ARSENAL"
			detail_text.text = "Unlock weapons and perks with %s, and set what you take into a run.\n\nWEAPONS  %d / %d\nPERKS  %d / %d" % [
				Currency.NAME, Save.data.unlocked_weapons.size(), Arsenal.WEAPONS.size(),
				Save.data.unlocked_perks.size(), Arsenal.PERKS.size()]
		"CREDITS":
			detail_title.text = "CREDITS"
			detail_text.text = "The people behind Fatal Beat."
		"QUIT":
			detail_title.text = String(Save.data.player_name).to_upper()
			detail_text.text = "RUNS  %d\nSTAGES CLEARED  %d\nZOMBIES KILLED  %d\nTIME PLAYED  %s\n%s EARNED  %d" % [
				int(life.runs), int(life.wins), int(life.kills), clock(float(life.play_time)),
				Currency.NAME, int(life.fragments_earned)]
