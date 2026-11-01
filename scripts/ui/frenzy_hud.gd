extends CanvasLayer
## Frenzy HUD (bottom left) and the heartbeat screen pulse.
##
## - Multiplier (×1 → ×16) and tier name in the Frenzy color, beating with the
##   music and popping when the tier changes.
## - Heart monitor trace: a pixel ECG line whose spike reaches the right end on
##   every beat ("every beat is your last"). Judged actions leave marks on it,
##   so the last few beats show how well you kept the rhythm.
## - Segmented meter: progress toward the next tier.
## - Screen edges flush with the Frenzy color on each heartbeat, stronger on
##   higher tiers (separate layer under the vignette, see beat_pulse.gdshader).
## - Tier up: callout in the middle of the screen + screen punch.

const INK := Color(0.02, 0.02, 0.04, 0.9)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const MISS_GREY := Color(0.5, 0.48, 0.46)
## Edge pulse strength per tier (0 = none on STEADY).
const EDGE_PULSE: Array[float] = [0.0, 0.14, 0.24, 0.36, 0.48]
const PULSE_LAYER := 4

## Size of the heart monitor, in screen px.
@export var trace_size: Vector2 = Vector2(232, 52)
## How many beats fit on the heart monitor.
@export var trace_beats: float = 3.0
@export var meter_segments: int = 12

var _mult: Label
var _tier_name: Label
var _trace: Control
var _meter: Control
var _callout: Label
var _pulse_rect: ColorRect
var _pulse_mat: ShaderMaterial
var _hits: Array = []          # [beat time, grade]
var _mult_pop := 1.0
var _mult_tween: Tween
var _callout_tween: Tween
var _shake := 0.0
var _edge_kick := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE


func _ready() -> void:
	_build()
	_build_pulse_layer()
	Beat.judged.connect(_on_judged)
	Beat.bar.connect(_on_bar)
	Frenzy.tier_changed.connect(_on_tier_changed)
	Frenzy.changed.connect(func(_t: int, _m: float) -> void: _meter.queue_redraw())
	_refresh_labels()


func _process(delta: float) -> void:
	var hb := Beat.heartbeat()
	var tint := Frenzy.color()
	_shake = maxf(_shake - delta * 4.0, 0.0)
	_edge_kick = maxf(_edge_kick - delta * 2.5, 0.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)

	# Multiplier beats with the music; FATAL flickers white-hot on each beat.
	var color := tint
	if Frenzy.tier == Frenzy.MAX_TIER:
		color = tint.lerp(Color(1.0, 0.95, 0.88), hb * 0.8)
	_mult.label_settings.font_color = color.lerp(_flash_color, _flash)
	_tier_name.label_settings.font_color = tint.lerp(BONE_DIM, 0.25)
	# Between rounds the meter is frozen: say so.
	_tier_name.text = "HELD" if Frenzy.hold and Frenzy.tier > 0 else Frenzy.tier_name()
	_mult.pivot_offset = Vector2(0.0, _mult.size.y * 0.7)
	_mult.scale = Vector2.ONE * _mult_pop * (1.0 + hb * lerpf(0.05, 0.12, Frenzy.level()))
	_mult.position.x = roundf(sin(Time.get_ticks_msec() * 0.08) * 5.0 * _shake)

	var strength: float = EDGE_PULSE[Frenzy.tier] * (0.35 + 0.65 * hb) + _edge_kick
	_pulse_mat.set_shader_parameter(&"intensity", clampf(strength, 0.0, 1.0))
	_pulse_mat.set_shader_parameter(&"tint", tint.darkened(0.25))
	_pulse_rect.visible = strength > 0.005

	var oldest := Beat.now() - trace_beats * Beat.seconds_per_beat()
	_hits = _hits.filter(func(h: Array) -> bool: return h[0] > oldest)
	_trace.queue_redraw()
	if Frenzy.tier == Frenzy.MAX_TIER:
		_meter.queue_redraw()


# --- Build ---------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 28
	box.offset_bottom = -22
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)

	# Multiplier and tier name share a row.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	_mult = _label(40)
	row.add_child(_mult)
	_tier_name = _label(30)
	_tier_name.size_flags_vertical = Control.SIZE_SHRINK_END
	_tier_name.custom_minimum_size.y = 40
	_tier_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	row.add_child(_tier_name)

	_trace = Control.new()
	_trace.custom_minimum_size = trace_size
	_trace.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trace.draw.connect(_draw_trace)
	box.add_child(_trace)

	_meter = Control.new()
	_meter.custom_minimum_size = Vector2(trace_size.x, 10)
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	box.add_child(_meter)

	_callout = _label(60)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_callout.offset_top = 110
	_callout.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_callout.modulate.a = 0.0
	root.add_child(_callout)


func _build_pulse_layer() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HeartbeatPulse"
	layer.layer = PULSE_LAYER
	add_child(layer)
	_pulse_rect = ColorRect.new()
	_pulse_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pulse_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulse_mat = ShaderMaterial.new()
	_pulse_mat.shader = preload("res://assets/shaders/beat_pulse.gdshader")
	_pulse_rect.material = _pulse_mat
	_pulse_rect.visible = false
	layer.add_child(_pulse_rect)


func _label(size: int) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = Frenzy.color()
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.outline_color = INK
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _refresh_labels() -> void:
	_mult.text = "×%d" % Frenzy.multiplier()
	_tier_name.text = Frenzy.tier_name()


# --- Heart monitor -------------------------------------------------------------

## ECG shape around a beat; x is the time from the beat in beats (-0.5..0.5).
func _ecg(x: float) -> float:
	var v := 0.12 * _bump(x, -0.16, 0.045)     # P wave
	v -= 0.16 * _bump(x, -0.035, 0.014)        # Q
	v += 1.0 * _bump(x, 0.0, 0.016)            # R spike (on the beat)
	v -= 0.34 * _bump(x, 0.04, 0.016)          # S
	v += 0.24 * _bump(x, 0.27, 0.06)           # T wave
	return v


func _bump(x: float, center: float, width: float) -> float:
	var k := (x - center) / width
	return exp(-k * k)


func _draw_trace() -> void:
	var w := trace_size.x
	var h := trace_size.y
	var mid := roundf(h * 0.8 / 2.0) * 2.0
	var tint := Frenzy.color()
	var amp := h * 0.62 * lerpf(0.8, 1.0, Frenzy.level())
	var spb := Beat.seconds_per_beat()
	var steps := int(w / 2.0)
	# Fixed time grid: the trace steps 2 px at a time (pixel art) and every
	# sample keeps its value while it scrolls, so the spike never flickers.
	var dt := trace_beats * spb / steps
	var now := Beat.now()
	var head := floorf(now / dt) * dt

	# Dotted baseline.
	for x in range(0, int(w), 8):
		_trace.draw_rect(Rect2(x, mid, 2, 2), Color(tint, 0.12))

	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in steps + 1:
		var t := head - (steps - i) * dt
		var beat_x := t / spb
		var rel := beat_x - roundf(beat_x)
		var y := roundf((mid - _ecg(rel) * amp) / 2.0) * 2.0
		pts.append(Vector2(i * 2.0, y))
		cols.append(Color(tint, lerpf(0.08, 1.0, pow(float(i) / steps, 1.6))))
	# Ink under-stroke for contrast over the map, then soft glow, then the line.
	_trace.draw_polyline_colors(pts, _alpha_scaled(cols, INK, 0.7), 6.0, false)
	_trace.draw_polyline_colors(pts, _alpha_scaled(cols, tint, 0.18), 10.0, false)
	_trace.draw_polyline_colors(pts, cols, 2.0, false)

	# Head: bright blip at "now", bigger on the beat.
	var hb := Beat.heartbeat()
	var head_pos := pts[pts.size() - 1]
	var s := 4.0 + roundf(hb * 2.0) * 2.0
	_trace.draw_rect(Rect2(head_pos - Vector2(s, s) / 2.0 - Vector2(2, 2), Vector2(s, s) + Vector2(4, 4)), INK)
	_trace.draw_rect(Rect2(head_pos - Vector2(s, s) / 2.0, Vector2(s, s)), tint.lerp(Color.WHITE, 0.4 + 0.4 * hb))

	# Judged actions on the trace.
	for hit in _hits:
		var x := roundf(w - (now - float(hit[0])) / (trace_beats * spb) * w)
		x = roundf(x / 2.0) * 2.0
		match int(hit[1]):
			Beat.Grade.PERFECT:
				_diamond(Vector2(x, 4), 4.0, tint.lerp(Color.WHITE, 0.45))
			Beat.Grade.GOOD:
				_diamond(Vector2(x, 4), 2.0, tint)
			Beat.Grade.MISS:
				var y := h - 4.0
				_trace.draw_rect(Rect2(x - 3, y - 3, 6, 6), INK)
				_trace.draw_rect(Rect2(x - 2, y - 1, 4, 2), MISS_GREY)


func _alpha_scaled(cols: PackedColorArray, color: Color, k: float) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(cols.size())
	for i in cols.size():
		out[i] = Color(color, cols[i].a * k)
	return out


func _diamond(c: Vector2, r: float, color: Color) -> void:
	var outer := PackedVector2Array([c + Vector2(0, -r - 2), c + Vector2(r + 2, 0), c + Vector2(0, r + 2), c + Vector2(-r - 2, 0)])
	var inner := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	_trace.draw_colored_polygon(outer, INK)
	_trace.draw_colored_polygon(inner, color)


# --- Meter ---------------------------------------------------------------------

func _draw_meter() -> void:
	var w := trace_size.x
	var gap := 2.0
	var n := meter_segments
	var seg := floorf((w - gap * (n - 1)) / n)
	var tint := Frenzy.color()
	var fill := Frenzy.meter * n
	var maxed := Frenzy.tier == Frenzy.MAX_TIER
	for i in n:
		var r := Rect2(i * (seg + gap), 2, seg, 6)
		_meter.draw_rect(r.grow(2.0), INK)
		_meter.draw_rect(r, Color(tint, 0.14))
		var k := clampf(fill - i, 0.0, 1.0)
		if k > 0.0:
			var c := tint
			if maxed:
				# Maxed out: segments shimmer white-hot along the bar.
				c = tint.lerp(Color(1.0, 0.95, 0.88), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012 - i * 0.7))
			_meter.draw_rect(Rect2(r.position, Vector2(roundf(seg * k / 2.0) * 2.0, r.size.y)), c)


# --- Events --------------------------------------------------------------------

func _on_judged(grade: Beat.Grade, _offset: float) -> void:
	if grade == Beat.Grade.NONE:
		return
	_hits.append([Beat.now(), grade])
	match grade:
		Beat.Grade.PERFECT:
			_edge_kick = maxf(_edge_kick, 0.08 + 0.04 * Frenzy.tier)
			_flash = 0.6
			_flash_color = Color(1.0, 0.95, 0.88)
		Beat.Grade.MISS:
			_flash = 0.5
			_flash_color = MISS_GREY


## Downbeat: on higher tiers the camera thumps with the bar.
func _on_bar(_index: int) -> void:
	if Frenzy.tier >= 2:
		get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.005 * Frenzy.tier)


func _on_tier_changed(tier: int, previous: int) -> void:
	_refresh_labels()
	_meter.queue_redraw()
	if _mult_tween:
		_mult_tween.kill()
	if tier > previous:
		_mult_pop = 1.7
		_mult_tween = create_tween()
		_mult_tween.tween_property(self, "_mult_pop", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_flash = 1.0
		_flash_color = Color.WHITE
		_edge_kick = 0.35
		_show_callout(tier)
		var tint := Frenzy.color()
		WeaponFX.screen_punch(0.2 + 0.07 * tier, Color(tint, 0.08))
		get_tree().call_group(&"player_camera", &"add_zoom_punch", 0.03)
		Sfx.play(&"frenzy_up", -2.0, 1.0 + 0.06 * tier, 0.0)
		get_tree().call_group(&"player_camera", &"add_trauma", 0.18)
	else:
		Sfx.play(&"frenzy_down", -4.0)
		# Dropped a tier: the multiplier shudders and goes grey for a moment.
		_mult_pop = 0.8
		_mult_tween = create_tween()
		_mult_tween.tween_property(self, "_mult_pop", 1.0, 0.25).set_ease(Tween.EASE_OUT)
		_shake = 1.0
		_flash = 1.0
		_flash_color = MISS_GREY


func _show_callout(tier: int) -> void:
	var tint := Frenzy.color(tier)
	var text := "FATAL BEAT" if tier == Frenzy.MAX_TIER else Frenzy.tier_name(tier)
	_callout.text = "×%d  %s" % [Frenzy.MULTIPLIERS[tier], text]
	_callout.label_settings.font_color = tint.lerp(Color.WHITE, 0.15)
	_callout.reset_size()
	_callout.offset_left = -_callout.size.x / 2.0
	_callout.offset_right = _callout.size.x / 2.0
	_callout.pivot_offset = _callout.size / 2.0
	_callout.scale = Vector2.ONE * 1.6
	_callout.modulate.a = 1.0
	if _callout_tween:
		_callout_tween.kill()
	_callout_tween = create_tween().set_parallel()
	_callout_tween.tween_property(_callout, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_property(_callout, "modulate:a", 0.0, 0.45).set_delay(0.85)
