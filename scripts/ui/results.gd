extends MenuScreen
## Game over (Game.last_result): the round reached, the score and the stats
## of the game (kills, points earned, accuracy, barricades cleared, Mystery
## Box rolls, mini-bosses killed, time), the best run of the mode (solo or
## multiplayer) on that map, and NEW BEST RUN when this game beat it. The run
## was already saved by Game.finish_game().
##
## Multiplayer: the host takes everyone back to the lobby (or leaves); the
## others wait for the host or leave.

const ITEMS := ["PLAY AGAIN", "SOLO", "MENU"]
const ITEMS_HOST := ["BACK TO THE LOBBY", "LEAVE"]
const ITEMS_GUEST := ["LEAVE"]

## Most chalk marks drawn under the round (more than that: the number only).
const TALLY_MAX := 40

var _round: Label
var _tally: Control
var _marks := 0


func _setup() -> void:
	var r := Game.last_result
	if r.is_empty():
		Game.go.call_deferred(Game.MENU_SCENE)
		return
	set_header("GAME OVER", "%s%s" % [r.map, "   ·   MULTIPLAYER" if Net.in_session() else ""],
		"W / S  select      ENTER  confirm" if not Net.in_session() or Net.is_host()
		else "WAITING FOR THE HOST      ENTER  leave")
	var rounds := int(r.round)
	var caption := label(30, BONE_DIM)
	caption.text = "YOU SURVIVED"
	caption.position = Vector2(LEFT, 350)
	add_child(caption)
	_round = label(120, BLOOD)
	_round.text = str(rounds)
	_round.position = Vector2(LEFT - 6, 372)
	add_child(_round)
	var font := get_theme_default_font()
	var unit := label(40, BONE)
	unit.text = "ROUND" if rounds == 1 else "ROUNDS"
	unit.position = Vector2(LEFT + font.get_string_size(str(rounds), HORIZONTAL_ALIGNMENT_LEFT, -1, 120).x + 10, 428)
	add_child(unit)
	# The rounds in chalk, like the round counter in the game.
	_tally = Control.new()
	_tally.position = Vector2(LEFT, 508)
	_tally.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tally.draw.connect(_draw_tally)
	add_child(_tally)
	if r.get("new_best", false):
		var best := _stamp("NEW BEST RUN")
		best.position = Vector2(LEFT, 580 if rounds <= TALLY_MAX else 520)
		add_child(best)
		best.pivot_offset = Vector2(90, 20)
		best.scale = Vector2(2.0, 2.0)
		best.modulate.a = 0.0
		var t := create_tween()
		t.tween_interval(0.9 + minf(rounds, TALLY_MAX) * 0.05)
		t.tween_callback(Sfx.play.bind(&"ui_select", 2.0, 0.8, 0.0))
		t.parallel().tween_property(best, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(best, "modulate:a", 1.0, 0.1)
	# The number slams in, then the chalk marks are scratched one by one.
	_round.pivot_offset = Vector2(30, 60)
	_round.scale = Vector2(1.8, 1.8)
	create_tween().tween_property(_round, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play(&"game_over", 0.0, 1.0, 0.0)
	_scratch_tally(rounds if rounds <= TALLY_MAX else 0)


func _scratch_tally(n: int) -> void:
	await get_tree().create_timer(0.7).timeout
	for i in n:
		if not is_inside_tree():
			return
		_marks = i + 1
		_tally.queue_redraw()
		Sfx.play(&"ui_move", 0.0, 0.8 if (i + 1) % 5 == 0 else 1.0, 0.15)
		await get_tree().create_timer(0.05).timeout


## Chalk tally marks: four strokes and a slash across them, per five rounds.
func _draw_tally() -> void:
	var chalk := Color(BONE, 0.85)
	for i in _marks:
		var group := i / 5
		var k := i % 5
		var x := group * 64.0 + k * 10.0
		if k < 4:
			var lean := float(_hash(i) % 3) * 2.0 - 2.0
			_chalk_line(Vector2(x, 0), Vector2(x + lean, 36), chalk, i)
		else:
			_chalk_line(Vector2(x - 44, 30), Vector2(x - 2, 4), chalk, i)


func _chalk_line(a: Vector2, b: Vector2, c: Color, seed_value: int) -> void:
	var steps := int(a.distance_to(b) / 2.0)
	for s in steps + 1:
		if _hash(seed_value * 97 + s) % 7 == 0:
			continue
		var p := (a.lerp(b, float(s) / steps) / 2.0).round() * 2.0
		_tally.draw_rect(Rect2(p, Vector2(4, 2)), c)


## A red rubber stamp: boxed text.
func _stamp(text: String) -> Control:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = GOLD
	style.set_border_width_all(4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 2
	style.content_margin_bottom = 4
	style.anti_aliasing = false
	box.add_theme_stylebox_override("panel", style)
	var l := label(30, GOLD)
	l.text = text
	box.add_child(l)
	return box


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
	var mode := String(r.get("mode", Game.SOLO))
	var record := "BEST %s RUN\n%s" % [mode.to_upper(), run_text(Game.best_for(mode, String(r.map_id)))]
	detail_text.text = "TIME  %s\nKILLS  %d\nPOINTS EARNED  %s\nACCURACY  %d%%\nBARRICADES CLEARED  %d\nMYSTERY BOX ROLLS  %d\nPATIENT ZERO KILLED  %d\n\n%s" % [
		clock(float(r.time)), int(r.kills), thousands(int(r.points_earned)), roundi(float(r.accuracy) * 100.0),
		int(r.get("barricades", 0)), int(r.boxes), int(r.bosses), record]
