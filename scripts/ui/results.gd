extends MenuScreen
## Game over (Game.last_result): the round reached, the score and the stats
## of the game (kills, points earned, accuracy, barricades cleared, Mystery
## Box rolls, mini-bosses killed, time), and NEW RECORD when it beat the best
## game on that map at that difficulty. The record was already saved by
## Game.finish_game().
##
## Multiplayer: the host takes everyone back to the lobby (or leaves); the
## others wait for the host or leave. Records are for solo games.

const ITEMS := ["PLAY AGAIN", "SOLO", "MENU"]
const ITEMS_HOST := ["BACK TO THE LOBBY", "LEAVE"]
const ITEMS_GUEST := ["LEAVE"]

var _round: Label


func _setup() -> void:
	var r := Game.last_result
	if r.is_empty():
		Game.go.call_deferred(Game.MENU_SCENE)
		return
	set_header("GAME OVER", "%s   ·   %s%s" % [r.map, r.difficulty, "   ·   MULTIPLAYER" if Net.in_session() else ""],
		"W / S  select      ENTER  confirm" if not Net.in_session() or Net.is_host()
		else "WAITING FOR THE HOST      ENTER  leave")
	var rounds := int(r.round)
	var caption := label(30, BONE_DIM)
	caption.text = "YOU SURVIVED"
	caption.position = Vector2(66, 360)
	add_child(caption)
	_round = label(120, BLOOD)
	_round.text = str(rounds)
	_round.position = Vector2(60, 384)
	add_child(_round)
	var unit := label(40, BONE)
	unit.text = "ROUND" if rounds == 1 else "ROUNDS"
	unit.position = Vector2(90 + 36 * str(rounds).length(), 440)
	add_child(unit)
	if r.get("new_best", false):
		var best := label(30, GOLD)
		best.text = "NEW RECORD"
		best.position = Vector2(66, 520)
		add_child(best)
	# The number slams in.
	_round.pivot_offset = Vector2(30, 60)
	_round.scale = Vector2(1.8, 1.8)
	create_tween().tween_property(_round, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play(&"game_over", 0.0, 1.0, 0.0)


func _items() -> Array:
	if Net.in_session():
		return ITEMS_HOST if Net.is_host() else ITEMS_GUEST
	return ITEMS


func _row_count() -> int:
	return _items().size()


func _row_label(i: int) -> String:
	return _items()[i]


func _on_accept(i: int) -> void:
	if _leaving:
		return
	match _items()[i]:
		"BACK TO THE LOBBY":
			_leaving = true
			Net.back_to_lobby()
		"LEAVE":
			Net.leave()
			leave_to(Game.MULTI_SCENE)
		"PLAY AGAIN":
			_leaving = true
			fade(0.0, 1.0, 0.4)
			get_tree().create_timer(0.45).timeout.connect(Game.retry)
		"SOLO":
			leave_to(Game.SOLO_SCENE)
		"MENU":
			leave_to(Game.MENU_SCENE)


func _on_back() -> void:
	if Net.in_session():
		Net.leave()
		leave_to(Game.MULTI_SCENE)
		return
	leave_to(Game.MENU_SCENE)


func _refresh_detail() -> void:
	var r := Game.last_result
	if r.is_empty():
		return
	detail_title.text = "SCORE  %s" % thousands(int(r.score))
	var best := Game.best_for(String(r.map_id), Game.difficulty)
	var record := "RECORD HERE  ROUND %d  ·  %s" % [int(best.get("round", 0)), thousands(int(best.get("score", 0)))]
	if bool(r.get("multiplayer", false)):
		record = "MULTIPLAYER GAME: RECORDS ARE FOR SOLO"
	detail_text.text = "TIME  %s\nKILLS  %d\nPOINTS EARNED  %s\nACCURACY  %d%%\nBARRICADES CLEARED  %d\nMYSTERY BOX ROLLS  %d\nPATIENT ZERO KILLED  %d\n\n%s" % [
		clock(float(r.time)), int(r.kills), thousands(int(r.points_earned)), roundi(float(r.accuracy) * 100.0),
		int(r.get("barricades", 0)), int(r.boxes), int(r.bosses), record]
