@tool
class_name PerkSpot
extends Marker2D
## A perk machine in the city (the black soda machine with a colored glow).
## The perk machines are not in the game yet (see Perks), so for now they are set
## dressing: they light up the street corners. The marker keeps its id and
## name for level design.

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
