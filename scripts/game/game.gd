extends Node
## Session state, registered as the "Game" autoload: the stage and difficulty
## picked for the next run, the stats of the run being played, and the run
## life cycle (start, finish once, retry, back to the menus). Scene changes go
## through here.
##
## Permanent data lives elsewhere: Save (profile), Currency (Fragments),
## Unlocks (owned items and the loadout), Arsenal (equipment data),
## Difficulty (multipliers), StageCatalog (stages).

const NAME_SCENE := "res://scenes/ui/name_entry.tscn"
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const STAGES_SCENE := "res://scenes/ui/stage_selection.tscn"
const LOADOUT_SCENE := "res://scenes/ui/loadout_menu.tscn"
const ARSENAL_SCENE := "res://scenes/ui/arsenal_menu.tscn"
const CREDITS_SCENE := "res://scenes/ui/credits.tscn"
const RUN_SCENE := "res://scenes/maps/city_playtest.tscn"
const RESULTS_SCENE := "res://scenes/ui/results.tscn"

## Stage of the next / current run.
var stage: StageData
## Stats of the current run (see reset_stats()); last_result after it ends.
var stats := {}
var last_result := {}

var _songs: Array[Dictionary] = []
var _finished := true


func _ready() -> void:
	_songs = SongLibrary.songs()
	stage = StageCatalog.get_stage(String(Save.data.get("last_stage", "")))
	if stage and not Unlocks.stage_unlocked(stage):
		stage = StageCatalog.all()[0]


func _exit_tree() -> void:
	_songs.clear()


func songs() -> Array[Dictionary]:
	return _songs


func song() -> Dictionary:
	return stage.song() if stage else (_songs[0] if not _songs.is_empty() else {})


var difficulty: int:
	get:
		return int(Save.data.get("difficulty", Difficulty.ELEVATED))
	set(value):
		Save.data.difficulty = clampi(value, 0, Difficulty.count() - 1)
		Save.save()


func difficulty_data() -> Dictionary:
	return Difficulty.get_level(difficulty)


func diff(key: String) -> float:
	return Difficulty.value(difficulty, key)


# --- Equipment in the run ------------------------------------------------------------

func has_perk(id: String) -> bool:
	return id in Unlocks.equipped_perks()


## A number of an equipped perk (Arsenal.PERKS params), or the default when the
## perk is not equipped.
func perk_param(id: String, key: String, default: float) -> float:
	if not has_perk(id):
		return default
	return float(Arsenal.perk(id).params.get(key, default))


## Damage multiplier of a weapon (starters are weaker), 1 for others.
func weapon_power(index: int) -> float:
	return float(Arsenal.weapon_entry(index).get("power", 1.0))


func weapon_beat_bonus(index: int, grade: Beat.Grade) -> float:
	var e := Arsenal.weapon_entry(index)
	match grade:
		Beat.Grade.PERFECT:
			return float(e.get("perfect", 1.5))
		Beat.Grade.GOOD:
			return float(e.get("good", 1.25))
	return 1.0


## Applies the difficulty and the equipped perks to the rhythm systems.
func apply_run_modifiers() -> void:
	Beat.window_scale = diff("window") * perk_param("perfect_pitch", "window_mult", 1.0)
	Frenzy.drain_scale = perk_param("encore", "drain_mult", 1.0)


# --- Run life cycle --------------------------------------------------------------

func start_run(stage_to_play: StageData = stage) -> void:
	stage = stage_to_play
	Save.data.last_stage = stage.id
	Save.save()
	Beat.stop_song(0.4)
	_go(RUN_SCENE)


func reset_stats() -> void:
	_finished = false
	stats = {"perfect": 0, "good": 0, "miss": 0, "kills": 0, "points": 0, "damage_dealt": 0.0,
		"shots_fired": 0, "shots_hit": 0, "max_tier": 0, "high_frenzy_time": 0.0, "time": 0.0,
		"progress": 0.0}


## Ends the run once: rank, Fragments, best score and lifetime stats. Calling
## it again (retry, menu) returns the same result without paying twice.
func finish_run(completed: bool) -> Dictionary:
	if _finished:
		return last_result
	_finished = true
	var first_clear := completed and not Unlocks.stage_completed(stage.id)
	var result := stats.duplicate()
	result.points = roundi(float(stats.points) * diff("score"))
	result["completed"] = completed
	result["rank"] = Rewards.rank(stats, completed)
	result["rhythm"] = Rewards.rhythm(stats)
	result["accuracy"] = Rewards.accuracy(stats)
	result["fragments"] = Rewards.fragments(result, stage, difficulty, completed, first_clear)
	result["first_clear"] = first_clear
	result["stage"] = stage.title
	result["stage_id"] = stage.id
	result["difficulty"] = difficulty_data().name
	result["new_best"] = _record_best(result)
	if completed:
		Unlocks.complete_stage(stage.id)
	var life: Dictionary = Save.data.lifetime
	life.runs = int(life.runs) + 1
	life.wins = int(life.wins) + (1 if completed else 0)
	life.kills = int(life.kills) + int(stats.kills)
	life.play_time = float(life.play_time) + float(stats.time)
	Currency.add(int(result.fragments))   # also saves
	Save.save()
	last_result = result
	return result


## Best result of a stage at a difficulty ({} if none).
func best_for(stage_id: String, level: int) -> Dictionary:
	var per_stage: Dictionary = Save.data.best.get(stage_id, {})
	return per_stage.get(str(level), {})


func _record_best(result: Dictionary) -> bool:
	var old := best_for(stage.id, difficulty)
	var better: bool = old.is_empty() or int(result.points) > int(old.get("score", 0)) \
		or (bool(result.completed) and not bool(old.get("completed", false)))
	if not better:
		return false
	if not Save.data.best.has(stage.id):
		Save.data.best[stage.id] = {}
	Save.data.best[stage.id][str(difficulty)] = {"score": int(result.points), "rank": String(result.rank),
		"completed": bool(result.completed), "time": float(result.time)}
	return true


func retry() -> void:
	Engine.time_scale = 1.0
	_go(RUN_SCENE)


func back_to_menu() -> void:
	Engine.time_scale = 1.0
	_go(MENU_SCENE)


func go(scene: String) -> void:
	Engine.time_scale = 1.0
	_go(scene)


func _go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)
