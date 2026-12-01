class_name LoadingScreen
extends CanvasLayer
## The loading screen: covers the screen while a scene loads on a thread and
## is set up, so the game never freezes in plain sight (launching the game,
## starting a game, back to the menus).
##
##   LoadingScreen.open(tree, scene, title, subtitle, logo, wait_backdrop)
##
## It lives on the root, above every scene, so it stays up across the scene
## change: it fades in, loads the scene (and, for the menus, the city behind
## them: MenuBackdrop), switches to it, waits a few frames for it to settle,
## then fades out. In the look of the game: the night, ash falling, the
## title (the FATAL Z logo, or the map and its line) and the progress
## scratched in chalk tally marks like the rounds, "LOADING" with a red dot
## blinking like the camera's REC.

const LAYER := 90
## Chalk marks for the whole load (groups of five, the fifth across).
const MARKS := 20
const ASH := 46
## Shortest time on screen (s), so it never just flashes.
const MIN_TIME := 0.7
const FADE := 0.3
const LEFT := MenuScreen.LEFT
const NIGHT := Color(0.012, 0.014, 0.025)

static var _current: LoadingScreen

var target := ""
var title := ""
var subtitle := ""
var logo := false
var wait_backdrop := false
## Starts covered (launching the game), instead of fading in.
var instant := false

var _cover: ColorRect
var _art: Control
var _texts: Control
var _shown := 0.0
var _goal := 0.0
var _phase := 0
var _t := 0.0
var _phase_t := 0.0
var _frames := 0
var _requested := false
var _packed: PackedScene
var _ash: Array = []


## True while a loading screen is up (the menu backdrop stays alive under it).
static func active() -> bool:
	return is_instance_valid(_current)


static func open(tree: SceneTree, scene: String, title_text := "", sub := "", show_logo := false,
		backdrop := false, covered := false) -> void:
	if is_instance_valid(_current):
		_current._drop()
	var s := LoadingScreen.new()
	s.target = scene
	s.title = title_text
	s.subtitle = sub
	s.logo = show_logo
	s.wait_backdrop = backdrop
	s.instant = covered
	_current = s
	tree.root.add_child.call_deferred(s)


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.color = NIGHT
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_cover)
	_art = Control.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	_cover.add_child(_art)
	_texts = Control.new()
	_texts.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(_texts)
	_build_texts()
	for i in ASH:
		_ash.append([Vector2(randf() * 1280.0, randf() * 720.0), randf_range(8.0, 22.0), randf_range(0.15, 0.45)])
	if instant:
		_cover.modulate.a = 1.0
		_phase = 1
	else:
		_cover.modulate.a = 0.0


func _build_texts() -> void:
	if logo:
		_build_logo()
	else:
		_build_title()
	var loading := _label(20, MenuScreen.BONE_DIM)
	loading.text = "LOADING"
	loading.position = Vector2(LEFT + 18, 566)
	_texts.add_child(loading)


## The logo exactly where the menus put theirs (MenuScreen.show_logo()), so
## when the menu comes in it stays in place and only the city appears.
func _build_logo() -> void:
	var base_y := 128.0
	var fatal := _label(100, MenuScreen.BONE)
	fatal.text = "FATAL"
	_texts.add_child(fatal)
	var font := fatal.get_theme_font(&"font")
	fatal.position = Vector2(LEFT - 4, base_y - font.get_ascent(100))
	var z := _label(160, MenuScreen.BLOOD)
	z.text = "Z"
	_texts.add_child(z)
	z.position = Vector2(LEFT - 4 + roundf(font.get_string_size("FATAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x + 18.0),
		base_y - font.get_ascent(160))
	if subtitle != "":
		var sub := _label(30, MenuScreen.BONE)
		sub.text = subtitle
		sub.position = Vector2(LEFT, base_y + 30.0)
		_texts.add_child(sub)


func _build_title() -> void:
	var lines := VBoxContainer.new()
	lines.position = Vector2(LEFT, 250)
	lines.add_theme_constant_override("separation", 4)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texts.add_child(lines)
	var big := _label(80, MenuScreen.BONE)
	big.text = title
	lines.add_child(big)
	if subtitle != "":
		var sub := _label(30, MenuScreen.BONE_DIM)
		sub.text = subtitle
		lines.add_child(sub)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.outline_color = Color(0.02, 0.02, 0.04, 0.9)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _process(delta: float) -> void:
	_t += delta
	_phase_t += delta
	_shown = move_toward(_shown, _goal, delta * 1.6)
	for a in _ash:
		var p: Vector2 = a[0]
		p += Vector2(-0.35, 1.0) * float(a[1]) * delta
		if p.y > 724.0:
			p = Vector2(randf() * 1400.0, -4.0)
		a[0] = p
	_art.queue_redraw()
	match _phase:
		0:
			# Fading in over whatever is on screen.
			_cover.modulate.a = minf(_phase_t / FADE, 1.0)
			if _phase_t >= FADE:
				_next_phase()
		1:
			_load(delta)
		2:
			# The new scene is in: a few frames for it to settle.
			_frames += 1
			if _frames >= 4 and _phase_t > 0.2:
				_goal = 1.0
				if _shown >= 0.999 and _t >= MIN_TIME:
					_next_phase()
		3:
			_cover.modulate.a = 1.0 - minf(_phase_t / FADE, 1.0)
			if _phase_t >= FADE:
				if _current == self:
					_current = null
				queue_free()


func _next_phase() -> void:
	_phase += 1
	_phase_t = 0.0


## Loads the scene (and the menus' city) on threads; switches when all is in.
func _load(_delta: float) -> void:
	if not _requested:
		_requested = true
		ResourceLoader.load_threaded_request(target, "", true)
		if wait_backdrop:
			MenuBackdrop.ensure(get_tree())
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(target, progress)
	var scene_part: float = float(progress[0]) if not progress.is_empty() else 0.0
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		scene_part = 1.0
	var parts := scene_part * (0.55 if wait_backdrop else 0.85)
	var backdrop_done := not wait_backdrop or MenuBackdrop.is_ready()
	if wait_backdrop:
		parts += 0.3 if backdrop_done else 0.3 * MenuBackdrop.progress()
	_goal = maxf(_goal, parts)
	if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		push_warning("LoadingScreen: could not load %s." % target)
		get_tree().change_scene_to_file(target)
		_phase = 2
		_phase_t = 0.0
		return
	if status != ResourceLoader.THREAD_LOAD_LOADED or not backdrop_done:
		return
	# All in: let the chalk catch up, then switch while the screen is covered.
	if _shown < _goal - 0.02:
		return
	_packed = ResourceLoader.load_threaded_get(target) as PackedScene
	get_tree().change_scene_to_packed(_packed)
	_next_phase()


## Another load replaced this one before it finished.
func _drop() -> void:
	if _requested and ResourceLoader.load_threaded_get_status(target) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		ResourceLoader.load_threaded_get(target)
	queue_free()


func _exit_tree() -> void:
	if _current == self:
		_current = null
	# Never leave a load running on its thread (quitting would hang).
	if _requested and _phase <= 1 and ResourceLoader.load_threaded_get_status(target) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		ResourceLoader.load_threaded_get(target)


func _draw_art() -> void:
	# Ash drifting down through the dark.
	for a in _ash:
		var p: Vector2 = (a[0] as Vector2 / 2.0).round() * 2.0
		_art.draw_rect(Rect2(p, Vector2(2, 2)), Color(0.62, 0.6, 0.56, float(a[2])))
	# The red dot blinking beside LOADING.
	if fmod(_t, 1.2) < 0.7:
		_art.draw_rect(Rect2(LEFT, 574, 8, 8), MenuScreen.BLOOD)
	# The progress, scratched in chalk.
	var marks := int(_shown * MARKS + 0.001)
	var chalk := Color(MenuScreen.BONE, 0.85)
	for i in marks:
		var group := i / 5
		var k := i % 5
		var x := LEFT + group * 64.0 + k * 10.0
		if k < 4:
			var lean := float(_hash(i) % 3) * 2.0 - 2.0
			_chalk_line(Vector2(x, 610), Vector2(x + lean, 646), chalk, i)
		else:
			_chalk_line(Vector2(x - 44, 640), Vector2(x - 2, 614), chalk, i)


func _chalk_line(a: Vector2, b: Vector2, c: Color, seed_value: int) -> void:
	var steps := int(a.distance_to(b) / 2.0)
	for s in steps + 1:
		if _hash(seed_value * 97 + s) % 7 == 0:
			continue
		var p := (a.lerp(b, float(s) / steps) / 2.0).round() * 2.0
		_art.draw_rect(Rect2(p, Vector2(4, 2)), c)


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ ((n * 19349663) >> 3)
	return absi(x) & 0x7fffffff
