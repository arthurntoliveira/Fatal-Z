extends MenuScreen
## Stage selection: every stage (StageCatalog), its picture (a building of the
## city), song, BPM, length, description, best result per difficulty and lock
## state. The selected stage's song plays as a preview. Enter opens the
## loadout for that stage.

const Props := preload("res://scripts/maps/city_props.gd")

var _stages: Array[StageData] = []


func _setup() -> void:
	_stages = StageCatalog.all()
	set_header("STAGES", "WHERE DOES THE SHOW GO TONIGHT", "W / S  select      ENTER  prepare      ESC  back")
	row = maxi(_stages.find(Game.stage), 0)


func _row_count() -> int:
	return _stages.size()


func _row_label(i: int) -> String:
	return "%02d  %s" % [i + 1, _stages[i].title]


func _row_value(i: int) -> String:
	var s := _stages[i]
	if not Unlocks.stage_unlocked(s):
		return "LOCKED"
	return "CLEARED" if Unlocks.stage_completed(s.id) else ""


func _row_changeable(_i: int) -> bool:
	return false


func _row_value_color(i: int) -> Color:
	return LOCKED if not Unlocks.stage_unlocked(_stages[i]) else GOLD


func select(i: int) -> void:
	super.select(i)
	# The song follows the highlighted stage.
	if _stages.size() > 0 and Unlocks.stage_unlocked(_stages[row]):
		Game.stage = _stages[row]
		_play_music()


func _on_accept(i: int) -> void:
	var s := _stages[i]
	if not Unlocks.stage_unlocked(s):
		var need := StageCatalog.get_stage(s.unlock_after)
		notify("CLEAR %s FIRST" % (need.title if need else "THE PREVIOUS STAGE"), BLOOD)
		return
	Game.stage = s
	leave_to(Game.LOADOUT_SCENE)


func _on_back() -> void:
	leave_to(Game.MENU_SCENE)


func _refresh_detail() -> void:
	var s := _stages[row]
	var song := s.song()
	var d: Array = Props.PROPS.get(s.preview_prop, [])
	if not d.is_empty():
		show_icon(load(Props.sheet_path(d[0])), d[1], Vector2(396, 90))
		detail_icon.modulate = Color.WHITE if Unlocks.stage_unlocked(s) else Color(0.25, 0.25, 0.28)
	detail_title.text = s.title
	var text := "%s\n%s\n\nSONG  %s  -  %s\n%d BPM   ·   ABOUT %s   ·   BOSS  %s" % [
		s.subtitle.to_upper(), s.description, String(song.title).to_upper(), song.artist,
		roundi(float(song.bpm)), clock(_estimate(s, song)), s.boss_name]
	if not Unlocks.stage_unlocked(s):
		var need := StageCatalog.get_stage(s.unlock_after)
		text += "\n\nLOCKED: clear %s to open it." % (need.title if need else "the previous stage")
	else:
		var bests := ""
		for i in Difficulty.count():
			var b := Game.best_for(s.id, i)
			if not b.is_empty():
				bests += "\n%s  %s  %d%s" % [Difficulty.get_level(i).name, b.rank, int(b.score),
					"" if b.get("completed", false) else "  (failed)"]
		text += "\n\nBEST" + (bests if bests != "" else "\nNot played yet.")
	detail_text.text = text


## Rough length of a run: the song up to the boss plus about a minute of fight.
func _estimate(s: StageData, song: Dictionary) -> float:
	var sections: Array = song.sections
	if sections.is_empty():
		return float(song.length)
	var idx := s.boss_section if s.boss_section >= 0 else sections.size() - 1
	return float(sections[clampi(idx, 0, sections.size() - 1)].start) + 60.0
