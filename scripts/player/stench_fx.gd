class_name StenchFX
extends Node2D
## How a player reeking of spitter goo looks (Player.stench), on every copy.
## Drawn in the character's own art pixels (scaled by the player's
## visual_scale, like SyringeFX), unshaded so it reads at night:
## - a green haze: soft blobs swelling off the body and drifting up, behind
##   the character, so only the part outside the silhouette shows (an aura,
##   the face stays clear);
## - cartoon stink lines: three wavy squiggles rising off the head, swaying;
## - two flies looping around the head, passing in front and behind.
## It fades in when it starts and thins out in the last second.

const FUME := Color(0.55, 0.72, 0.18)
const FUME_LIGHT := Color(0.78, 0.94, 0.34)
const FUME_DARK := Color(0.2, 0.32, 0.08)
const FLY := Color("1b1420")
const WING := Color(0.85, 0.9, 0.95)

## The haze: blobs at once, how long one lasts (s), how far it drifts up
## (art px), its radius from birth to the end.
const PUFFS := 8
const PUFF_TIME := 1.8
const PUFF_RISE := 11.0
const PUFF_RADIUS := Vector2(1.5, 4.5)
## Stink lines: x of each (art px from the head's center), how long one
## takes to rise (s), from and to which height, and its length (px).
const LINES := [-5.0, 0.0, 5.0]
const LINE_TIME := 1.5
const LINE_RISE := Vector2(-24.0, -36.0)
const LINE_LENGTH := 6
## Flies: around this point (just over the hair, so they never cross the
## face), this far out (art px).
const FLY_CENTER := Vector2(0.0, -28.0)
const FLY_ORBIT := Vector2(12.0, 3.0)
const FLY_SPEED := [3.3, -4.2]

var _player: Player
var _t := 0.0
## Seconds since the stench started (for the fade in).
var _on_for := 0.0
## The layer behind the character (haze, flies on the far side).
var _back: Node2D


func _ready() -> void:
	_player = get_parent() as Player
	material = _unshaded()
	_back = Node2D.new()
	_back.name = "StenchBack"
	_back.show_behind_parent = true
	_back.material = _unshaded()
	_back.visible = false
	_back.draw.connect(_draw_back)
	# Behind the player's own drawing, so a sibling, not a child of this.
	_player.add_child.call_deferred(_back)


static func _unshaded() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return mat


func _process(delta: float) -> void:
	var on := _player != null and _player.is_stinking()
	if not on and not visible:
		_on_for = 0.0
		return
	_t += delta
	_on_for += delta
	visible = on
	scale = Vector2.ONE * _player.visual_scale
	queue_redraw()
	if is_instance_valid(_back):
		_back.visible = on
		_back.scale = scale
		_back.queue_redraw()


## How strong it all is now: fades in over 0.3 s, out over the last second.
func _strength() -> float:
	return clampf(_on_for / 0.3, 0.0, 1.0) * clampf(_player.stench, 0.0, 1.0)


## A stable random 0..1 for puff i in its n-th life.
static func _hash(i: int, n: int) -> float:
	return fposmod(sin(float(n) * 12.9898 + float(i) * 78.233) * 43758.5453, 1.0)


# --- In front: stink lines, near flies ---------------------------------------------

func _draw() -> void:
	var s := _strength()
	for k in LINES.size():
		var f := fposmod(_t / LINE_TIME + float(k) / LINES.size(), 1.0)
		_draw_line(float(LINES[k]), f, k, s)
	_draw_flies(self, true, s)


## One squiggle, f of the way up: a wavy column of pixels that sways as it
## rises, light on the left, a dark edge on the right.
func _draw_line(x0: float, f: float, k: int, s: float) -> void:
	var a := sin(f * PI) * s
	if a <= 0.02:
		return
	var base := lerpf(LINE_RISE.x, LINE_RISE.y, f)
	var sway := sin(_t * 2.0 + k * 1.9) * 1.0
	for j in LINE_LENGTH:
		var y := roundf(base - j)
		var x := roundf(x0 + sway + sin(float(j) * 1.05 + _t * 6.0 + k * 2.3) * 1.2)
		# The tip thins out.
		var tip := 1.0 - float(j) / LINE_LENGTH * 0.6
		draw_rect(Rect2(x + 1.0, y, 1.0, 1.0), Color(FUME_DARK, 0.45 * a * tip))
		draw_rect(Rect2(x, y, 1.0, 1.0), Color(FUME_LIGHT, 0.95 * a * tip))


## The flies whose loop is on the near side (front) or the far side.
func _draw_flies(on: CanvasItem, front: bool, s: float) -> void:
	for i in FLY_SPEED.size():
		var ang := _t * float(FLY_SPEED[i]) + i * 2.6
		# Near side: the lower half of the loop (it reads as in front).
		if (sin(ang) > 0.0) != front:
			continue
		var p := FLY_CENTER + Vector2(cos(ang) * FLY_ORBIT.x,
			sin(ang) * FLY_ORBIT.y + sin(_t * 7.0 + i * 3.0) * 1.5 - i * 2.0)
		p = p.round()
		on.draw_rect(Rect2(p, Vector2(2, 1)), Color(FLY, 0.95 * s))
		# Wings: a pale flicker over the body, up and down (what reads at
		# night, the body is dark).
		if int(_t * 24.0 + i) % 2 == 0:
			on.draw_rect(Rect2(p + Vector2(-1, -1), Vector2(1, 1)), Color(WING, 0.8 * s))
			on.draw_rect(Rect2(p + Vector2(2, -1), Vector2(1, 1)), Color(WING, 0.8 * s))
		else:
			on.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(1, 1)), Color(WING, 0.55 * s))
			on.draw_rect(Rect2(p + Vector2(2, 0), Vector2(1, 1)), Color(WING, 0.55 * s))


# --- Behind: the haze, far flies --------------------------------------------------

func _draw_back() -> void:
	var s := _strength()
	for i in PUFFS:
		var life := _t / PUFF_TIME + float(i) / PUFFS
		var f := fposmod(life, 1.0)
		var n := int(floorf(life))
		var side := -1.0 if i % 2 == 0 else 1.0
		var from := Vector2(side * lerpf(5.0, 9.0, _hash(i, n)), -lerpf(3.0, 18.0, _hash(i + 17, n)))
		var drift := Vector2(side * 3.0 * f + sin(f * TAU + i) * 1.0, -PUFF_RISE * f)
		var r := lerpf(PUFF_RADIUS.x, PUFF_RADIUS.y, sqrt(f))
		var a := sin(f * PI) * s
		_disc(_back, (from + drift).round(), r, Color(FUME, 0.38 * a))
		_disc(_back, (from + drift + Vector2(-0.5, -0.5) * r * 0.4).round(), r * 0.5, Color(FUME_LIGHT, 0.3 * a))
	_draw_flies(_back, false, s)


## A pixel disc (row by row, no smoothing).
static func _disc(on: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var rr := int(ceilf(r))
	for dy in range(-rr, rr + 1):
		var half := floorf(sqrt(maxf(r * r - dy * dy, 0.0)))
		if half <= 0.0 and absf(dy) >= r:
			continue
		on.draw_rect(Rect2(c.x - half, c.y + dy, half * 2.0 + 1.0, 1.0), color)
