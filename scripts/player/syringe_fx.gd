class_name SyringeFX
extends Node2D
## The syringe application, drawn over the character in its own art pixels
## (this node is scaled by the player's visual_scale and mirrored to face the
## aim; +x is the front of the character).
##
## Phases of the progress (0 to 1, Perks.INJECTION_TIME long):
## draw (the hand brings the syringe up from the hip, needle down, and flicks
## it level), stab (into the side of the arm, with a small glint), dose (the
## plunger goes down, the colored liquid drains and motes of it rise along the
## body), pull out, and toss (the empty syringe spins away and the hand drops).
## burst() is the moment the buff becomes active.

const STAB_AT := 0.28
const DOSE_END := 0.7
const PULL_END := 0.8
const TOSS_AT := 0.86

const OUTLINE := Color("1b1420")
const SKIN := Color("8b433b")
const SKIN_LIGHT := Color("96564f")
const GLASS := Color("bcd8d6")
const GLASS_SHADE := Color("7f9fa3")
const STEEL := Color("e3ecee")

var progress := 0.0
var color := Color.WHITE


func pose(value: float, facing: float, pixel_scale: float, tint: Color) -> void:
	progress = clampf(value, 0.0, 1.0)
	color = tint
	scale = Vector2(-1.0 if facing < 0.0 else 1.0, 1.0) * pixel_scale
	visible = true
	queue_redraw()


## How strongly the dose glows on the character right now (0 to 1).
static func glow_at(p: float) -> float:
	return smoothstep(STAB_AT, STAB_AT + 0.12, p) * (1.0 - smoothstep(DOSE_END, 0.95, p))


## How hard the needle went in (1 on the stab, fading fast): body squash.
static func stab_at(p: float) -> float:
	if p < STAB_AT:
		return 0.0
	return maxf(1.0 - (p - STAB_AT) / 0.06, 0.0)


## The buff kicks in: a ring of the syringe color at the feet, a flash of its
## light, and motes rising off the body.
static func burst(pos: Vector2, tint: Color) -> void:
	WeaponFX.shockwave(pos, 52.0, tint, tint.lightened(0.55), 0.42)
	WeaponFX.flash_light(pos + Vector2(0, -22), 1.6, 1.8, tint, 0.55)
	WeaponFX.sparks(pos + Vector2(0, -20), Vector2.UP, 12, 150.0, 0.45, tint.lightened(0.3))


func _draw() -> void:
	var p := progress
	var hand := Vector2(7, -5)
	var angle := -PI / 2.0          # needle pointing down
	var alpha := smoothstep(0.0, 0.06, p)
	if p < 0.16:
		var k := _ease_out(p / 0.16)
		hand = Vector2(7, -5).lerp(Vector2(9, -12), k)
		angle = lerpf(-PI / 2.0, -0.62, k)
	elif p < 0.22:
		hand = Vector2(9, -12)
		angle = lerpf(-0.62, -0.35, _ease_out((p - 0.16) / 0.06))
	elif p < STAB_AT:
		var k := pow((p - 0.22) / (STAB_AT - 0.22), 2.0)    # speeds into the arm
		hand = Vector2(9, -12).lerp(Vector2(5, -10), k)
		angle = -0.35
	elif p < DOSE_END:
		# Holding it in; the hand trembles a little while pushing the plunger.
		hand = Vector2(5, -10) + Vector2(0, roundf(sin(p * 90.0) * 0.4))
		angle = -0.35
	elif p < PULL_END:
		var k := _ease_out((p - DOSE_END) / (PULL_END - DOSE_END))
		hand = Vector2(5, -10).lerp(Vector2(9, -13), k)
		angle = lerpf(-0.35, -0.55, k)
	else:
		var k := smoothstep(PULL_END, 1.0, p)
		hand = Vector2(9, -13).lerp(Vector2(7, -5), k)
		angle = -0.55
		alpha = 1.0 - smoothstep(0.9, 1.0, p)
	hand = hand.round()
	var dose := 1.0 - smoothstep(STAB_AT + 0.02, DOSE_END - 0.02, p)

	if p < TOSS_AT:
		_draw_syringe(hand, angle, dose, alpha)
	else:
		# Tossed: flies back over the shoulder, spinning, and fades.
		var t := (p - TOSS_AT) / (1.0 - TOSS_AT)
		var from := Vector2(9, -13)
		var at := from + Vector2(-14.0 * t, -9.0 * t + 16.0 * t * t)
		_draw_syringe(at.round(), angle - t * 9.0, 0.0, 1.0 - t)
	_draw_hand(hand, alpha)

	# The glint of the needle going in.
	var stab := stab_at(p)
	if stab > 0.0:
		var tip := hand + Vector2(-5, 0).rotated(angle)
		var c := Color(1.0, 1.0, 0.95, stab)
		draw_rect(Rect2(tip.round() + Vector2(-1, 0), Vector2(3, 1)), c)
		draw_rect(Rect2(tip.round() + Vector2(0, -1), Vector2(1, 3)), c)

	# Motes of the dose rising from the arm along the body.
	var glow := glow_at(p)
	if glow > 0.0:
		var origin := Vector2(1, -10)
		for i in 5:
			var phase := fposmod(p * 2.6 + i * 0.2, 1.0)
			var mote := origin + Vector2(roundf(sin(i * 2.4 + p * 14.0) * 3.0) - 1.0 + i % 3 - 1, roundf(-phase * 14.0))
			var c := Color(color.lightened(0.35), sin(phase * PI) * glow)
			draw_rect(Rect2(mote, Vector2.ONE), c)


## Barrel along -x from the grip: needle, glass with the dose, finger flange,
## plunger rod and thumb rest (pushed in as the dose drains).
func _draw_syringe(grip: Vector2, angle: float, dose: float, alpha: float) -> void:
	if alpha <= 0.0:
		return
	draw_set_transform(grip, angle)
	var a := func(c: Color) -> Color: return Color(c, c.a * alpha)
	draw_rect(Rect2(-6, 0, 2, 1), a.call(STEEL))                     # needle
	draw_rect(Rect2(-4, -1, 5, 3), a.call(OUTLINE))                  # barrel
	draw_rect(Rect2(-3, 0, 3, 1), a.call(GLASS))
	var fill := roundf(3.0 * dose)
	if fill > 0.0:
		draw_rect(Rect2(-3, 0, fill, 1), a.call(color))
	draw_rect(Rect2(1, -2, 1, 5), a.call(OUTLINE))                   # flange
	var rod := roundf(lerpf(0.0, 2.0, dose))
	if rod > 0.0:
		draw_rect(Rect2(2, 0, rod, 1), a.call(STEEL))
	draw_rect(Rect2(2 + rod, -1, 1, 3), a.call(color.lightened(0.2)))
	draw_set_transform(Vector2.ZERO)


## Same shape and colors as the hands on the guns (WeaponHolder).
func _draw_hand(at: Vector2, alpha: float) -> void:
	if alpha <= 0.0:
		return
	var o := Color(OUTLINE, alpha)
	draw_rect(Rect2(at + Vector2(0, -1), Vector2(2, 1)), o)
	draw_rect(Rect2(at + Vector2(0, 1), Vector2(2, 1)), o)
	draw_rect(Rect2(at + Vector2(-1, 0), Vector2(1, 1)), o)
	draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 1)), o)
	draw_rect(Rect2(at, Vector2(1, 1)), Color(SKIN_LIGHT, alpha))
	draw_rect(Rect2(at + Vector2(1, 0), Vector2(1, 1)), Color(SKIN, alpha))


static func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)
