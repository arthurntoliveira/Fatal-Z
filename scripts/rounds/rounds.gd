class_name Rounds
extends RefCounted
## How each round of the Zombies mode plays: how many zombies, how tough, how
## fast, how often they come out, which kinds, and the mini-boss every
## BOSS_EVERY rounds. All the numbers are here; the Round Director only reads
## them (and the difficulty multiplies them).

## A mini-boss (PATIENT ZERO) joins every 10th round.
const BOSS_EVERY := 10
## The horde is lighter on mini-boss rounds.
const BOSS_ROUND_HORDE := 0.6
## Mini-boss health (on top of boss_health() and the difficulty): a flat
## multiplier, and how much each extra player adds (+100% per teammate: a
## squad of 2 fights a boss with twice the health of a solo one).
const BOSS_HEALTH_MULT := 1.35
const BOSS_HEALTH_PER_PLAYER := 1.0

## Zombies per round (before the difficulty and the team size): one smooth
## curve, BASE + PER_ROUND x (r-1) + CURVE x (r-1)^2, so no round brings a
## sudden wall of zombies. Round 1: 6, round 5: 16, round 10: 31, round 20: 70.
const COUNT_BASE := 6.0
const COUNT_PER_ROUND := 2.2
const COUNT_CURVE := 0.06

## Zombies alive at once: BASE + PER_ROUND x r, up to CAP (no jump at a given
## round). Round 1: 7, round 5: 13, round 10: 20, CAP from round 13.
const MAX_ALIVE_BASE := 5.0
const MAX_ALIVE_PER_ROUND := 1.5
const MAX_ALIVE_CAP := 24

## Seconds between two groups coming out: START on round 1, times DECAY every
## round, never under MIN. Round 1: 2.2 s, round 5: 1.65 s, round 10: 1.15 s.
const SPAWN_INTERVAL_START := 2.2
const SPAWN_INTERVAL_DECAY := 0.93
const SPAWN_INTERVAL_MIN := 0.5

## How many come out together: 1 until BURST_FROM, then the average grows by
## BURST_PER_ROUND a round (a fraction is a chance of one more), up to BURST_MAX.
const BURST_FROM := 5
const BURST_PER_ROUND := 0.15
const BURST_MAX := 3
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
	var k := float(maxi(r, 1) - 1)
	var n := COUNT_BASE + COUNT_PER_ROUND * k + COUNT_CURVE * k * k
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
	return mini(roundi(MAX_ALIVE_BASE + MAX_ALIVE_PER_ROUND * r), MAX_ALIVE_CAP)


## Chance that a walker of round r is a runner (fast, like CoD's sprinters):
## none in the first rounds, then more and more.
static func runner_chance(r: int) -> float:
	return 0.0 if r < 4 else minf(0.09 * (r - 3), 0.55)


## How much faster a runner is than a walker.
const RUNNER_SPEED := 1.75


## Seconds between two groups of zombies coming out.
static func spawn_interval(r: int) -> float:
	return maxf(SPAWN_INTERVAL_START * pow(SPAWN_INTERVAL_DECAY, r - 1), SPAWN_INTERVAL_MIN)


## How many come out together (each from its own door): after BURST_FROM they
## start to arrive in groups, a little more often every round (see BURST_*).
static func spawn_burst(r: int) -> int:
	var avg := clampf(1.0 + BURST_PER_ROUND * (r - BURST_FROM), 1.0, float(BURST_MAX))
	var n := int(avg)
	if randf() < avg - n:
		n += 1
	return mini(n, BURST_MAX)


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
	return (1.0 + 0.75 * (k - 1)) * BOSS_HEALTH_MULT


## Mini-boss health multiplier for a team of `players`.
static func boss_team_health(players: int) -> float:
	return 1.0 + BOSS_HEALTH_PER_PLAYER * maxi(players - 1, 0)
