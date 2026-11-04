extends CanvasLayer
## Game crosshair (animated cursor), adapted from the prototype. Registered as
## the "Cursor" autoload: call Cursor.pulse() or Cursor.set_reload_progress(...).
##
## - Hides the system cursor and confines it to the window.
## - The animation plays once per pulse() (in the prototype: on every shot).
## - Reload ring around the crosshair (set_reload_progress).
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
	set_crosshair(crosshair)


func _process(_delta: float) -> void:
	# Rounded to the pixel so the crosshair never blurs between two pixels.
	var mouse := get_viewport().get_mouse_position().round()
	sprite.position = mouse
	reload_ring.position = mouse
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
