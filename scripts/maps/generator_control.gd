extends Marker2D

@export var breaker := false


func _ready() -> void:
	add_to_group(&"interactables")


func interact_point() -> Vector2:
	return global_position


func interact_radius() -> float:
	return 44.0


func interact_prompt() -> Dictionary:
	var hub := NetGame.instance
	if not hub:
		return {}
	var grid := hub.power
	if breaker:
		return {"text": "THROW THE BREAKER"} if grid.stage == CityPower.Stage.REPAIRED else {}
	if grid.stage != CityPower.Stage.BROKEN:
		return {}
	if grid.collected.size() == CityPower.PART_NAMES.size():
		return {"text": "INSTALL THE PARTS  ·  REPAIR THE GENERATOR"}
	return {"text": grid.objective(), "info": true}


func interact(actor: Player) -> void:
	var hub := NetGame.instance
	if not hub or not hub.power.can_use(actor, interact_point(), interact_radius()):
		return
	if breaker:
		hub.power.switch_on()
	else:
		hub.power.repair()
