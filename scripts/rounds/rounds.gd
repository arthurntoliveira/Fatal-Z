class_name Rounds
extends RefCounted
## How each round of the Zombies mode plays: how many zombies, how tough, how
## fast, how often they come out, which kinds, and the mini-boss every
## BOSS_EVERY rounds. All the numbers are here; the Round Director only reads
## them (and the difficulty multiplies them).

## A mini-boss (THE HEADLINER) joins every 10th round.
const BOSS_EVERY := 10
## The horde is lighter on mini-boss rounds.
const BOSS_ROUND_HORDE := 0.6
## Zombies of the first five rounds (then the formula in count()).
const EARLY_COUNTS := [6, 8, 13, 18, 24]
## Seconds between rounds.
const BREAK_TIME := 10.0
const STARTING_POINTS := 500

## Points: per hit, per kill (ZombieCatalog "points" by kind) and for a nuke.
const POINTS_HIT := 10
const POINTS_NUKE := 400

## Power-ups: chance per kill, the most per round, how long a drop stays on
## the ground and how long the timed ones last.
const DROP_CHANCE := 0.03
const DROPS_PER_ROUND := 4
const DROP_LIFETIME := 26.0
const POWER_UP_TIME := 30.0


static func is_boss_round(r: int) -> bool:
	return r > 0 and r % BOSS_EVERY == 0


## Zombies in round r (before the difficulty).
static func count(r: int) -> int:
	var n: float
	if r <= EARLY_COUNTS.size():
		n = EARLY_COUNTS[maxi(r, 1) - 1]
	else:
		var k := r - EARLY_COUNTS.size()
		n = 24.0 + 2.0 * k + floorf(k * k * 0.05)
	if is_boss_round(r):
		n *= BOSS_ROUND_HORDE
	return maxi(roundi(n), 1)


## Zombie health multiplier: grows steadily up to round 10, then by 7% a round.
static func health(r: int) -> float:
	if r <= 10:
		return 1.0 + 0.35 * (r - 1)
	return (1.0 + 0.35 * 9.0) * pow(1.07, r - 10)


## Walk speed multiplier: the first rounds shamble, later ones run.
static func speed(r: int) -> float:
	var early := [0.72, 0.8, 0.88, 0.95]
	if r <= early.size():
		return early[maxi(r, 1) - 1]
	return minf(1.0 + 0.02 * (r - 5), 1.25)


## Zombies alive at once.
static func max_alive(r: int) -> int:
	return mini(6 + r * 2, 16)


## Seconds between two zombies coming out.
static func spawn_interval(r: int) -> float:
	return maxf(2.2 * pow(0.93, r - 1), 0.45)


## Mix of kinds {kind: weight} in round r.
static func mix(r: int) -> Dictionary:
	var m := {"walker": 1.0}
	if r >= 3:
		m["leaper"] = minf(0.08 * (r - 2), 0.35)
	if r >= 5:
		m["spitter"] = minf(0.06 * (r - 4), 0.3)
	if r >= 7:
		m["tank"] = minf(0.02 * (r - 6), 0.1)
	return m


## Most tanks alive at once in round r.
static func max_tanks(r: int) -> int:
	return 1 + r / 15


## Health multiplier of the mini-boss (on top of the difficulty): stronger
## every time it comes back.
static func boss_health(r: int) -> float:
	var k := r / BOSS_EVERY
	return 1.0 + 0.75 * (k - 1)
