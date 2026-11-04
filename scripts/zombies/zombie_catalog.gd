class_name ZombieCatalog
extends RefCounted
## Zombie types: art, stats and behavior profile. Sprite sheets are 32x32
## frames (same format as the player) and face LEFT.
##
##   hp        health on round 1          speed     walk speed (px/s), randomized ±13%
##   damage    melee damage               reach     melee reach (px)
##   windup    melee wind-up (s)          cooldown  time between melee attacks (s)
##   scale     sprite scale               mass      knockback resistance (1 = walker)
##   points    points for a kill (money)  blood     blood color
##   special   "" / "leap" / "spit" / "charge" / "boss" (charge + ground slams)

const DIR := "res://assets/zombies/"
const FRAME := Vector2i(32, 32)

const TYPES := {
	"walker": {
		"folder": "Zombie1", "run": "Zombie_Run.png", "idle": "Zombie_Idle.png", "hit": "Zombie_Hit.png",
		"knocked": "Zombie_Knocked .png", "death": ["Zombie_Death 1.png", "Zombie_Death 2 .png"],
		"hp": 110.0, "speed": 78.0, "damage": 20.0, "reach": 26.0, "windup": 0.32, "cooldown": 1.0,
		"scale": 1.75, "mass": 1.0, "points": 60, "special": "", "blood": Color(0.52, 0.04, 0.04),
	},
	"tank": {
		"folder": "Zombie2", "run": "Zombie 2_Run.png", "idle": "Zombie 2_Idle.png", "hit": "Zombie 2_Hit.png",
		"knocked": "Zombie 2_Knocked.png", "death": ["Zombie 2_Death 1 .png", "Zombie 2_ Death 2 .png"],
		"hp": 650.0, "speed": 46.0, "damage": 28.0, "reach": 34.0, "windup": 0.5, "cooldown": 1.4,
		"scale": 2.5, "mass": 4.0, "points": 250, "special": "charge", "blood": Color(0.45, 0.04, 0.05),
	},
	"boss": {
		"folder": "Zombie2", "run": "Zombie 2_Run.png", "idle": "Zombie 2_Idle.png", "hit": "Zombie 2_Hit.png",
		"knocked": "Zombie 2_Knocked.png", "death": ["Zombie 2_Death 1 .png", "Zombie 2_ Death 2 .png"],
		"hp": 3500.0, "speed": 56.0, "damage": 30.0, "reach": 44.0, "windup": 0.5, "cooldown": 1.2,
		"scale": 3.6, "mass": 14.0, "points": 1500, "special": "boss", "blood": Color(0.42, 0.03, 0.05),
	},
	"leaper": {
		"folder": "Zombie4", "run": "Zombie 4_Run.png", "idle": "Zombie 4_Idle.png", "hit": "Zombie 4_Hit.png",
		"knocked": "Zombie 4_Knocked .png", "death": ["Zombie 4_Death .png"],
		"hp": 80.0, "speed": 104.0, "damage": 16.0, "reach": 24.0, "windup": 0.24, "cooldown": 0.9,
		"scale": 1.7, "mass": 0.8, "points": 80, "special": "leap", "blood": Color(0.56, 0.05, 0.05),
	},
	"spitter": {
		"folder": "Zombie3", "run": "Zombie 3_Run .png", "idle": "Zombie 3_Idle .png", "hit": "Zombie 3_Hit .png",
		"knocked": "Zombie 3_Knocked .png", "death": ["Zombie 3_Death.png"],
		"hp": 130.0, "speed": 56.0, "damage": 20.0, "reach": 26.0, "windup": 0.34, "cooldown": 1.1,
		"scale": 1.8, "mass": 1.1, "points": 80, "special": "spit", "blood": Color(0.62, 0.6, 0.12),
	},
}

static var _frames := {}


static func get_type(kind: String) -> Dictionary:
	return TYPES.get(kind, TYPES.walker)


## Shared SpriteFrames per type (built once): run, idle, hit, knocked, death_0..n.
static func frames(kind: String) -> SpriteFrames:
	if _frames.has(kind):
		return _frames[kind]
	var t := get_type(kind)
	var base: String = DIR + t.folder + "/"
	var f := SpriteFrames.new()
	f.remove_animation(&"default")
	_add(f, &"run", base + t.run, 11.0, true)
	_add(f, &"idle", base + t.idle, 8.0, true)
	_add(f, &"hit", base + t.hit, 22.0, false)
	_add(f, &"knocked", base + t.knocked, 10.0, true)
	var deaths: Array = t.death
	for i in deaths.size():
		_add(f, StringName("death_%d" % i), base + deaths[i], 13.0, false)
	_frames[kind] = f
	return f


static func death_count(kind: String) -> int:
	return (get_type(kind).death as Array).size()


static func _add(f: SpriteFrames, anim: StringName, path: String, fps: float, loop: bool) -> void:
	var tex := load(path) as Texture2D
	f.add_animation(anim)
	f.set_animation_speed(anim, fps)
	f.set_animation_loop(anim, loop)
	for i in roundi(tex.get_width() / float(FRAME.x)):
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(Vector2(i * FRAME.x, 0), FRAME)
		f.add_frame(anim, a)
