class_name Difficulty
extends RefCounted
## The three difficulty levels, named after the heart monitor. Every system
## reads its multipliers from here (one table, no difficulty logic spread
## around the code).
##
##   enemy_hp       zombie health
##   enemy_damage   damage the player takes
##   enemy_count    how many zombies a stage sends (and how many at once)
##   enemy_speed    zombie walk speed
##   aggression     attack / special cooldown multiplier (lower = more aggressive)
##   window         on-beat hit windows (bigger = easier timing). Never tied to
##                  the song: the same song can be played at any difficulty.
##   score          score multiplier
##   reward         Fragments multiplier

const RESTING := 0
const ELEVATED := 1
const TACHYCARDIA := 2

const LEVELS: Array[Dictionary] = [
	{"id": "resting", "name": "RESTING",
		"about": "Forgiving timing, a slower and weaker horde. Smaller rewards.",
		"enemy_hp": 0.7, "enemy_damage": 0.6, "enemy_count": 0.75, "enemy_speed": 0.9,
		"aggression": 1.25, "window": 1.3, "score": 0.75, "reward": 0.7},
	{"id": "elevated", "name": "ELEVATED",
		"about": "The intended experience.",
		"enemy_hp": 1.0, "enemy_damage": 1.0, "enemy_count": 1.0, "enemy_speed": 1.0,
		"aggression": 1.0, "window": 1.0, "score": 1.0, "reward": 1.0},
	{"id": "tachycardia", "name": "TACHYCARDIA",
		"about": "Tight timing and a relentless, faster horde. Bigger scores and rewards.",
		"enemy_hp": 1.3, "enemy_damage": 1.3, "enemy_count": 1.25, "enemy_speed": 1.12,
		"aggression": 0.8, "window": 0.85, "score": 1.5, "reward": 1.6},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(i: int) -> Dictionary:
	return LEVELS[clampi(i, 0, LEVELS.size() - 1)]


static func value(i: int, key: String) -> float:
	return float(get_level(i).get(key, 1.0))
