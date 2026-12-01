class_name Interactor
extends Node
## "Press F to buy": finds the closest thing this copy's player can use (wall
## weapons, the Mystery Box, barricades, a downed teammate) and uses it when
## the interact action is pressed. The HUD shows prompt() and hold_progress().
##
## Usable things are in group "interactables" and implement:
##   interact_point() -> Vector2    where the player must stand near
##   interact_radius() -> float     how near
##   interact_prompt() -> Dictionary  {} = nothing to do right now; else
##                                  {"text": String, "price": int (0 = free),
##                                   "info": true (just shown, F does nothing),
##                                   "hold": seconds (F must be held that long)}
##                                  (seen from this copy's player)
##   interact(actor: Player) -> void   run by the host (NetGame.interact())

var _player: Player
var _current: Node
var _prompt := {}
var _hold := 0.0


func _ready() -> void:
	add_to_group(&"interactor")


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = NetGame.instance.local_player if NetGame.instance else null
	var before := _current
	_current = null
	_prompt = {}
	if is_instance_valid(_player) and _player.is_standing() and not _player.is_injecting():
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
	# Holding F (reviving): fills up while held next to the same thing.
	var need := float(_prompt.get("hold", 0.0))
	if need > 0.0 and _current == before and _player.controls_enabled and Input.is_action_pressed(&"interact"):
		_hold += delta
		if _hold >= need:
			_hold = 0.0
			_use()
	else:
		_hold = 0.0


## What the player can do right now ({} = nothing): {"text", "price", ...}.
func prompt() -> Dictionary:
	return _prompt


## The thing F would use right now (null = nothing).
func current() -> Node:
	return _current


## 0..1 while F is being held for a "hold" prompt (-1 when not holding).
func hold_progress() -> float:
	var need := float(_prompt.get("hold", 0.0))
	if need <= 0.0 or _hold <= 0.0:
		return -1.0
	return clampf(_hold / need, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if not is_instance_valid(_current) or not _player.controls_enabled:
		return
	get_viewport().set_input_as_handled()
	if float(_prompt.get("hold", 0.0)) > 0.0:
		return
	if bool(_prompt.get("info", false)):
		Sfx.play(&"ui_error", 0.0, 1.0, 0.0)
		return
	_use()


func _use() -> void:
	if NetGame.instance:
		NetGame.instance.interact(_current)
	else:
		_current.call(&"interact", _player)
