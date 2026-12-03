class_name Tuning
extends RefCounted
## Balance knobs for the playtest feedback features, in one place. Change a
## number here and run the game again: nothing else needs to change.
##
## The round curve (how many zombies, how fast they come out) and the boss
## health are in scripts/rounds/rounds.gd, with the rest of the round numbers.

# --- 1. Friendly fire (multiplayer only) -------------------------------------------

## Fraction of a bullet's damage a teammate takes (0 = off, 1 = full damage).
const FRIENDLY_FIRE_MULT := 0.1
## Fraction of an explosion's damage a teammate takes (rockets, grenades).
const FRIENDLY_FIRE_EXPLOSION_MULT := 0.1
## How close a bullet must pass to a teammate's body to hit them (px).
const FRIENDLY_FIRE_HIT_RADIUS := 13.0

# --- 3. Zombies block the player --------------------------------------------------

## Radius around a walker's feet the player cannot walk through (px; grows
## with the zombie's size, tanks and the boss block more).
const ZOMBIE_BLOCK_RADIUS := 20.0
## How much of the player's push into a zombie is cancelled (0..1). Below 1 the
## player can always squeeze through slowly, so the horde never locks them in.
const ZOMBIE_BLOCK_STRENGTH := 0.8
## Speed (px/s) at which an overlapping player is eased out of a zombie.
const ZOMBIE_BLOCK_PUSH := 70.0
## Slide (dash): zombies it runs into are shoved aside with this force...
const SLIDE_SHOVE_FORCE := 300.0
## ...and stagger for this long (walkers, leapers, spitters; tanks and the
## boss are only pushed).
const SLIDE_SHOVE_STUN := 0.35

# --- 4. Death penalty (multiplayer only) ------------------------------------------

## Fraction of the points a player loses when they bleed out (0.5 = half).
const DEATH_POINTS_LOST := 0.5

# --- 5. Spitter goo --------------------------------------------------------------

## How much of the player's movement the spitter leads (1 = exactly where
## they will be when the goo lands, if they keep going).
const SPIT_LEAD := 1.0
## Longest lead (px), so a sprinting player is not aimed across the map.
const SPIT_MAX_LEAD := 220.0
## Seconds an acid pool stays on the ground.
const SPIT_POOL_LIFE := 9.0
## Speed while standing in a pool (fraction of normal), and how long the
## slow lingers after stepping out (s).
const SPIT_SLOW_FACTOR := 0.55
const SPIT_SLOW_LINGER := 0.6
## A glob that lands this close to the player is a direct hit (px).
const SPIT_DIRECT_RADIUS := 30.0
## A direct hit leaves the player reeking (STENCH): the zombies near them
## smell it, go for them before anyone else, come straight in (no flanking)
## and a little faster. Kept mild: the fast ones are already fast.
## Seconds it lasts (a new hit starts it over, it does not add up)...
const STENCH_TIME := 6.0
## ...how far the zombies smell it (px)...
const STENCH_RADIUS := 420.0
## ...their speed while they do (x their own)...
const STENCH_SPEED := 1.1
## ...but the smell never pushes one past this (px/s; the player runs at
## 240). A zombie already faster than this (runners) gains nothing.
const STENCH_SPEED_CAP := 180.0

# --- 6. PATIENT ZERO enraged (below half health) ----------------------------------
# Its health is in rounds.gd (BOSS_HEALTH_*). Enraged it is faster and slams
# more often; these keep it hard, but leave a window to shoot. The slam
# times are before the difficulty (HARD makes them 20% shorter).

## Walk speed multiplier when it enrages.
const BOSS_ENRAGE_SPEED := 1.15
## Seconds between slams when enraged: alone, and with teammates (it has
## more targets to split its attacks between). Calm: 2.8.
const BOSS_ENRAGE_SLAM_EVERY_SOLO := 2.3
const BOSS_ENRAGE_SLAM_EVERY_TEAM := 1.7
## Warning before an enraged slam lands (s). Calm: 0.85.
const BOSS_ENRAGE_SLAM_WINDUP := 0.75
## Enraged slam reach (x the calm one).
const BOSS_ENRAGE_SLAM_RADIUS := 1.1
## Chance an enraged slam is followed right away by a charge: alone, and
## with teammates.
const BOSS_ENRAGE_CHAIN_SOLO := 0.35
const BOSS_ENRAGE_CHAIN_TEAM := 0.75
## Seconds it stands still after an enraged slam (the window to shoot it).
const BOSS_ENRAGE_RECOVER := 0.6

# --- 7. Asking the squad to pay (multiplayer only) --------------------------------

## Seconds a request stays up for the squad before it expires.
const BUY_REQUEST_TIME := 15.0
## Seconds a player waits between two requests.
const BUY_REQUEST_COOLDOWN := 3.0
