extends CanvasLayer
## Weapon HUD (bottom right): gun icon, name, ammo (magazine / reserve) and
## the controls.
## Listens to the WeaponHolder signals.

const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
const RUST := Color(0.86, 0.47, 0.18)
const AlienUpgrade := preload("res://scripts/weapons/alien_upgrade.gd")

@export var holder_path: NodePath = ^"../AimPivot"

var _icon: TextureRect
var _name: Label
var _ammo: Label
var _index: Label
var _box: VBoxContainer
var _pop: Tween
var _reloading := false
var _t := 0.0
var _last_ammo := -1
var _ammo_tween: Tween


func _ready() -> void:
	_build()
	var holder := get_node_or_null(holder_path)
	if holder:
		holder.weapon_changed.connect(_on_weapon_changed)
		holder.ammo_changed.connect(_on_ammo_changed)
		holder.reload_changed.connect(_on_reload_changed)
		if holder.data:
			_on_weapon_changed(holder.data)
			_on_ammo_changed(holder.current_ammo(), holder.data.mag, holder.current_reserve())


func _process(delta: float) -> void:
	_t += delta
	if _reloading:
		_ammo.modulate.a = 0.55 + 0.45 * sin(_t * 12.0)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_right = -28
	_box.offset_bottom = -22
	_box.add_theme_constant_override("separation", 2)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_box)

	_icon = TextureRect.new()
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.custom_minimum_size = Vector2(192, 64)
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_END
	_icon.pivot_offset = Vector2(96, 32)
	_box.add_child(_icon)

	_name = _label(30, BONE)
	_box.add_child(_name)
	_ammo = _label(40, Color.WHITE)
	_box.add_child(_ammo)
	_index = _label(20, BONE_DIM)
	_box.add_child(_index)
	var hint := _label(20, BONE_DIM)
	hint.text = "LMB shoot  ·  SPACE slide  ·  RMB aim  ·  R reload  ·  V melee  ·  Q / E switch  ·  F buy  ·  ESC pause"
	_box.add_child(hint)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.shadow_size = 0
	ls.outline_color = Color(0.02, 0.02, 0.04, 0.9)
	ls.shadow_size = 0
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _on_weapon_changed(data: Dictionary) -> void:
	_last_ammo = -1
	var atlas := AtlasTexture.new()
	atlas.atlas = data.texture
	atlas.region = Rect2(data.used)
	_icon.texture = atlas
	_icon.material = AlienUpgrade.material() if bool(data.get("alien", false)) else null
	# Whole-number zoom, so every art pixel is the same size on screen.
	var used: Vector2 = Rect2(data.used).size
	var zoom := maxf(1.0, minf(floorf(192.0 / used.x), floorf(64.0 / used.y)))
	_icon.custom_minimum_size = used * zoom
	_icon.size = used * zoom
	_icon.pivot_offset = used * zoom / 2.0
	_name.text = String(data.name).to_upper()
	_name.label_settings.font_color = AlienUpgrade.COLOR if bool(data.get("alien", false)) else BONE
	var h := get_node_or_null(holder_path)
	var count: int = h.slots.size() if h else 1
	var at: int = h.slot + 1 if h else 1
	_index.text = "%s  ·  %d / %d" % [String(data.type).replace("_", "-").to_upper(), at, count]
	if _pop:
		_pop.kill()
	_icon.scale = Vector2(0.6, 0.6)
	_icon.modulate.a = 0.0
	_pop = create_tween().set_parallel()
	_pop.tween_property(_icon, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop.tween_property(_icon, "modulate:a", 1.0, 0.12)


func _on_ammo_changed(ammo: int, magazine: int, reserve: int) -> void:
	if _reloading:
		return
	_ammo.text = "%d / %d" % [ammo, reserve] if ammo > 0 or reserve > 0 else "NO AMMO"
	_ammo.label_settings.font_color = RUST if ammo == 0 else (Color(1.0, 0.85, 0.6) if ammo <= magazine / 4.0 else Color.WHITE)
	# Each shot punches the counter; a full magazine (reload done) flashes it.
	if ammo < _last_ammo:
		_punch_ammo(1.18 if ammo > 0 else 1.35, RUST if ammo == 0 else Color(1.0, 0.95, 0.8))
	elif ammo == magazine and _last_ammo >= 0 and ammo > _last_ammo:
		_punch_ammo(1.25, Color(1.0, 0.9, 0.55))
	_last_ammo = ammo


func _punch_ammo(size: float, flash: Color) -> void:
	if _ammo_tween:
		_ammo_tween.kill()
	_ammo.pivot_offset = _ammo.size * Vector2(1.0, 0.5)
	_ammo.scale = Vector2.ONE * size
	_ammo.self_modulate = flash * 1.6
	_ammo_tween = create_tween().set_parallel()
	_ammo_tween.tween_property(_ammo, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ammo_tween.tween_property(_ammo, "self_modulate", Color.WHITE, 0.2)


func _on_reload_changed(reloading: bool) -> void:
	_reloading = reloading
	_ammo.modulate.a = 1.0
	if reloading:
		_ammo.text = "RELOADING"
		_ammo.label_settings.font_color = RUST
