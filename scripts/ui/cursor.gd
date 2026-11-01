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
	sprite.position = get_viewport().get_mouse_position().round()
	reload_ring.position = sprite.position


## Plays the crosshair animation once (call on every shot).
func pulse() -> void:
	# Frame 0 is the idle crosshair; start at 1 so the response is immediate.
	sprite.play()
	sprite.frame = 1
	# Kick: the crosshair pops bigger with a slight twist and settles back.
	if _pop:
		_pop.kill()
	sprite.scale = Vector2.ONE * cursor_scale * 1.3
	sprite.rotation = randf_range(-0.12, 0.12)
	_pop = create_tween().set_parallel()
	_pop.tween_property(sprite, "scale", Vector2.ONE * cursor_scale, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pop.tween_property(sprite, "rotation", 0.0, 0.14)


## Reload progress around the crosshair: 0..1; negative hides the ring.
func set_reload_progress(progress: float) -> void:
	_reload_progress = progress
	reload_ring.queue_redraw()


func _draw_reload_ring() -> void:
	if _reload_progress < 0.0:
		return
	reload_ring.draw_arc(Vector2.ZERO, reload_ring_radius, 0.0, TAU, 48,
		reload_ring_background, reload_ring_width, true)
	# Starts at the top and fills clockwise.
	var end_angle := -PI / 2.0 + TAU * clampf(_reload_progress, 0.0, 1.0)
	reload_ring.draw_arc(Vector2.ZERO, reload_ring_radius, -PI / 2.0, end_angle, 48,
		reload_ring_color, reload_ring_width, true)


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
