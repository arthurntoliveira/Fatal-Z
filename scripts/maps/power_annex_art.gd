@tool
extends Node2D
## Freestanding yard utility bay on the same two-world-pixel grid as the city.
## Separate pieces keep the slab behind characters and fences in front of them.
## With power (set_power_stage()) the engine shudders as it catches, then
## idles with a light shake and puffs of exhaust; the status lamp is red when
## broken, blinks amber once repaired (throw the breaker) and is green online.

enum Piece { SLAB, BACKBOARD, ENGINE, SIDE_FENCE, FRONT_FENCE, CABLES }
@export var piece: Piece = Piece.SLAB:
	set(value):
		piece = value
		queue_redraw()

const INK := Color("282a29")
const SHADOW := Color("181c22", 0.5)
const STEEL := Color("646c69")
const EDGE := Color("92968a")
const RUST := Color("805840")
const RUST_LIGHT := Color("a57852")
const PAINT := Color("646e53")
const PAINT_LIGHT := Color("8a9170")
const PAINT_DARK := Color("434c3f")
const BONE := Color("c3b999")
const YELLOW := Color("b39a55")

const LAMP_COLORS := [Color("ad3525"), Color("ebbe4f"), Color("8cdd7d")]
## 3x5 stencil letters for the plate.
const STENCIL := {
	"2": ["XXX", "..X", "XXX", "X..", "XXX"],
	"0": ["XXX", "X.X", "X.X", "X.X", "XXX"],
	"V": ["X.X", "X.X", "X.X", "X.X", ".X."],
}

var _online := false
var _stage := CityPower.Stage.BROKEN
var _t := 0.0
## Seconds since the engine started (it shakes hard for the first moment).
var _running := INF
var _shake := Vector2.ZERO
## Seconds left of a knock from the wrench while the parts go in (jolt()).
var _jolt := 0.0


func _ready() -> void:
	if Engine.is_editor_hint() or piece != Piece.ENGINE:
		return
	# Real puffs instead of bare particle squares.
	var smoke := get_node_or_null(^"ExhaustPoint/Smoke") as CPUParticles2D
	if smoke:
		smoke.texture = PixelArt.puff(6, 41)
		smoke.amount = 10
		smoke.lifetime = 1.6
		smoke.scale_amount_min = 0.8
		smoke.scale_amount_max = 1.5
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.5))
		grow.add_point(Vector2(1.0, 1.4))
		smoke.scale_amount_curve = grow
		smoke.initial_velocity_min = 22.0
		smoke.initial_velocity_max = 32.0
		# Light enough to read against the dark sheet metal behind it.
		var fade := Gradient.new()
		fade.set_color(0, Color(0.62, 0.6, 0.56, 0.85))
		fade.set_color(1, Color(0.42, 0.41, 0.4, 0.0))
		smoke.color_ramp = fade


func set_power_stage(stage: CityPower.Stage) -> void:
	var was_online := _online
	_online = stage == CityPower.Stage.ONLINE
	_stage = stage
	if _online and not was_online:
		_running = 0.0
	elif not _online:
		_running = INF
		_shake = Vector2.ZERO
	var lamp := get_node_or_null(^"StatusLamp") as Polygon2D
	if lamp:
		lamp.color = LAMP_COLORS[stage]
	var emergency := get_node_or_null(^"EmergencyLight") as PointLight2D
	if emergency:
		emergency.energy = 1.0 if _online else 0.4
	queue_redraw()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	match piece:
		Piece.ENGINE:
			if not _online:
				_jolt = maxf(_jolt - delta, 0.0)
				var was := _shake
				_shake = Vector2(roundf(randf_range(-1.0, 1.0)), 0.0) if _jolt > 0.0 else Vector2.ZERO
				if _shake != was:
					queue_redraw()
				return
			_running += delta
			# Catching: a hard, uneven shudder that settles into the idle beat.
			var start := 1.0 - smoothstep(0.0, 1.1, _running)
			var beat := 1.0 if fposmod(_t * 14.0, 1.0) < 0.5 else 0.0
			_shake = Vector2(roundf(randf_range(-1.0, 1.0) * start * 2.0), -beat * (1.0 if start < 0.5 else 2.0))
			queue_redraw()
		Piece.BACKBOARD:
			var lamp := get_node_or_null(^"StatusLamp") as Polygon2D
			if lamp == null:
				return
			var base: Color = LAMP_COLORS[_stage]
			match _stage:
				CityPower.Stage.REPAIRED:
					lamp.color = base if fposmod(_t, 0.5) < 0.3 else base.darkened(0.7)
				CityPower.Stage.ONLINE:
					lamp.color = base.lightened(0.15 + 0.1 * sin(_t * 4.0))
				_:
					lamp.color = base.darkened(0.35 if fposmod(_t, 3.1) < 0.12 else 0.0)


## The wrench knocks the engine (installing the parts): a short rattle.
func jolt() -> void:
	_jolt = 0.12


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	match piece:
		Piece.SLAB: _slab()
		Piece.BACKBOARD: _backboard()
		Piece.ENGINE: _engine()
		Piece.SIDE_FENCE: _side_fence()
		Piece.FRONT_FENCE: _front_fence()
		Piece.CABLES: _cables()


func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func _line(points: Array, color: Color, width := 1.0) -> void:
	var vertices := PackedVector2Array()
	for point: Vector2 in points:
		vertices.append(point)
	draw_polyline(vertices, color, width, false)


func _slab() -> void:
	# Low concrete plinth, with a bevel and chipped, dirty expansion joints.
	_rect(-47, 1, 97, 91, SHADOW)
	_rect(-48, 0, 94, 89, INK)
	_rect(-47, 0, 92, 86, Color("777b71"))
	_rect(-46, 1, 90, 84, Color("686d65"))
	_rect(-48, 85, 94, 3, Color("444b46"))
	_rect(-46, 85, 90, 1, Color("999b89"))
	_rect(-47, 1, 1, 82, EDGE)
	for x in [-24, 0, 24]:
		_rect(x, 2, 1, 82, Color("535c55"))
		_rect(x + 1, 2, 1, 82, Color("747b70"))
	for y in [26, 54]:
		_rect(-45, y, 88, 1, Color("515951"))
		_rect(-45, y + 1, 88, 1, Color("7b8174"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4162
	for i in 145:
		var x := rng.randi_range(-45, 43)
		var y := rng.randi_range(2, 83)
		_rect(x, y, rng.randi_range(1, 2), 1,
			Color("555c55") if i % 3 else Color("86897b"))
	_line([Vector2(-42, 66), Vector2(-36, 63), Vector2(-30, 66), Vector2(-26, 71), Vector2(-19, 73)], INK)
	_line([Vector2(28, 43), Vector2(25, 48), Vector2(29, 53), Vector2(27, 58)], Color("424b44"))
	# Worn yellow approach markings; the center remains an open entrance.
	for x in range(-41, 39, 8):
		if x > -13 and x < 24:
			continue
		_rect(x, 78, 5, 3, YELLOW.darkened(0.18))
		_rect(x + 3, 78, 2, 1, Color("686d65"))
	# Oil around the generator feet, not a smooth ellipse.
	_rect(-28, 49, 34, 7, Color("444c45"))
	_rect(-23, 46, 21, 11, Color("444c45"))
	_rect(-20, 49, 15, 5, Color("39423e"))
	# Drain on the right, clear of the control-panel approach.
	_rect(27, 59, 13, 6, INK)
	for x in range(28, 40, 2):
		_rect(x, 59, 1, 5, STEEL)


func _backboard() -> void:
	# Cast shadow, corrugated sheet and an angled, shallow rain canopy.
	_rect(-44, -46, 92, 51, SHADOW)
	_rect(-45, -48, 89, 47, INK)
	_rect(-44, -47, 87, 45, Color("515d5c"))
	for x in range(-43, 43, 5):
		_rect(x, -46, 1, 43, Color("717b74"))
		_rect(x + 3, -46, 1, 43, Color("394743"))
	# Rust streaks collect around fasteners and the lower seam.
	for mark in [Vector3(-38, -39, 10), Vector3(-18, -45, 6), Vector3(8, -30, 13), Vector3(36, -42, 9)]:
		_rect(mark.x, mark.y, 2, mark.z, RUST)
		_rect(mark.x, mark.y, 1, 3, RUST_LIGHT)
	_rect(-44, -7, 87, 4, RUST.darkened(0.2))
	for x in [-41, -15, 12, 39]:
		_rect(x, -44, 1, 1, EDGE)
		_rect(x, -6, 1, 1, INK)
	# Heavy support posts, flush to the back of the bay.
	for x in [-45, 41]:
		_rect(x, -49, 3, 52, INK)
		_rect(x, -49, 1, 51, STEEL)
		_rect(x + 1, -15, 1, 13, RUST)
	_rect(-48, -54, 95, 8, INK)
	_rect(-47, -53, 93, 5, Color("666e68"))
	for x in range(-45, 44, 6):
		_rect(x, -53, 1, 5, EDGE)
		_rect(x + 3, -51, 2, 3, RUST)
	_rect(-47, -48, 93, 2, Color("353d39"))
	# A junction box terminates the conduit inside this freestanding shelter.
	_line([Vector2(-39, -32), Vector2(-28, -32), Vector2(-28, -39), Vector2(21, -39), Vector2(21, -29)], INK, 3)
	_line([Vector2(-39, -33), Vector2(-29, -33), Vector2(-29, -40), Vector2(21, -40), Vector2(21, -29)], STEEL)
	_rect(-42, -36, 5, 7, INK)
	_rect(-41, -35, 3, 5, STEEL)
	_rect(12, -31, 23, 28, INK)
	_rect(13, -30, 21, 26, Color("62695f"))
	_rect(14, -29, 19, 1, EDGE)
	_rect(13, -5, 21, 1, RUST)
	_rect(15, -27, 17, 12, Color("363e38"))
	_rect(16, -26, 15, 10, Color("a49b77"))
	# Electrical warning triangle and lightning glyph, in actual art pixels.
	for row in 8:
		_rect(23 - floori(row / 2.0), -25 + row, 1 + floori(row / 2.0) * 2, 1, YELLOW)
	_line([Vector2(24, -24), Vector2(22, -21), Vector2(24, -21), Vector2(22, -18)], INK)
	_rect(16, -12, 3, 3, Color("652d27"))
	_rect(17, -12, 1, 1, Color("c36c40"))
	_rect(23, -12, 7, 6, Color("313b33"))
	var lever_y := -17 if _online else -11
	_rect(25, lever_y, 2, 7, EDGE)
	_rect(23, lever_y if _online else -6, 6, 2, RUST_LIGHT)
	# Small utility light and a faded identification plate.
	_rect(-22, -46, 22, 4, INK)
	_rect(-20, -45, 18, 2, Color("a79d79"))
	_rect(-38, -26, 20, 9, INK)
	_rect(-37, -25, 18, 7, BONE.darkened(0.25))
	# Stenciled voltage, worn at the edges.
	var x := -36
	for ch in "220V":
		var rows: Array = STENCIL[ch]
		for gy in 5:
			for gx in 3:
				if rows[gy][gx] == "X" and posmod(gx + gy + x, 7) != 3:
					_rect(x + gx, -24 + gy, 1, 1, Color("3d3a33"))
		x += 4


func _engine() -> void:
	# A stationary diesel set: skid, rubber mounts, alternator, louvered hood.
	_rect(-29, -1, 61, 6, SHADOW)
	_rect(-30, -4, 58, 4, INK)
	_rect(-29, -4, 56, 1, STEEL)
	for x in [-25, 19]:
		_rect(x, -2, 5, 4, Color("252d2a"))
		_rect(x + 1, -2, 3, 1, RUST)
	# Everything above the skid rides on the rubber mounts and shakes.
	draw_set_transform(_shake, 0.0, Vector2(2, 2))
	# Fuel tank under the engine, with a worn paint seam.
	_rect(-26, -12, 51, 8, INK)
	_rect(-25, -11, 49, 5, PAINT_DARK)
	_rect(-24, -11, 47, 1, PAINT)
	_rect(-20, -8, 20, 1, RUST)
	# Alternator housing at the left.
	_rect(-28, -27, 18, 16, INK)
	_rect(-30, -24, 3, 10, INK)
	_rect(-27, -26, 17, 14, STEEL)
	_rect(-29, -23, 2, 7, PAINT_DARK)
	_rect(-26, -26, 15, 2, EDGE)
	for x in range(-25, -11, 3):
		_rect(x, -23, 1, 9, Color("3d4844"))
		_rect(x + 1, -22, 1, 7, Color("879083"))
	_rect(-25, -14, 13, 1, RUST)
	# Slightly sloped hood top, then front and right return.
	_rect(-12, -33, 35, 3, INK)
	_rect(-15, -30, 40, 20, INK)
	_rect(-11, -32, 33, 4, PAINT_LIGHT)
	_rect(-14, -28, 36, 16, PAINT)
	_rect(22, -29, 3, 17, PAINT_DARK)
	_rect(-13, -28, 34, 1, Color("a0a284"))
	_rect(-13, -13, 35, 1, PAINT_DARK)
	# Ventilation slots and a maintenance hatch.
	for x in range(-10, 6, 3):
		_rect(x, -25, 2, 10, Color("303b31"))
		_rect(x, -24, 1, 8, Color("91967c"))
	_rect(8, -25, 11, 11, PAINT_DARK)
	_rect(9, -24, 9, 9, PAINT)
	_rect(16, -20, 1, 3, INK)
	_rect(10, -23, 5, 3, BONE)
	_rect(11, -22, 3, 1, PAINT_DARK)
	# Run light on the hatch: green and blinking while the engine runs.
	_rect(10, -17, 1, 1, Color("8cdd7d") if _online and fposmod(_t, 1.0) < 0.6 else Color("2c3a30"))
	for point in [Vector2(-12, -26), Vector2(20, -26), Vector2(20, -14), Vector2(-12, -14)]:
		_rect(point.x, point.y, 1, 1, EDGE)
	# Exhaust, insulated pipe and cap. Its dark mouth reads as switched off.
	_rect(15, -43, 4, 11, INK)
	_rect(16, -42, 2, 9, STEEL)
	_rect(16, -38, 1, 4, RUST)
	# The rain cap flaps open on every stroke of the running engine.
	var flap := -1.0 if _online and _shake.y < 0.0 else 0.0
	_rect(13, -44 + flap, 7, 2, INK)
	_rect(14, -44 + flap, 5, 1, EDGE)
	_rect(-7, -35, 6, 2, INK)
	_rect(-6, -35, 4, 1, EDGE)
	# Chipped paint and a pair of exposed service pipes.
	for point in [Vector2(-8, -29), Vector2(1, -31), Vector2(12, -16), Vector2(18, -27)]:
		_rect(point.x, point.y, 3, 1, RUST)
		_rect(point.x, point.y + 1, 1, 1, RUST_LIGHT)
	_line([Vector2(-16, -12), Vector2(-16, -7), Vector2(7, -7), Vector2(7, -11)], INK, 2)
	_line([Vector2(20, -9), Vector2(29, -9), Vector2(29, -19)], Color("8d775a"))


func _side_fence() -> void:
	# Short right return: diagonal mesh, with a torn section near the entrance.
	_line([Vector2(0, -37), Vector2(0, -2)], INK, 2)
	_line([Vector2(1, -37), Vector2(1, -2)], EDGE)
	_line([Vector2(0, -37), Vector2(7, -23), Vector2(7, 10)], STEEL)
	_line([Vector2(0, -12), Vector2(7, 10)], RUST)
	for y in range(-35, -3, 6):
		_line([Vector2(0, y), Vector2(7, y + 9)], Color("656e65"))
		_line([Vector2(0, y + 4), Vector2(7, y - 1)], Color("858c7d"))
	_rect(6, -25, 2, 38, INK)
	_rect(6, -25, 1, 36, STEEL)
	_rect(5, 10, 4, 2, RUST)


func _front_fence() -> void:
	# Only a left fragment; a 72px opening on the right leads to the switch.
	_rect(-44, -30, 2, 31, INK)
	_rect(-44, -30, 1, 29, EDGE)
	_rect(-20, -24, 2, 25, INK)
	_rect(-20, -24, 1, 23, RUST_LIGHT)
	_line([Vector2(-44, -28), Vector2(-31, -28), Vector2(-20, -22)], STEEL)
	_line([Vector2(-44, -2), Vector2(-19, -2)], INK)
	for x in range(-42, -18, 5):
		_line([Vector2(x, -25), Vector2(minf(x + 12, -19), -13), Vector2(x, -1)], Color("727c70"))
		_line([Vector2(x, -2), Vector2(minf(x + 12, -19), -14), Vector2(x, -26)], Color("4d5b52"))
	# A broken top wire hangs outward.
	_line([Vector2(-20, -22), Vector2(-15, -18), Vector2(-13, -21)], RUST_LIGHT)
	_rect(-45, 0, 4, 2, INK)
	_rect(-21, 0, 4, 2, INK)


func _cables() -> void:
	# A heavy cable leaves the slab and follows the factory toward the street.
	_line([Vector2(0, 0), Vector2(-5, 3), Vector2(-13, 3), Vector2(-18, -2),
		Vector2(-18, -10), Vector2(-15, -13), Vector2(-5, -13), Vector2(0, -8),
		Vector2(0, 0), Vector2(8, 4), Vector2(14, 2), Vector2(14, -37)], INK, 2)
	_line([Vector2(15, 1), Vector2(15, -37)], Color("776c50"))
