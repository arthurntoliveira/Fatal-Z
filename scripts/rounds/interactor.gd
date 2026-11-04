class_name Interactor
extends Node
## "Press F to buy": finds the closest thing the player can use (wall weapons,
## the Mystery Box) and uses it when the interact action is pressed. The HUD
## shows prompt().
##
## Usable things are in group "interactables" and implement:
##   interact_point() -> Vector2    where the player must stand near
##   interact_radius() -> float     how near
##   interact_prompt() -> Dictionary  {} = nothing to do right now; else
##                                  {"text": String, "price": int (0 = free)}
##   interact() -> void

var _player: Player
var _current: Node
var _prompt := {}


func _ready() -> void:
	add_to_group(&"interactor")


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Player
	_current = null
	_prompt = {}
	if not is_instance_valid(_player) or _player.is_dead():
		return
	var best := INF
	for n in get_tree().get_nodes_in_group(&"interactables"):
		var d: float = _player.global_position.distance_to(n.call(&"interact_point"))
		if d > float(n.call(&"interact_radius")) or d >= best:
			continue
		var p: Dictionary = n.call(&"interact_prompt")
		if p.is_empty():
			continue
		best = d
		_current = n
		_prompt = p


## What the player can do right now ({} = nothing): {"text", "price"}.
func prompt() -> Dictionary:
	return _prompt


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if is_instance_valid(_current):
		_current.call(&"interact")
		get_viewport().set_input_as_handled()
