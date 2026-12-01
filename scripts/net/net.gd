extends Node
## The multiplayer session, registered as the "Net" autoload: hosting and
## joining games on the local network (LAN, or a virtual LAN such as Radmin
## VPN), the players in the session and finding open games.
##
## - The host runs the game (zombies, rounds, points, the Mystery Box...) and
##   the others follow it; every player moves and shoots their own character
##   (see NetGame). Up to MAX_PLAYERS players.
## - The lobby starts the game when every player in it is READY (after a
##   START_DELAY countdown, run by the host). After a game each player picks
##   PLAY AGAIN (back to the lobby, ready: play_again()) or the main menu.
## - Transport: ENet on PORT (UDP). The host may need to allow Godot through
##   the Windows firewall the first time.
## - Finding games: the host shouts "here is a game" (a UDP broadcast) every
##   second on DISCOVERY_PORT, to the whole network and to every virtual
##   network it is on (Radmin addresses are 26.x.x.x); browse() lists them.
##   Joining by IP works too (join()).
##
## Outside a session the game is offline: multiplayer.get_unique_id() is 1 and
## the local player is the host of its own solo game, so the game code does
## not need two paths.
##
## Command line (testing several copies on one PC; after "--"):
##   --mp-host            host a game right away (the lobby opens)
##   --mp-join=IP         join the game at IP right away
##   --mp-name=NAME       player name for this copy
##   --mp-autostart=N     the host starts the game when N players are in

signal players_changed
signal games_changed
## Joining: connected and accepted by the host (the lobby can open).
signal joined
## Joining failed, or the session ended (host gone, kicked, ...).
signal session_ended(reason: String)
## The host changed the map in the lobby.
signal settings_changed

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 4
## Bumped when the network messages change: other versions cannot join.
const PROTOCOL := 6
const GAME_ID := "fatal-z"
const BROADCAST_EVERY := 1.0
## A game not heard of for this long leaves the list.
const GAME_TIMEOUT := 3.5
## Seconds from everyone being ready to the game starting.
const START_DELAY := 3.0
## A connection silent for this long is lost (ms).
const TIMEOUT_MIN_MS := 4000
const TIMEOUT_MAX_MS := 8000

## peer id -> {"name": String, "ready": bool}
var players := {}
## Games found on the network: "ip" -> {"ip", "name", "map", "players", "max",
## "playing", "seen"}
var games := {}
## Map id picked in the lobby (the host decides).
var map_id := ""
## True while the game (not the lobby) is being played.
var playing := false
## Why the last session ended (shown by the menus), then cleared.
var last_error := ""
## Seconds until the game starts (everyone is ready), -1 when not counting.
var start_in := -1.0

var _session := false
var _hosting := false
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_t := 0.0
var _args := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"


## Closing the game: the others are told right away (not after a time-out).
func _exit_tree() -> void:
	leave()


func _process(delta: float) -> void:
	if _hosting and not playing:
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = BROADCAST_EVERY
			_broadcast()
		_update_countdown(delta)
	elif _session and start_in > 0.0:
		start_in = maxf(start_in - delta, 0.0)
	if _listener:
		_listen()


# --- Session -----------------------------------------------------------------------

## True in a multiplayer session (lobby or game), host or not.
func in_session() -> bool:
	return _session


## True when this copy runs the game: the host, or any offline (solo) game.
func is_host() -> bool:
	return not _session or multiplayer.is_server()


func local_id() -> int:
	return multiplayer.get_unique_id()


## Name of a player in the session (the profile name offline).
func player_name(id: int) -> String:
	if players.has(id):
		return String(players[id].name)
	return local_name()


func local_name() -> String:
	var n := String(_args.get("mp-name", ""))
	if n == "":
		n = String(Save.data.get("player_name", "PLAYER"))
	return n.to_upper()


## Peer ids in the session, sorted (the host first); [1] offline.
func ids() -> Array[int]:
	var out: Array[int] = []
	if not _session:
		out.append(1)
		return out
	for id in players:
		out.append(int(id))
	out.sort()
	return out


## Opens a game on this computer. "" on success, else the reason.
func host() -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return "COULD NOT OPEN PORT %d (ALREADY HOSTING?)" % PORT
	multiplayer.multiplayer_peer = peer
	_session = true
	_hosting = true
	playing = false
	players = {1: {"name": local_name(), "ready": false}}
	if map_id == "":
		map_id = Game.map.id if Game.map else MapCatalog.all()[0].id
	_open_beacon()
	stop_browsing()
	players_changed.emit()
	return ""


## Connects to the game at ip. joined or session_ended follows.
func join(ip: String) -> String:
	leave()
	ip = ip.strip_edges()
	if not ip.is_valid_ip_address():
		return "NOT A VALID IP ADDRESS"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		return "COULD NOT CONNECT"
	multiplayer.multiplayer_peer = peer
	_session = true
	_hosting = false
	playing = false
	players = {}
	return ""


## Leaves the session (or stops hosting it): back to offline.
func leave() -> void:
	if _beacon:
		_beacon.close()
		_beacon = null
	_hosting = false
	_session = false
	playing = false
	start_in = -1.0
	players = {}
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## Host: changes the map of the lobby for everyone.
func set_settings(new_map: String) -> void:
	if not is_host():
		return
	map_id = new_map
	_settings.rpc(map_id)
	settings_changed.emit()


## Host: everyone goes into the game (no one is ready any more after it).
func start_game() -> void:
	if not (is_host() and _session):
		return
	start_in = -1.0
	for id in players:
		players[id]["ready"] = false
	_start.rpc(map_id, players)


## Whether a player in the session is ready to start.
func is_ready(id: int) -> bool:
	return bool(players.get(id, {}).get("ready", false))


## Everyone in the session is ready.
func all_ready() -> bool:
	if players.is_empty():
		return false
	for id in players:
		if not is_ready(int(id)):
			return false
	return true


## This player is (or is not) ready to start. The host keeps the list.
func set_ready(on: bool) -> void:
	if not _session:
		return
	if multiplayer.is_server():
		_apply_ready(1, on)
	else:
		_ask_ready.rpc_id(1, on)


## After a game: back to the lobby, already ready, to wait for the others.
func play_again() -> void:
	if not _session:
		return
	playing = false
	Game.go(Game.LOBBY_SCENE)
	set_ready(true)


@rpc("any_peer", "call_remote", "reliable")
func _ask_ready(on: bool) -> void:
	if multiplayer.is_server():
		_apply_ready(multiplayer.get_remote_sender_id(), on)


func _apply_ready(id: int, on: bool) -> void:
	if not players.has(id):
		return
	players[id]["ready"] = on
	_roster.rpc(players)
	players_changed.emit()


## Host, in the lobby: counts down once everyone is ready (and stops if
## someone is not any more, or someone joins), then starts.
func _update_countdown(delta: float) -> void:
	if not all_ready():
		if start_in >= 0.0:
			start_in = -1.0
			_countdown.rpc(-1.0)
		return
	if start_in < 0.0:
		start_in = START_DELAY
		_countdown.rpc(start_in)
		players_changed.emit()
	start_in -= delta
	if start_in <= 0.0:
		start_game()


@rpc("authority", "call_remote", "reliable")
func _countdown(seconds: float) -> void:
	start_in = seconds
	players_changed.emit()


func arg(key: String, default := "") -> String:
	return String(_args.get(key, default))


@rpc("authority", "call_remote", "reliable")
func _settings(new_map: String) -> void:
	map_id = new_map
	settings_changed.emit()


@rpc("authority", "call_local", "reliable")
func _start(new_map: String, roster: Dictionary) -> void:
	map_id = new_map
	players = roster
	playing = true
	start_in = -1.0
	Game.start_game(MapCatalog.get_map(map_id))



# --- Joining handshake --------------------------------------------------------------

func _on_connected() -> void:
	# Notice a host that vanished (closed the game, lost the connection) in
	# seconds, not half a minute.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(1):
		enet.get_peer(1).set_timeout(0, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	_register.rpc_id(1, local_name(), PROTOCOL)


@rpc("any_peer", "call_remote", "reliable")
func _register(player: String, protocol: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var reason := ""
	if protocol != PROTOCOL:
		reason = "THE HOST HAS ANOTHER VERSION OF THE GAME"
	elif playing:
		reason = "THAT GAME HAS ALREADY STARTED"
	elif players.size() >= MAX_PLAYERS:
		reason = "THAT GAME IS FULL"
	if reason != "":
		_rejected.rpc_id(id, reason)
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
				(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id))
		return
	players[id] = {"name": _unique_name(player.strip_edges().left(16).to_upper()), "ready": false}
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		enet.get_peer(id).set_timeout(0, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	_welcome.rpc_id(id, map_id)
	_roster.rpc(players)
	players_changed.emit()


func _unique_name(n: String) -> String:
	if n == "":
		n = "PLAYER"
	var taken := []
	for p in players.values():
		taken.append(String(p.name))
	var out := n
	var k := 2
	while out in taken:
		out = "%s %d" % [n, k]
		k += 1
	return out


@rpc("authority", "call_remote", "reliable")
func _welcome(new_map: String) -> void:
	map_id = new_map
	joined.emit()


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	_end(reason)


@rpc("authority", "call_remote", "reliable")
func _roster(roster: Dictionary) -> void:
	players = roster
	players_changed.emit()


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not players.has(id):
		return
	players.erase(id)
	_roster.rpc(players)
	players_changed.emit()


func _on_connection_failed() -> void:
	_end("COULD NOT REACH THE HOST")


func _on_server_disconnected() -> void:
	_end("THE HOST LEFT THE GAME")


func _end(reason: String) -> void:
	var was_playing := playing
	leave()
	last_error = reason
	session_ended.emit(reason)
	if was_playing or get_tree().current_scene == null \
			or not String(get_tree().current_scene.scene_file_path).ends_with("multiplayer_menu.tscn"):
		Game.go(Game.MULTI_SCENE)


# --- Finding games -------------------------------------------------------------------

## Starts listening for games on the network (games / games_changed).
func browse() -> void:
	if _listener:
		return
	_listener = PacketPeerUDP.new()
	if _listener.bind(DISCOVERY_PORT) != OK:
		push_warning("Net: cannot listen for games on port %d." % DISCOVERY_PORT)
		_listener = null
	games.clear()
	games_changed.emit()


func stop_browsing() -> void:
	if _listener:
		_listener.close()
		_listener = null
	games.clear()


func _listen() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	while _listener.get_available_packet_count() > 0:
		var bytes := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		var info: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not (info is Dictionary) or String(info.get("game", "")) != GAME_ID:
			continue
		if int(info.get("protocol", 0)) != PROTOCOL:
			continue
		info["ip"] = ip
		info["seen"] = now
		changed = changed or not games.has(ip) or int(games[ip].players) != int(info.players) \
			or bool(games[ip].playing) != bool(info.playing)
		games[ip] = info
	for ip in games.keys():
		if now - float(games[ip].seen) > GAME_TIMEOUT:
			games.erase(ip)
			changed = true
	if changed:
		games_changed.emit()


func _open_beacon() -> void:
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon_t = 0.0


func _broadcast() -> void:
	if _beacon == null:
		return
	var m := MapCatalog.get_map(map_id)
	var info := {"game": GAME_ID, "protocol": PROTOCOL, "name": local_name(),
		"map": m.title if m else map_id, "players": players.size(), "max": MAX_PLAYERS,
		"playing": playing}
	var bytes := JSON.stringify(info).to_utf8_buffer()
	for address in broadcast_addresses():
		_beacon.set_dest_address(address, DISCOVERY_PORT)
		_beacon.put_packet(bytes)


## Where the beacon is sent: the whole network, and the broadcast address of
## every network this computer is on (Radmin VPN: 26.255.255.255).
func broadcast_addresses() -> Array[String]:
	var out: Array[String] = ["255.255.255.255"]
	for ip in local_ips():
		var p := ip.split(".")
		var b := "26.255.255.255" if p[0] == "26" else "%s.%s.%s.255" % [p[0], p[1], p[2]]
		if not (b in out):
			out.append(b)
	return out


## IPv4 addresses of this computer (no loopback), Radmin (26.x) first: the
## ones to tell friends.
func local_ips() -> Array[String]:
	var out: Array[String] = []
	for ip in IP.get_local_addresses():
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		if ip.begins_with("26."):
			out.push_front(ip)
		else:
			out.append(ip)
	return out
