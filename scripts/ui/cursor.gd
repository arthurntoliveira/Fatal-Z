extends CanvasLayer
## Game crosshair (animated cursor), adapted from the prototype. Registered as
## the "Cursor" autoload: call Cursor.pulse() or Cursor.set_reload_progress(...).
##
## - Hides the system cursor and confines it to the window.
## - The animation plays once per pulse() (in the prototype: on every shot).
## - Reload ring around the crosshair (set_reload_progress).
## - Hitmarker (hit_marker()): four short strokes around the crosshair when a
##   shot lands, white, red when it kills (no floating damage numbers).
## To change the crosshair: open scenes/ui/cursor.tscn and pick one in "crosshair".

const SHEET: Texture2D = preload("res://assets/ui/cursor/crosshairs.png")
const FRAME_SIZE := Vector2i(64, 64)
## Frame count of each crosshair (one crosshair per sprite sheet row).
const FRAME_COUNTS: Array[int] = [3, 3, 6, 4, 5, 3, 4, 3, 5]

## Crosshair used by the whole game (in sprite sheet row order).
@export_enum("Small cross", "Three dots", "Big cross", "Cross dots", "Arrows < · >",
		"Big circle", "Ring with dot", "X", "Brackets [ · ]") var crosshair: int = 0:
	set = set_crosshair
@export var fps: float = 10.0
## Crosshair scale. The prototype ran at 640x360; this project runs at 1280x720,
## so 2x keeps the same on-screen size.
@export var cursor_scale: float = 2.0

@export_group("Reload ring")
@export var reload_ring_radius: float = 22.0
@export var reload_ring_width: float = 3.0
@export var reload_ring_color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var reload_ring_background: Color = Color(0.0, 0.0, 0.0, 0.5)

var _reload_progress := -1.0 ## -1 = not reloading
var _pop: Tween
var _pop_scale := 1.0 ## shot kick
var _hit := 0.0 ## seconds left of the hitmarker
var _hit_life := 0.2
var _hit_kill := false
var _marker: Node2D
## Where the cursor was put last (-1 = not known yet), for the sensitivity.
var _cursor_at := Vector2(-1, -1)

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var reload_ring: Node2D = $ReloadRing


func _ready() -> void:
	# Keeps drawing the crosshair while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Hides the system cursor and confines it to the game window.
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	sprite.sprite_frames = _build_frames()
	sprite.scale = Vector2.ONE * cursor_scale
	sprite.animation_finished.connect(sprite.stop)
	reload_ring.draw.connect(_draw_reload_ring)
	_marker = Node2D.new()
	_marker.draw.connect(_draw_hit_marker)
	add_child(_marker)
	set_crosshair(crosshair)


## Mouse sensitivity (Settings): the system moves the cursor, and it is put
## back where the move times the sensitivity takes it. Only positions are
## used (not the event's relative move), so the move made by putting it back
## is never counted again. At 100% nothing is touched.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		return
	var to := sensitive_move(_cursor_at, (event as InputEventMouseMotion).position, Settings.mouse_sensitivity,
		get_viewport().get_visible_rect().size)
	if to.distance_squared_to((event as InputEventMouseMotion).position) > 0.25:
		get_viewport().warp_mouse(to)
	_cursor_at = to


## Where the cursor goes: from `was` (where it was put last), the system
## moved it to `now`; that move times `sensitivity`, kept on the screen.
static func sensitive_move(was: Vector2, now: Vector2, sensitivity: float, view: Vector2) -> Vector2:
	if absf(sensitivity - 1.0) < 0.01 or was.x < 0.0 \
			or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return now
	return (was + (now - was) * sensitivity).clamp(Vector2.ZERO, view - Vector2.ONE)


func _process(delta: float) -> void:
	# Rounded to the pixel so the crosshair never blurs between two pixels.
	var mouse := get_viewport().get_mouse_position().round()
	sprite.position = mouse
	reload_ring.position = mouse
	_marker.position = mouse
	if _hit > 0.0:
		_hit = maxf(_hit - delta, 0.0)
		_marker.queue_redraw()
	sprite.scale = Vector2.ONE * cursor_scale * _pop_scale


## Plays the crosshair animation once (call on every shot).
func pulse() -> void:
	# Frame 0 is the idle crosshair; start at 1 so the response is immediate.
	sprite.play()
	sprite.frame = 1
	# Kick: the crosshair pops bigger with a slight twist and settles back.
	if _pop:
		_pop.kill()
	_pop_scale = 1.3
	sprite.rotation = randf_range(-0.12, 0.12)
	_pop = create_tween().set_parallel()
	_pop.tween_property(self, "_pop_scale", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pop.tween_property(sprite, "rotation", 0.0, 0.14)


## A shot landed on a zombie (kill: it was the killing hit).
func hit_marker(kill := false) -> void:
	# A kill is never covered by a plain hit right after it.
	if _hit > 0.0 and _hit_kill and not kill:
		return
	_hit_kill = kill
	_hit_life = 0.3 if kill else 0.18
	_hit = _hit_life
	_marker.queue_redraw()


## Four short diagonal strokes around the crosshair on its pixel grid,
## pushed out a little as they fade.
func _draw_hit_marker() -> void:
	if _hit <= 0.0:
		return
	var k := _hit / _hit_life
	var cell := cursor_scale
	# Just outside the crosshair's corners.
	var gap := roundf((13.0 + (1.0 - k) * 4.0) / cell) * cell
	var color := Color(0.92, 0.16, 0.1) if _hit_kill else Color(1.0, 0.98, 0.92)
	color.a = minf(k * 1.6, 1.0)
	var ink := Color(0.02, 0.02, 0.04, color.a * 0.8)
	var length := 4 if _hit_kill else 3
	for pass_i in 2:
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			for i in length:
				var p: Vector2 = d * (gap + i * cell)
				if pass_i == 0:
					_marker.draw_rect(Rect2(p - Vector2.ONE * cell, Vector2.ONE * cell * 3.0), ink)
				else:
					_marker.draw_rect(Rect2(p, Vector2.ONE * cell), color)


## Reload progress around the crosshair: 0..1; negative hides the ring.
func set_reload_progress(progress: float) -> void:
	_reload_progress = progress
	reload_ring.queue_redraw()


func _draw_reload_ring() -> void:
	if _reload_progress < 0.0:
		return
	# Pixel ring on the crosshair pixel grid, filling clockwise from the top.
	var cell := cursor_scale
	var count := maxi(int(TAU * reload_ring_radius / cell), 12)
	var fill := clampf(_reload_progress, 0.0, 1.0)
	var last := Vector2(INF, INF)
	var dot := Vector2.ONE * cell * 2.0
	for i in count:
		var k := float(i) / count
		var p := (Vector2.from_angle(-PI / 2.0 + TAU * k) * reload_ring_radius / cell).round() * cell
		if p == last:
			continue
		last = p
		reload_ring.draw_rect(Rect2(p - dot / 2.0 - Vector2.ONE * cell, dot + Vector2.ONE * cell * 2.0), Color(0.02, 0.02, 0.04, 0.55))
		reload_ring.draw_rect(Rect2(p - dot / 2.0, dot), reload_ring_color if k <= fill else reload_ring_background)

func _notification(what: int) -> void:
	# Back from another window the cursor comes in anywhere: not a move (the
	# mouse sensitivity starts again from where it comes in).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		_cursor_at = Vector2(-1, -1)
	# Out of focus the OS shows its own cursor; avoids a "frozen" crosshair on screen.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		visible = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		visible = true


func set_crosshair(index: int) -> void:
	crosshair = clampi(index, 0, FRAME_COUNTS.size() - 1)
	if is_node_ready():
		sprite.animation = _animation_name(crosshair)
		sprite.stop()


func _build_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for row in FRAME_COUNTS.size():
		var animation := _animation_name(row)
		frames.add_animation(animation)
		frames.set_animation_speed(animation, fps)
		frames.set_animation_loop(animation, false)
		for column in FRAME_COUNTS[row]:
			var atlas := AtlasTexture.new()
			atlas.atlas = SHEET
			atlas.region = Rect2(Vector2(column, row) * Vector2(FRAME_SIZE), FRAME_SIZE)
			frames.add_frame(animation, atlas)
	return frames


func _animation_name(index: int) -> StringName:
	return StringName("crosshair_%d" % index)
