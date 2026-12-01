extends Node
## The player profile, registered as the "Save" autoload: the player name, the
## last map played, the best run on each map in each mode (solo and
## multiplayer), and lifetime stats. A game is only written here when it ends
## (see Game.finish_game()).
##
## Stored in user://save.cfg (ConfigFile keeps the value types). Everything
## loaded is validated: unknown maps are dropped and missing keys get
## defaults, so a broken or old file never breaks the game. Profiles from the
## stage-based version (VERSION 1) keep the name and the lifetime kills and
## play time. Older records were solo only: VERSION 3 ones are kept as solo
## best runs, and from VERSION 2 (three difficulties) the HARD record of each
## map, the one difficulty the game has now.

signal changed

const PATH := "user://save.cfg"
## The last good save, kept beside it (read when the save cannot be).
const BACKUP := "user://save.cfg.bak"
const VERSION := 4
## The modes that keep best runs (Game.SOLO, Game.MULTIPLAYER).
const MODES := ["solo", "multiplayer"]
## In VERSION 2 records were per difficulty; HARD was level 2.
const V2_HARD := "2"

var data := {}


func _ready() -> void:
	load_data()


func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"player_name": "",
		"last_map": "",
		## Last address typed in MULTIPLAYER > JOIN BY IP.
		"last_ip": "",
		## best[mode][map_id] = {round, score, kills, time}, mode in MODES
		"best": {"solo": {}, "multiplayer": {}},
		"lifetime": {"games": 0, "kills": 0, "rounds": 0, "best_round": 0, "play_time": 0.0},
	}


func has_profile() -> bool:
	return String(data.get("player_name", "")) != ""


func load_data() -> void:
	var raw := _read(PATH)
	# Unreadable or cut short (another copy of the game writing it right
	# then, a crash): the last good one.
	if String(raw.get("player_name", "")) == "" and FileAccess.file_exists(BACKUP):
		var backup := _read(BACKUP)
		if String(backup.get("player_name", "")) != "":
			raw = backup
	data = _validate(raw)


func _read(path: String) -> Dictionary:
	var raw := {}
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK and cfg.has_section("profile"):
		for key in cfg.get_section_keys("profile"):
			raw[key] = cfg.get_value("profile", key)
	return raw


## Writes the profile. Never puts an empty profile over one that has a
## player (only reset() does that on purpose). Two copies of the game on one
## computer (testing multiplayer) each write through a temporary file of
## their own, and the good save is kept as BACKUP first.
func save(allow_empty := false) -> void:
	if not has_profile() and not allow_empty and String(_read(PATH).get("player_name", "")) != "":
		push_warning("Save: not writing an empty profile over a player's save.")
		return
	var cfg := ConfigFile.new()
	for key in data:
		cfg.set_value("profile", key, data[key])
	var tmp := "%s.%d.tmp" % [PATH, OS.get_process_id()]
	if cfg.save(tmp) != OK:
		return
	var file := ProjectSettings.globalize_path(PATH)
	if FileAccess.file_exists(PATH) and String(_read(PATH).get("player_name", "")) != "":
		DirAccess.copy_absolute(file, ProjectSettings.globalize_path(BACKUP))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), file)
	changed.emit()


## Erases the profile (debug / "new game").
func reset() -> void:
	data = defaults()
	save(true)


# --- Validation --------------------------------------------------------------------

func _validate(raw: Dictionary) -> Dictionary:
	var d := defaults()
	d.player_name = String(raw.get("player_name", "")).strip_edges().left(16)
	var ip := String(raw.get("last_ip", "")).strip_edges()
	d.last_ip = ip if ip.is_valid_ip_address() else ""
	var map_ids := []
	for m in MapCatalog.all():
		map_ids.append(m.id)
	d.last_map = String(raw.get("last_map", ""))
	if not (d.last_map in map_ids):
		d.last_map = ""

	var old_version := int(raw.get("version", VERSION))
	var best: Variant = raw.get("best", {})
	if best is Dictionary:
		if old_version == 2 or old_version == 3:
			_read_runs(best, d.best.solo, map_ids, V2_HARD if old_version == 2 else "")
		elif old_version >= 4:
			for mode in MODES:
				var runs: Variant = (best as Dictionary).get(mode, {})
				if runs is Dictionary:
					_read_runs(runs, d.best[mode], map_ids, "")

	var life: Variant = raw.get("lifetime", {})
	if life is Dictionary:
		for key in d.lifetime:
			if key == "play_time":
				d.lifetime[key] = maxf(float(life.get(key, 0.0)), 0.0)
			else:
				d.lifetime[key] = maxi(int(life.get(key, 0)), 0)
		if old_version < 2:
			d.lifetime.games = maxi(int(life.get("runs", 0)), 0)
	return d


## Copies the valid best runs of src (map_id -> run) into dst. With level,
## each map holds runs per difficulty and only that level is kept.
func _read_runs(src: Dictionary, dst: Dictionary, map_ids: Array, level: String) -> void:
	for map_id in src:
		var b: Variant = src[map_id]
		if not (String(map_id) in map_ids) or not (b is Dictionary):
			continue
		if level != "":
			b = (b as Dictionary).get(level, {})
		if b is Dictionary and not (b as Dictionary).is_empty():
			dst[String(map_id)] = {"round": maxi(int(b.get("round", 0)), 0),
				"score": maxi(int(b.get("score", 0)), 0), "kills": maxi(int(b.get("kills", 0)), 0),
				"time": maxf(float(b.get("time", 0.0)), 0.0)}
