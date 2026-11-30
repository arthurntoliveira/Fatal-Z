extends Node
## The player profile, registered as the "Save" autoload: the player name, the
## last map played, the record on each map, and lifetime stats. A game is only
## written here when it ends (see Game.finish_game()).
##
## Stored in user://save.cfg (ConfigFile keeps the value types). Everything
## loaded is validated: unknown maps are dropped and missing keys get
## defaults, so a broken or old file never breaks the game. Profiles from the
## stage-based version (VERSION 1) keep the name and the lifetime kills and
## play time. Profiles from VERSION 2 (three difficulties) keep the HARD
## record of each map, the one difficulty the game has now.

signal changed

const PATH := "user://save.cfg"
const VERSION := 3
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
		## best[map_id] = {round, score, kills, time}
		"best": {},
		"lifetime": {"games": 0, "kills": 0, "rounds": 0, "best_round": 0, "play_time": 0.0},
	}


func has_profile() -> bool:
	return String(data.get("player_name", "")) != ""


func load_data() -> void:
	var raw := {}
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK and cfg.has_section("profile"):
		for key in cfg.get_section_keys("profile"):
			raw[key] = cfg.get_value("profile", key)
	data = _validate(raw)


func save() -> void:
	var cfg := ConfigFile.new()
	for key in data:
		cfg.set_value("profile", key, data[key])
	# Write to a temporary file first, so a crash mid-write never corrupts the save.
	var tmp := PATH + ".tmp"
	if cfg.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH))
	changed.emit()


## Erases the profile (debug / "new game").
func reset() -> void:
	data = defaults()
	save()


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
	if old_version >= 2 and best is Dictionary:
		for map_id in best:
			if not (String(map_id) in map_ids) or not (best[map_id] is Dictionary):
				continue
			var b: Variant = best[map_id]
			if old_version == 2:
				b = (best[map_id] as Dictionary).get(V2_HARD, {})
			if b is Dictionary and not (b as Dictionary).is_empty():
				d.best[String(map_id)] = {"round": maxi(int(b.get("round", 0)), 0),
					"score": maxi(int(b.get("score", 0)), 0), "kills": maxi(int(b.get("kills", 0)), 0),
					"time": maxf(float(b.get("time", 0.0)), 0.0)}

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
