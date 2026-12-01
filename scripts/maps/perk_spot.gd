@tool
class_name PerkSpot
extends Marker2D
## Syringe vending machine. Walk to the dispenser and press F to purchase.
## Existing map markers select their syringe through Perks.SPOT_PERKS;
## perk_id can override that choice in the editor.

## Unique id of the spot (e.g. "perk_gas_station").
@export var spot_id: StringName = &""
## Human-readable name of the point of interest.
@export var display_name: String = ""
@export var perk_id: String = ""
@export var purchase_radius: float = 72.0
## Glow color that identifies the spot in the scene.
@export var glow_color: Color = Color(1.0, 0.3, 0.3):
	set(value):
		glow_color = value
		_apply_color()

var _badge: Sprite2D
var _panel: Node2D
var _title: Label
var _price: Label
var _flash := 0.0
var _powered := true
var _t := 0.0
## Seconds since the power-on wave reached this machine (CityPower.boot_lit()).
var _boot := INF
## Seconds since the last purchase (the syringe drops into the tray).
var _dispense_t := INF
## The mains hum of the machine while it has power.
var _hum: LoopSound


func _ready() -> void:
	add_to_group(&"perk_spots", true)
	var data := syringe_data()
	if not data.is_empty():
		glow_color = data.color
		_build_dispenser(data)
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")
		_hum = LoopSound.make(&"machine_hum", 220.0, 0.0, false)
		_hum.position = Vector2(0, -30)
		add_child(_hum)
		if NetGame.instance:
			set_powered(NetGame.instance.power.stage == CityPower.Stage.ONLINE)
	_apply_color()


func syringe_data() -> Dictionary:
	return Perks.get_perk(perk_id if perk_id != "" else String(Perks.SPOT_PERKS.get(String(spot_id), "")))


func _build_dispenser(data: Dictionary) -> void:
	_panel = Node2D.new()
	_panel.name = "SyringeDispenser"
	_panel.z_index = 1
	_panel.draw.connect(_draw_dispenser)
	add_child(_panel)
	_badge = Sprite2D.new()
	_badge.texture = Perks.icon(data.id)
	_badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_badge.position = Vector2(0, -52)
	_badge.scale = Vector2.ONE * 0.8
	_panel.add_child(_badge)
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_badge.material = unshaded
	# Name and price, for laying out the map in the editor only: in the game
	# the prompt at the bottom of the screen says both.
	_title = _make_label(String(data.name), 14, Vector2(-100, -91), data.color)
	_price = _make_label("SYRINGE  ·  %d" % int(data.price), 12, Vector2(-100, -76), Color(0.91, 0.86, 0.74))


func _make_label(text: String, font_size: int, at: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.custom_minimum_size.x = 200
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = 4
	settings.outline_color = Color(0.02, 0.02, 0.04)
	label.label_settings = settings
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	label.material = unshaded
	label.visible = Engine.is_editor_hint()
	_panel.add_child(label)
	return label


func _lit() -> bool:
	return _powered and not _sold_out() and CityPower.boot_lit(_boot, get_instance_id())


## Solo: RECOVERY got the player back up as many times as it can this game
## (Perks.SELF_REVIVES); the machine goes dark and sells no more.
func _sold_out() -> bool:
	# In the editor the autoloads (Net, Game) are placeholders.
	if Engine.is_editor_hint():
		return false
	return syringe_data().get("id", "") == "adrenaline" and not NetGame.online() \
		and Game.self_revives_left() <= 0


## Three vials of the syringe color (bubbling while powered), a status light,
## and the tray the bought syringe drops into.
func _draw_dispenser() -> void:
	var lit := _lit()
	var tint := glow_color.lerp(Color.WHITE, _flash * 0.7)
	if not lit:
		tint = Color("626961")
	_panel.draw_rect(Rect2(-12, -42, 24, 25), Color(0.025, 0.035, 0.05))
	_panel.draw_rect(Rect2(-11, -41, 22, 23), tint.darkened(0.7))
	# The bought vial empties, then refills from the bottom.
	var refill := clampf((_dispense_t - 0.5) / 1.2, 0.0, 1.0)
	for i in 3:
		var x: int = [-7, 0, 7][i]
		_panel.draw_rect(Rect2(x - 2, -35, 4, 10), Color(0.75, 0.85, 0.85))
		var level := 7.0 if i != 1 else roundf(7.0 * refill)
		if level > 0.0:
			_panel.draw_rect(Rect2(x - 1, -27 - level, 2, level), tint)
		if lit and level >= 3.0:
			# A bubble rises through the liquid now and then.
			var k := fposmod(_t * 0.9 + i * 0.37, 1.0)
			var by := -28.0 - roundf(k * (level - 1.0))
			_panel.draw_rect(Rect2(x - 1 + (int(_t * 2.0 + i) % 2), by, 1, 1), tint.lightened(0.6))
		_panel.draw_line(Vector2(x, -25), Vector2(x, -22), Color(0.9, 0.9, 0.8), 1.0)
		_panel.draw_rect(Rect2(x - 2, -38, 4, 2), tint.lightened(0.25))
	# Status light: slow blink of the color when ready, dim red without power.
	var led := tint.lightened(0.5) if fposmod(_t, 1.6) < 1.2 else tint.darkened(0.3)
	if not lit:
		led = Color("5a2a26") if fposmod(_t, 2.0) < 1.0 else Color("3a2522")
	_panel.draw_rect(Rect2(8, -41, 2, 2), led)
	_panel.draw_rect(Rect2(-7, -12, 14, 3), Color(0.02, 0.02, 0.03))
	_panel.draw_rect(Rect2(-6, -12, 12, 1), tint)
	# The bought syringe drops from the middle vial into the tray, then fades.
	if _dispense_t < 1.4:
		var fall := clampf(_dispense_t / 0.35, 0.0, 1.0)
		var y := roundf(lerpf(-24.0, -11.0, fall * fall))
		var a := 1.0 - smoothstep(0.9, 1.4, _dispense_t)
		_panel.draw_rect(Rect2(-4, y - 1, 8, 3), Color(0.02, 0.02, 0.03, a))
		_panel.draw_rect(Rect2(-3, y, 4, 1), Color(glow_color, a))
		_panel.draw_rect(Rect2(1, y, 2, 1), Color(0.75, 0.85, 0.85, a))
		_panel.draw_rect(Rect2(-6, y, 2, 1), Color(0.9, 0.95, 0.95, a))


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _panel == null:
		return
	_t += delta
	_boot += delta
	_dispense_t += delta
	_flash = maxf(_flash - delta * 2.0, 0.0)
	var lit := _lit()
	if _hum and _hum.on != lit:
		_hum.on = lit
	$Glow.visible = lit
	$FloorHalo.visible = lit
	_badge.visible = lit
	# The badge is a backlit sign on top of the machine: steady, with now and
	# then the stutter of an old tube.
	var stutter := fposmod(_t + float(get_instance_id() % 997) * 0.013, 6.5)
	var dim := stutter < 0.3 and int(stutter * 26.0) % 3 == 0
	_badge.self_modulate = Color.WHITE.lerp(glow_color.lightened(0.6), 0.3 + _flash * 0.5) \
		* (Color(0.45, 0.45, 0.45) if dim else Color.WHITE)
	_panel.queue_redraw()


func interact_point() -> Vector2:
	return global_position + Vector2(0, 18)


func interact_radius() -> float:
	return purchase_radius


func interact_prompt() -> Dictionary:
	var data := syringe_data()
	var player := NetGame.instance.local_player if NetGame.instance else null
	if data.is_empty() or player == null:
		return {}
	if NetGame.instance.power.stage != CityPower.Stage.ONLINE:
		return CityPower.LOCKED_PROMPT
	if _sold_out():
		return {"text": "%s  ·  EMPTY" % data.name, "price": 0, "info": true}
	if player.has_perk(data.id):
		return {"text": "%s  ·  ALREADY ACTIVE" % data.name, "price": 0, "info": true}
	var about: String = data.about
	if not NetGame.online() and data.has("about_solo"):
		about = "%s  ·  %d LEFT" % [data.about_solo, Game.self_revives_left()]
	return {"text": "%s SYRINGE  ·  %s" % [data.name, about], "price": int(data.price)}


## The host validates distance, state, inventory and points before charging.
func interact(actor: Player) -> void:
	var hub := NetGame.instance
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	var data := syringe_data()
	if hub == null or director == null or not Net.is_host() or data.is_empty() or not is_instance_valid(actor):
		return
	if hub.power.stage != CityPower.Stage.ONLINE or _sold_out():
		return
	if not actor.is_standing() or not actor.controls_enabled or actor.is_injecting() \
			or actor.has_perk(data.id) or actor.global_position.distance_to(interact_point()) > purchase_radius:
		return
	if not director.spend(int(data.price), actor.peer_id):
		hub.to_owner(actor, &"feedback", [&"ui_error"])
		return
	hub.give_syringe(actor, data.id)
	_dispense()
	if NetGame.online():
		_net_dispense.rpc()


func _dispense() -> void:
	_flash = 1.0
	Sfx.play_at(&"vend", global_position + Vector2(0, -24))
	_dispense_t = 0.0
	WeaponFX.flash_light(global_position + Vector2(0, -32), 1.4, 1.2, glow_color, 0.4)
	if _badge:
		_badge.scale = Vector2.ONE * 1.15
		create_tween().tween_property(_badge, "scale", Vector2.ONE * 0.8, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


@rpc("authority", "call_remote", "reliable")
func _net_dispense() -> void:
	_dispense()


func _apply_color() -> void:
	if not is_node_ready():
		return
	var glow := get_node_or_null(^"Glow") as PointLight2D
	if glow:
		glow.color = glow_color
	var halo := get_node_or_null(^"FloorHalo") as PointLight2D
	if halo:
		halo.color = glow_color


func set_powered(on: bool) -> void:
	# Switched on during a game: it flickers to life when the wave gets here.
	if on and not _powered and is_inside_tree() and not Engine.is_editor_hint():
		_boot = -CityPower.wave_delay(get_tree(), global_position)
	elif not on:
		_boot = INF
	_powered = on
	$Glow.enabled = on
	$FloorHalo.enabled = on
	if _panel:
		_badge.visible = on
		_panel.queue_redraw()
