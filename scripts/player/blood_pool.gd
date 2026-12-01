class_name BloodPool
extends Node2D
## A pool of blood spreading on the ground under a player who is down
## (DownedFX), in art pixels and lit by the scene like the other decals: a dark
## rim, the wet body and a glint of light on it. It spreads fast at first and
## slows down; stop() freezes it, and a while later it dries out and fades.

const ART := 2.0
## Size at full spread (art pixels), and how long it takes to get there.
const MAX_RADIUS := 11.0
const SPREAD_TIME := 7.0
const STAY := 25.0
const DRY := 6.0
const RIM := Color(0.15, 0.01, 0.015)
const BODY := Color(0.29, 0.02, 0.03)
const WET := Color(0.42, 0.07, 0.07)

var _t := 0.0
var _seed := 0
var _stopped := INF


func _ready() -> void:
	_seed = randi()
	z_index = 0


func stop() -> void:
	if _stopped == INF:
		_stopped = _t


func _process(delta: float) -> void:
	_t += delta
	if _stopped != INF:
		var left := _t - _stopped - STAY
		if left > 0.0:
			modulate.a = 1.0 - left / DRY
			if left >= DRY:
				queue_free()
		return
	queue_redraw()


func _radius() -> float:
	var t := minf(_t if _stopped == INF else _stopped, SPREAD_TIME)
	return 1.5 + (MAX_RADIUS - 1.5) * (1.0 - pow(1.0 - t / SPREAD_TIME, 2.2))


func _draw() -> void:
	var r := _radius()
	var n := ceili(r) + 2
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			# Squashed to the ground and broken up so the edge is never round.
			var d := Vector2(x, y * 2.0).length()
			var edge := r + _noise(x, y) * 2.4 - 1.2
			if d > edge:
				continue
			var c := BODY
			if d > edge - 1.2:
				c = RIM
			elif d < r * 0.45 and _noise(x + 7, y + 3) > 0.55:
				c = WET
			draw_rect(Rect2(Vector2(x, y) * ART, Vector2.ONE * ART), Color(c, 0.92))
	# The light catches the wet surface in one or two pixels.
	if r > 4.0:
		draw_rect(Rect2(Vector2(-2, -1) * ART, Vector2(ART * 2.0, ART)), Color(0.6, 0.24, 0.21, 0.75))


func _noise(x: int, y: int) -> float:
	var h := absi(hash(Vector3i(x, y, _seed)))
	return float(h % 1000) / 1000.0
