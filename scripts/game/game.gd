extends Node
## Session state, registered as the "Game" autoload: the map and difficulty
## picked for the next game, the stats of the game being played, the perks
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
const RUN_SCENE := "res://scenes/maps/city_playtest.tscn"
const RESULTS_SCENE := "res://scenes/ui/results.tscn"

## Map of the next / current game.
var map: MapData
## Stats of the current game (see reset_stats()); last_result after it ends.
var stats := {}
var last_result := {}
## Mirror of the local player's syringe inventory (remote players own theirs).
var perks: Array[String] = []

var _finished := true


func _ready() -> void:
	map = MapCatalog.get_map(String(Save.data.get("last_map", "")))


## The difficulty of the next / current game: the saved one, or in a
## multiplayer session the one the host picked (Net.difficulty).
var difficulty: int:
	get:
		if Net.in_session():
			return clampi(Net.difficulty, 0, Difficulty.count() - 1)
		return int(Save.data.get("difficulty", Difficulty.MEDIUM))
	set(value):
		Save.data.difficulty = clampi(value, 0, Difficulty.count() - 1)
		Save.save()


func difficulty_data() -> Dictionary:
	return Difficulty.get_level(difficulty)


func diff(key: String) -> float:
	return Difficulty.value(difficulty, key)


# --- Perks in the game ----------------------------------------------------------------

func has_perk(id: String) -> bool:
	return id in perks


## A number of a held perk (Perks params), or the default when the player does
## not have it.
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
	result["difficulty"] = difficulty_data().name
	# Records are for solo games; multiplayer games count in the lifetime stats.
	result["multiplayer"] = Net.in_session()
	result["new_best"] = false if Net.in_session() else _record_best(result)
	var life: Dictionary = Save.data.lifetime
	life.games = int(life.games) + 1
	life.kills = int(life.kills) + int(stats.kills)
	life.rounds = int(life.rounds) + int(stats.round)
	life.best_round = maxi(int(life.best_round), int(stats.round))
	life.play_time = float(life.play_time) + float(stats.time)
	Save.save()
	last_result = result
	return result


## Best game on a map at a difficulty ({} if none): {round, score, kills, time}.
func best_for(map_id: String, level: int) -> Dictionary:
	var per_map: Dictionary = Save.data.best.get(map_id, {})
	return per_map.get(str(level), {})


## A higher round wins; on the same round, the higher score.
func _record_best(result: Dictionary) -> bool:
	var old := best_for(map.id, difficulty)
	var better: bool = old.is_empty() or int(result.round) > int(old.get("round", 0)) \
		or (int(result.round) == int(old.get("round", 0)) and int(result.score) > int(old.get("score", 0)))
	if not better:
		return false
	if not Save.data.best.has(map.id):
		Save.data.best[map.id] = {}
	Save.data.best[map.id][str(difficulty)] = {"round": int(result.round), "score": int(result.score),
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


func _go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)
