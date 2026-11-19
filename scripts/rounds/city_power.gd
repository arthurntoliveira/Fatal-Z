class_name CityPower
extends Node
## Shared by everyone in one match. Only the host advances the objective.

signal changed

enum Stage { BROKEN, REPAIRED, ONLINE }
enum Part { FUSE, WIRING, BELT, FILTER }
const PART_NAMES := ["FUSE", "WIRING LOOM", "DRIVE BELT", "FUEL FILTER"]
const LOCKED_PROMPT := {"text": "NO POWER / RESTORE THE FACTORY GENERATOR", "info": true}

var stage := Stage.BROKEN
var collected := PackedInt32Array()


func objective() -> String:
	if stage == Stage.ONLINE:
		return ""
	if stage == Stage.REPAIRED:
		return "SWITCH ON FACTORY POWER"
	if collected.size() == PART_NAMES.size():
		return "REPAIR THE FACTORY GENERATOR"
	return "GENERATOR PARTS   %d / %d" % [collected.size(), PART_NAMES.size()]


func can_use(actor: Player, point: Vector2, radius: float) -> bool:
	if not Net.is_host() or not get_parent().is_started or not is_instance_valid(actor):
		return false
	if not actor.is_standing() or not actor.controls_enabled or actor.is_injecting() \
			or actor.global_position.distance_to(point) > radius:
		return false
	var areas := get_tree().get_first_node_in_group(&"map_areas") as MapAreas
	return areas == null or areas.is_open(point)


func collect(part: Part) -> void:
	if not Net.is_host() or stage != Stage.BROKEN or part in collected:
		return
	collected.append(part)
	_publish("%s FOUND  /  %d OF %d" % [PART_NAMES[part], collected.size(), PART_NAMES.size()])


func repair() -> void:
	if not Net.is_host() or stage != Stage.BROKEN or collected.size() != PART_NAMES.size():
		return
	stage = Stage.REPAIRED
	_publish("GENERATOR REPAIRED  /  USE THE BREAKER")


func switch_on() -> void:
	if not Net.is_host() or stage != Stage.REPAIRED:
		return
	stage = Stage.ONLINE
	_publish("POWER ONLINE  /  SYRINGES AND INFESTOR READY")


func _publish(message: String) -> void:
	changed.emit()
	if Net.in_session():
		sync_state.rpc(stage, collected)
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	if director:
		director.announce(message, Color("e5c781"))


@rpc("authority", "call_remote", "reliable")
func sync_state(current_stage: Stage, parts: PackedInt32Array) -> void:
	stage = current_stage
	collected = parts.duplicate()
	changed.emit()
