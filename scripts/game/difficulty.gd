class_name Difficulty
extends RefCounted
## The game's one difficulty (HARD), the same in solo and multiplayer. Every
## system reads its multipliers over the Rounds numbers from here (one table,
## no difficulty logic spread around the code).
##
##   enemy_hp       zombie health
##   enemy_damage   damage the player takes
##   enemy_count    how many zombies a round sends (and how many at once)
##   enemy_speed    zombie walk speed
##   aggression     attack / special cooldown multiplier (lower = more aggressive)
##   score          score multiplier (records)

const TUNING := {
	"enemy_hp": 1.3, "enemy_damage": 1.3, "enemy_count": 1.25, "enemy_speed": 1.12,
	"aggression": 0.8, "score": 1.5,
}


static func value(key: String) -> float:
	return float(TUNING.get(key, 1.0))
