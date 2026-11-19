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


func _ready() -> void:
	add_to_group(&"perk_spots", true)
	var data := syringe_data()
	if not data.is_empty():
		glow_color = data.color
		_build_dispenser(data)
	if not Engine.is_editor_hint():
		add_to_group(&"interactables")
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
	_title = _make_label(String(data.name), 14, Vector2(-100, -91), data.color)
	_price = _make_label("SYRINGE  /  %d" % int(data.price), 12, Vector2(-100, -76), Color(0.91, 0.86, 0.74))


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


func _draw_dispenser() -> void:
	var tint := glow_color.lerp(Color.WHITE, _flash * 0.7)
	if not _powered:
		tint = Color("626961")
	_panel.draw_rect(Rect2(-12, -42, 24, 25), Color(0.025, 0.035, 0.05))
	_panel.draw_rect(Rect2(-11, -41, 22, 23), tint.darkened(0.7))
	for x in [-7, 0, 7]:
		_panel.draw_rect(Rect2(x - 2, -35, 4, 10), Color(0.75, 0.85, 0.85))
		_panel.draw_rect(Rect2(x - 1, -34, 2, 7), tint)
		_panel.draw_line(Vector2(x, -25), Vector2(x, -22), Color(0.9, 0.9, 0.8), 1.0)
		_panel.draw_rect(Rect2(x - 2, -38, 4, 2), tint.lightened(0.25))
	_panel.draw_rect(Rect2(-7, -12, 14, 3), Color(0.02, 0.02, 0.03))
	_panel.draw_rect(Rect2(-6, -12, 12, 1), tint)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _panel == null:
		return
	_flash = maxf(_flash - delta * 2.0, 0.0)
	_panel.queue_redraw()
	var player := NetGame.instance.local_player if NetGame.instance else null
	var near := is_instance_valid(player) and player.global_position.distance_to(interact_point()) < 150.0
	_title.visible = near
	_price.visible = near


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
	if player.has_perk(data.id):
		return {"text": "%s / ALREADY ACTIVE" % data.name, "price": 0, "info": true}
	return {"text": "SYRINGE: %s\n%s" % [data.name, data.about], "price": int(data.price)}


## The host validates distance, state, inventory and points before charging.
func interact(actor: Player) -> void:
	var hub := NetGame.instance
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	var data := syringe_data()
	if hub == null or director == null or not Net.is_host() or data.is_empty() or not is_instance_valid(actor):
		return
	if hub.power.stage != CityPower.Stage.ONLINE:
		return
	if not actor.is_standing() or not actor.controls_enabled or actor.is_injecting() \
			or actor.has_perk(data.id) or actor.global_position.distance_to(interact_point()) > purchase_radius:
		return
	if not director.spend(int(data.price), actor.peer_id):
		hub.to_owner(actor, &"feedback", [&"ui_error"])
		return
	hub.give_syringe(actor, data.id)
	hub.to_owner(actor, &"feedback", [&"ui_buy"])
	_dispense()
	if NetGame.online():
		_net_dispense.rpc()


func _dispense() -> void:
	_flash = 1.0
	if _badge:
		_badge.scale = Vector2.ONE
		create_tween().tween_property(_badge, "scale", Vector2.ONE * 0.8, 0.3)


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
	_powered = on
	$Glow.enabled = on
	$FloorHalo.enabled = on
	if _panel:
		_badge.visible = on
		_price.text = "SYRINGE  /  %d" % int(syringe_data().price) if on else "NO POWER"
		_panel.queue_redraw()
