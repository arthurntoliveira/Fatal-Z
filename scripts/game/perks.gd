class_name Perks
extends RefCounted
## Syringe catalog shared by the machines, player effects and HUD.
## Effects last until the player goes down or dies. No duplicate purchases.

const INJECTION_TIME := 1.6
## RECOVERY in solo: a fall puts the player down for SELF_REVIVE_TIME seconds,
## then they get back up alone (it uses up the syringe, like any fall). Up to
## SELF_REVIVES times a game; then the hospital machine runs out. In
## multiplayer RECOVERY halves the time to revive a teammate instead.
const SELF_REVIVE_TIME := 8.0
const SELF_REVIVES := 3
const SPOT_PERKS := {
	"perk_residential": "endurance", "perk_court": "double_dose",
	"perk_gas_station": "thick_skin", "perk_factory": "quick_hands",
	"perk_hospital": "adrenaline", "perk_military": "reflex",
}

## Prices start at 5000; mobility and reload upgrades lead up to health and damage.
const LIST: Array[Dictionary] = [
	{"id": "adrenaline", "name": "RECOVERY", "short": "REC",
		"about": "FASTER HEALING  ·  REVIVE TEAMMATES IN HALF THE TIME",
		"about_solo": "FASTER HEALING  ·  GET BACK UP WHEN YOU FALL",
		"price": 5000, "color": Color(0.85, 0.95, 1.0), "icon": "cross",
		"params": {"regen_delay_mult": 0.5, "regen_rate": 55.0, "revive_mult": 0.5}},
	{"id": "quick_hands", "name": "QUICK HANDS",
		"short": "RLD", "about": "RELOAD IN HALF THE TIME",
		"price": 8000, "color": Color(0.35, 0.6, 1.0), "icon": "reload",
		"params": {"reload_mult": 0.5}},
	{"id": "thick_skin", "name": "VITALITY", "short": "HP",
		"about": "250 MAX HEALTH",
		"price": 9000, "color": Color(1.0, 0.28, 0.22), "icon": "heart",
		"params": {"max_health": 250.0}},
	{"id": "double_dose", "name": "DOUBLE DOSE", "short": "DMG",
		"about": "2X DAMAGE  ·  FASTER FIRE RATE",
		"price": 10000, "color": Color(1.0, 0.82, 0.25), "icon": "bullets",
		"params": {"damage_mult": 2.0, "fire_rate_mult": 1.33}},
	{"id": "endurance", "name": "ENDURANCE", "short": "SPD",
		"about": "MOVE 25% FASTER",
		"price": 6000, "color": Color(0.35, 1.0, 0.45), "icon": "boot",
		"params": {"speed_mult": 1.25}},
	{"id": "reflex", "name": "REFLEX", "short": "SLD",
		"about": "SLIDE AGAIN AFTER 2 S",
		"price": 7000, "color": Color(0.8, 0.4, 1.0), "icon": "bolt",
		"params": {"slide_cooldown": 2.0}},
]

## Each syringe's dose is a different little bottle (so they read apart by
## shape, not only by color): rows of the silhouette from the top, as
## [first row, last row, half width, material]; "label": the rows of the
## pharmacy label (a stripe of the syringe's color, then the symbol);
## "liquid": the first row of liquid in the "liq" part.
## Materials: glass (empty), liq, metal, rubber, cap (the syringe's color),
## paint (a ring of the syringe's color on the glass).
const BOTTLES := {
	# RECOVERY: a glass ampoule with the break ring at its neck.
	"cross": {"rows": [[1, 3, 1, "glass"], [4, 4, 0, "paint"], [5, 5, 1, "glass"], [6, 6, 2, "glass"],
		[7, 8, 3, "glass"], [9, 19, 4, "liq"], [20, 20, 3, "liq"]], "liquid": 9, "label": [12, 17]},
	# QUICK HANDS: a cartridge, metal cap on top, plunger at the bottom.
	"reload": {"rows": [[1, 2, 3, "metal"], [3, 3, 4, "metal"], [4, 5, 4, "glass"], [6, 17, 4, "liq"],
		[18, 20, 4, "rubber"]], "liquid": 6, "label": [9, 14]},
	# VITALITY: a fat vial with a flip-off cap and a crimped collar.
	"heart": {"rows": [[1, 2, 3, "cap"], [3, 3, 3, "metal"], [4, 4, 2, "glass"], [5, 5, 4, "glass"],
		[6, 19, 5, "liq"], [20, 20, 4, "liq"]], "liquid": 7, "label": [11, 16]},
	# DOUBLE DOSE: a round flask with a rubber stopper.
	"bullets": {"rows": [[1, 2, 2, "rubber"], [3, 6, 1, "glass"], [7, 7, 3, "glass"], [8, 8, 4, "glass"],
		[9, 9, 5, "glass"], [10, 11, 6, "liq"], [12, 15, 7, "liq"], [16, 17, 6, "liq"], [18, 18, 5, "liq"],
		[19, 19, 4, "liq"], [20, 20, 3, "liq"]], "liquid": 10, "label": [12, 17]},
	# ENDURANCE: a dropper bottle, rubber bulb on a metal collar.
	"boot": {"rows": [[1, 1, 1, "rubber"], [2, 4, 2, "rubber"], [5, 6, 3, "metal"], [7, 7, 2, "glass"],
		[8, 8, 4, "glass"], [9, 19, 5, "liq"], [20, 20, 4, "liq"]], "liquid": 10, "label": [12, 17]},
	# REFLEX: an auto-injector pen, colored safety cap, needle at the tip.
	"bolt": {"rows": [[1, 4, 3, "cap"], [5, 5, 4, "metal"], [6, 16, 4, "liq"], [17, 17, 4, "metal"],
		[18, 19, 2, "rubber"], [20, 20, 0, "metal"]], "liquid": 6, "label": [8, 13]},
}

## The symbol stamped on the label, 5x5 ("X" = ink).
const SYMBOLS := {
	"cross": ["..X..", "..X..", "XXXXX", "..X..", "..X.."],
	"reload": ["XXXXX", ".X.X.", "..X..", ".XXX.", "XXXXX"],
	"heart": ["XX.XX", "XXXXX", "XXXXX", ".XXX.", "..X.."],
	"bullets": [".XXX.", "XXXXX", "X.X.X", "XXXXX", ".X.X."],
	"boot": ["X.X..", ".X.X.", "..X.X", ".X.X.", "X.X.."],
	"bolt": ["..XX.", ".XX..", "XXXXX", "..XX.", ".XX.."],
}

const ICON_SIZE := 22
const INK := Color(0.03, 0.025, 0.04)
const PAPER := Color(0.87, 0.83, 0.71)

static func get_perk(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return {}


## The syringe's bottle, 22x22 pixel art (2x in the HUD, nearest filtering).
static func icon(id: String) -> Texture2D:
	var data := get_perk(id)
	if data.is_empty():
		return null
	var color: Color = data.color
	var bottle: Dictionary = BOTTLES[data.icon]
	var n := ICON_SIZE
	var cx := n / 2
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	# The silhouette, row by row.
	var inside := {}
	for part in bottle.rows:
		for y in range(part[0], part[1] + 1):
			var hw: int = part[2]
			for x in range(cx - hw, cx + hw + 1):
				var t := float(x - (cx - hw)) / maxf(hw * 2.0, 1.0)
				img.set_pixel(x, y, _shade(String(part[3]), color, t, hw, x - (cx - hw), y == bottle.liquid))
				inside[Vector2i(x, y)] = true
	# Ink outline around it.
	for key: Vector2i in inside:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q: Vector2i = key + d
			if not inside.has(q) and q.x >= 0 and q.y >= 0 and q.x < n and q.y < n:
				img.set_pixelv(q, INK)
	# The label wraps around the body: a stripe of the syringe's color, then
	# the symbol in ink (the cross in red, like on a first aid kit).
	var top: int = bottle.label[0]
	for y in range(top, bottle.label[1] + 1):
		for x in n:
			if not inside.has(Vector2i(x, y)):
				continue
			var right := not inside.has(Vector2i(x + 1, y))
			var left := not inside.has(Vector2i(x - 1, y))
			var c := color.darkened(0.15) if y == top else PAPER
			if right:
				c = c.darkened(0.3)
			elif left:
				c = c.darkened(0.12)
			img.set_pixel(x, y, c)
	var ink := Color(0.72, 0.1, 0.08) if data.icon == "cross" else Color(0.13, 0.09, 0.08)
	var rows: Array = SYMBOLS[data.icon]
	for y in 5:
		for x in 5:
			if rows[y][x] == "X":
				img.set_pixel(cx - 2 + x, top + 1 + y, ink)
	return ImageTexture.create_from_image(img)


## One pixel of a bottle part: t = 0..1 across the row (light from the left),
## i = the pixel's column within the row.
static func _shade(material: String, color: Color, t: float, hw: int, i: int, surface: bool) -> Color:
	var base: Color
	match material:
		"glass":
			base = Color(0.3, 0.34, 0.37)
		"liq":
			base = color.darkened(0.12)
			if surface:
				base = color.lightened(0.3)
		"metal":
			base = Color(0.6, 0.6, 0.62)
		"rubber":
			base = Color(0.17, 0.15, 0.16)
		"cap", "paint":
			base = color
	if hw == 0:
		return base
	if i == 1 and material != "rubber":
		return base.lightened(0.5)
	if t >= 0.99:
		return base.darkened(0.45)
	if t >= 0.75:
		return base.darkened(0.22)
	if i == 0:
		return base.darkened(0.1)
	return base