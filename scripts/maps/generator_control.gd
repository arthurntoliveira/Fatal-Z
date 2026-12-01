extends Marker2D
## The two controls of the factory generator (CityPower): the repair point,
## where the parts are installed by holding F (wrench clanks and sparks off
## the engine while it is held), and the breaker that switches the power on.

## Seconds F is held to install the parts.
const REPAIR_TIME := 2.6
## Seconds between wrench clanks while installing.
const CLANK := 0.32

@export var breaker := false

var _clank := 0.0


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
		return {"text": "INSTALL THE PARTS  ·  REPAIR THE GENERATOR", "hold": REPAIR_TIME}
	return {"text": grid.objective(), "info": true}


func interact(actor: Player) -> void:
	var hub := NetGame.instance
	if not hub or not hub.power.can_use(actor, interact_point(), interact_radius()):
		return
	if breaker:
		hub.power.switch_on()
	else:
		hub.power.repair()


## This copy's player holding F on the repair point: the wrench works on the
## engine.
func _process(delta: float) -> void:
	if breaker:
		return
	var interactor := get_tree().get_first_node_in_group(&"interactor") as Interactor
	if interactor == null or interactor.current() != self or interactor.hold_progress() <= 0.0:
		_clank = 0.0
		return
	_clank -= delta
	if _clank > 0.0:
		return
	_clank = CLANK * randf_range(0.8, 1.2)
	var engine := get_parent().get_node_or_null(^"DieselGenerator") as Node2D
	var at := (engine.global_position if engine else global_position) + Vector2(randf_range(-26.0, 26.0), randf_range(-40.0, -18.0))
	Sfx.play(&"wrench", -3.0, randf_range(0.85, 1.15), 0.0)
	WeaponFX.sparks(at, Vector2.UP.rotated(randf_range(-0.8, 0.8)), 8, 140.0, 0.35)
	if engine and engine.has_method(&"jolt"):
		engine.jolt()
	WeaponFX.flash_light(at, 0.8, 0.6, Color(1.0, 0.8, 0.45), 0.08)
	if randf() < 0.4:
		WeaponFX.dust(at, Vector2.UP, 2, 0.4)
	get_tree().call_group(&"player_camera", &"add_trauma", 0.06)
