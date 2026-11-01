extends Node
## Frenzy meter, registered as the "Frenzy" autoload. On-beat actions fill it;
## misses and idling drain it. Each full meter climbs one tier, raising the
## score multiplier (x1 → x16) and the intensity of every rhythm visual.
##
## The palette goes from the HUD bone white to rust, blood and a white-hot
## crimson, like heat building up in the city fires.

signal changed(tier: int, meter: float)
signal tier_changed(tier: int, previous: int)

const MULTIPLIERS: Array[int] = [1, 2, 4, 8, 16]
const NAMES: Array[String] = ["STEADY", "RUSH", "FRENZY", "MAYHEM", "FATAL"]
const COLORS: Array[Color] = [
	Color(0.91, 0.86, 0.74),   # bone
	Color(1.0, 0.74, 0.32),    # amber
	Color(0.95, 0.46, 0.16),   # rust
	Color(0.92, 0.17, 0.12),   # blood
	Color(1.0, 0.28, 0.32),    # white-hot crimson
]
const MAX_TIER := 4

@export var perfect_gain: float = 0.2
@export var good_gain: float = 0.11
@export var miss_loss: float = 0.28
## Taking a hit drains a lot; each kill adds a little.
@export var hurt_loss: float = 0.5
@export var kill_gain: float = 0.07
## Gains shrink on higher tiers (gain × falloff^tier), so x16 must be earned.
@export var gain_falloff: float = 0.78
## Seconds without an on-beat action before the meter starts draining.
@export var idle_delay: float = 2.0
@export var idle_drain: float = 0.3
## Constant drain per tier and second, so high tiers need a steady rhythm
## (and dense on-beat play) to hold.
@export var tier_drain: float = 0.02
## Meter left after dropping a tier.
@export var drop_refill: float = 0.6

## Multiplier on idle drain and miss loss (the ENCORE perk halves it).
var drain_scale := 1.0
## True between rounds: the meter is frozen (no drain), so the break does not
## cost the streak.
var hold := false
var tier := 0
var meter := 0.0

var _idle := 0.0


func _ready() -> void:
	Beat.judged.connect(_on_judged)


func _process(delta: float) -> void:
	if hold:
		_idle = 0.0
		return
	_idle += delta
	if tier > 0:
		_drain(tier_drain * tier * drain_scale * delta)
	if _idle > idle_delay and (tier > 0 or meter > 0.0):
		_drain(idle_drain * drain_scale * delta)


func multiplier() -> int:
	return MULTIPLIERS[tier]


func tier_name(t: int = tier) -> String:
	return NAMES[clampi(t, 0, MAX_TIER)]


func color(t: int = tier) -> Color:
	return COLORS[clampi(t, 0, MAX_TIER)]


## Overall intensity 0..1 (tier plus progress inside it), for visuals.
func level() -> float:
	return clampf((tier + meter) / float(MAX_TIER), 0.0, 1.0)


func reset() -> void:
	hold = false
	var previous := tier
	tier = 0
	meter = 0.0
	if previous != 0:
		tier_changed.emit(tier, previous)
	changed.emit(tier, meter)


## The player got hit.
func hurt(strength := 1.0) -> void:
	_drain(hurt_loss * clampf(strength, 0.2, 2.0))


## A zombie died.
func add_kill() -> void:
	_gain(kill_gain)


func _on_judged(grade: Beat.Grade, _offset: float) -> void:
	match grade:
		Beat.Grade.PERFECT:
			_gain(perfect_gain * Beat.last_weight)
		Beat.Grade.GOOD:
			_gain(good_gain * Beat.last_weight)
		Beat.Grade.MISS:
			_drain(miss_loss * drain_scale)


func _gain(amount: float) -> void:
	_idle = 0.0
	meter += amount * pow(gain_falloff, tier)
	if meter >= 1.0:
		if tier < MAX_TIER:
			var previous := tier
			tier += 1
			meter = 0.0
			tier_changed.emit(tier, previous)
		else:
			meter = 1.0
	changed.emit(tier, meter)


func _drain(amount: float) -> void:
	meter -= amount
	if meter < 0.0:
		if tier > 0:
			var previous := tier
			tier -= 1
			meter = drop_refill
			tier_changed.emit(tier, previous)
		else:
			meter = 0.0
	changed.emit(tier, meter)
