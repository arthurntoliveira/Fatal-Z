class_name WeaponCatalog
extends RefCounted
## Catalog of the weapons in res://assets/guns/ (one static image per gun, all
## facing right). Each gun belongs to a TYPE that defines how it fires and
## animates. Grip and muzzle points are detected from the image (the muzzle is
## the right end of the barrel; the grip is the handle behind the trigger);
## GRIP_OVERRIDES fixes the guns where the detection picks the wrong spot.

const DIR := "res://assets/guns/"

## Firing / animation profile per weapon type.
##   rate      shots per second          auto     hold to fire
##   mag       magazine size             reload   reload time (s)
##   spread    total cone in degrees     pellets  projectiles per shot
##   kick      recoil push-back (px)     kick_rot recoil rotation (rad)
##   shake     camera trauma per shot    push     player knockback (px/s)
##   range     hitscan range (px)        fire     "hitscan" / "rocket" / "grenade"
##   casing    "brass" / "shell" / ""    tracer   tracer width (px)
##   damage    damage per bullet / pellet (explosives: at the center of the blast)
##   pierce    zombies one bullet can go through
##   length    on-screen gun length in world px (the player is ~45 px tall);
##             each gun is scaled so its sprite matches this length
const TYPES := {
	"pistol": {"length": 15.0, "damage": 40.0, "pierce": 1, "rate": 5.0, "auto": false, "mag": 12, "reload": 1.0, "spread": 2.5, "pellets": 1,
		"kick": 5.0, "kick_rot": 0.16, "shake": 0.07, "push": 0.0, "range": 900.0,
		"fire": "hitscan", "casing": "brass", "tracer": 2.0},
	"revolver": {"length": 19.0, "damage": 95.0, "pierce": 2, "rate": 2.4, "auto": false, "mag": 6, "reload": 1.6, "spread": 1.0, "pellets": 1,
		"kick": 9.0, "kick_rot": 0.32, "shake": 0.16, "push": 40.0, "range": 1100.0,
		"fire": "hitscan", "casing": "", "tracer": 2.5},
	"smg": {"length": 23.0, "damage": 24.0, "pierce": 1, "rate": 13.0, "auto": true, "mag": 30, "reload": 1.4, "spread": 7.0, "pellets": 1,
		"kick": 3.5, "kick_rot": 0.07, "shake": 0.05, "push": 0.0, "range": 850.0,
		"fire": "hitscan", "casing": "brass", "tracer": 1.6},
	"rifle": {"length": 32.0, "damage": 38.0, "pierce": 1, "rate": 9.0, "auto": true, "mag": 30, "reload": 1.8, "spread": 3.0, "pellets": 1,
		"kick": 5.0, "kick_rot": 0.08, "shake": 0.08, "push": 0.0, "range": 1200.0,
		"fire": "hitscan", "casing": "brass", "tracer": 2.0},
	"shotgun": {"length": 32.0, "damage": 24.0, "pierce": 1, "rate": 1.4, "auto": false, "mag": 6, "reload": 2.0, "spread": 18.0, "pellets": 8,
		"kick": 11.0, "kick_rot": 0.34, "shake": 0.28, "push": 110.0, "range": 520.0,
		"fire": "hitscan", "casing": "shell", "tracer": 1.4},
	"sawed_off": {"length": 21.0, "damage": 22.0, "pierce": 1, "rate": 3.0, "auto": false, "mag": 2, "reload": 1.5, "spread": 28.0, "pellets": 10,
		"kick": 12.0, "kick_rot": 0.42, "shake": 0.32, "push": 140.0, "range": 380.0,
		"fire": "hitscan", "casing": "shell", "tracer": 1.4},
	"lmg": {"length": 36.0, "damage": 40.0, "pierce": 2, "rate": 11.0, "auto": true, "mag": 100, "reload": 3.2, "spread": 5.0, "pellets": 1,
		"kick": 5.0, "kick_rot": 0.06, "shake": 0.09, "push": 0.0, "range": 1100.0,
		"fire": "hitscan", "casing": "brass", "tracer": 2.0},
	"sniper": {"length": 40.0, "damage": 260.0, "pierce": 4, "rate": 1.0, "auto": false, "mag": 5, "reload": 2.4, "spread": 0.0, "pellets": 1,
		"kick": 14.0, "kick_rot": 0.3, "shake": 0.34, "push": 70.0, "range": 2200.0,
		"fire": "hitscan", "casing": "brass", "tracer": 3.2},
	"rocket": {"length": 36.0, "damage": 320.0, "pierce": 1, "rate": 0.8, "auto": false, "mag": 1, "reload": 2.2, "spread": 0.0, "pellets": 1,
		"kick": 12.0, "kick_rot": 0.18, "shake": 0.25, "push": 90.0, "range": 1400.0,
		"fire": "rocket", "casing": "", "tracer": 0.0},
	"grenade": {"length": 27.0, "damage": 150.0, "pierce": 1, "rate": 1.2, "auto": false, "mag": 4, "reload": 2.6, "spread": 0.0, "pellets": 1,
		"kick": 9.0, "kick_rot": 0.22, "shake": 0.16, "push": 40.0, "range": 560.0,
		"fire": "grenade", "casing": "", "tracer": 0.0},
}

## [display name, image number, type]
const WEAPONS := [
	["Service Pistol", 1, "pistol"], ["Wood Grip Pistol", 2, "pistol"],
	["Pocket Pistol", 3, "pistol"], ["Machine Pistol", 4, "smg"],
	["Suppressed Pistol", 5, "pistol"], ["Crimson Pistol", 6, "pistol"],
	["Desert Pistol", 7, "pistol"], ["Hand Cannon", 8, "revolver"],
	["Compact Pistol", 9, "pistol"], ["Chrome Pistol", 10, "pistol"],
	["Drum SMG", 11, "smg"], ["Bullpup SMG", 12, "smg"],
	["Tactical PDW", 13, "smg"], ["Tan PDW", 14, "smg"],
	["Box SMG", 15, "smg"], ["Stamped SMG", 16, "smg"],
	["Copper SMG", 17, "smg"], ["Street SMG", 18, "smg"],
	["Heavy Sniper", 19, "sniper"], ["Long Revolver", 20, "revolver"],
	["Frontier Revolver", 21, "revolver"], ["Sawed-Off", 22, "sawed_off"],
	["Pump Shotgun", 23, "shotgun"], ["Tactical Shotgun", 24, "shotgun"],
	["Wood Stock SMG", 25, "smg"], ["Chrome SMG", 26, "smg"],
	["Folding SMG", 27, "smg"], ["Classic SMG", 28, "smg"],
	["Mini SMG", 29, "smg"], ["Tactical SMG", 30, "smg"],
	["Urban SMG", 31, "smg"], ["Bullpup Rifle", 32, "rifle"],
	["Jungle Rifle", 33, "rifle"], ["Desert Rifle", 34, "rifle"],
	["Service Rifle", 35, "rifle"], ["Wood Rifle", 36, "rifle"],
	["Riot Shotgun", 37, "shotgun"], ["Ember Shotgun", 38, "shotgun"],
	["Combat Shotgun", 39, "shotgun"], ["Coach Gun", 40, "sawed_off"],
	["Hunting Shotgun", 41, "shotgun"], ["Carbine", 42, "rifle"],
	["Compact Carbine", 43, "smg"], ["Grenade Launcher", 44, "grenade"],
	["Rocket Launcher", 45, "rocket"], ["Belt LMG", 46, "lmg"],
	["Box LMG", 47, "lmg"], ["Desert Sniper", 48, "sniper"],
	["Wood Sniper", 49, "sniper"], ["Jungle Sniper", 50, "sniper"],
]

## Hand position (image px) for guns where the detection is wrong.
const GRIP_OVERRIDES := {
	11: Vector2(25, 14.5), 13: Vector2(31, 17.5), 16: Vector2(22.75, 16),
	17: Vector2(28, 16.25), 19: Vector2(44, 15.5), 29: Vector2(25, 16),
	41: Vector2(23.5, 14.5), 44: Vector2(17, 16.5), 48: Vector2(47.5, 13.25),
	49: Vector2(43, 14.5),
}

static var _cache := {}


static func count() -> int:
	return WEAPONS.size()


## Full data of weapon i: type stats + name, texture, grip and muzzle (image px).
static func get_weapon(i: int) -> Dictionary:
	i = posmod(i, WEAPONS.size())
	if _cache.has(i):
		return _cache[i]
	var entry: Array = WEAPONS[i]
	var d: Dictionary = TYPES[entry[2]].duplicate()
	d["name"] = entry[0]
	d["type"] = entry[2]
	d["index"] = i
	var tex: Texture2D = load(DIR + "%d.png" % entry[1])
	d["texture"] = tex
	var points := _analyze(tex.get_image())
	d["grip"] = GRIP_OVERRIDES.get(entry[1], points.grip)
	d["muzzle"] = points.muzzle
	d["used"] = points.used
	# Scale that makes the visible sprite as long as the type length.
	d["scale"] = d.length / float(points.used.size.x)
	_cache[i] = d
	return d


## Finds the muzzle (right end of the barrel) and the grip (top of the first
## handle-like drop below the receiver, skipping the stock on long guns).
static func _analyze(img: Image) -> Dictionary:
	if img.is_compressed():
		img.decompress()
	var u := img.get_used_rect()
	var xr := u.end.x - 1
	var top := u.end.y
	var bottom := u.position.y
	for y in range(u.position.y, u.end.y):
		if img.get_pixel(xr, y).a > 0.5:
			top = mini(top, y)
			bottom = maxi(bottom, y)
	var muzzle := Vector2(xr + 1, (top + bottom + 1) / 2.0)
	# Lowest opaque pixel of each column; the most common one is the receiver line.
	var col_bottom := {}
	var counts := {}
	for x in range(u.position.x, u.end.x):
		var b := -1
		for y in range(u.end.y - 1, u.position.y - 1, -1):
			if img.get_pixel(x, y).a > 0.5:
				b = y
				break
		col_bottom[x] = b
		if b >= 0:
			counts[b] = counts.get(b, 0) + 1
	var line := u.end.y - 1
	var best := -1
	for b in counts:
		if counts[b] > best or (counts[b] == best and b < line):
			best = counts[b]
			line = b
	# Groups of columns that drop below the receiver (handle, magazine, stock).
	var drops: Array[Vector2i] = []
	var start := -1
	for x in range(u.position.x, u.end.x + 1):
		var drop: bool = x < u.end.x and col_bottom[x] > line + 2
		if drop and start < 0:
			start = x
		elif not drop and start >= 0:
			drops.append(Vector2i(start, x - 1))
			start = -1
	var pick := Vector2i(u.position.x, u.position.x + 3)
	if not drops.is_empty():
		pick = drops[0]
		if u.size.x >= 34:
			for c in drops:
				if c.x > u.position.x + u.size.x * 0.22:
					pick = c
					break
	return {"grip": Vector2(pick.x + 2.5, line + 1.5), "muzzle": muzzle, "used": u}
