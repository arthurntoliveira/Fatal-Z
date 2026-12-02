class_name SoundLab
extends RefCounted
## Where every sound of the game is made (Sfx plays them). No audio files:
## each sound is built from layers, like a sound designer stacks samples:
##
##   noise()    a burst of noise through a low-pass that closes as it fades
##              (the body of a shot, a thud, rumble, wind)
##   tone()     a tone gliding between two pitches (the pressure "boom", hums)
##   ring()     a few inharmonic partials (metal, glass, bells)
##   click()    a metal click with its ring and an optional body (mechanics)
##   band()     noise through a resonant band-pass that sweeps (whooshes,
##              slides of metal, breath, creaks)
##   crackle()  random pops (fire, gravel, debris, splinters)
##   voice()    a rough throat through two formants (zombies, grunts)
##
## then shaped with drive() (saturation), echo() (the street throwing the
## sound back) and turned into a 16-bit stream by to_wav(), which also evens
## out the loudness so Sfx.LEVEL sets the mix. Every recipe takes a variant
## number and its own random generator: the same sound is made several times,
## never quite the same, so repeats do not sound robotic.
##
## A recipe is func(v: int, rng: RandomNumberGenerator, rate: int) -> buffer.
## Everything here is plain computation, safe to run on a worker thread.

const HI := 32000
const MID := 24000
const LO := 22050

## Gun recipes (see gun()): the snap of the shot, the blast, the pressure
## boom, the rumble that follows and the echo, plus mechanical events.
const GUNS := {
	"pistol": {"len": 0.8, "crack": 0.9, "crack_lp": 9000.0, "body": 0.9, "body_decay": 24.0,
		"lp0": 7000.0, "lp1": 900.0, "boom": 0.6, "f0": 190.0, "f1": 70.0, "boom_decay": 30.0,
		"tail": 0.25, "tail_decay": 6.0, "tail_lp": 700.0, "echo": 0.11, "echo_gain": 0.25, "drive": 1.6,
		"events": [[0.05, "click", 0.12]]},
	"smg": {"len": 0.5, "crack": 0.8, "crack_lp": 10000.0, "body": 0.75, "body_decay": 38.0,
		"lp0": 7500.0, "lp1": 1300.0, "boom": 0.45, "f0": 210.0, "f1": 90.0, "boom_decay": 45.0,
		"tail": 0.14, "tail_decay": 10.0, "tail_lp": 800.0, "echo": 0.085, "echo_gain": 0.16, "drive": 1.7,
		"events": [[0.025, "click", 0.08]]},
	"rifle": {"len": 1.0, "crack": 1.1, "crack_lp": 12000.0, "body": 1.0, "body_decay": 20.0,
		"lp0": 9000.0, "lp1": 800.0, "boom": 0.75, "f0": 160.0, "f1": 55.0, "boom_decay": 24.0,
		"tail": 0.32, "tail_decay": 4.5, "tail_lp": 550.0, "echo": 0.14, "echo_gain": 0.3, "drive": 2.0,
		"events": [[0.035, "click", 0.07]]},
	"lmg": {"len": 0.95, "crack": 1.0, "crack_lp": 10000.0, "body": 1.05, "body_decay": 18.0,
		"lp0": 7000.0, "lp1": 650.0, "boom": 0.95, "f0": 130.0, "f1": 48.0, "boom_decay": 20.0,
		"tail": 0.35, "tail_decay": 4.2, "tail_lp": 450.0, "echo": 0.13, "echo_gain": 0.28, "drive": 2.3,
		"events": []},
	"revolver": {"len": 1.3, "crack": 1.0, "crack_lp": 8000.0, "body": 1.1, "body_decay": 13.0,
		"lp0": 5500.0, "lp1": 500.0, "boom": 1.15, "f0": 115.0, "f1": 40.0, "boom_decay": 12.0,
		"tail": 0.5, "tail_decay": 3.0, "tail_lp": 450.0, "echo": 0.17, "echo_gain": 0.36, "drive": 2.2,
		"events": [[0.3, "cylinder", 0.07]]},
	"sniper": {"len": 1.9, "crack": 1.3, "crack_lp": 14000.0, "body": 1.1, "body_decay": 11.0,
		"lp0": 10000.0, "lp1": 450.0, "boom": 1.25, "f0": 95.0, "f1": 32.0, "boom_decay": 9.0,
		"tail": 0.65, "tail_decay": 2.2, "tail_lp": 350.0, "echo": 0.22, "echo_gain": 0.42, "drive": 2.6,
		"events": [[0.62, "bolt_up", 0.16], [0.76, "bolt_back", 0.14], [0.94, "bolt_fwd", 0.18]]},
	"shotgun": {"len": 1.5, "crack": 0.8, "crack_lp": 7000.0, "body": 1.3, "body_decay": 10.0,
		"lp0": 5000.0, "lp1": 380.0, "boom": 1.35, "f0": 88.0, "f1": 34.0, "boom_decay": 10.0,
		"tail": 0.5, "tail_decay": 3.2, "tail_lp": 420.0, "echo": 0.16, "echo_gain": 0.36, "drive": 2.4,
		"events": [[0.42, "pump_back", 0.2], [0.56, "pump_fwd", 0.24]]},
	"sawed_off": {"len": 1.2, "crack": 1.0, "crack_lp": 6500.0, "body": 1.5, "body_decay": 9.0,
		"lp0": 4500.0, "lp1": 320.0, "boom": 1.6, "f0": 80.0, "f1": 30.0, "boom_decay": 9.0,
		"tail": 0.55, "tail_decay": 3.0, "tail_lp": 400.0, "echo": 0.14, "echo_gain": 0.34, "drive": 2.8,
		"events": []},
	"suppressed": {"len": 0.4, "crack": 0.15, "crack_lp": 3000.0, "body": 0.7, "body_decay": 45.0,
		"lp0": 2600.0, "lp1": 500.0, "boom": 0.25, "f0": 160.0, "f1": 80.0, "boom_decay": 50.0,
		"tail": 0.04, "tail_decay": 20.0, "tail_lp": 400.0, "echo": 0.05, "echo_gain": 0.05, "drive": 1.2,
		"events": [[0.03, "click", 0.3]]},
}


## Every sound: [id, rate, variants, recipe, loop]. In the order they are
## made (the ones needed first come first).
func catalog() -> Array:
	var out := [["wind", LO, 1, wind, true], ["groan", LO, 4, far_moan, false]]
	for type in GUNS:
		out.append(["shot_" + type, HI, 3, gun.bind(GUNS[type]), false])
	out.append_array([
		["shot_rocket", HI, 2, rocket_launch, false],
		["shot_grenade", HI, 2, grenade_launch, false],
		["empty", HI, 2, dry_fire, false],
		["hit", HI, 4, flesh_hit, false],
		["kill", HI, 4, flesh_kill, false],
		["step", MID, 5, step, false],
		["hurt", MID, 3, hurt, false],
		["slide", MID, 2, slide, false],
		["melee_swing", MID, 3, melee_swing, false],
		["melee_hit", HI, 3, melee_hit, false],
		["mag_out", HI, 4, mag_out, false],
		["mag_in", HI, 4, mag_in, false],
		["rack", HI, 4, rack, false],
		["slide_drop", HI, 4, slide_drop, false],
		["cyl_open", HI, 4, cyl_open, false],
		["cyl_close", HI, 4, cyl_close, false],
		["shell_in", HI, 4, shell_in, false],
		["pump", HI, 4, pump, false],
		["break_open", HI, 4, break_open, false],
		["break_close", HI, 4, break_close, false],
		["bolt_open", HI, 4, bolt_open, false],
		["bolt_close", HI, 4, bolt_close, false],
		["tube_open", HI, 4, tube_open, false],
		["tube_load", HI, 4, tube_load, false],
		["rustle", MID, 4, rustle, false],
		["mag_tap", HI, 4, mag_tap, false],
		["belt", HI, 4, belt, false],
		["cart_in", HI, 4, cart_in, false],
		["cyl_spin", HI, 4, cyl_spin, false],
		["rocket_slide", MID, 4, rocket_slide, false],
		["explosion", MID, 3, explosion, false],
		["zmoan", LO, 5, zombie_moan, false],
		["zgrowl", LO, 4, zombie_growl, false],
		["zscreech", LO, 3, zombie_screech, false],
		["zhork", LO, 3, zombie_hork, false],
		["ztank", LO, 2, zombie_tank, false],
		["zdeath", LO, 4, zombie_death, false],
		["boss_roar", LO, 2, boss_roar, false],
		["spawn", MID, 3, spawn, false],
		["slam", MID, 2, slam, false],
		["heartbeat", MID, 2, heartbeat, false],
		["get_up", MID, 2, get_up, false],
		["heal", MID, 2, breath, false],
		["syringe_cap", HI, 2, syringe_cap, false],
		["syringe_stab", HI, 2, syringe_stab, false],
		["syringe_push", MID, 2, syringe_push, false],
		["syringe_rush", MID, 2, syringe_rush, false],
		["vend", HI, 2, vend, false],
		["power_up_drop", LO, 2, power_up_drop, false],
		["power_up", LO, 2, power_up, false],
		["power_up_end", LO, 1, power_up_end, false],
		["coins", HI, 2, coins, false],
		["cash", HI, 3, cash, false],
		["part_pickup", HI, 3, part_pickup, false],
		["wrench", HI, 4, wrench, false],
		["repair", MID, 1, repair, false],
		["power_on", LO, 1, power_on, false],
		["barricade_crash", MID, 2, barricade_crash, false],
		["rubble", MID, 3, rubble, false],
		["box_tick", HI, 3, box_tick, false],
		["box_open", MID, 2, box_open, false],
		["box_laugh", LO, 2, box_laugh, false],
		["box_offer", LO, 1, box_offer, false],
		["round_start", LO, 1, round_start, false],
		["round_end", LO, 1, round_end, false],
		["game_over", LO, 1, game_over, false],
		["laser_light", HI, 3, laser_light, false],
		["laser_heavy", HI, 2, laser_heavy, false],
		["alien_upgrade", LO, 1, alien_upgrade, false],
		["far_moan", LO, 3, far_moan, false],
		["far_shot", MID, 3, far_shot, false],
		["far_boom", LO, 2, far_boom, false],
		["far_scream", LO, 2, far_scream, false],
		["metal_creak", LO, 3, metal_creak, false],
		["crow", MID, 2, crow, false],
		["fire_loop", LO, 1, fire_loop, true],
		["generator_loop", LO, 1, generator_loop, true],
		["machine_hum", LO, 1, machine_hum, true],
		["infestor_loop", LO, 1, infestor_loop, true],
		["power_up_hum", LO, 1, power_up_hum, true],
	])
	return out


## The menu sounds: made first, right away (Sfx._ready).
func ui_catalog() -> Array:
	return [
		["ui_move", HI, 3, ui_move, false],
		["ui_select", HI, 2, ui_select, false],
		["ui_back", HI, 2, ui_back, false],
		["ui_type", HI, 4, ui_type, false],
		["ui_error", HI, 1, ui_error, false],
		["ui_buy", HI, 2, ui_buy, false],
	]


# --- Building blocks -------------------------------------------------------------------

static func buf(seconds: float, rate: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(int(seconds * rate), 1))
	b.fill(0.0)
	return b


## Coefficient of a one-pole filter at hz.
static func _coef(hz: float, rate: int) -> float:
	var w := TAU * clampf(hz, 10.0, rate * 0.45) / rate
	return w / (1.0 + w)


## x varied by up to +-spread (each variant a little different).
static func j(rng: RandomNumberGenerator, x: float, spread := 0.1) -> float:
	return x * rng.randf_range(1.0 - spread, 1.0 + spread)


## Noise through a low-pass whose cutoff glides from lp0 to lp1 (speed k,
## 1/s) and an optional high-pass; amp falls at decay (1/s) after attack
## seconds. Lasts dur seconds (dur <= 0: until it is silent).
static func noise(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, amp: float,
		decay: float, lp0: float, lp1 := -1.0, k := 20.0, hp := 0.0, dur := -1.0, attack := 0.0) -> void:
	var start := int(at * rate)
	var length := int((dur if dur > 0.0 else 8.0 / maxf(decay, 0.05)) * rate)
	var end := mini(start + length, b.size())
	if lp1 <= 0.0:
		lp1 = lp0
	var env := amp
	var dec := exp(-decay / rate)
	var g := 1.0
	var gdec := exp(-k / rate)
	var low := 0.0
	var hlow := 0.0
	var ha := _coef(hp, rate) if hp > 0.0 else 0.0
	var att := maxi(int(attack * rate), 1)
	for i in range(start, end):
		var n := i - start
		var a := _coef(lp1 + (lp0 - lp1) * g, rate)
		g *= gdec
		low += (randf_noise(rng) - low) * a
		var y := low * sqrt((2.0 - a) / a)
		if ha > 0.0:
			hlow += (y - hlow) * ha
			y -= hlow
		b[i] += y * env * (minf(float(n) / att, 1.0))
		env *= dec


static func randf_noise(rng: RandomNumberGenerator) -> float:
	return rng.randf() * 2.0 - 1.0


## A tone gliding from f0 to f1 (speed k), falling at decay. wave: 0 sine,
## 1 saw, 2 triangle.
static func tone(b: PackedFloat32Array, rate: int, at: float, amp: float, f0: float, f1: float,
		k: float, decay: float, wave := 0, dur := -1.0, attack := 0.002) -> void:
	var start := int(at * rate)
	var length := int((dur if dur > 0.0 else 8.0 / maxf(decay, 0.05)) * rate)
	var end := mini(start + length, b.size())
	var ph := 0.0
	var env := amp
	var dec := exp(-decay / rate)
	var g := 1.0
	var gdec := exp(-k / rate)
	var att := maxi(int(attack * rate), 1)
	for i in range(start, end):
		var n := i - start
		ph = fposmod(ph + (f1 + (f0 - f1) * g) / rate, 1.0)
		g *= gdec
		var x: float
		if wave == 0:
			x = sin(TAU * ph)
		elif wave == 1:
			x = ph * 2.0 - 1.0
		else:
			x = 1.0 - 4.0 * absf(ph - 0.5)
		b[i] += x * env * minf(float(n) / att, 1.0)
		env *= dec


## Inharmonic partials (metal, glass, bells): the higher ones die sooner.
static func ring(b: PackedFloat32Array, rate: int, at: float, amp: float, freqs: Array, decay: float) -> void:
	for idx in freqs.size():
		var f: float = freqs[idx]
		tone(b, rate, at, amp / (1.0 + idx * 0.5), f, f, 1.0, decay * (1.0 + idx * 0.45), 0, -1.0, 0.0004)


## A metal click: a snap of bright noise, its ring and an optional body.
static func click(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, amp: float,
		ring_hz := 3200.0, body_hz := 0.0) -> void:
	noise(b, rate, rng, at, amp, 900.0, 14000.0, 6000.0, 300.0, 1500.0)
	var f := j(rng, ring_hz, 0.06)
	tone(b, rate, at, amp * 0.3, f, f, 1.0, 130.0, 0, -1.0, 0.0003)
	tone(b, rate, at, amp * 0.16, f * 1.47, f * 1.47, 1.0, 190.0, 0, -1.0, 0.0003)
	if body_hz > 0.0:
		tone(b, rate, at, amp * 0.5, body_hz * 1.4, body_hz, 60.0, 70.0)
		noise(b, rate, rng, at, amp * 0.5, 110.0, 2500.0, 800.0, 80.0)


## Noise through a resonant band-pass whose center goes from f0 to f1 over
## dur. q: 0.05 (a whistle) .. 1.5 (wide). shape 0 swell, 1 falls, 2 rises.
static func band(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, dur: float,
		amp: float, f0: float, f1: float, q: float, shape := 0) -> void:
	var start := int(at * rate)
	var n := maxi(int(dur * rate), 1)
	var end := mini(start + n, b.size())
	var low := 0.0
	var bp := 0.0
	for i in range(start, end):
		var u := float(i - start) / n
		var fc := minf(lerpf(f0, f1, u), rate / 6.5)
		var f := 2.0 * sin(PI * fc / rate)
		low += f * bp
		var high := randf_noise(rng) - low - q * bp
		bp += f * high
		var e: float
		if shape == 0:
			e = sin(PI * u)
		elif shape == 1:
			e = (1.0 - u) * (1.0 - u) * minf(u * 40.0, 1.0)
		else:
			e = u * u
		b[i] += bp * e * amp * sqrt(q * rate / (2.0 * fc)) * 0.5


## Random pops: per_sec of them over dur, mostly small with a few loud ones.
static func crackle(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, dur: float,
		per_sec: float, amp: float, hp := 1500.0, lp := 9000.0, fade := true) -> void:
	var count := int(per_sec * dur)
	for c in count:
		var t := at + rng.randf() * dur
		var size := pow(rng.randf(), 2.5)
		var k := (1.0 - (t - at) / dur) if fade else 1.0
		noise(b, rate, rng, t, amp * (0.25 + size) * k, rng.randf_range(700.0, 2400.0), lp, lp, 1.0, hp, 0.008)


## A part of a gun striking another, the way it really happens: two to four
## contacts a millisecond or so apart (parts never meet all at once), each a
## soft pulse as long as the contact lasts (hard steel: short and bright;
## polymer: longer and duller), ringing a dense cloud of the part's modes at
## random pitches (never the same twice, never one clear note), the crack of
## the contact and, with thud_hz, the dull knock of the frame and the hand.
## metal: 0 polymer .. 1 steel.
static func knock(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, amp: float,
		hz := 2500.0, metal := 0.6, thud_hz := 0.0) -> void:
	var start := int(at * rate)
	var damp := lerpf(320.0, 120.0, metal)
	var n := mini(int(6.0 / damp * rate), b.size() - start)
	if n <= 0:
		return
	var ex := PackedFloat32Array()
	ex.resize(n)
	ex.fill(0.0)
	var contact := lerpf(0.0008, 0.00012, metal)
	var t := 0.0
	var g := 1.0
	for _h in rng.randi_range(2, 4):
		var w := maxi(int(contact * rng.randf_range(0.7, 1.5) * rate), 2)
		var s0 := int(t * rate)
		for i in w:
			if s0 + i < n:
				ex[s0 + i] += g * (0.5 - 0.5 * cos(TAU * float(i + 1) / float(w + 1)))
		t += rng.randf_range(0.0006, 0.004)
		g *= rng.randf_range(0.25, 0.6)
	# The modes: many, at random pitches around hz, the high ones dying first.
	var modal := PackedFloat32Array()
	modal.resize(n)
	modal.fill(0.0)
	for _m in int(lerpf(7.0, 16.0, metal)):
		var f := hz * pow(2.0, rng.randf_range(-0.9, 1.9))
		if f > rate * 0.4:
			continue
		var r := exp(-damp * rng.randf_range(0.9, 1.6) * maxf(sqrt(f / hz), 0.85) / rate)
		var wf := TAU * f / rate
		var c1 := 2.0 * r * cos(wf)
		var c2 := -r * r
		var gin := rng.randf_range(0.15, 1.0) * sin(wf)
		var y1 := 0.0
		var y2 := 0.0
		for i in n:
			var y := ex[i] * gin + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			modal[i] += y
	_add_peaked(b, start, modal, amp * lerpf(0.45, 0.7, metal))
	# The crack of the contact: a short burst, not brighter than a mic hears.
	var crack := PackedFloat32Array()
	crack.resize(mini(int(0.006 * rate), n))
	var low := 0.0
	var la := _coef(lerpf(3500.0, 8000.0, metal), rate)
	for i in crack.size():
		low += (randf_noise(rng) - low) * la
		crack[i] = low * exp(-float(i) / (0.0012 * rate))
	_add_peaked(b, start, crack, amp * 0.35)
	if thud_hz > 0.0:
		# Through the hand and the frame: a dark, short knock, not a note.
		var nb := mini(int(0.06 * rate), b.size() - start)
		var body := PackedFloat32Array()
		body.resize(nb)
		var bl := 0.0
		var bl2 := 0.0
		var ba := _coef(thud_hz * 2.2, rate)
		for i in nb:
			bl += (randf_noise(rng) - bl) * ba
			bl2 += (bl - bl2) * ba
			body[i] = bl2 * exp(-float(i) / (0.012 * rate)) * minf(float(i) / (0.0008 * rate), 1.0)
		_resonate(body, 0, body.duplicate(), rate, j(rng, thud_hz, 0.1), 260.0, 0.6)
		_add_peaked(b, start, body, amp * 0.5)


## Adds src into b from start, scaled so its peak is amp.
static func _add_peaked(b: PackedFloat32Array, start: int, src: PackedFloat32Array, amp: float) -> void:
	var peak := 0.0
	for x in src:
		peak = maxf(peak, absf(x))
	if peak <= 0.0:
		return
	var k := amp / peak
	for i in mini(src.size(), b.size() - start):
		b[start + i] += src[i] * k


## One mode: ex through a two-pole resonator at hz (decay 1/s), added into b
## from start with its peak at amp.
static func _resonate(b: PackedFloat32Array, start: int, ex: PackedFloat32Array, rate: int, hz: float,
		decay: float, amp: float) -> void:
	var r := exp(-decay / rate)
	var w := TAU * hz / rate
	var c1 := 2.0 * r * cos(w)
	var c2 := -r * r
	var y1 := 0.0
	var y2 := 0.0
	var out := PackedFloat32Array()
	out.resize(ex.size())
	for i in ex.size():
		var y := ex[i] + c1 * y1 + c2 * y2
		y2 = y1
		y1 = y
		out[i] = y
	_add_peaked(b, start, out, amp)


## A part sliding on metal: not a hiss but stick-slip, a run of tiny catches
## (more of them the faster the hand goes) ringing the parts in two bands that
## move with the speed (f0 -> f1), over a faint friction noise. Quiet next to
## the knocks, as it is for real. rough: 0 smooth .. 1 gritty.
static func scrape(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, dur: float,
		amp: float, f0: float, f1: float, rough := 0.6) -> void:
	var start := int(at * rate)
	var n := maxi(int(dur * rate), 1)
	var end := mini(start + n, b.size())
	var out := PackedFloat32Array()
	out.resize(end - start)
	var lo1 := 0.0
	var bp1 := 0.0
	var lo2 := 0.0
	var bp2 := 0.0
	var next := 0.0
	for i in range(start, end):
		var u := float(i - start) / n
		var e := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.85, 1.0, u))
		var x := randf_noise(rng) * lerpf(0.5, 0.15, rough)
		next -= 1.0
		if next <= 0.0:
			x += pow(rng.randf(), 2.0) * (1.0 if rng.randf() < 0.5 else -1.0) * lerpf(2.0, 6.0, rough)
			next = rate / lerpf(250.0, 1400.0, e) * rng.randf_range(0.3, 1.7)
		var fc := minf(lerpf(f0, f1, u) * rng.randf_range(0.97, 1.03), rate / 6.5)
		var g1 := 2.0 * sin(PI * fc / rate)
		lo1 += g1 * bp1
		bp1 += g1 * (x - lo1 - 0.5 * bp1)
		var g2 := 2.0 * sin(PI * minf(fc * 2.7, rate / 6.5) / rate)
		lo2 += g2 * bp2
		bp2 += g2 * (x - lo2 - 0.7 * bp2)
		out[i - start] = (bp1 + bp2 * 0.5) * e
	_add_peaked(b, start, out, amp * 0.55)


## Finishes a piece of foley: a short diffuse tail of the street around the
## hands (allpass-smeared, so no comb ring), the tops rolled off like a mic
## hears them and a touch of saturation to glue the layers.
static func room(b: PackedFloat32Array, rate: int, _rng: RandomNumberGenerator, wet := 0.1) -> void:
	var tail := b.duplicate()
	var low := 0.0
	var a := _coef(3000.0, rate)
	for i in tail.size():
		low += (tail[i] - low) * a
		tail[i] = low
	for d_ms: float in [4.7, 7.3, 11.9, 17.3, 23.9]:
		var d := int(d_ms * 0.001 * rate)
		var g := 0.5
		var buf_in := tail.duplicate()
		for i in tail.size():
			var delayed := tail[i - d] if i >= d else 0.0
			var x := buf_in[i]
			tail[i] = -g * x + (buf_in[i - d] if i >= d else 0.0) + g * delayed
	var l1 := 0.0
	var l2 := 0.0
	var top := _coef(8500.0, rate)
	for i in b.size():
		var y := b[i] + tail[i] * wet
		l1 += (y - l1) * top
		l2 += (l1 - l2) * top
		b[i] = tanh(l2 * 1.3) / tanh(1.3)

## A rough throat: a buzzing source (pitch f0a -> f0b, wavering) through two
## formants (f1a -> f1b, f2a -> f2b), with rasp (a growl) and breath (air).
## shape 0 swells, 1 hits and fades, 2 rises to a peak at 70% then drops.
static func voice(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, dur: float,
		amp: float, f0a: float, f0b: float, f1a: float, f1b: float, f2a: float, f2b: float,
		rasp: float, breath: float, shape := 0, wobble := 5.0) -> void:
	var start := int(at * rate)
	var n := maxi(int(dur * rate), 1)
	var end := mini(start + n, b.size())
	var ph := 0.0
	var low1 := 0.0
	var bp1 := 0.0
	var low2 := 0.0
	var bp2 := 0.0
	var drift := 0.0
	var q1 := 0.2
	var q2 := 0.14
	for i in range(start, end):
		var u := float(i - start) / n
		var t := u * dur
		drift = drift * 0.9995 + (rng.randf() - 0.5) * 0.004
		var f0 := lerpf(f0a, f0b, u) * (1.0 + 0.03 * sin(TAU * wobble * t) + drift)
		ph = fposmod(ph + f0 / rate, 1.0)
		var src := ph * 2.0 - 1.0
		var growl := 1.0 - rasp * (0.5 + 0.5 * sin(TAU * 33.0 * t + 2.0 * sin(TAU * 7.0 * t)))
		src = src * growl + randf_noise(rng) * (breath + rasp * 0.3)
		var g1 := 2.0 * sin(PI * minf(lerpf(f1a, f1b, u), rate / 6.5) / rate)
		var g2 := 2.0 * sin(PI * minf(lerpf(f2a, f2b, u), rate / 6.5) / rate)
		low1 += g1 * bp1
		bp1 += g1 * (src - low1 - q1 * bp1)
		low2 += g2 * bp2
		bp2 += g2 * (src - low2 - q2 * bp2)
		var y := bp1 * q1 + bp2 * q2 * 0.8
		var e: float
		if shape == 0:
			e = pow(sin(PI * u), 0.6)
		elif shape == 1:
			e = minf(u / 0.04, 1.0) * pow(1.0 - u, 1.4)
		else:
			e = smoothstep(0.0, 0.7, u) if u < 0.7 else (1.0 - u) / 0.3
		b[i] += y * e * amp


## Saturation: louder and grittier (k > 1).
static func drive(b: PackedFloat32Array, k: float) -> void:
	var norm := 1.0 / tanh(k)
	for i in b.size():
		b[i] = tanh(b[i] * k) * norm


## The street throws the sound back: repeats copies, each later, quieter
## and darker.
static func echo(b: PackedFloat32Array, rate: int, delay: float, gain: float, lp: float, repeats := 2) -> void:
	var src := b.duplicate()
	var a := _coef(lp, rate)
	for r in repeats:
		var low := 0.0
		for i in src.size():
			low += (src[i] - low) * a
			src[i] = low
		var d := int(delay * rate * (r + 1))
		var g := pow(gain, r + 1)
		for i in range(d, b.size()):
			b[i] += src[i - d] * g


## Fades the end of a sound into its start, so it loops with no seam
## (xfade seconds of the buffer are folded over).
static func loopify(b: PackedFloat32Array, rate: int, xfade: float) -> PackedFloat32Array:
	var x := int(xfade * rate)
	var n := b.size() - x
	for i in x:
		var k := float(i) / x
		b[i] = b[i] * k + b[n + i] * (1.0 - k)
	return b.slice(0, n)


## Into a 16-bit stream. The loudness is evened out (the loudest 40 ms of
## every sound end up about as loud), the peaks are softly limited.
static func to_wav(b: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var n := b.size()
	var win := maxi(int(0.04 * rate), 1)
	var loud := 0.0
	var sum := 0.0
	for i in n:
		sum += b[i] * b[i]
		if i >= win:
			sum -= b[i - win] * b[i - win]
		if i % 64 == 0:
			loud = maxf(loud, sum / minf(i + 1, win))
	var gain := 0.32 / maxf(sqrt(loud), 0.0001)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var y := b[i] * gain
		# Soft knee above 0.8.
		if absf(y) > 0.8:
			y = signf(y) * (0.8 + 0.2 * tanh((absf(y) - 0.8) / 0.2))
		var tail := 1.0 if loop else clampf(float(n - i) / (rate * 0.01), 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(y * tail, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


# --- Guns ------------------------------------------------------------------------------

func gun(_v: int, rng: RandomNumberGenerator, rate: int, p: Dictionary) -> PackedFloat32Array:
	var b := buf(float(p.len), rate)
	# The snap, the blast, the pressure, the rumble.
	noise(b, rate, rng, 0.0, float(p.crack), j(rng, 1100.0), float(p.crack_lp), float(p.crack_lp) * 0.4, 80.0, 500.0)
	noise(b, rate, rng, 0.0005, float(p.body), j(rng, float(p.body_decay)), j(rng, float(p.lp0)), float(p.lp1), 25.0)
	tone(b, rate, 0.0, float(p.boom), j(rng, float(p.f0)), float(p.f1), 28.0, float(p.boom_decay))
	noise(b, rate, rng, 0.004, float(p.tail), j(rng, float(p.tail_decay)), float(p.tail_lp), float(p.tail_lp) * 0.6,
		3.0, 40.0, -1.0, 0.015)
	# Each gun's own voice (weapon_voice()): the key its body rings in, the
	# chrome that sings, the incendiary hiss, the rattle of a drum or a belt.
	if p.has("res"):
		band(b, rate, rng, 0.0, 0.09, float(p.res_amp), float(p.res), float(p.res) * 0.82, 0.22, 1)
	if p.has("ring"):
		ring(b, rate, 0.002, 0.12, [float(p.ring), float(p.ring) * 1.63], 26.0)
	if p.has("hiss"):
		band(b, rate, rng, 0.02, 0.5, 0.35, 3800.0, 2600.0, 1.0, 1)
	if p.has("rattle"):
		for k in 3:
			click(b, rate, rng, 0.03 + k * j(rng, 0.018), 0.05, float(p.get("click", 3000.0)) * 0.7)
	for e: Array in p.events:
		var kind := String(e[1])
		if kind == "click" and p.has("click"):
			click(b, rate, rng, j(rng, float(e[0]), 0.05), float(e[2]), float(p.click))
		else:
			_event(b, rate, rng, j(rng, float(e[0]), 0.05), kind, float(e[2]))
	drive(b, float(p.drive))
	echo(b, rate, j(rng, float(p.echo)), float(p.echo_gain), 1200.0, 2)
	return b


## The voice of one gun of WeaponCatalog: the sound of its type, turned by
## what the gun is (small or big, chrome, wood, tactical, a drum, a belt,
## incendiary, pump or semi-auto) and by a signature of its own drawn from
## its name: pitch, body resonance, brightness, tail, echo, action. {} for
## the launchers (their type sound is the gun).
static func weapon_voice(i: int) -> Dictionary:
	var entry: Array = WeaponCatalog.WEAPONS[posmod(i, WeaponCatalog.WEAPONS.size())]
	var gun_name := String(entry[0])
	var type := String(entry[2])
	if not GUNS.has(type):
		return {}
	var p: Dictionary = GUNS["suppressed" if gun_name.begins_with("Suppressed") else type].duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(gun_name)
	var size := rng.randf_range(0.88, 1.12)
	if _has_any(gun_name, ["Pocket", "Compact", "Mini", "Machine"]):
		size *= 0.8
	if _has_any(gun_name, ["Desert", "Hand Cannon", "Heavy", "Hunting", "Long", "Belt", "Box LMG"]):
		size *= 1.25
	p.f0 = float(p.f0) / size
	p.f1 = float(p.f1) / size
	p.boom = float(p.boom) * sqrt(size)
	p.tail = float(p.tail) * size
	p.tail_decay = float(p.tail_decay) / size
	p.body_decay = float(p.body_decay) / sqrt(size)
	p.lp0 = float(p.lp0) * rng.randf_range(0.75, 1.25)
	p.crack = float(p.crack) * rng.randf_range(0.8, 1.2)
	p.crack_lp = float(p.crack_lp) * rng.randf_range(0.8, 1.2)
	p.echo = float(p.echo) * rng.randf_range(0.8, 1.25)
	p.drive = float(p.drive) * rng.randf_range(0.85, 1.2)
	p.res = rng.randf_range(380.0, 1400.0) / sqrt(size)
	p.res_amp = rng.randf_range(0.25, 0.5)
	p.click = rng.randf_range(2200.0, 4200.0)
	if gun_name.contains("Chrome"):
		p.ring = rng.randf_range(2300.0, 3100.0)
	if _has_any(gun_name, ["Wood", "Classic", "Frontier", "Coach", "Jungle"]):
		p.lp0 = float(p.lp0) * 0.7
		p.crack = float(p.crack) * 0.8
		p.res = float(p.res) * 0.8
	if _has_any(gun_name, ["Tactical", "PDW", "Bullpup", "Carbine"]):
		p.tail_decay = float(p.tail_decay) * 1.4
		p.crack = float(p.crack) * 1.15
		p.echo_gain = float(p.echo_gain) * 0.8
	if gun_name.contains("Ember"):
		p.hiss = true
	if _has_any(gun_name, ["Drum", "Belt", "Box"]):
		p.rattle = true
	if type == "shotgun" and _has_any(gun_name, ["Riot", "Combat", "Tactical"]):
		p.events = []
	return p


static func _has_any(text: String, words: Array) -> bool:
	for w: String in words:
		if text.contains(w):
			return true
	return false


## Mechanical events after a shot (and inside reloads).
func _event(b: PackedFloat32Array, rate: int, rng: RandomNumberGenerator, at: float, kind: String, amp: float) -> void:
	match kind:
		"click":
			click(b, rate, rng, at, amp, 3400.0)

		"cylinder":
			click(b, rate, rng, at, amp, 2600.0)
			click(b, rate, rng, at + 0.03, amp * 0.6, 2900.0)
		"bolt_up":
			click(b, rate, rng, at, amp, 2200.0, 300.0)
		"bolt_back":
			band(b, rate, rng, at, 0.06, amp, 2000.0, 1500.0, 0.6, 0)
			click(b, rate, rng, at + 0.06, amp * 0.8, 2500.0)
		"bolt_fwd":
			band(b, rate, rng, at, 0.05, amp, 1500.0, 2100.0, 0.6, 0)
			click(b, rate, rng, at + 0.05, amp * 1.2, 2000.0, 260.0)
		"pump_back":
			band(b, rate, rng, at, 0.08, amp, 1500.0, 1100.0, 0.5, 0)
			click(b, rate, rng, at + 0.075, amp, 1700.0, 220.0)
		"pump_fwd":
			band(b, rate, rng, at, 0.07, amp, 1100.0, 1500.0, 0.5, 0)
			click(b, rate, rng, at + 0.065, amp * 1.2, 1900.0, 260.0)



func rocket_launch(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.2, rate)
	tone(b, rate, 0.0, 1.0, j(rng, 80.0), 38.0, 18.0, 9.0)
	noise(b, rate, rng, 0.0, 0.6, 60.0, 5000.0, 900.0, 40.0)
	# The motor: a hiss that roars up and away.
	noise(b, rate, rng, 0.02, 0.8, 3.0, 2600.0, 1400.0, 2.0, 200.0, 0.9, 0.08)
	band(b, rate, rng, 0.02, 0.9, 0.5, 2600.0, 1700.0, 0.9, 1)
	crackle(b, rate, rng, 0.05, 0.6, 40.0, 0.25, 2000.0)
	echo(b, rate, 0.15, 0.3, 900.0)
	return b


## The launcher's hollow "thoomp".
func grenade_launch(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	tone(b, rate, 0.0, 1.0, j(rng, 190.0), 70.0, 30.0, 22.0)
	band(b, rate, rng, 0.0, 0.14, 0.9, 340.0, 300.0, 0.12, 1)
	noise(b, rate, rng, 0.0, 0.5, 30.0, 1500.0, 500.0, 20.0)
	click(b, rate, rng, 0.06, 0.25, 1800.0, 200.0)
	echo(b, rate, 0.12, 0.2, 800.0)
	return b


func dry_fire(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.15, rate)
	click(b, rate, rng, 0.0, 0.8, j(rng, 2700.0), 350.0)
	click(b, rate, rng, 0.035, 0.25, 3300.0)
	return b


func explosion(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.8, rate)
	noise(b, rate, rng, 0.0, 0.9, 45.0, 8000.0, 2000.0, 30.0)
	tone(b, rate, 0.0, 1.1, j(rng, 100.0), 34.0, 8.0, 6.0)
	noise(b, rate, rng, 0.0, 0.9, j(rng, 2.8), 700.0, 120.0, 3.5, 0.0, -1.0, 0.01)
	# A few bits of debris coming down.
	crackle(b, rate, rng, 0.12, 0.8, 14.0, 0.18, 1500.0, 6000.0)
	drive(b, 1.5)
	echo(b, rate, j(rng, 0.22), 0.2, 700.0, 2)
	return b


# --- Flesh, bodies, players ----------------------------------------------------------------

## A bullet going into a body: a wet thud.
func flesh_hit(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.18, rate)
	noise(b, rate, rng, 0.0, 0.9, j(rng, 40.0), 1800.0, 400.0, 40.0)
	tone(b, rate, 0.0, 0.5, j(rng, 150.0), 70.0, 30.0, 35.0)
	band(b, rate, rng, 0.005, j(rng, 0.07), 0.5, j(rng, 950.0), 450.0, 0.4, 1)
	return b


## A zombie falls apart: the burst, a crack of bone, the body hitting the street.
func flesh_kill(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.75, rate)
	band(b, rate, rng, 0.0, j(rng, 0.26), 0.9, j(rng, 800.0), 280.0, 0.5, 1)
	noise(b, rate, rng, 0.0, 0.7, 14.0, 1400.0, 300.0, 10.0)
	noise(b, rate, rng, 0.012, 0.35, 300.0, 9000.0, 4000.0, 20.0, 1800.0)
	var fall := j(rng, 0.32, 0.2)
	tone(b, rate, fall, 0.7, 95.0, 48.0, 20.0, 18.0)
	noise(b, rate, rng, fall, 0.45, 25.0, 600.0, 200.0, 10.0)
	crackle(b, rate, rng, fall, 0.12, 60.0, 0.12, 800.0, 3000.0)
	return b


## A footstep on grit: quiet, never twice the same.
func step(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.12, rate)
	band(b, rate, rng, 0.0, j(rng, 0.06), 0.6, j(rng, 750.0, 0.2), 480.0, 0.6, 1)
	tone(b, rate, 0.0, 0.35, j(rng, 95.0), 60.0, 40.0, 50.0)
	crackle(b, rate, rng, 0.004, 0.05, 140.0, 0.12, 3000.0, 9000.0)
	return b


## Hit by a zombie: the blow and a grunt.
func hurt(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	tone(b, rate, 0.0, 0.9, j(rng, 115.0), 50.0, 20.0, 14.0)
	noise(b, rate, rng, 0.0, 0.7, 18.0, 900.0, 300.0, 15.0)
	var f := j(rng, 125.0, 0.15)
	voice(b, rate, rng, 0.02, j(rng, 0.24), 0.9, f, f * 0.78, 560.0, 620.0, 1000.0, 1150.0, 0.35, 0.35, 1)
	return b


## Sliding on gravel.
func slide(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	band(b, rate, rng, 0.0, 0.42, 0.8, j(rng, 1900.0), 900.0, 0.7, 1)
	noise(b, rate, rng, 0.0, 0.5, 6.0, 700.0, 300.0, 4.0, 0.0, 0.42, 0.02)
	crackle(b, rate, rng, 0.0, 0.38, 110.0, 0.22, 2500.0, 9000.0)
	return b


func melee_swing(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.2, rate)
	band(b, rate, rng, 0.0, j(rng, 0.17), 0.9, j(rng, 350.0), j(rng, 1300.0), 0.8, 0)
	return b


## The rifle butt hits: a thump with a crunch in it.
func melee_hit(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	tone(b, rate, 0.0, 1.0, j(rng, 170.0), 60.0, 25.0, 22.0)
	noise(b, rate, rng, 0.0, 0.8, 30.0, 2500.0, 500.0, 30.0)
	crackle(b, rate, rng, 0.003, 0.05, 160.0, 0.35, 1500.0, 7000.0)
	band(b, rate, rng, 0.01, 0.12, 0.4, 700.0, 350.0, 0.5, 1)
	return b


# --- Reloads -------------------------------------------------------------------------------
# Every step is the real sequence of the hands and the parts: knock() for parts
# striking, scrape() for parts sliding, room() for the street around them.

## The release pressed and the empty magazine sliding out of the grip.
func mag_out(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	knock(b, rate, rng, 0.0, 0.45, j(rng, 3400.0), 0.35)
	var t := j(rng, 0.018, 0.3)
	scrape(b, rate, rng, t, j(rng, 0.08, 0.2), 0.5, j(rng, 1700.0), 1100.0, 0.7)
	knock(b, rate, rng, t + 0.075, 0.18, j(rng, 2300.0), 0.5)
	room(b, rate, rng)
	return b


## A full magazine slid into the well until the catch takes it.
func mag_in(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	scrape(b, rate, rng, 0.0, j(rng, 0.045, 0.2), 0.45, 1200.0, j(rng, 1800.0), 0.7)
	var t := j(rng, 0.045, 0.15)
	knock(b, rate, rng, t, 0.9, j(rng, 2500.0, 0.12), 0.65, j(rng, 330.0))
	knock(b, rate, rng, t + j(rng, 0.022, 0.3), 0.25, j(rng, 3300.0), 0.5)
	room(b, rate, rng)
	return b


## The charging handle: drawn back against the spring, let go, slams home.
func rack(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.42, rate)
	knock(b, rate, rng, 0.0, 0.35, j(rng, 2700.0), 0.5)
	scrape(b, rate, rng, 0.008, j(rng, 0.065, 0.15), 0.6, 1500.0, 2300.0, 0.6)
	var back := j(rng, 0.07, 0.1)
	knock(b, rate, rng, back, 0.55, j(rng, 2100.0), 0.7, 260.0)
	var home := back + j(rng, 0.075, 0.2)
	scrape(b, rate, rng, home - 0.028, 0.028, 0.5, 2400.0, 1700.0, 0.5)
	knock(b, rate, rng, home, 1.0, j(rng, 2300.0, 0.1), 0.8, j(rng, 320.0))
	knock(b, rate, rng, home + j(rng, 0.03, 0.3), 0.2, j(rng, 3600.0), 0.6)
	room(b, rate, rng)
	return b


## A pistol's slide let go: it snaps home.
func slide_drop(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.25, rate)
	knock(b, rate, rng, 0.0, 0.3, j(rng, 3000.0), 0.4)
	scrape(b, rate, rng, 0.006, 0.024, 0.45, 2600.0, 1900.0, 0.5)
	knock(b, rate, rng, 0.03, 1.0, j(rng, 2700.0, 0.1), 0.8, j(rng, 400.0))
	knock(b, rate, rng, 0.03 + j(rng, 0.025, 0.3), 0.15, j(rng, 4100.0), 0.6)
	room(b, rate, rng)
	return b


## The latch pushed, the cylinder swung out against the frame, still spinning.
func cyl_open(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.35, rate)
	knock(b, rate, rng, 0.0, 0.5, j(rng, 3000.0), 0.6)
	scrape(b, rate, rng, 0.012, j(rng, 0.06, 0.2), 0.35, 900.0, 1300.0, 0.4)
	var t := j(rng, 0.075, 0.1)
	knock(b, rate, rng, t, 0.75, j(rng, 2200.0), 0.75, 300.0)
	for k in 3:
		knock(b, rate, rng, t + 0.03 + k * j(rng, 0.028, 0.25), 0.12, j(rng, 3800.0, 0.1), 0.7)
	room(b, rate, rng)
	return b


## The cylinder swung back in: the slam and the latch snapping.
func cyl_close(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	scrape(b, rate, rng, 0.0, 0.025, 0.35, 1300.0, 900.0, 0.4)
	knock(b, rate, rng, 0.025, 1.0, j(rng, 2000.0), 0.8, j(rng, 300.0))
	knock(b, rate, rng, 0.025 + j(rng, 0.045, 0.2), 0.3, j(rng, 3400.0), 0.6)
	room(b, rate, rng)
	return b


## A shell pushed by the thumb past the loading gate into the tube.
func shell_in(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.25, rate)
	scrape(b, rate, rng, 0.0, j(rng, 0.045, 0.2), 0.4, 900.0, 1400.0, 0.8)
	var t := j(rng, 0.04, 0.15)
	knock(b, rate, rng, t, 0.6, j(rng, 1800.0), 0.55, j(rng, 240.0))
	knock(b, rate, rng, t + j(rng, 0.008, 0.3), 0.3, j(rng, 1100.0), 0.2)
	noise(b, rate, rng, t, 0.3, 80.0, 1500.0, 500.0, 40.0, 100.0)
	room(b, rate, rng)
	return b


## The fore-end racked back to its stop and run forward again.
func pump(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	scrape(b, rate, rng, 0.0, j(rng, 0.075, 0.15), 0.6, 1300.0, 900.0, 0.7)
	var back := j(rng, 0.075, 0.1)
	knock(b, rate, rng, back, 0.75, j(rng, 1600.0), 0.7, j(rng, 230.0))
	var fwd := back + j(rng, 0.1, 0.2)
	scrape(b, rate, rng, fwd, j(rng, 0.06, 0.15), 0.65, 900.0, 1400.0, 0.7)
	knock(b, rate, rng, fwd + 0.06, 1.0, j(rng, 1800.0), 0.75, j(rng, 260.0))
	knock(b, rate, rng, fwd + 0.06 + j(rng, 0.02, 0.3), 0.25, j(rng, 3000.0), 0.6)
	room(b, rate, rng)
	return b


## The lever thrown, the hinge turning, the barrels (or the cover) dropping
## to their stop and the extractor ticking.
func break_open(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.4, rate)
	knock(b, rate, rng, 0.0, 0.7, j(rng, 1900.0), 0.65, 250.0)
	scrape(b, rate, rng, 0.02, j(rng, 0.11, 0.15), 0.25, 600.0, 450.0, 0.9)
	var t := j(rng, 0.13, 0.1)
	knock(b, rate, rng, t, 0.6, j(rng, 1500.0), 0.6, 210.0)
	knock(b, rate, rng, t + j(rng, 0.012, 0.3), 0.25, j(rng, 2900.0), 0.5)
	room(b, rate, rng)
	return b


## Swung shut: the slam and the lever snapping back.
func break_close(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.35, rate)
	scrape(b, rate, rng, 0.0, 0.035, 0.2, 500.0, 700.0, 0.9)
	knock(b, rate, rng, 0.035, 1.0, j(rng, 1700.0), 0.75, j(rng, 280.0))
	knock(b, rate, rng, 0.035 + j(rng, 0.03, 0.25), 0.4, j(rng, 2600.0), 0.6)
	room(b, rate, rng)
	return b


## The bolt handle lifted out of its notch and drawn back to the stop.
func bolt_open(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.35, rate)
	knock(b, rate, rng, 0.0, 0.6, j(rng, 2200.0), 0.6, 280.0)
	var t := j(rng, 0.1, 0.15)
	scrape(b, rate, rng, t, j(rng, 0.07, 0.15), 0.55, 2000.0, 1400.0, 0.6)
	knock(b, rate, rng, t + 0.07, 0.65, j(rng, 2500.0), 0.7)
	room(b, rate, rng)
	return b


## Pushed home picking up a round, then turned down and locked.
func bolt_close(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.35, rate)
	scrape(b, rate, rng, 0.0, j(rng, 0.055, 0.15), 0.55, 1400.0, 2100.0, 0.6)
	knock(b, rate, rng, 0.055, 0.9, j(rng, 2000.0), 0.75, j(rng, 270.0))
	knock(b, rate, rng, 0.055 + j(rng, 0.075, 0.2), 0.7, j(rng, 2300.0), 0.7, 290.0)
	room(b, rate, rng)
	return b


## The launcher's breech opened.
func tube_open(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.35, rate)
	scrape(b, rate, rng, 0.0, 0.11, 0.45, 800.0, 550.0, 0.5)
	knock(b, rate, rng, 0.1, 0.7, j(rng, 1400.0), 0.5, 200.0)
	room(b, rate, rng)
	return b


## The round seated deep in the tube and the breech closed on it.
func tube_load(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	knock(b, rate, rng, 0.0, 1.0, j(rng, 1200.0), 0.55, j(rng, 140.0))
	noise(b, rate, rng, 0.0, 0.5, 30.0, 700.0, 250.0, 15.0)
	knock(b, rate, rng, j(rng, 0.12), 0.55, j(rng, 2100.0), 0.65)
	room(b, rate, rng)
	return b


## A hand in a pouch: a few brushes of cloth and webbing.
func rustle(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	var t := 0.0
	for _k in rng.randi_range(2, 4):
		band(b, rate, rng, t, rng.randf_range(0.06, 0.14), rng.randf_range(0.3, 0.55),
			rng.randf_range(1800.0, 3200.0), rng.randf_range(1300.0, 2400.0), 1.3, 0)
		t += rng.randf_range(0.03, 0.07)
	crackle(b, rate, rng, 0.0, 0.18, 45.0, 0.08, 2000.0, 7000.0)
	return b


## The palm slapping the magazine home: skin on polymer, the mag shifting.
func mag_tap(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.2, rate)
	noise(b, rate, rng, 0.0, 0.7, 90.0, 2600.0, 700.0, 60.0, 120.0, -1.0, 0.0015)
	knock(b, rate, rng, 0.001, 0.6, j(rng, 1400.0), 0.15, j(rng, 190.0))
	knock(b, rate, rng, j(rng, 0.006, 0.3), 0.2, j(rng, 2900.0), 0.55)
	room(b, rate, rng)
	return b


## An ammunition belt pulled through: a run of links.
func belt(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	var t := 0.0
	for _k in 7:
		knock(b, rate, rng, t, rng.randf_range(0.15, 0.3), rng.randf_range(2200.0, 3200.0), 0.7)
		t += j(rng, 0.045, 0.25)
	scrape(b, rate, rng, 0.0, 0.32, 0.25, 1300.0, 1000.0, 0.8)
	room(b, rate, rng)
	return b


## One cartridge pushed into a chamber of the cylinder.
func cart_in(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.14, rate)
	scrape(b, rate, rng, 0.0, 0.018, 0.25, 2400.0, 3000.0, 0.5)
	knock(b, rate, rng, 0.018, 0.55, j(rng, 3300.0, 0.12), 0.7, j(rng, 600.0))
	room(b, rate, rng)
	return b


## The cylinder spun: a ratchet slowing down over its own whir.
func cyl_spin(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.4, rate)
	var t := 0.0
	var gap := 0.022
	while t < 0.3:
		knock(b, rate, rng, t, 0.22 * (1.0 - t / 0.35), j(rng, 3500.0, 0.05), 0.6)
		t += gap * rng.randf_range(0.9, 1.1)
		gap *= 1.12
	scrape(b, rate, rng, 0.0, 0.3, 0.12, 1800.0, 1200.0, 0.5)
	room(b, rate, rng)
	return b


## A rocket slid into the tube until it seats.
func rocket_slide(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.45, rate)
	scrape(b, rate, rng, 0.0, 0.32, 0.6, 650.0, 420.0, 0.6)
	knock(b, rate, rng, 0.3, 0.6, j(rng, 900.0), 0.35, j(rng, 160.0))
	room(b, rate, rng)
	return b

# --- Zombies -------------------------------------------------------------------------------

## The moan of the dead: low, wavering, never the same twice.
func zombie_moan(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var dur := rng.randf_range(1.2, 1.9)
	var b := buf(dur + 0.2, rate)
	var f := rng.randf_range(68.0, 105.0)
	voice(b, rate, rng, 0.0, dur, 1.0, f, f * rng.randf_range(0.7, 0.95), j(rng, 450.0), j(rng, 620.0),
		j(rng, 950.0), j(rng, 1150.0), rng.randf_range(0.4, 0.7), 0.25, 0, rng.randf_range(3.0, 6.0))
	return b


## About to strike: a snarl.
func zombie_growl(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.55, rate)
	var f := rng.randf_range(85.0, 110.0)
	voice(b, rate, rng, 0.0, j(rng, 0.45), 1.0, f, f * 0.75, 650.0, 520.0, 1250.0, 1050.0, 0.9, 0.5, 1, 9.0)
	drive(b, 2.0)
	return b


## The leaper about to pounce: a high, torn shriek.
func zombie_screech(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.7, rate)
	var f := rng.randf_range(240.0, 300.0)
	voice(b, rate, rng, 0.0, j(rng, 0.6), 1.0, f, f * 1.35, 820.0, 950.0, 2000.0, 2300.0, 0.6, 0.45, 2, 11.0)
	drive(b, 3.0)
	return b


## The spitter gathering its goo: a wet gurgle and a hawk.
func zombie_hork(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.7, rate)
	voice(b, rate, rng, 0.0, 0.55, 0.8, j(rng, 62.0), 55.0, 350.0, 420.0, 800.0, 900.0, 0.8, 0.6, 2, 13.0)
	for k in 7:
		var t := rng.randf() * 0.5
		tone(b, rate, t, 0.25, rng.randf_range(180.0, 260.0), rng.randf_range(420.0, 650.0), 60.0, 60.0)
	band(b, rate, rng, 0.5, 0.12, 0.7, 1800.0, 1200.0, 0.5, 1)
	return b


## The tank about to charge: a deep roar.
func zombie_tank(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.3, rate)
	var f := rng.randf_range(52.0, 60.0)
	voice(b, rate, rng, 0.0, 1.2, 1.0, f, f * 0.85, 380.0, 330.0, 800.0, 720.0, 0.85, 0.4, 2, 6.0)
	tone(b, rate, 0.0, 0.4, 48.0, 42.0, 2.0, 2.5, 0, 1.2, 0.2)
	drive(b, 2.5)
	return b


## A last gurgle as it falls.
func zombie_death(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.8, rate)
	var f := rng.randf_range(80.0, 105.0)
	voice(b, rate, rng, 0.0, j(rng, 0.65), 1.0, f, f * 0.5, 600.0, 380.0, 1100.0, 800.0, 0.7, 0.45, 1, 14.0)
	return b


func boss_roar(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.4, rate)
	voice(b, rate, rng, 0.0, 2.1, 1.0, j(rng, 48.0), 40.0, 400.0, 330.0, 820.0, 700.0, 1.0, 0.4, 2, 4.0)
	voice(b, rate, rng, 0.05, 2.0, 0.6, j(rng, 73.0), 60.0, 600.0, 450.0, 1300.0, 1000.0, 0.9, 0.3, 2, 5.0)
	tone(b, rate, 0.0, 0.6, 50.0, 38.0, 1.0, 1.2, 0, 2.2, 0.3)
	drive(b, 3.0)
	echo(b, rate, 0.24, 0.35, 600.0, 3)
	return b


## Clawing out of the ground: dirt and grit falling, a low groan.
func spawn(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.9, rate)
	crackle(b, rate, rng, 0.0, 0.7, 50.0, 0.4, 300.0, 1800.0)
	noise(b, rate, rng, 0.0, 0.6, 3.0, 300.0, 150.0, 2.0, 0.0, 0.7, 0.1)
	voice(b, rate, rng, 0.2, 0.6, 0.35, j(rng, 70.0), 60.0, 420.0, 500.0, 850.0, 900.0, 0.6, 0.3, 0)
	return b


## A huge blow on the ground (tank slam, mini-boss).
func slam(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.2, rate)
	tone(b, rate, 0.0, 1.3, j(rng, 85.0), 28.0, 8.0, 6.0)
	noise(b, rate, rng, 0.0, 1.0, 10.0, 1200.0, 150.0, 6.0)
	crackle(b, rate, rng, 0.05, 0.7, 30.0, 0.3, 800.0, 4000.0)
	drive(b, 2.0)
	echo(b, rate, 0.18, 0.3, 600.0)
	return b


# --- The player's body -------------------------------------------------------------------------

func heartbeat(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	tone(b, rate, 0.0, 1.0, j(rng, 78.0), 38.0, 14.0, 16.0, 0, -1.0, 0.012)
	noise(b, rate, rng, 0.0, 0.5, 30.0, 160.0, 90.0, 5.0)
	drive(b, 1.6)
	return b


## A sharp breath in, and the feet hitting the ground.
func get_up(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	band(b, rate, rng, 0.0, 0.38, 0.9, 500.0, 2100.0, 0.8, 2)
	tone(b, rate, 0.37, 0.8, 120.0, 55.0, 20.0, 20.0)
	noise(b, rate, rng, 0.37, 0.4, 30.0, 700.0, 300.0, 10.0)
	return b


## A tired breath out (health coming back).
func breath(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.5, rate)
	band(b, rate, rng, 0.0, j(rng, 0.42), 0.8, j(rng, 1300.0), 600.0, 1.0, 0)
	return b


## The cap popped off the needle.
func syringe_cap(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.15, rate)
	click(b, rate, rng, 0.0, 0.5, j(rng, 2600.0))
	tone(b, rate, 0.0, 0.3, 950.0, 600.0, 80.0, 80.0)
	return b


## Into the arm: a sharp tick and a hiss through the teeth.
func syringe_stab(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.4, rate)
	noise(b, rate, rng, 0.0, 0.6, 400.0, 12000.0, 6000.0, 100.0, 3000.0)
	band(b, rate, rng, 0.003, 0.04, 0.5, 1600.0, 1200.0, 0.4, 1)
	band(b, rate, rng, 0.03, 0.3, 0.5, 4200.0, 3200.0, 0.9, 1)
	voice(b, rate, rng, 0.02, 0.14, 0.35, j(rng, 135.0), 120.0, 500.0, 520.0, 1100.0, 1150.0, 0.2, 0.4, 1)
	return b


## The plunger going down: a faint squeak and the dose hissing in.
func syringe_push(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	band(b, rate, rng, 0.0, 0.5, 0.2, j(rng, 1800.0), 1950.0, 0.05, 0)
	band(b, rate, rng, 0.0, 0.55, 0.35, 3500.0, 2800.0, 1.0, 0)
	return b


## The dose hits: blood rushing in the ears, the heart kicks twice.
func syringe_rush(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.3, rate)
	tone(b, rate, 0.0, 0.9, 62.0, 40.0, 3.0, 2.5, 0, -1.0, 0.05)
	tone(b, rate, 0.0, 0.8, 80.0, 40.0, 14.0, 16.0)
	tone(b, rate, 0.19, 0.6, 76.0, 40.0, 14.0, 16.0)
	band(b, rate, rng, 0.05, 0.85, 0.6, 400.0, j(rng, 3000.0), 0.9, 0)
	drive(b, 1.5)
	return b


# --- Machines, city power, power-ups ----------------------------------------------------

## A syringe machine selling: the motor whirs, a clunk, the vial drops in the tray.
func vend(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.9, rate)
	tone(b, rate, 0.0, 0.25, 85.0, 150.0, 4.0, 2.0, 1, 0.36, 0.05)
	band(b, rate, rng, 0.0, 0.36, 0.3, 600.0, 900.0, 0.3, 0)
	tone(b, rate, 0.38, 0.8, 170.0, 60.0, 25.0, 25.0)
	noise(b, rate, rng, 0.38, 0.6, 40.0, 1500.0, 500.0, 30.0)
	var f := j(rng, 3400.0)
	ring(b, rate, 0.52, 0.3, [f, f * 1.5, f * 2.2], 30.0)
	ring(b, rate, 0.6, 0.15, [f * 1.04, f * 1.53], 35.0)
	return b


## A dropped power-up: something unholy waking up, low and breathy.
func power_up_drop(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.4, rate)
	for f in [55.0, 55.6, 82.4]:
		tone(b, rate, 0.0, 0.25, f, f, 1.0, 1.5, 1, 1.3, 0.5)
	band(b, rate, rng, 0.0, 1.2, 0.6, 2600.0, 600.0, 0.15, 0)
	_lowpass(b, rate, 900.0)
	tone(b, rate, 0.9, 0.5, 70.0, 40.0, 10.0, 8.0)
	return b


## Picked up: a deep blow, a dark chord and a cold shimmer.
func power_up(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.0, rate)
	tone(b, rate, 0.0, 1.0, 72.0, 34.0, 10.0, 4.0)
	noise(b, rate, rng, 0.0, 0.6, 10.0, 900.0, 200.0, 8.0)
	# A minor chord, each note a pair of slightly detuned saws.
	for f in [110.0, 130.81, 164.81]:
		tone(b, rate, 0.01, 0.18, f * 1.004, f * 1.004, 1.0, 1.6, 1, -1.0, 0.02)
		tone(b, rate, 0.01, 0.18, f * 0.996, f * 0.996, 1.0, 1.6, 1, -1.0, 0.02)
	_lowpass(b, rate, 1400.0)
	ring(b, rate, 0.02, 0.12, [1730.0, 2310.0, 3170.0, 4090.0], 3.0)
	echo(b, rate, 0.3, 0.3, 900.0)
	return b


## A power-up running out: the chord sinks away.
func power_up_end(_v: int, _rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.2, rate)
	for f in [110.0, 130.81, 164.81]:
		tone(b, rate, 0.0, 0.25, f, f * 0.6, 2.0, 2.2, 1, -1.0, 0.05)
	_lowpass(b, rate, 800.0)
	return b


## Points spent: an old brass cash register. A key struck, the crank
## ratcheting round, the drawer rolling out on its runners and slamming
## against its stop, and the "ching" of its bell (one strike, two struck
## tones beating a little, gone quickly).
func cash(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.9, rate)
	click(b, rate, rng, 0.0, 0.6, j(rng, 1400.0), 200.0)
	click(b, rate, rng, j(rng, 0.045), 0.45, 1600.0, 180.0)
	var t := 0.08
	while t < 0.2:
		click(b, rate, rng, t, 0.16, 1100.0)
		t += j(rng, 0.024, 0.15)
	band(b, rate, rng, 0.17, 0.12, 0.55, 520.0, 300.0, 0.7, 0)
	tone(b, rate, 0.28, 1.0, j(rng, 120.0), 55.0, 25.0, 22.0)
	noise(b, rate, rng, 0.28, 0.6, 35.0, 1100.0, 300.0, 20.0)
	click(b, rate, rng, 0.285, 0.3, 900.0)
	var f := j(rng, 1650.0, 0.03)
	tone(b, rate, 0.3, 0.3, f, f, 1.0, 9.0, 0, -1.0, 0.001)
	tone(b, rate, 0.3, 0.26, f * 1.008, f * 1.008, 1.0, 9.0, 0, -1.0, 0.001)
	tone(b, rate, 0.3, 0.1, f * 2.41, f * 2.41, 1.0, 16.0, 0, -1.0, 0.001)
	return b

## Double points: a handful of coins.
func coins(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	for k in 5:
		var f := rng.randf_range(2600.0, 4200.0)
		ring(b, rate, k * j(rng, 0.06), rng.randf_range(0.2, 0.4), [f, f * 1.38, f * 2.1], 22.0)
	return b


func part_pickup(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.4, rate)
	var f := j(rng, 1480.0)
	ring(b, rate, 0.0, 0.4, [f, f * 1.51, f * 2.7], 28.0)
	tone(b, rate, 0.0, 0.6, 220.0, 80.0, 30.0, 30.0)
	noise(b, rate, rng, 0.0, 0.3, 80.0, 3000.0, 800.0, 50.0)
	return b


func wrench(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	var f := j(rng, 820.0, 0.15)
	ring(b, rate, 0.0, 0.6, [f, f * 1.6, f * 3.01], 24.0)
	noise(b, rate, rng, 0.0, 0.6, 90.0, 5000.0, 1500.0, 60.0)
	return b


func repair(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.1, rate)
	for k in 5:
		click(b, rate, rng, k * 0.11, 0.5, rng.randf_range(1800.0, 2600.0), 300.0)
	tone(b, rate, 0.55, 1.0, 160.0, 60.0, 14.0, 10.0)
	ring(b, rate, 0.55, 0.3, [620.0, 1340.0, 2010.0], 7.0)
	noise(b, rate, rng, 0.55, 0.5, 14.0, 1200.0, 300.0, 10.0)
	return b


## The breaker clunks, the diesel coughs a few times and catches.
func power_on(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.6, rate)
	tone(b, rate, 0.0, 1.2, 130.0, 40.0, 16.0, 14.0)
	noise(b, rate, rng, 0.0, 0.8, 40.0, 1500.0, 400.0, 20.0)
	var t := 0.35
	var gap := 0.22
	while t < 2.4:
		var k := clampf((t - 0.35) / 1.4, 0.0, 1.0)
		noise(b, rate, rng, t, 0.5 + 0.4 * k, 30.0, 500.0, 200.0, 10.0)
		tone(b, rate, t, 0.4 + 0.3 * k, 70.0, 45.0, 20.0, 25.0)
		t += gap
		gap = maxf(gap * 0.82, 0.07)
	tone(b, rate, 1.0, 0.2, 100.0, 100.0, 1.0, 1.0, 1, 1.5, 0.6)
	_lowpass(b, rate, 2500.0)
	return b


# --- Barricades, the box, rounds -------------------------------------------------------

## Junk coming down: wood splintering, metal clanging, rubble.
func barricade_crash(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.6, rate)
	crackle(b, rate, rng, 0.0, 0.5, 70.0, 0.7, 900.0, 7000.0)
	tone(b, rate, 0.0, 1.0, j(rng, 100.0), 45.0, 10.0, 8.0)
	ring(b, rate, j(rng, 0.06), 0.35, [520.0, 1210.0, 1790.0, 2630.0], 5.0)
	crackle(b, rate, rng, 0.3, 1.0, 25.0, 0.35, 300.0, 1500.0)
	noise(b, rate, rng, 0.0, 0.8, 4.0, 900.0, 200.0, 3.0)
	echo(b, rate, 0.17, 0.3, 800.0)
	return b


func rubble(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	crackle(b, rate, rng, 0.0, 0.45, 30.0, 0.5, 300.0, 2000.0)
	tone(b, rate, 0.0, 0.5, j(rng, 120.0), 60.0, 20.0, 20.0)
	return b


## The box flipping through its guns: a ratchet in an old wooden crate.
func box_tick(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.12, rate)
	click(b, rate, rng, 0.0, 0.6, j(rng, 2200.0))
	band(b, rate, rng, 0.0, 0.05, 0.6, 650.0, 550.0, 0.3, 1)
	return b


## The lid creaks open and drops back.
func box_open(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.8, rate)
	# A creak: a quick run of tiny knocks through a wooden resonance.
	var t := 0.0
	while t < 0.4:
		band(b, rate, rng, t, 0.012, 0.6, j(rng, 900.0), 850.0, 0.1, 1)
		t += j(rng, 0.018, 0.4)
	tone(b, rate, 0.42, 0.9, 120.0, 55.0, 18.0, 16.0)
	noise(b, rate, rng, 0.42, 0.6, 30.0, 1200.0, 300.0, 20.0)
	return b


## The box leaving: a low, slow laugh from inside it.
func box_laugh(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.6, rate)
	var f := j(rng, 82.0)
	for k in 4:
		voice(b, rate, rng, k * 0.27, 0.22, 1.0 - k * 0.15, f * (1.0 - k * 0.04), f * 0.9 * (1.0 - k * 0.04),
			700.0, 650.0, 1100.0, 1050.0, 0.6, 0.6, 1, 8.0)
	_lowpass(b, rate, 1800.0)
	echo(b, rate, 0.2, 0.35, 700.0)
	return b


## A gun rises out of the box: one low bell.
func box_offer(_v: int, _rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.2, rate)
	_bell(b, rate, 0.0, 0.8, 196.0, 1.6)
	return b


## A bell: the partials of a real bell, the hum lasting longest.
func _bell(b: PackedFloat32Array, rate: int, at: float, amp: float, f: float, decay: float) -> void:
	var partials := [[0.5, 1.0, 0.6], [1.0, 0.8, 1.0], [1.19, 0.5, 1.4], [1.5, 0.35, 1.8],
		[2.0, 0.3, 2.2], [2.52, 0.2, 2.9], [3.0, 0.12, 3.5]]
	for p: Array in partials:
		tone(b, rate, at, amp * float(p[1]), f * float(p[0]), f * float(p[0]), 1.0, decay * float(p[2]), 0, -1.0, 0.001)


## A round begins: a church bell tolls once over a low rumble.
func round_start(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(3.0, rate)
	_bell(b, rate, 0.0, 1.0, 110.0, 1.2)
	noise(b, rate, rng, 0.0, 0.6, 1.5, 120.0, 80.0, 1.0, 0.0, 2.6, 0.05)
	echo(b, rate, 0.35, 0.3, 600.0)
	return b


## A round survived: the bell twice, higher and softer.
func round_end(_v: int, _rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.4, rate)
	_bell(b, rate, 0.0, 0.7, 165.0, 2.0)
	_bell(b, rate, 0.5, 0.5, 147.0, 2.0)
	return b


## Game over: the low bell, a heavy blow under it.
func game_over(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(3.2, rate)
	_bell(b, rate, 0.0, 1.0, 73.0, 0.9)
	tone(b, rate, 0.0, 0.8, 70.0, 30.0, 6.0, 3.0)
	noise(b, rate, rng, 0.0, 0.4, 3.0, 300.0, 100.0, 2.0)
	echo(b, rate, 0.4, 0.3, 500.0)
	return b


# --- The INFESTOR (alien guns) ----------------------------------------------------------------

func laser_light(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.3, rate)
	var f := j(rng, 1800.0)
	tone(b, rate, 0.0, 0.8, f, 160.0, 19.0, 21.0)
	tone(b, rate, 0.0, 0.4, f * 1.5, 240.0, 22.0, 25.0, 2)
	band(b, rate, rng, 0.0, 0.08, 0.4, 900.0, 400.0, 0.4, 1)
	tone(b, rate, 0.0, 0.3, 110.0, 90.0, 20.0, 32.0)
	return b


func laser_heavy(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.6, rate)
	var f := j(rng, 1300.0)
	tone(b, rate, 0.0, 0.8, f, 65.0, 12.0, 11.0)
	tone(b, rate, 0.0, 0.5, f * 0.5, 50.0, 10.0, 12.0, 1)
	band(b, rate, rng, 0.0, 0.2, 0.5, 700.0, 250.0, 0.3, 1)
	drive(b, 1.6)
	return b


## A gun given to the INFESTOR: wet, rising, alive.
func alien_upgrade(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.2, rate)
	tone(b, rate, 0.0, 0.6, 90.0, 800.0, 2.5, 1.5, 2, 1.0, 0.1)
	for k in 10:
		var t := rng.randf() * 0.9
		tone(b, rate, t, 0.25, rng.randf_range(150.0, 250.0), rng.randf_range(500.0, 900.0), 50.0, 40.0)
	band(b, rate, rng, 0.0, 1.0, 0.5, 300.0, 1500.0, 0.3, 0)
	return b


# --- Far away (ambience) ---------------------------------------------------------------------

func far_moan(v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := zombie_moan(v, rng, rate)
	_lowpass(b, rate, 700.0)
	return b


## A shot somewhere in the city, its echo rolling between the buildings.
func far_shot(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(2.0, rate)
	noise(b, rate, rng, 0.0, 1.0, 14.0, 1500.0, 300.0, 10.0)
	tone(b, rate, 0.0, 0.8, 90.0, 40.0, 10.0, 10.0)
	_lowpass(b, rate, 1000.0)
	echo(b, rate, j(rng, 0.32, 0.3), 0.5, 600.0, 3)
	return b


func far_boom(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(3.0, rate)
	tone(b, rate, 0.0, 1.0, 60.0, 25.0, 4.0, 2.0)
	noise(b, rate, rng, 0.0, 1.0, 1.4, 300.0, 70.0, 1.5)
	echo(b, rate, 0.45, 0.4, 300.0, 2)
	return b


## Someone, somewhere, screaming. Far, muffled, short.
func far_scream(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.4, rate)
	var f := rng.randf_range(330.0, 420.0)
	voice(b, rate, rng, 0.0, j(rng, 0.9), 1.0, f, f * 0.8, 900.0, 800.0, 1800.0, 1600.0, 0.3, 0.3, 2, 6.0)
	_lowpass(b, rate, 1200.0)
	echo(b, rate, 0.3, 0.4, 700.0, 2)
	return b


## Metal sheet or a sign bending in the wind.
func metal_creak(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.6, rate)
	var t := 0.0
	var f := j(rng, 520.0, 0.3)
	while t < 1.3:
		var k := t / 1.3
		band(b, rate, rng, t, 0.01, sin(PI * k), f * (1.0 + 0.3 * k), f * (1.0 + 0.3 * k), 0.04, 1)
		t += 0.012 + 0.03 * absf(sin(k * 9.0))
	return b


func crow(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(1.3, rate)
	for k in 2 + rng.randi() % 2:
		var at := k * j(rng, 0.38)
		voice(b, rate, rng, at, 0.22, 1.0, j(rng, 520.0), 430.0, 1400.0, 1200.0, 2200.0, 2000.0, 0.5, 0.6, 1, 20.0)
	_lowpass(b, rate, 3000.0)
	return b


# --- Loops (placed in the world by Ambience and the props) ------------------------------------

## A fire: a low roar breathing slowly, crackles and pops, a hiss.
func fire_loop(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 5.0
	var b := buf(span + 0.5, rate)
	noise(b, rate, rng, 0.0, 0.6, 0.0, 260.0, 260.0, 1.0, 40.0, span + 0.5)
	var n := b.size()
	for i in n:
		var t := float(i) / rate
		b[i] *= 0.7 + 0.3 * sin(TAU * 0.4 * t) * sin(TAU * 0.23 * t + 1.0)
	crackle(b, rate, rng, 0.0, span + 0.5, 24.0, 0.9, 1400.0, 9000.0, false)
	for k in 6:
		click(b, rate, rng, rng.randf() * span, 0.5, rng.randf_range(1200.0, 2200.0))
	noise(b, rate, rng, 0.0, 0.04, 0.0, 9000.0, 9000.0, 1.0, 4000.0, span + 0.5)
	return loopify(b, rate, 0.5)


## The diesel idling: a chug fourteen times a second, the shake of the
## housing, the hum of the alternator.
func generator_loop(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 2.0
	var b := buf(span + 0.25, rate)
	var pulses := int(14.0 * (span + 0.25))
	for k in pulses:
		var t := k / 14.0
		noise(b, rate, rng, t, j(rng, 0.8, 0.15), 40.0, 420.0, 200.0, 10.0)
		tone(b, rate, t, 0.4, 62.0, 48.0, 30.0, 30.0)
		if k % 2 == 0:
			band(b, rate, rng, t, 0.05, 0.25, 900.0, 700.0, 0.6, 1)
		if k % 3 == 0:
			click(b, rate, rng, t + 0.02, 0.06, rng.randf_range(1100.0, 1500.0))
	tone(b, rate, 0.0, 0.12, 100.0, 100.0, 1.0, 0.0, 0, span + 0.25, 0.01)
	tone(b, rate, 0.0, 0.06, 200.0, 200.0, 1.0, 0.0, 0, span + 0.25, 0.01)
	return loopify(b, rate, 0.25)


## A machine on the grid: the mains hum, a faint fizz.
func machine_hum(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 2.0
	var b := buf(span + 0.2, rate)
	tone(b, rate, 0.0, 0.5, 60.0, 60.0, 1.0, 0.0, 0, span + 0.2, 0.01)
	tone(b, rate, 0.0, 0.3, 120.0, 120.0, 1.0, 0.0, 0, span + 0.2, 0.01)
	tone(b, rate, 0.0, 0.12, 180.0, 180.0, 1.0, 0.0, 2, span + 0.2, 0.01)
	noise(b, rate, rng, 0.0, 0.05, 0.0, 6000.0, 6000.0, 1.0, 2500.0, span + 0.2)
	return loopify(b, rate, 0.2)


## The INFESTOR: something wet breathing and bubbling in the tank.
func infestor_loop(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 4.0
	var b := buf(span + 0.4, rate)
	noise(b, rate, rng, 0.0, 0.5, 0.0, 300.0, 300.0, 1.0, 30.0, span + 0.4)
	for i in b.size():
		var t := float(i) / rate
		b[i] *= 0.5 + 0.5 * sin(TAU * 0.5 * t)
	for k in int(span * 5.0):
		var t := rng.randf() * span
		tone(b, rate, t, rng.randf_range(0.15, 0.4), rng.randf_range(160.0, 260.0), rng.randf_range(450.0, 750.0),
			40.0, 45.0)
	return loopify(b, rate, 0.4)


## Over a power-up: a low, breathing drone.
func power_up_hum(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 3.0
	var b := buf(span + 0.3, rate)
	for f in [55.0, 55.5, 82.4]:
		tone(b, rate, 0.0, 0.3, f, f, 1.0, 0.0, 1, span + 0.3, 0.01)
	band(b, rate, rng, 0.0, span + 0.3, 0.4, 1500.0, 900.0, 0.2, 0)
	_lowpass(b, rate, 700.0)
	for i in b.size():
		b[i] *= 0.75 + 0.25 * sin(TAU * float(i) / rate)
	return loopify(b, rate, 0.3)


## Wind: gusts over a low hum (the menus and the streets).
func wind(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var span := 8.0
	var b := buf(span + 1.0, rate)
	var low := 0.0
	for i in b.size():
		var t := float(i) / rate
		var gust := 0.55 + 0.3 * sin(TAU * t / 8.0) + 0.15 * sin(TAU * t / 2.0 + 1.3)
		low += (randf_noise(rng) - low) * _coef(120.0 + 260.0 * gust, rate)
		b[i] = low * gust * 3.0 + sin(TAU * 55.0 * t) * 0.03
	return loopify(b, rate, 1.0)


# --- Menus: subtle, things in the city ------------------------------------------------------

## A tick of chalk.
func ui_move(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.07, rate)
	noise(b, rate, rng, 0.0, 0.6, 80.0, 9000.0, 4000.0, 50.0, 2500.0)
	tone(b, rate, 0.0, 0.25, j(rng, 230.0), 190.0, 40.0, 90.0)
	return b


## A heavy latch.
func ui_select(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.32, rate)
	tone(b, rate, 0.0, 0.9, 150.0, 55.0, 30.0, 18.0)
	noise(b, rate, rng, 0.0, 0.6, 120.0, 6000.0, 1500.0, 60.0)
	ring(b, rate, 0.0, 0.08, [1270.0, 1873.0], 26.0)
	click(b, rate, rng, j(rng, 0.07), 0.35, 1900.0, 200.0)
	return b


## A dull knock.
func ui_back(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.18, rate)
	tone(b, rate, 0.0, 0.8, j(rng, 120.0), 60.0, 25.0, 28.0)
	noise(b, rate, rng, 0.0, 0.4, 60.0, 1300.0, 400.0, 30.0)
	return b


## A typewriter key.
func ui_type(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.06, rate)
	noise(b, rate, rng, 0.0, 0.7, 160.0, 9000.0, 3000.0, 60.0, 1500.0)
	tone(b, rate, 0.0, 0.2, j(rng, 2100.0), 2100.0, 1.0, 200.0)
	tone(b, rate, 0.0, 0.3, 95.0, 80.0, 30.0, 80.0)
	return b


## Not possible: two muffled knocks.
func ui_error(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.25, rate)
	for k in 2:
		tone(b, rate, k * 0.09, 0.8, 110.0, 70.0, 30.0, 30.0)
		noise(b, rate, rng, k * 0.09, 0.4, 70.0, 900.0, 300.0, 30.0)
	return b


## Done (a name saved, joined a game): a rubber stamp on the chart.
func ui_buy(_v: int, rng: RandomNumberGenerator, rate: int) -> PackedFloat32Array:
	var b := buf(0.25, rate)
	tone(b, rate, 0.0, 0.9, j(rng, 160.0), 70.0, 30.0, 30.0)
	noise(b, rate, rng, 0.0, 0.6, 60.0, 2500.0, 600.0, 40.0)
	return b

## One-pole low-pass over the whole buffer.
static func _lowpass(b: PackedFloat32Array, rate: int, hz: float) -> void:
	var a := _coef(hz, rate)
	var low := 0.0
	for i in b.size():
		low += (b[i] - low) * a
		b[i] = low
