class_name Pulse
extends RefCounted
## A resting heartbeat for the game's look (the beating heart by the health
## bar, the heart monitor in the menus, glowing things that throb): a strong
## "lub" and a softer "dub" at a fixed rate. Purely visual: nothing in the
## game follows music.

## Beats per minute of the heart.
const RATE := 72.0


## Heartbeat envelope, 0..1 (1 right on the "lub").
static func heartbeat() -> float:
	var period := 60.0 / RATE
	var t := fposmod(Time.get_ticks_msec() / 1000.0, period)
	var lub := exp(-t * 13.0)
	var dub := 0.0
	var d := t - period * 0.3
	if d >= 0.0:
		dub = 0.55 * exp(-d * 15.0)
	return clampf(maxf(lub, dub), 0.0, 1.0)


## Seconds per heartbeat.
static func period() -> float:
	return 60.0 / RATE


## Seconds since the game started (the clock of the heart monitor).
static func now() -> float:
	return Time.get_ticks_msec() / 1000.0
