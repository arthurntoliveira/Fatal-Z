@tool
extends Node2D
## An industrial weapon cradle colonized by living alien tissue.

const Upgrade := preload("res://scripts/weapons/alien_upgrade.gd")
const RADIUS := 66.0
const INK := Color("20262b")
const STEEL := Color("58645f")
const RIM := Color("899083")
const RUST := Color("8e6149")
var _time := 0.0
var _flash := 0.0
var _preview_weapon := -1
var _powered := true
## Seconds since the power-on wave reached it (CityPower.boot_lit()).
var _boot := INF
## Something alive breathing and bubbling in the tank, while it has power.
var _gurgle: LoopSound
@onready var _preview: Sprite2D = $WeaponPreview
@onready var _glow: PointLight2D = $Glow
@onready var _caption: Label = $Caption


func _ready() -> void:
	# Name and price, for laying out the map in the editor only: in the game
	# the prompt at the bottom of the screen says both.
	_caption.text = "INFESTOR\n%d" % Upgrade.PRICE
	_caption.visible = Engine.is_editor_hint()
	add_to_group(&"weapon_upgrade_machines", true)
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")
		_gurgle = LoopSound.make(&"infestor_loop", 300.0, 0.0, false)
		_gurgle.position = Vector2(0, -70)
		add_child(_gurgle)
	_update_preview(Arsenal.STARTER)
	if not Engine.is_editor_hint() and NetGame.instance:
		set_powered(NetGame.instance.power.stage == CityPower.Stage.ONLINE)


func set_powered(on: bool) -> void:
	if on and not _powered and is_inside_tree() and not Engine.is_editor_hint():
		_boot = -CityPower.wave_delay(get_tree(), global_position)
	elif not on:
		_boot = INF
	_powered = on
	_glow.enabled = on
	_preview.visible = on
	queue_redraw()


func _lit() -> bool:
	return _powered and CityPower.boot_lit(_boot, get_instance_id())


func _process(delta: float) -> void:
	_time += delta
	_boot += delta
	_flash = maxf(_flash - delta * 1.5, 0.0)
	_glow.energy = 0.7 + sin(_time * 2.6) * 0.12 + _flash * 1.4
	var lit := _lit()
	if _gurgle and _gurgle.on != lit:
		_gurgle.on = lit
	_glow.visible = lit
	_preview.visible = lit
	# The infested gun floats in the fluid of the chamber.
	_preview.position = Vector2(0, -70 + roundf(sin(_time * 1.7) * 2.0))
	_preview.self_modulate = Color.WHITE.lerp(Upgrade.CORE, _flash * 0.8)
	var actor := NetGame.instance.local_player if NetGame.instance else null
	if is_instance_valid(actor):
		var holder := actor.aim_pivot as WeaponHolder
		if holder and holder.index != _preview_weapon:
			_update_preview(holder.index)
	queue_redraw()


func _update_preview(weapon: int) -> void:
	_preview_weapon = weapon
	var data := WeaponCatalog.get_weapon(weapon)
	_preview.texture = Upgrade.texture(weapon)
	_preview.offset = -Rect2(data.used).get_center().round()
	# Whole-number zoom (like the HUD icon) so every art pixel stays square.
	_preview.scale = Vector2.ONE * maxf(1.0, floorf(minf(54.0 / data.used.size.x, 32.0 / data.used.size.y)))
	_preview.material = Upgrade.material()


func interact_point() -> Vector2:
	return global_position + Vector2(0, 34)


func interact_radius() -> float:
	return RADIUS


func interact_prompt() -> Dictionary:
	var actor := NetGame.instance.local_player if NetGame.instance else null
	if not is_instance_valid(actor):
		return {}
	if NetGame.instance.power.stage != CityPower.Stage.ONLINE:
		return CityPower.LOCKED_PROMPT
	var holder := actor.aim_pivot as WeaponHolder
	if holder == null or holder.slots.is_empty():
		return {}
	if holder.is_alien_upgraded():
		return {"text": "INFESTOR  ·  THIS GUN IS ALREADY INFESTED", "info": true, "price": 0}
	return {"text": "INFEST %s  ·  2X DAMAGE" % String(holder.data.name).to_upper(), "price": Upgrade.PRICE}


func interact(actor: Player, weapon_context := Vector2i(-1, -1)) -> void:
	var hub := NetGame.instance
	if hub == null or not Net.is_host() or not is_instance_valid(actor):
		return
	if not actor.is_standing() or not actor.controls_enabled or actor.is_injecting() \
			or actor.global_position.distance_to(interact_point()) > RADIUS:
		return
	if hub.buy_weapon_upgrade(actor, weapon_context):
		_wake()
		if NetGame.online():
			_net_wake.rpc()


@rpc("authority", "call_remote", "reliable")
func _net_wake() -> void:
	_wake()


## A purchase: the tissue clenches, the chamber flares and spits spores.
func _wake() -> void:
	_flash = 1.0
	Sfx.play_at(&"alien_upgrade", global_position + Vector2(0, -70))
	var chamber := global_position + Vector2(0, -70)
	WeaponFX.sparks(chamber, Vector2.ZERO, 16, 110.0, 0.5, Upgrade.COLOR)
	WeaponFX.sparks(global_position + Vector2(0, -116), Vector2.UP, 8, 80.0, 0.45, Upgrade.CORE)
	WeaponFX.shockwave(chamber, 70.0, Upgrade.COLOR, Upgrade.CORE, 0.4)
	WeaponFX.flash_light(chamber, 2.2, 2.4, Upgrade.COLOR, 0.6)


func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	var lit := _lit()
	var pulse := 0.6 + 0.25 * sin(_time * 2.6) + _flash * 0.3
	if not lit:
		pulse = 0.22
	# The tissue squirms (harder right after a purchase); still without power.
	var squirm := (1.0 + _flash * 2.0) if lit else 0.0
	# Two short steel feet sit directly in the sand.
	_rect(-28, -3, 58, 6, Color("262321", 0.35))
	for x in [-26, 16]:
		_rect(x, -2, 10, 6, INK)
		_rect(x + 1, 0, 8, 2, STEEL)
	_rect(-29, -56, 58, 56, INK)
	_rect(-28, -55, 56, 53, STEEL)
	_rect(-28, -55, 1, 51, RIM)
	_rect(23, -53, 4, 49, Color("35433e"))
	# Angled cap, pipes and old yellow safety paint.
	_rect(-27, -64, 54, 10, INK)
	_rect(-25, -63, 50, 6, RIM)
	_rect(-25, -60, 50, 3, STEEL)
	for x in [-24, 19]:
		_rect(x, -58, 5, 48, INK)
		_rect(x, -57, 2, 46, Color("737c70"))
		_rect(x + 2, -31, 2, 9, RUST)
	# Recessed chamber, purple membranes and luminous fluid columns.
	_rect(-19, -53, 38, 36, INK)
	_rect(-17, -51, 34, 32, Color("30253d"))
	_rect(-15, -49, 30, 27, Color("1b172c"))
	for x in [-16, 13]:
		_rect(x, -48, 3, 26, Color("573564"))
		_rect(x + 1, -46, 1, 20, Upgrade.COLOR * pulse)
		if lit:
			# Bubbles rising through the fluid columns.
			for b in 2:
				var k := fposmod(_time * 0.55 + b * 0.5 + x * 0.013, 1.0)
				_rect(x + 1, -27 - roundf(k * 18.0), 1, 1, Upgrade.CORE)
	_rect(-17, -22, 34, 3, Color("694275"))
	_rect(-15, -22, 30, 1, Upgrade.CORE * pulse)
	# Living tissue spills around the containment window, never over the icon.
	for side in [-1, 1]:
		var points := PackedVector2Array([Vector2(side * 25, -54), Vector2(side * 21, -48),
			Vector2(side * 23, -40), Vector2(side * 20, -32), Vector2(side * 24, -25),
			Vector2(side * 21, -16), Vector2(side * 25, -8)])
		for i in range(1, points.size() - 1):
			points[i].x += roundf(sin(_time * 2.3 + i * 1.3 + side) * 0.9 * squirm)
		draw_polyline(points, Color("38223f"), 4.0)
		draw_polyline(points, Color("a45bb0") * pulse, 1.0)
		_rect(side * 23 - 1, -43, 3, 4, Color("7c468e"))
		_rect(side * 23, -42, 1, 1, Upgrade.CORE * pulse)
	# Lower control panel and a pulsing bio-reactor lens.
	_rect(-17, -15, 24, 11, INK)
	_rect(-16, -14, 22, 9, Color("414b45"))
	for x in [-13, -8, -3]:
		_rect(x, -12, 3, 2, Color("949b7c"))
		_rect(x, -8, 2, 1, RUST)
	_rect(10, -14, 8, 9, INK)
	_rect(11, -12, 6, 5, Color("80499d"))
	_rect(13, -11, 2, 3, Upgrade.CORE * pulse)
	# Chipped paint exposes rust along the steel edges.
	for point in [Vector2(-26, -51), Vector2(20, -60), Vector2(-14, -56), Vector2(25, -18), Vector2(-23, -5)]:
		_rect(point.x, point.y, 3, 1, RUST)
		_rect(point.x, point.y + 1, 1, 2, Color("a77a56"))
