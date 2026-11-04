class_name Difficulty
extends RefCounted
## The three difficulty levels. Every system reads its multipliers from here
## (one table, no difficulty logic spread around the code).
##
##   enemy_hp       zombie health
##   enemy_damage   damage the player takes
##   enemy_count    how many zombies a round sends (and how many at once)
##   enemy_speed    zombie walk speed
##   aggression     attack / special cooldown multiplier (lower = more aggressive)
##   score          score multiplier (records)

const EASY := 0
const MEDIUM := 1
const HARD := 2

const LEVELS: Array[Dictionary] = [
	{"id": "easy", "name": "EASY",
		"about": "A slower, weaker and smaller horde. Lower scores.",
		"enemy_hp": 0.7, "enemy_damage": 0.6, "enemy_count": 0.75, "enemy_speed": 0.9,
		"aggression": 1.25, "score": 0.75},
	{"id": "medium", "name": "MEDIUM",
		"about": "The intended experience.",
		"enemy_hp": 1.0, "enemy_damage": 1.0, "enemy_count": 1.0, "enemy_speed": 1.0,
		"aggression": 1.0, "score": 1.0},
	{"id": "hard", "name": "HARD",
		"about": "A tougher, faster, relentless horde. Bigger scores.",
		"enemy_hp": 1.3, "enemy_damage": 1.3, "enemy_count": 1.25, "enemy_speed": 1.12,
		"aggression": 0.8, "score": 1.5},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(i: int) -> Dictionary:
	return LEVELS[clampi(i, 0, LEVELS.size() - 1)]


static func value(i: int, key: String) -> float:
	return float(get_level(i).get(key, 1.0))
