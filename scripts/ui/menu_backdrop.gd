class_name MenuBackdrop
extends CanvasLayer
## Behind every menu: the city of the game at night, filmed like a security
## camera that cuts from one area of the map to the next and drifts slowly,
## with a few zombies shambling about, ash falling, wind and moans far away.
##
## One instance is shared by all the menus (MenuScreen calls ensure()), so
## moving between menus never reloads it; it frees itself as soon as the
## current scene is not a menu (the game started) and no LoadingScreen is up.
## The city loads on a thread; the LoadingScreen waits for it (is_ready()),
## so it is never set up in plain sight.

const CITY := "res://scenes/maps/city.tscn"
const ZOOM := 1.55
## Seconds on each area, how far the camera drifts in that time (px) and the
## cut to black between two areas.
const SHOT_TIME := 14.0
const DRIFT := 90.0
const CUT := 0.6
## Zombies around each shot.
const ZOMBIES := 5
const ZOMBIE_KINDS := ["walker", "walker", "walker", "leaper", "spitter"]

static var _instance: MenuBackdrop

var _viewport: SubViewport
var _city: Node2D
var _camera: Camera2D
var _cover: ColorRect
var _cam_label: Label
var _rec: ColorRect
var _wind: AudioStreamPlayer
var _shots: Array = []
var _shot := -1
var _shot_t := 0.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _zombies: Array = []
var _groan_in := 6.0
var _cutting := false
var _loading := true


## Makes sure the backdrop is up (called by every menu screen).
static func ensure(tree: SceneTree) -> void:
	if is_instance_valid(_instance):
		return
	_instance = MenuBackdrop.new()
	_instance.name = "MenuBackdrop"
	tree.root.add_child.call_deferred(_instance)


## The city is loaded and in place.
static func is_ready() -> bool:
	return is_instance_valid(_instance) and not _instance._loading and _instance._city != null


## How far the city has loaded (0..1).
static func progress() -> float:
	if is_ready():
		return 1.0
	var p := []
	ResourceLoader.load_threaded_get_status(CITY, p)
	return float(p[0]) if not p.is_empty() else 0.0


func _ready() -> void:
	layer = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	var view := SubViewportContainer.new()
	view.stretch = true
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	_viewport = SubViewport.new()
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.audio_listener_enable_2d = false
	_viewport.physics_object_picking = false
	view.add_child(_viewport)
	_camera = Camera2D.new()
	_camera.zoom = Vector2(ZOOM, ZOOM)
	_viewport.add_child(_camera)
	_build_overlay()
	_wind = AudioStreamPlayer.new()
	_wind.stream = Sfx.wind()
	_wind.volume_db = -60.0
	add_child(_wind)
	if _wind.stream:
		_wind.play()
	create_tween().tween_property(_wind, "volume_db", -27.0, 3.0)
	ResourceLoader.load_threaded_request(CITY)


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != null and not (scene is MenuScreen) and not LoadingScreen.active():
		queue_free()
		return
	# The wind may still be being made (Sfx) when the first menu opens.
	if _wind.stream == null and Sfx.wind():
		_wind.stream = Sfx.wind()
		_wind.play()
	if _loading:
		_poll_load()
		return
	_shot_t += delta
	var k := clampf(_shot_t / SHOT_TIME, 0.0, 1.0)
	_camera.position = _from.lerp(_to, k * k * (3.0 - 2.0 * k)).round()
	if _shot_t >= SHOT_TIME and not _cutting:
		_cut_to(_shot + 1)
	_rec.visible = fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.7
	for z in _zombies:
		_walk(z, delta)
	_groan_in -= delta
	if _groan_in <= 0.0:
		_groan_in = randf_range(7.0, 15.0)
		Sfx.play(&"groan", randf_range(-17.0, -11.0), randf_range(0.8, 1.15), 0.0)


func _exit_tree() -> void:
	if _instance == self:
		_instance = null
	# Never leave the city loading on its thread (quitting while it loads
	# would hang the game): wait for it and drop it.
	if _loading and ResourceLoader.load_threaded_get_status(CITY) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		ResourceLoader.load_threaded_get(CITY)
	_loading = false


# --- Loading ------------------------------------------------------------------------

func _poll_load() -> void:
	match ResourceLoader.load_threaded_get_status(CITY):
		ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(CITY) as PackedScene
			_city = packed.instantiate() as Node2D
			_viewport.add_child(_city)
			_viewport.move_child(_camera, -1)
			_camera.make_current()
			_shots = _make_shots()
			_loading = false
			_cut_to(0, false)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_loading = false
			set_process(false)


## One shot per area of the map: its center and its name.
func _make_shots() -> Array:
	var map: MapData = Game.map if Game.map else MapCatalog.all()[0]
	var out := []
	for a in map.areas:
		var r: Rect2 = a.rect
		out.append({"name": String(a.name), "at": r.get_center()})
	if out.is_empty():
		out.append({"name": map.title, "at": map.bounds.get_center()})
	var bounds := map.bounds
	_camera.limit_left = int(bounds.position.x)
	_camera.limit_top = int(bounds.position.y)
	_camera.limit_right = int(bounds.end.x)
	_camera.limit_bottom = int(bounds.end.y)
	return out


# --- Shots ----------------------------------------------------------------------------

## Cuts to another area: a quick dip to black, a new place, new zombies.
func _cut_to(i: int, dip := true) -> void:
	_cutting = true
	if dip:
		var t := create_tween()
		t.tween_property(_cover, "color:a", 1.0, CUT * 0.5)
		await t.finished
		if not is_inside_tree():
			return
	_shot = posmod(i, _shots.size())
	var s: Dictionary = _shots[_shot]
	var dir := Vector2.RIGHT.rotated(randf() * TAU)
	_from = s.at - dir * DRIFT * 0.5
	_to = s.at + dir * DRIFT * 0.5
	_shot_t = 0.0
	_camera.position = _from.round()
	_camera.reset_smoothing()
	_cam_label.text = "CAM %d   %s" % [_shot + 1, String(s.name)]
	_spawn_zombies(s.at)
	var back := create_tween()
	back.tween_property(_cover, "color:a", 0.0, CUT if dip else 2.0)
	_cutting = false


func _spawn_zombies(around: Vector2) -> void:
	for z in _zombies:
		if is_instance_valid(z.sprite):
			z.sprite.queue_free()
	_zombies.clear()
	var world := _city.get_node_or_null(^"World")
	if world == null:
		return
	var space := _city.get_world_2d().direct_space_state
	var tries := 0
	while _zombies.size() < ZOMBIES and tries < 60:
		tries += 1
		var p := around + Vector2(randf_range(-360, 360), randf_range(-200, 200))
		if not _open_ground(space, p):
			continue
		var kind: String = ZOMBIE_KINDS.pick_random()
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = ZombieCatalog.frames(kind)
		var sc: float = float(ZombieCatalog.get_type(kind).scale)
		spr.scale = Vector2(sc, sc)
		spr.offset = Vector2(0, -16)
		spr.position = p
		spr.play(&"idle")
		spr.frame = randi() % 4
		world.add_child(spr)
		_zombies.append({"sprite": spr, "target": p, "wait": randf_range(0.0, 3.0),
			"speed": randf_range(14.0, 24.0), "space": space})


## Walks a zombie to a nearby open spot, waits a little, picks another.
func _walk(z: Dictionary, delta: float) -> void:
	var spr: AnimatedSprite2D = z.sprite
	if not is_instance_valid(spr):
		return
	if z.wait > 0.0:
		z.wait -= delta
		if z.wait <= 0.0:
			var next: Vector2 = spr.position + Vector2(randf_range(-140, 140), randf_range(-90, 90))
			if _open_ground(z.space, next) and _open_ground(z.space, spr.position.lerp(next, 0.5)):
				z.target = next
				spr.play(&"run")
				spr.speed_scale = 0.55
				spr.flip_h = next.x > spr.position.x
			else:
				z.wait = 0.5
		return
	var to: Vector2 = z.target - spr.position
	var step: float = z.speed * delta
	if to.length() <= step:
		spr.position = z.target
		spr.play(&"idle")
		spr.speed_scale = 1.0
		z.wait = randf_range(1.5, 4.5)
	else:
		spr.position += to.normalized() * step


## True when nothing solid (a building, a wall, a car) stands on that point.
func _open_ground(space: PhysicsDirectSpaceState2D, p: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = p
	q.collide_with_areas = false
	return space.intersect_point(q, 1).is_empty()


# --- Overlay ----------------------------------------------------------------------------

func _build_overlay() -> void:
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/menu_shade.gdshader")
	shade.material = mat
	add_child(shade)
	var ash := CPUParticles2D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	ash.texture = ImageTexture.create_from_image(img)
	ash.amount = 90
	ash.lifetime = 10.0
	ash.preprocess = 10.0
	ash.position = Vector2(640, 260)
	ash.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ash.emission_rect_extents = Vector2(760, 460)
	ash.direction = Vector2(0.5, 1.0)
	ash.spread = 30.0
	ash.gravity = Vector2(6, 7)
	ash.initial_velocity_min = 6.0
	ash.initial_velocity_max = 20.0
	ash.scale_amount_min = 1.0
	ash.scale_amount_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.69, 0.66, 0.0))
	ramp.add_point(0.25, Color(0.72, 0.69, 0.66, 0.45))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.72, 0.69, 0.66, 0.0))
	ash.color_ramp = ramp
	add_child(ash)
	# The camera's corner: a blinking record light and the area on screen.
	var corner := HBoxContainer.new()
	corner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner.offset_right = -40
	corner.offset_bottom = -26
	corner.alignment = BoxContainer.ALIGNMENT_END
	corner.add_theme_constant_override("separation", 10)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	var dot := CenterContainer.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rec = ColorRect.new()
	_rec.color = Color(0.85, 0.1, 0.08)
	_rec.custom_minimum_size = Vector2(8, 8)
	dot.add_child(_rec)
	corner.add_child(dot)
	_cam_label = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 20
	ls.font_color = Color(0.91, 0.86, 0.74, 0.55)
	_cam_label.label_settings = ls
	corner.add_child(_cam_label)
	_cover = ColorRect.new()
	_cover.color = Color(0.0, 0.0, 0.0, 1.0)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)
