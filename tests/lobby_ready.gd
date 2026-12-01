extends Node
## Launch two copies: -- --ready-host and -- --ready-client (host first).
## The lobby starts only when everyone is READY, after the countdown; after a
## game, PLAY AGAIN takes each player back to the lobby already ready, and
## the next game starts when the last one comes back.

var failures := 0
var checks := 0
var host := false
var started_at := Time.get_ticks_msec()


func _ready() -> void:
	host = "--ready-host" in OS.get_cmdline_user_args()
	# Scene changes would free this node: a stand-in becomes the current
	# scene, and this node stays on the root beside it.
	var stand_in := Node.new()
	get_tree().root.add_child.call_deferred(stand_in)
	(func() -> void: get_tree().current_scene = stand_in).call_deferred()
	_run.call_deferred()


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - started_at > 120000:
		check(false, "Lobby test timed out")
		_finish()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("LOBBY PASS: ", message)


func wait_for(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000.0
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


## Back in the lobby (through the loading screen, from a game).
func _in_lobby() -> bool:
	var scene := get_tree().current_scene
	return scene != null and String(scene.scene_file_path) == Game.LOBBY_SCENE


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _finish() -> void:
	print("LOBBY %s: %d passed, %d failed" % ["HOST" if host else "CLIENT", checks - failures, failures])
	Net.leave()
	get_tree().quit(1 if failures > 0 else 0)


func _run() -> void:
	if host:
		await _run_host()
	else:
		await _run_client()
	_finish()


func _run_host() -> void:
	check(Net.host() == "", "Host opens a game")
	Game.go(Game.LOBBY_SCENE)
	check(await wait_for(func() -> bool: return Net.players.size() == 2, 15.0), "Client joins the lobby")
	var client := 0
	for id in Net.players:
		if int(id) != 1:
			client = int(id)
	check(not Net.is_ready(1) and not Net.is_ready(client), "Nobody starts ready")
	Net.set_ready(true)
	await _wait(1.0)
	check(Net.is_ready(1) and Net.start_in < 0.0 and not Net.playing, "Host alone ready: no countdown")
	check(await wait_for(func() -> bool: return Net.start_in > 0.0, 8.0), "Everyone ready: the countdown starts")
	var t0 := Time.get_ticks_msec()
	check(await wait_for(func() -> bool: return Net.playing, 6.0), "The game starts after the countdown")
	check(Time.get_ticks_msec() - t0 > 2000, "It waited for the countdown")
	check(not Net.is_ready(1) and not Net.is_ready(client), "Nobody is ready any more once it starts")
	# The client goes back first (PLAY AGAIN); the host is still in the game.
	check(await wait_for(func() -> bool: return Net.is_ready(client), 10.0), "Client came back ready")
	await _wait(1.0)
	check(Net.playing and Net.start_in < 0.0, "Host still on the results: nothing starts")
	Net.play_again()
	check(await wait_for(_in_lobby, 20.0) and Net.is_ready(1), "PLAY AGAIN takes the host to the lobby, ready")
	check(await wait_for(func() -> bool: return Net.start_in > 0.0, 5.0), "Countdown once the host is back")
	check(await wait_for(func() -> bool: return Net.playing, 6.0), "The next game starts")
	await _wait(1.0)


func _run_client() -> void:
	await _wait(1.0)
	check(Net.join("127.0.0.1") == "", "Client connects")
	check(await wait_for(func() -> bool: return Net.players.size() == 2, 10.0), "Client is in the roster")
	Game.go(Game.LOBBY_SCENE)
	await _wait(2.0)
	Net.set_ready(true)
	check(await wait_for(func() -> bool: return Net.start_in > 0.0, 5.0), "Client sees the countdown")
	check(await wait_for(func() -> bool: return Net.playing, 6.0), "Client goes into the game")
	await _wait(2.0)
	# Game over, PLAY AGAIN.
	Net.play_again()
	check(await wait_for(_in_lobby, 20.0), "PLAY AGAIN takes the client to the lobby")
	check(await wait_for(func() -> bool: return Net.is_ready(Net.local_id()), 3.0), "The client is ready in the lobby")
	check(await wait_for(func() -> bool: return Net.playing, 40.0), "The next game starts for the client too")
	await _wait(1.0)
