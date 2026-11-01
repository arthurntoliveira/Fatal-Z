extends Node
## Permanent progression, registered as the "Save" autoload: the player name,
## Fragments, unlocked weapons / perks / stages, the equipped loadout, the
## last choices in the menus, best results per stage and difficulty, and
## lifetime stats. Run data is never stored here until a run is finished
## (see Game.finish_run()).
##
## Stored in user://save.cfg (ConfigFile keeps the value types). Everything
## loaded is validated: unknown ids are dropped, missing keys get defaults,
## starter items are always unlocked, so a broken or old file never breaks the
## game. Results from the old prototype file (user://progress.cfg) are carried
## over the first time.
##
## Other systems read and change "data" through Currency, Unlocks and Game,
## then call save().

signal changed

const PATH := "user://save.cfg"
const OLD_PATH := "user://progress.cfg"
const VERSION := 1

var data := {}


func _ready() -> void:
	load_data()


func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"player_name": "",
		"fragments": 0,
		"unlocked_weapons": [Arsenal.starter_weapon("primary"), Arsenal.starter_weapon("secondary")],
		"unlocked_perks": Arsenal.starter_perks(),
		"completed_stages": [],
		"loadout": {
			"primary": Arsenal.starter_weapon("primary"),
			"secondary": Arsenal.starter_weapon("secondary"),
			"perks": _perk_slots(Arsenal.starter_perks()),
		},
		"last_stage": "",
		"difficulty": Difficulty.ELEVATED,
		"best": {},
		"lifetime": {"runs": 0, "wins": 0, "kills": 0, "fragments_earned": 0, "play_time": 0.0},
	}


func has_profile() -> bool:
	return String(data.get("player_name", "")) != ""


func load_data() -> void:
	var raw := {}
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in cfg.get_section_keys("profile") if cfg.has_section("profile") else []:
			raw[key] = cfg.get_value("profile", key)
	else:
		raw = _migrate_old()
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
	d.fragments = maxi(int(raw.get("fragments", 0)), 0)
	d.difficulty = clampi(int(raw.get("difficulty", d.difficulty)), 0, Difficulty.count() - 1)
	d.last_stage = String(raw.get("last_stage", ""))

	var weapons: Array = d.unlocked_weapons
	for w in _as_array(raw.get("unlocked_weapons", [])):
		if not Arsenal.weapon_entry(int(w)).is_empty() and not (int(w) in weapons):
			weapons.append(int(w))
	var perks: Array = d.unlocked_perks
	for p in _as_array(raw.get("unlocked_perks", [])):
		if not Arsenal.perk(String(p)).is_empty() and not (String(p) in perks):
			perks.append(String(p))
	var stage_ids := []
	for s in StageCatalog.all():
		stage_ids.append(s.id)
	for s in _as_array(raw.get("completed_stages", [])):
		if String(s) in stage_ids and not (String(s) in d.completed_stages):
			d.completed_stages.append(String(s))

	var lo: Dictionary = raw.get("loadout", {}) if raw.get("loadout", {}) is Dictionary else {}
	var primary := int(lo.get("primary", d.loadout.primary))
	if primary in weapons and Arsenal.weapon_entry(primary).get("slot") == "primary":
		d.loadout.primary = primary
	var secondary := int(lo.get("secondary", d.loadout.secondary))
	if secondary in weapons and Arsenal.weapon_entry(secondary).get("slot") == "secondary":
		d.loadout.secondary = secondary
	var equipped: Array = []
	for p in _as_array(lo.get("perks", d.loadout.perks)).slice(0, Arsenal.PERK_SLOTS):
		equipped.append(String(p) if (String(p) in perks and not (String(p) in equipped)) else "")
	d.loadout.perks = _perk_slots(equipped)

	var best: Variant = raw.get("best", {})
	if best is Dictionary:
		for stage_id in best:
			if String(stage_id) in stage_ids and best[stage_id] is Dictionary:
				d.best[String(stage_id)] = best[stage_id]
	var life: Variant = raw.get("lifetime", {})
	if life is Dictionary:
		for key in d.lifetime:
			d.lifetime[key] = maxf(float(life.get(key, 0)), 0.0) if key == "play_time" else maxi(int(life.get(key, 0)), 0)
	return d


## Exactly PERK_SLOTS entries ("" = empty slot).
func _perk_slots(list: Array) -> Array:
	var out: Array = []
	for i in Arsenal.PERK_SLOTS:
		out.append(String(list[i]) if i < list.size() else "")
	return out


func _as_array(v: Variant) -> Array:
	return v if v is Array else []


## The prototype kept settings and best scores per song in progress.cfg; the
## best score of the hospital song becomes the hospital best.
func _migrate_old() -> Dictionary:
	var raw := {}
	var cfg := ConfigFile.new()
	if cfg.load(OLD_PATH) != OK:
		return raw
	raw["difficulty"] = int(cfg.get_value("settings", "difficulty", Difficulty.ELEVATED))
	var best := {}
	for stage in StageCatalog.all():
		# Only stages open from the start existed in the prototype.
		if stage.unlock_after != "":
			continue
		var old: Variant = cfg.get_value("best", stage.song_id, {})
		if old is Dictionary and not old.is_empty():
			var diff := 0
			for i in Difficulty.count():
				if Difficulty.get_level(i).name == String(old.get("difficulty", "")):
					diff = i
			best[stage.id] = {str(diff): {"score": int(old.get("points", 0)), "rank": String(old.get("rank", "D")),
				"completed": false}}
	raw["best"] = best
	return raw
