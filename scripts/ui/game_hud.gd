extends CanvasLayer
## Run HUD.
##
## - Top left: the stage, the song (artist, difficulty, current section), the
##   stage bar (progress along the song up to the boss, then the boss) and
##   the score, which pops with "+N".
## - Center: the title card, section / director notices and the end banner.
## - Health: a pixel heart that beats with the music and a bar (longer with
##   THICK SKIN) with a white trail showing the damage just taken.
## - Edge markers for nearby zombies off screen, colored by kind.
## - The boss health bar during the boss fight.
## - The screen edges bleed as health drops; at low health they throb with the
##   beat ("every beat is your last").
## - When the run ends (boss down or death) a banner shows, then the results
##   screen opens.

const INK := Color(0.02, 0.02, 0.04, 0.9)
const BLOOD := Color(0.74, 0.08, 0.06)
const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const RUST := Color(0.86, 0.47, 0.18)
const DAMAGE_LAYER := 5
const CALLOUTS := {"chorus": "CHORUS", "drop": "DROP", "breakdown": "BREAKDOWN"}
## Seconds (real time) between the end of the run and the results screen.
const RESULTS_DELAY := 3.2

@export var director_path: NodePath = ^"../StageDirector"
@export var bar_width: float = 280.0

var _director: StageDirector
var _player: Player
var _stage_label: Label
var _artist: Label
var _bar: Control
var _points_label: Label
var _points_pop: Label
var _callout: Label
var _callout_sub: Label
var _notice: Label
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: Control
var _boss: Zombie
var _damage_mat: ShaderMaterial
var _damage_rect: ColorRect
var _shade: ColorRect
var _health_bar: Control
var _edge: Control
var _trail := 1.0
const HEART := [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]
const EDGE_COLORS := {"walker": Color(0.75, 0.72, 0.66), "leaper": Color(1.0, 0.74, 0.32),
	"spitter": Color(0.7, 0.85, 0.25), "tank": Color(0.92, 0.25, 0.15), "boss": Color(0.92, 0.12, 0.1)}
var _hit_flash := 0.0
var _over := false
var _pop_tween: Tween
var _callout_tween: Tween
var _notice_tween: Tween


func _ready() -> void:
	_build()
	_build_damage_layer()
	# Keeps working while the game is paused (the pause menu lives here).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_director = get_node_or_null(director_path) as StageDirector
	var stage := Game.stage
	var song := stage.song()
	_stage_label.text = stage.title
	_artist.text = "%s  -  %s   ·   %s" % [String(song.title).to_upper(), song.artist, Game.difficulty_data().name]
	_boss_name.text = stage.boss_name
	if _director:
		_director.section_started.connect(_on_section_started)
		_director.points_changed.connect(_on_points_changed)
		_director.boss_spawned.connect(_on_boss_spawned)
		_director.notice.connect(_show_notice)
		_director.run_finished.connect(_on_run_finished)
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player:
		_player.damaged.connect(func(_a: float) -> void: _hit_flash = 1.0)
	_show_callout(stage.title, BONE, stage.subtitle.to_upper())


func _process(delta: float) -> void:
	_hit_flash = maxf(_hit_flash - delta * 2.5, 0.0)
	_bar.queue_redraw()
	_health_bar.queue_redraw()
	_edge.queue_redraw()
	if _player:
		_trail = move_toward(_trail, _player.health / _player.max_health, delta * 0.35) if _trail > _player.health / _player.max_health else _player.health / _player.max_health
	_boss_box.visible = is_instance_valid(_boss) and _boss.state != Zombie.State.DEAD and not _over
	if _boss_box.visible:
		_boss_bar.queue_redraw()
	var missing := 0.0
	if _player:
		missing = 1.0 - _player.health / _player.max_health
	var amount := pow(missing, 0.8) * 0.7 + _hit_flash * 0.35
	if _player and not _player.is_dead() and missing > 0.6:
		amount += Beat.heartbeat() * 0.25
	if _player and _player.is_dead():
		amount = 0.75
	_damage_mat.set_shader_parameter(&"intensity", clampf(amount, 0.0, 1.0))
	_damage_rect.visible = amount > 0.01


# --- Build ---------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var box := VBoxContainer.new()
	box.position = Vector2(28, 16)
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_stage_label = _label(30, BONE)
	box.add_child(_stage_label)
	_artist = _label(20, BONE_DIM)
	box.add_child(_artist)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(bar_width, 24)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	box.add_child(_bar)
	_health_bar = Control.new()
	_health_bar.custom_minimum_size = Vector2(bar_width, 24)
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.draw.connect(_draw_health)
	box.add_child(_health_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	_points_label = _label(40, BONE)
	_points_label.text = "0"
	row.add_child(_points_label)
	_points_pop = _label(30, Color(1.0, 0.8, 0.4))
	_points_pop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_points_pop.modulate.a = 0.0
	row.add_child(_points_pop)

	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_boss_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_boss_box.offset_bottom = -34
	_boss_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	root.add_child(_boss_box)
	_boss_name = _label(40, BLOOD)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name)
	_boss_bar = Control.new()
	_boss_bar.custom_minimum_size = Vector2(520, 16)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.draw.connect(_draw_boss_bar)
	_boss_box.add_child(_boss_bar)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 150
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_callout = _label(80, BLOOD)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.modulate.a = 0.0
	center.add_child(_callout)
	_callout_sub = _label(30, BONE_DIM)
	_callout_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_sub.modulate.a = 0.0
	center.add_child(_callout_sub)
	# Notices and hints sit low on the screen, away from the action in the middle.
	_notice = _label(30, BONE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.offset_bottom = -112
	_notice.modulate.a = 0.0
	root.add_child(_notice)

	_edge = Control.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.draw.connect(_draw_edge)
	root.add_child(_edge)

	_shade = ColorRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.01, 0.0, 0.0, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)
	root.move_child(_shade, 0)


func _build_damage_layer() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DamageVignette"
	layer.layer = DAMAGE_LAYER
	add_child(layer)
	_damage_rect = ColorRect.new()
	_damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = preload("res://assets/shaders/beat_pulse.gdshader")
	_damage_mat.set_shader_parameter(&"tint", Color(0.42, 0.0, 0.01))
	_damage_mat.set_shader_parameter(&"inner", 0.42)
	_damage_rect.material = _damage_mat
	_damage_rect.visible = false
	layer.add_child(_damage_rect)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.outline_color = INK
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# --- Stage bar -------------------------------------------------------------------

## Pixel bar: the song sections up to the boss as ticks (mini-boss sections in
## rust), the part already played in bone, a red skull block at the end for
## the boss, and a playhead that beats with the music.
func _draw_bar() -> void:
	if _director == null:
		return
	var w := bar_width - 20.0
	var y := 10.0
	var h := 6.0
	var boss_t := maxf(_director.boss_time(), 1.0)
	_bar.draw_rect(Rect2(-2, y - 2, w + 4, h + 4), INK)
	_bar.draw_rect(Rect2(0, y, w, h), Color(BONE_DIM, 0.22))
	var k := clampf(_director.progress() / 0.85, 0.0, 1.0)
	_bar.draw_rect(Rect2(0, y, roundf(w * k / 2.0) * 2.0, h), Color(BONE, 0.85))
	for s in _director.song.sections:
		var x := roundf(w * float(s.start) / boss_t / 2.0) * 2.0
		if x <= 0.0 or x >= w:
			continue
		var mini: bool = _director.stage.encounter(String(s.name)).get("mini_boss", false)
		_bar.draw_rect(Rect2(x - 1, y - (3 if mini else 0), 2, h + (6 if mini else 0)), RUST if mini else INK)
	# Boss block.
	var boss_on := _director.phase == StageDirector.Phase.BOSS or _director.phase == StageDirector.Phase.OVER
	_bar.draw_rect(Rect2(w + 4, y - 4, 14, h + 8), INK)
	_bar.draw_rect(Rect2(w + 6, y - 2, 10, h + 4), BLOOD.lerp(Color.WHITE, Beat.heartbeat() * 0.4) if boss_on else Color(BLOOD, 0.5))
	if not _over:
		var pulse := Beat.heartbeat()
		var s := 6.0 + roundf(pulse * 2.0) * 2.0
		var head := Vector2(roundf(w * k / 2.0) * 2.0, y + h / 2.0)
		_bar.draw_rect(Rect2(head - Vector2(s, s) / 2.0 - Vector2(2, 2), Vector2(s + 4, s + 4)), INK)
		_bar.draw_rect(Rect2(head - Vector2(s, s) / 2.0, Vector2(s, s)), BONE.lerp(Color.WHITE, pulse * 0.5))


## Pixel heart + health bar. The heart beats with the music, faster and redder
## when health is low.
func _draw_health() -> void:
	if _player == null:
		return
	var k := clampf(_player.health / _player.max_health, 0.0, 1.0)
	var low := k < 0.35
	var hb := Beat.heartbeat()
	var cell := 2.0 + (2.0 if hb > 0.5 and (low or hb > 0.85) else 0.0)
	var heart_c := BLOOD.lerp(Color(1.0, 0.35, 0.3), hb * (1.0 if low else 0.4))
	var origin := Vector2(10, 12) - Vector2(3.5, 3.0) * cell
	for y in HEART.size():
		for x in 7:
			if HEART[y][x] == "X":
				_health_bar.draw_rect(Rect2(origin + Vector2(x, y) * cell - Vector2(2, 2), Vector2(cell + 4, cell + 4)), INK)
	for y in HEART.size():
		for x in 7:
			if HEART[y][x] == "X":
				_health_bar.draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell)), heart_c)
	var x0 := 28.0
	var w := roundf((bar_width - 40.0) * clampf(_player.max_health / 100.0, 0.6, 1.4) / 2.0) * 2.0
	var y := 8.0
	var h := 8.0
	_health_bar.draw_rect(Rect2(x0 - 2, y - 2, w + 4, h + 4), INK)
	_health_bar.draw_rect(Rect2(x0, y, w, h), Color(0.22, 0.03, 0.03))
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * _trail / 2.0) * 2.0, h), Color(0.95, 0.9, 0.85, 0.8))
	var fill := BLOOD.lerp(Color(1.0, 0.3, 0.25), hb * 0.6) if low else Color(0.78, 0.12, 0.1)
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * k / 2.0) * 2.0, h), fill)
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * k / 2.0) * 2.0, 2), Color(1.0, 0.45, 0.4, 0.6))
	for i in range(1, int(_player.max_health / 25.0)):
		_health_bar.draw_rect(Rect2(x0 + roundf(w * i * 25.0 / _player.max_health), y, 2, h), Color(INK, 0.7))


## Markers on the screen edge for zombies close by but off screen.
func _draw_edge() -> void:
	if _player == null or _over:
		return
	var view := get_viewport().get_visible_rect()
	var inner := view.grow(-26.0)
	var xf := get_viewport().get_canvas_transform()
	var center := inner.get_center()
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var zn := z as Zombie
		if zn.state == Zombie.State.EMERGE:
			continue
		var d := zn.global_position.distance_to(_player.global_position)
		if d > 760.0:
			continue
		var sp: Vector2 = xf * (zn.global_position + Vector2(0, -20))
		if view.has_point(sp):
			continue
		var dir := (sp - center).normalized()
		var t := INF
		if dir.x != 0.0:
			t = minf(t, ((inner.end.x if dir.x > 0.0 else inner.position.x) - center.x) / dir.x)
		if dir.y != 0.0:
			t = minf(t, ((inner.end.y if dir.y > 0.0 else inner.position.y) - center.y) / dir.y)
		var p := (center + dir * t).round()
		var big := zn.kind == "tank" or zn.kind == "boss" or zn.boss
		var s := (12.0 if big else 8.0) * (1.0 + 0.6 * (1.0 - d / 760.0))
		var side := dir.orthogonal()
		var col: Color = EDGE_COLORS.get(zn.kind, BONE)
		col.a = lerpf(0.9, 0.35, d / 760.0)
		var tri := PackedVector2Array([p + dir * s, p - dir * s * 0.5 + side * s * 0.7, p - dir * s * 0.5 - side * s * 0.7])
		var out := PackedVector2Array([p + dir * (s + 4.0), p - dir * (s * 0.5 + 3.0) + side * (s * 0.7 + 4.0), p - dir * (s * 0.5 + 3.0) - side * (s * 0.7 + 4.0)])
		_edge.draw_colored_polygon(out, Color(INK, col.a))
		_edge.draw_colored_polygon(tri, col)


func _draw_boss_bar() -> void:
	if not is_instance_valid(_boss):
		return
	var w := _boss_bar.size.x
	var k := clampf(_boss.health / _boss.max_health, 0.0, 1.0)
	_boss_bar.draw_rect(Rect2(-4, -4, w + 8, 20), INK)
	_boss_bar.draw_rect(Rect2(0, 0, w, 12), Color(0.25, 0.03, 0.03))
	_boss_bar.draw_rect(Rect2(0, 0, roundf(w * k / 2.0) * 2.0, 12), BLOOD.lerp(Color(1.0, 0.4, 0.3), Beat.heartbeat() * 0.4))
	for i in range(1, 10):
		_boss_bar.draw_rect(Rect2(roundf(w * i / 10.0), 0, 2, 12), Color(INK, 0.6))


# --- Events --------------------------------------------------------------------------

func _on_section_started(section: Dictionary, index: int) -> void:
	var song := Game.stage.song()
	_artist.text = "%s  -  %s   ·   %s   ·   %s" % [String(song.title).to_upper(), song.artist,
		Game.difficulty_data().name, String(section.name).to_upper()]
	var key := String(section.name)
	if index > 0 and CALLOUTS.has(key) and _director and _director.phase == StageDirector.Phase.STAGE:
		_show_callout(CALLOUTS[key], BLOOD)


func _on_boss_spawned(b: Zombie) -> void:
	_boss = b
	_show_callout(Game.stage.boss_name, BLOOD, "the last song of the night")


func _on_run_finished(completed: bool) -> void:
	_over = true
	_show_callout("STAGE CLEAR" if completed else "YOU DIED", BONE if completed else BLOOD, "")
	if not completed:
		Engine.time_scale = 0.3
		var slow := create_tween().set_ignore_time_scale(true)
		slow.tween_interval(0.5)
		slow.tween_property(Engine, "time_scale", 1.0, 1.4)
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(RESULTS_DELAY - 0.8)
	t.tween_property(_shade, "color:a", 1.0, 0.8)
	t.tween_callback(Game.go.bind(Game.RESULTS_SCENE))


func _show_callout(text: String, color: Color, sub := "") -> void:
	_callout.text = text
	_callout.label_settings.font_color = color
	_callout_sub.text = sub
	_callout.reset_size()
	_callout.pivot_offset = _callout.size / 2.0
	_callout.scale = Vector2.ONE * 1.4
	if _callout_tween:
		_callout_tween.kill()
	_callout_tween = create_tween().set_ignore_time_scale(true)
	_callout_tween.set_parallel()
	_callout_tween.tween_property(_callout, "modulate:a", 1.0, 0.2)
	_callout_tween.tween_property(_callout_sub, "modulate:a", 1.0, 0.3)
	_callout_tween.tween_property(_callout, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _over:
		return
	_callout_tween.chain().tween_interval(1.3)
	_callout_tween.chain().tween_property(_callout, "modulate:a", 0.0, 0.6)
	_callout_tween.parallel().tween_property(_callout_sub, "modulate:a", 0.0, 0.6)


func _show_notice(text: String, color: Color) -> void:
	_notice.text = text
	_notice.label_settings.font_color = color
	_notice.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.6)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.5)


func _on_points_changed(total: int, delta: int) -> void:
	_points_label.text = _thousands(total)
	if delta <= 0:
		return
	_points_pop.text = "+%d" % delta
	_points_pop.modulate.a = 1.0
	if _pop_tween:
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_interval(0.35)
	_pop_tween.tween_property(_points_pop, "modulate:a", 0.0, 0.4)
	_points_label.pivot_offset = Vector2(0, _points_label.size.y / 2.0)
	_points_label.scale = Vector2.ONE * 1.12
	create_tween().tween_property(_points_label, "scale", Vector2.ONE, 0.15)


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


# --- Pause ---------------------------------------------------------------------

const PAUSE_ITEMS := ["RESUME", "RESTART", "QUIT TO MENU"]
var _pause: Control
var _pause_labels: Array[Label] = []
var _pause_row := 0


func _build_pause() -> void:
	_pause = Control.new()
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.visible = false
	add_child(_pause)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.0, 0.02, 0.72)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	_pause.add_child(box)
	var title := _label(80, BLOOD)
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	for item in PAUSE_ITEMS:
		var l := _label(40, BONE_DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		_pause_labels.append(l)
	var hint := _label(20, BONE_DIM)
	hint.text = "W / S  select      ENTER  confirm      ESC  resume"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	var paused := get_tree().paused
	if event.is_action_pressed(&"ui_cancel"):
		_set_paused(not paused)
	elif paused and (event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up")):
		_pause_select(_pause_row - 1)
	elif paused and (event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down")):
		_pause_select(_pause_row + 1)
	elif paused and (event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact")):
		Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
		match PAUSE_ITEMS[_pause_row]:
			"RESUME":
				_set_paused(false)
			"RESTART":
				get_tree().paused = false
				Beat.stop_song()
				Game.retry()
			"QUIT TO MENU":
				get_tree().paused = false
				Beat.stop_song()
				Game.back_to_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func _set_paused(on: bool) -> void:
	if _pause == null:
		_build_pause()
	get_tree().paused = on
	Beat.pause_song(on)
	_pause.visible = on
	Sfx.play(&"ui_back" if not on else &"ui_select", 0.0, 1.0, 0.0)
	if on:
		_pause_select(0)


func _pause_select(i: int) -> void:
	_pause_row = posmod(i, PAUSE_ITEMS.size())
	for k in _pause_labels.size():
		var on := k == _pause_row
		_pause_labels[k].text = ("> %s <" % PAUSE_ITEMS[k]) if on else PAUSE_ITEMS[k]
		_pause_labels[k].label_settings.font_color = RUST if on else BONE_DIM
	Sfx.play(&"ui_move", 0.0, 1.0, 0.0)
