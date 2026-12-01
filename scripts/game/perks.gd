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

const GLYPHS := {
	"heart": [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X...", "......."],
	"cross": ["..XXX..", "..XXX..", "XXXXXXX", "XXXXXXX", "XXXXXXX", "..XXX..", "..XXX.."],
	"reload": [".XXXXX.", "XX...XX", "X.....X", "....XXX", "X....X.", "XX...X.", ".XXXX.."],
	"bullets": [".X..X..", "XXX.XXX", "XXX.XXX", "X.X.X.X", "X.X.X.X", "XXX.XXX", "XXX.XXX"],
	"boot": ["..XXX..", "..XXX..", ".XXXX..", ".XXXX..", ".XXXXX.", "XXXXXXX", "XXXXXXX"],
	"bolt": ["...XX..", "..XX...", ".XX....", "XXXXXX.", "...XX..", "..XX...", ".XX...."],
}

static func get_perk(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return {}


## An exact 20px pixel-art badge, enlarged with nearest filtering in the HUD.
static func icon(id: String) -> Texture2D:
	var data := get_perk(id)
	if data.is_empty():
		return null
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	var color: Color = data.color
	for y in 20:
		for x in 20:
			var distance := Vector2(x - 9.5, y - 9.5).length()
			if distance <= 9.5:
				var shade := Color(0.03, 0.025, 0.04) if distance > 8.4 else color.darkened(0.58)
				if distance <= 8.4 and distance > 7.0:
					shade = color
				img.set_pixel(x, y, shade)
	var rows: Array = GLYPHS[data.icon]
	for y in 7:
		for x in 7:
			if rows[y][x] == "X":
				img.set_pixel(x + 6, y + 6, Color(1.0, 0.96, 0.86))
	return ImageTexture.create_from_image(img)
