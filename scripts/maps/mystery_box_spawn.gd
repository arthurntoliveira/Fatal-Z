@tool
class_name MysteryBoxSpawn
extends Marker2D
## Marks a possible Mystery Box spawn location.
## There is no box model yet: the node only draws the area (2x1 tiles)
## where it will appear. No gameplay.

## Unique id of the spot (e.g. "box_plaza").
@export var spot_id: StringName = &""
## Human-readable name of the point of interest.
@export var display_name: String = ""
## Spot where the box appears at the start of a match.
@export var is_initial_spawn: bool = false


func _ready() -> void:
	add_to_group(&"mystery_box_spawns", true)
