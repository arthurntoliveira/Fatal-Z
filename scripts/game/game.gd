extends Node
## Session state, registered as the "Game" autoload: the map picked for the
## next game, the stats of the game being played, the perks
## the player holds in it, and the game life cycle (start, finish once,
## retry, back to the menus). Scene changes go through here.
##
## Permanent data lives in Save (profile and records). Map data in MapCatalog,
## weapon rules in Arsenal, difficulty multipliers in Difficulty, round
## numbers in Rounds.

const NAME_SCENE := "res://scenes/ui/name_entry.tscn"
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const SOLO_SCENE := "res://scenes/ui/solo_menu.tscn"
const MULTI_SCENE := "res://scenes/ui/multiplayer_menu.tscn"
const LOBBY_SCENE := "res://scenes/ui/lobby.tscn"
const CREDITS_SCENE := "res://scenes/ui/credits.tscn"
const CONTROLS_SCENE := "res://scenes/ui/controls.tscn"
const SETTINGS_SCENE := "res://scenes/ui/settings.tscn"
const RUN_SCENE := "res://scenes/maps/city_playtest.tscn"
const RESULTS_SCENE := "res://scenes/ui/results.tscn"

## The modes that keep their own best runs (Save.data.best[mode]).
const SOLO := "solo"
const MULTIPLAYER := "multiplayer"

## Map of the next / current game.
var map: MapData
## Stats of the current game (see reset_stats()); last_result after it ends.
var stats := {}
var last_result := {}
## Mirror of the local player's syringe inventory (remote players own theirs).
var perks: Array[String] = []
## Solo: times the player got back up alone with RECOVERY this game.
var self_revives := 0

var _finished := true


func _ready() -> void:
	map = MapCatalog.get_map(String(Save.data.get("last_map", "")))


## A difficulty multiplier (the game has one difficulty, see Difficulty).
func diff(key: String) -> float:
	return Difficulty.value(key)


# --- Perks in the game ----------------------------------------------------------------

func has_perk(id: String) -> bool:
	return id in perks


## A number of a held perk (Perks params), or the default when the player does
## not have it.
## Solo: how many more times RECOVERY can get the player back up this game.
func self_revives_left() -> int:
	return maxi(Perks.SELF_REVIVES - self_revives, 0)


func perk_param(id: String, key: String, default: float) -> float:
	if not has_perk(id):
		return default
	return float(Perks.get_perk(id).params.get(key, default))


# --- Game life cycle ---------------------------------------------------------------

func start_game(map_to_play: MapData = map) -> void:
	map = map_to_play
	Save.data.last_map = map.id
	Save.save()
	_go(RUN_SCENE)


func reset_stats() -> void:
	_finished = false
	perks.clear()
	self_revives = 0
	stats = {"kills": 0, "score": 0, "points_earned": 0,
		"damage_dealt": 0.0, "shots_fired": 0, "shots_hit": 0, "time": 0.0,
		"round": 0, "boxes": 0, "bosses": 0, "barricades": 0}


static func accuracy(s: Dictionary) -> float:
	return float(s.shots_hit) / float(s.shots_fired) if int(s.shots_fired) > 0 else 0.0


## Ends the game once (the player died): records and lifetime stats. Calling
## it again returns the same result.
func finish_game() -> Dictionary:
	if _finished:
		return last_result
	_finished = true
	var result := stats.duplicate()
	result["score"] = roundi(float(stats.score) * diff("score"))
	result["accuracy"] = accuracy(stats)
	result["map"] = map.title
	result["map_id"] = map.id
	# Solo and multiplayer keep their own best runs. In multiplayer the round
	# is the team's and the score this player's own.
	result["multiplayer"] = Net.in_session()
	result["mode"] = mode()
	result["new_best"] = _record_best(result)
	var life: Dictionary = Save.data.lifetime
	life.games = int(life.games) + 1
	life.kills = int(life.kills) + int(stats.kills)
	life.rounds = int(life.rounds) + int(stats.round)
	life.best_round = maxi(int(life.best_round), int(stats.round))
	life.play_time = float(life.play_time) + float(stats.time)
	Save.save()
	last_result = result
	return result


## The mode of the current game: MULTIPLAYER in a session, else SOLO.
func mode() -> String:
	return MULTIPLAYER if Net.in_session() else SOLO


## Best run of a mode on a map ({} if none): {round, score, kills, time}.
func best_for(game_mode: String, map_id: String) -> Dictionary:
	var runs: Dictionary = Save.data.best.get(game_mode, {})
	return runs.get(map_id, {})


## Best run of a mode on any map ({} if none).
func best_run(game_mode: String) -> Dictionary:
	var top := {}
	var runs: Dictionary = Save.data.best.get(game_mode, {})
	for map_id in runs:
		if beats(runs[map_id], top):
			top = runs[map_id]
	return top


## A higher round wins; on the same round, the higher score. Anything beats
## no run at all.
static func beats(run: Dictionary, other: Dictionary) -> bool:
	return other.is_empty() or int(run.round) > int(other.get("round", 0)) \
		or (int(run.round) == int(other.get("round", 0)) and int(run.score) > int(other.get("score", 0)))


func _record_best(result: Dictionary) -> bool:
	if not beats(result, best_for(mode(), map.id)):
		return false
	if not Save.data.best.has(mode()):
		Save.data.best[mode()] = {}
	Save.data.best[mode()][map.id] = {"round": int(result.round), "score": int(result.score),
		"kills": int(result.kills), "time": float(result.time)}
	return true


func retry() -> void:
	Engine.time_scale = 1.0
	_go(RUN_SCENE)


## Back to the main menu (leaving the multiplayer session, if any).
func back_to_menu() -> void:
	Engine.time_scale = 1.0
	Net.leave()
	_go(MENU_SCENE)


func go(scene: String) -> void:
	Engine.time_scale = 1.0
	_go(scene)


## Heavy changes go through the loading screen: a game (the whole city), or a
## menu when the city behind the menus is not up (launching, back from a
## game). Between menus the change is instant.
func _go(scene: String) -> void:
	if scene == RUN_SCENE:
		var sub := String(map.subtitle).to_upper() if map else ""
		if Net.in_session():
			sub += ("   ·   " if sub != "" else "") + "MULTIPLAYER"
		LoadingScreen.open(get_tree(), scene, map.title if map else "", sub)
	elif not MenuBackdrop.is_ready():
		LoadingScreen.open(get_tree(), scene, "", "HOW LONG CAN YOU LAST?", true, true)
	else:
		get_tree().change_scene_to_file(scene)
