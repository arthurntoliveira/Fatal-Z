extends MenuScreen
## Results of the last run (Game.last_result): stage clear or death, rank,
## score, accuracy, rhythm, kills, damage, time, peak Frenzy, Fragments earned
## and new records. The Fragments were already paid by Game.finish_run(), once;
## leaving or retrying never pays again.

const ITEMS := ["PLAY AGAIN", "MENU", "ARSENAL"]
const RANK_COLORS := {"S": Color(1.0, 0.32, 0.3), "A": Color(0.95, 0.46, 0.16),
	"B": Color(1.0, 0.74, 0.32), "C": Color(0.91, 0.86, 0.74), "D": Color(0.55, 0.53, 0.5)}

var _rank: Label
var _fragments: Label


func _setup() -> void:
	var r := Game.last_result
	if r.is_empty():
		Game.go.call_deferred(Game.MENU_SCENE)
		return
	var won := bool(r.completed)
	set_header("STAGE CLEAR" if won else "YOU DIED", "%s   ·   %s" % [r.stage, r.difficulty],
		"W / S  select      ENTER  confirm")
	_title.label_settings.font_color = BONE if won else BLOOD
	_rank = label(120, RANK_COLORS.get(r.rank, BONE))
	_rank.text = String(r.rank)
	_rank.position = Vector2(66, 360)
	add_child(_rank)
	_fragments = label(40, GOLD)
	_fragments.text = "+%d  %s" % [int(r.fragments), Currency.NAME]
	_fragments.position = Vector2(180, 400)
	add_child(_fragments)
	var extra := label(20, GOLD)
	var notes := []
	if r.get("new_best", false):
		notes.append("NEW BEST")
	if r.get("first_clear", false):
		notes.append("FIRST CLEAR BONUS")
	extra.text = "   ·   ".join(notes)
	extra.position = Vector2(184, 450)
	add_child(extra)
	# The rank slams in.
	_rank.pivot_offset = Vector2(40, 60)
	_rank.scale = Vector2(1.8, 1.8)
	create_tween().tween_property(_rank, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play(&"frenzy_up" if won else &"frenzy_down", 0.0, 1.0, 0.0)


func _row_count() -> int:
	return ITEMS.size()


func _row_label(i: int) -> String:
	return ITEMS[i]


func _on_accept(i: int) -> void:
	if _leaving:
		return
	match ITEMS[i]:
		"PLAY AGAIN":
			_leaving = true
			Beat.stop_song(0.4)
			fade(0.0, 1.0, 0.4)
			get_tree().create_timer(0.45).timeout.connect(Game.retry)
		"MENU":
			leave_to(Game.MENU_SCENE)
		"ARSENAL":
			leave_to(Game.ARSENAL_SCENE)


func _on_back() -> void:
	leave_to(Game.MENU_SCENE)


func _refresh_detail() -> void:
	var r := Game.last_result
	if r.is_empty():
		return
	detail_title.text = "SCORE  %s" % _thousands(int(r.points))
	var tier := int(r.max_tier)
	detail_text.text = "TIME  %s\nKILLS  %d\nDAMAGE DEALT  %s\nACCURACY  %d%%\nON BEAT  %d%%   (PERFECT %d  GOOD %d  MISS %d)\nPEAK FRENZY  x%d %s\n\n%s  %d" % [
		clock(float(r.time)), int(r.kills), _thousands(int(r.damage_dealt)), roundi(float(r.accuracy) * 100.0),
		roundi(float(r.rhythm) * 100.0), int(r.perfect), int(r.good), int(r.miss),
		Frenzy.MULTIPLIERS[tier], Frenzy.tier_name(tier), Currency.NAME, Currency.balance()]


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
