@tool
class_name PerkSpot
extends Marker2D
## Marks the location of a future Perk machine.
## For now the black soda machine is only a visual marker.
## No gameplay: it only stores the spot data for future use.

## Unique id of the spot (e.g. "perk_gas_station").
@export var spot_id: StringName = &""
## Human-readable name of the point of interest.
@export var display_name: String = ""
## Glow color that identifies the spot in the scene.
@export var glow_color: Color = Color(1.0, 0.3, 0.3):
	set(value):
		glow_color = value
		_apply_color()


func _ready() -> void:
	add_to_group(&"perk_spots", true)
	_apply_color()


func _apply_color() -> void:
	if not is_node_ready():
		return
	var glow := get_node_or_null(^"Glow") as PointLight2D
	if glow:
		glow.color = glow_color
	var halo := get_node_or_null(^"FloorHalo") as PointLight2D
	if halo:
		halo.color = glow_color
