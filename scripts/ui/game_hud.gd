extends CanvasLayer
## Game HUD: round counter and points (top left), damage vignette and the
## death screen.
##
## - Rounds 1-5 are shown as blood-red tally marks, then as a number. The
##   counter blinks during the break between rounds and a big callout
##   announces each new round.
## - Points pop with a "+N" every time they go up.
## - The screen edges bleed as health drops; at low health they throb with the
##   beat ("every beat is your last").
## - Death: slow motion, then YOU DIED with the round reached and the points.
##   R (or Enter) restarts.

const INK := Color(0.02, 0.02, 0.04, 0.9)
const BLOOD := Color(0.74, 0.08, 0.06)
const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const DAMAGE_LAYER := 5

@export var director_path: NodePath = ^"../ZombieDirector"

var _director: ZombieDirector
var _player: Player
var _round_view: Control
var _round_label: Label
var _points_label: Label
var _points_pop: Label
var _callout: Label
var _damage_mat: ShaderMaterial
var _damage_rect: ColorRect
var _over: Control
var _over_shade: ColorRect
var _over_box: VBoxContainer
var _over_detail: Label
var _over_hint: Label
var _round := 0
var _blinking := false
var _round_flash := 0.0
var _hit_flash := 0.0
var _dead := false
var _can_restart := false
var _t := 0.0
var _pop_tween: Tween
var _callout_tween: Tween


func _ready() -> void:
	_build()
	_build_damage_layer()
	_director = get_node_or_null(director_path) as ZombieDirector
	if _director:
		_director.round_started.connect(_on_round_started)
		_director.round_cleared.connect(_on_round_cleared)
		_director.points_changed.connect(_on_points_changed)
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player:
		_player.damaged.connect(func(_a: float) -> void: _hit_flash = 1.0)
		_player.died.connect(_on_player_died)


func _process(delta: float) -> void:
	_t += delta
	_hit_flash = maxf(_hit_flash - delta * 2.5, 0.0)
	_round_flash = maxf(_round_flash - delta * 1.5, 0.0)
	# Round counter: blinks white during the break, flashes when a round starts.
	var c := BLOOD
	if _blinking:
		c = BLOOD.lerp(BONE, 0.5 + 0.5 * sin(_t * 6.0))
	c = c.lerp(Color.WHITE, _round_flash)
	_round_view.modulate = c
	_round_view.queue_redraw()

	var missing := 0.0
	if _player:
		missing = 1.0 - _player.health / _player.max_health
	var amount := pow(missing, 0.8) * 0.7 + _hit_flash * 0.35
	if _player and not _dead and missing > 0.6:
		amount += Beat.heartbeat() * 0.25
	if _dead:
		amount = 0.75
	_damage_mat.set_shader_parameter(&"intensity", clampf(amount, 0.0, 1.0))
	_damage_rect.visible = amount > 0.01


func _unhandled_input(event: InputEvent) -> void:
	if not _can_restart:
		return
	var restart := event.is_action_pressed(&"reload")
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER]:
		restart = true
	if restart:
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		Frenzy.reset()
		get_tree().reload_current_scene()


# --- Build ---------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var box := VBoxContainer.new()
	box.position = Vector2(28, 18)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)

	_round_view = Control.new()
	_round_view.custom_minimum_size = Vector2(170, 62)
	_round_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round_view.draw.connect(_draw_round)
	box.add_child(_round_view)
	_round_label = _label(60, Color.WHITE)
	_round_label.position = Vector2(0, -6)
	_round_view.add_child(_round_label)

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

	_callout = _label(80, BLOOD)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.set_anchors_preset(Control.PRESET_CENTER)
	_callout.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_callout.grow_vertical = Control.GROW_DIRECTION_BOTH
	_callout.offset_top = -150
	_callout.modulate.a = 0.0
	root.add_child(_callout)

	# Death screen.
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.visible = false
	root.add_child(_over)
	_over_shade = ColorRect.new()
	_over_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over_shade.color = Color(0.01, 0.0, 0.0, 0.0)
	_over_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(_over_shade)
	_over_box = VBoxContainer.new()
	_over_box.set_anchors_preset(Control.PRESET_CENTER)
	_over_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_over_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_over_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_over_box.add_theme_constant_override("separation", 10)
	_over_box.modulate.a = 0.0
	_over.add_child(_over_box)
	var title := _label(120, BLOOD)
	title.text = "YOU DIED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_over_box.add_child(title)
	_over_detail = _label(30, BONE)
	_over_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_over_box.add_child(_over_detail)
	_over_hint = _label(20, BONE_DIM)
	_over_hint.text = "R  restart"
	_over_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_over_box.add_child(_over_hint)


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


# --- Round counter -----------------------------------------------------------

## Rounds 1-5: tally marks (four strokes and a slash); later rounds: a number.
## Drawn white and tinted by the control's modulate.
func _draw_round() -> void:
	_round_label.visible = _round > 5
	if _round > 5 or _round <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in mini(_round, 4):
		var x := 8.0 + i * 20.0
		var lean := rng.randf_range(-3.0, 3.0)
		_stroke(Vector2(x + lean, 6), Vector2(x - lean, 56), 7.0, rng)
	if _round == 5:
		_stroke(Vector2(-2, 46), Vector2(82, 14), 7.0, rng)


## Pixel brush stroke on a 4 px grid: ink outline first, then the stroke,
## two cells thick with a slightly ragged width.
func _stroke(a: Vector2, b: Vector2, _width: float, rng: RandomNumberGenerator) -> void:
	var cell := 4.0
	var steps := maxi(int(a.distance_to(b) / cell), 1)
	var side := (b - a).orthogonal().normalized()
	var cells: Array[Vector2] = []
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		var wide := 1 if (i == 0 or i == steps) else (2 if rng.randf() < 0.8 else 1)
		for w in wide:
			cells.append(((p + side * cell * (w - 0.5)) / cell).floor() * cell)
	for c in cells:
		_round_view.draw_rect(Rect2(c - Vector2(cell, cell), Vector2(cell, cell) * 3.0), INK)
	for c in cells:
		_round_view.draw_rect(Rect2(c, Vector2(cell, cell)), Color.WHITE)


func _on_round_started(n: int) -> void:
	_round = n
	_round_label.text = str(n)
	_blinking = false
	_round_flash = 1.0
	_show_callout("ROUND %d" % n, BLOOD)


func _on_round_cleared(_n: int) -> void:
	_blinking = true


func _show_callout(text: String, color: Color) -> void:
	_callout.text = text
	_callout.label_settings.font_color = color
	_callout.reset_size()
	_callout.offset_left = -_callout.size.x / 2.0
	_callout.offset_right = _callout.size.x / 2.0
	_callout.pivot_offset = _callout.size / 2.0
	_callout.scale = Vector2.ONE * 1.5
	_callout.modulate.a = 0.0
	if _callout_tween:
		_callout_tween.kill()
	_callout_tween = create_tween()
	_callout_tween.set_parallel()
	_callout_tween.tween_property(_callout, "modulate:a", 1.0, 0.25)
	_callout_tween.tween_property(_callout, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.chain().tween_interval(1.4)
	_callout_tween.chain().tween_property(_callout, "modulate:a", 0.0, 0.6)


# --- Points --------------------------------------------------------------------

func _on_points_changed(total: int, delta: int) -> void:
	_points_label.text = _thousands(total)
	_points_pop.text = "+%d" % delta
	_points_pop.modulate.a = 1.0
	_points_pop.position.y = 0.0
	if _pop_tween:
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_interval(0.35)
	_pop_tween.tween_property(_points_pop, "modulate:a", 0.0, 0.4)
	_points_label.pivot_offset = Vector2(0, _points_label.size.y / 2.0)
	_points_label.scale = Vector2.ONE * 1.12
	create_tween().tween_property(_points_label, "scale", Vector2.ONE, 0.15)


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


# --- Death ---------------------------------------------------------------------

func _on_player_died() -> void:
	_dead = true
	var rounds := _director.round_number if _director else 0
	var pts := _director.points if _director else 0
	_over_detail.text = "Round %d   ·   %s points" % [maxi(rounds, 1), _thousands(pts)]
	_over.visible = true
	# Slow motion while the player falls, then the death screen.
	Engine.time_scale = 0.3
	var slow := create_tween().set_ignore_time_scale(true)
	slow.tween_interval(0.5)
	slow.tween_property(Engine, "time_scale", 1.0, 1.4)
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(0.9)
	t.tween_property(_over_shade, "color:a", 0.62, 0.8)
	t.parallel().tween_property(_over_box, "modulate:a", 1.0, 0.8)
	t.tween_callback(func() -> void: _can_restart = true)
