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
##
## Multiplayer: T (pad d-pad up) asks the squad to pay for the thing in front
## when the player is short of points; Y (pad d-pad down) pays for a
## teammate's request (RoundDirector buy requests).

## Keys of the buy requests (added at start if the project has no such action).
const REQUEST_ACTIONS := {&"request_buy": [KEY_T, JOY_BUTTON_DPAD_UP],
	&"accept_request": [KEY_Y, JOY_BUTTON_DPAD_DOWN]}

var _player: Player
var _current: Node
var _prompt := {}
var _hold := 0.0


func _ready() -> void:
	add_to_group(&"interactor")
	add_actions()


## Adds the buy request actions if the project has none (the Settings
## autoload calls this first, so their keys can be changed too).
static func add_actions() -> void:
	for action in REQUEST_ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var key := InputEventKey.new()
		key.physical_keycode = REQUEST_ACTIONS[action][0]
		InputMap.action_add_event(action, key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = REQUEST_ACTIONS[action][1]
		InputMap.action_add_event(action, pad)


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


## True when T would ask the squad to pay for what F is showing.
func can_request() -> bool:
	var director := _director()
	return director != null and is_instance_valid(_current) and director.can_request(_current, _prompt)


func _director() -> RoundDirector:
	return get_tree().get_first_node_in_group(&"round_director") as RoundDirector


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or event.is_echo():
		return
	if is_instance_valid(_player) and _player.controls_enabled:
		if event.is_action_pressed(&"request_buy") and can_request():
			get_viewport().set_input_as_handled()
			_director().request_buy(_current, _prompt)
			return
		if event.is_action_pressed(&"accept_request") and _director():
			get_viewport().set_input_as_handled()
			_director().accept_request()
			return
	if not event.is_action_pressed(&"interact"):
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
