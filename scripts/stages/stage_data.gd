class_name StageData
extends Resource
## One stage of Fatal Beat: a song, a place in the city and the encounters the
## Stage Director plays along the song. New stages are new .tres files in
## res://data/stages/ (StageCatalog finds them); no code changes needed.
##
## Encounters are keyed by the section names of the song (songs.json:
## intro, verse, build, chorus, bridge, breakdown, drop, outro). Each one may
## set:
##   intensity   0..1, how hard the music pushes (spawn pace and zombies at once)
##   mix         {kind: weight} of the zombies that come out
##   mini_boss   true = a bigger tank joins once when the section starts
## Sections missing from "encounters" use DEFAULT_ENCOUNTERS.

const DEFAULT_ENCOUNTERS := {
	"intro": {"intensity": 0.25, "mix": {"walker": 1.0}},
	"verse": {"intensity": 0.5, "mix": {"walker": 1.0, "leaper": 0.2}},
	"build": {"intensity": 0.7, "mix": {"walker": 1.0, "leaper": 0.35, "spitter": 0.15}},
	"chorus": {"intensity": 1.0, "mix": {"walker": 1.0, "leaper": 0.35, "spitter": 0.25, "tank": 0.05}},
	"drop": {"intensity": 1.0, "mix": {"walker": 1.0, "leaper": 0.4, "spitter": 0.3, "tank": 0.08}},
	"bridge": {"intensity": 0.45, "mix": {"walker": 1.0, "spitter": 0.3}},
	"breakdown": {"intensity": 0.55, "mix": {"walker": 1.0, "spitter": 0.35, "tank": 0.1}, "mini_boss": true},
	"outro": {"intensity": 0.4, "mix": {"walker": 1.0, "leaper": 0.25}},
}

@export var id: String = ""
@export var title: String = ""
## Short line under the title.
@export var subtitle: String = ""
@export_multiline var description: String = ""
## Song id: a file name in res://assets/music/.
@export var song_id: String = ""
## Order in the stage list.
@export var order: int = 0
## Stage that must be completed to unlock this one ("" = open from the start).
@export var unlock_after: String = ""
## City prop shown as the stage picture (see city_props.gd).
@export var preview_prop: String = "hosp_main"

@export_group("Place")
## Building the run starts from, and the offset from its base (world px).
## Empty building = start_position is used as is (world px).
@export var start_building: String = "hosp_main_01"
@export var start_offset: Vector2 = Vector2(14, 44)
@export var start_position: Vector2 = Vector2.ZERO

@export_group("Encounters")
@export var encounters: Dictionary = {}
## Spawn pressure of the whole stage (multiplies the music pacing).
@export var pace: float = 1.0
## Most mini-bosses (breakdown tanks) a stage sends, and how far into the
## stage the first one may come (0..1).
@export var mini_boss_limit: int = 2
@export var mini_boss_after: float = 0.25
## Zombie health grows from 1x to this by the end of the song.
@export var health_ramp: float = 1.4

@export_group("Boss")
@export var boss_kind: String = "boss"
@export var boss_name: String = "THE HEADLINER"
## Section index (in the first pass of the song) where the boss arrives;
## -1 = the last section. The song keeps looping during the fight.
@export var boss_section: int = -1
## Boss health multiplier (on top of the difficulty).
@export var boss_health: float = 1.0

@export_group("Rewards")
## Fragments for completing the stage at ELEVATED, before performance bonuses.
@export var reward_base: int = 150


## Encounter for a section name (falls back to the defaults).
func encounter(section_name: String) -> Dictionary:
	if encounters.has(section_name):
		var e: Dictionary = DEFAULT_ENCOUNTERS.get(section_name, DEFAULT_ENCOUNTERS["verse"]).duplicate()
		e.merge(encounters[section_name], true)
		return e
	return DEFAULT_ENCOUNTERS.get(section_name, DEFAULT_ENCOUNTERS["verse"])


## The song entry of this stage (SongLibrary), or the first song available
## ({} when assets/music/ has none).
func song() -> Dictionary:
	var songs := Game.songs()
	for s in songs:
		if s.id == song_id:
			return s
	if songs.is_empty():
		push_error("No songs in res://assets/music/: add at least one.")
		return {}
	return songs[0]
