class_name Arsenal
extends RefCounted
## Everything the player can equip before a run: weapons for the two slots and
## perks. Prices are in Fragments (permanent currency, see Currency). Starter
## items cost 0 and are always unlocked.
##
## Weapons point at the WeaponCatalog (art, firing profile). On top of that
## each entry has:
##   slot      "primary" or "secondary"
##   price     Fragments to unlock
##   power     damage multiplier (starter weapons are weaker, so there is
##             something to work toward, but a skilled player can still win)
##   perfect / good   damage multipliers for on-beat shots
##   about     one line for the menus
##
## Perks: all their numbers live in "params"; the game asks for them through
## Game.perk_param(), so the effects stay in one place.

const WEAPONS: Array[Dictionary] = [
	# --- Primary ---
	{"weapon": 21, "slot": "primary", "price": 0, "power": 0.85, "perfect": 1.5, "good": 1.25,
		"about": "A rusty double barrel. Two shells, a brutal blast up close."},
	{"weapon": 22, "slot": "primary", "price": 350, "power": 1.0, "perfect": 1.5, "good": 1.25,
		"about": "Six shells and a wide spread that clears the way."},
	{"weapon": 39, "slot": "primary", "price": 550, "power": 1.15, "perfect": 1.5, "good": 1.25,
		"about": "A heavier double barrel that tears through a crowd."},
	{"weapon": 18, "slot": "primary", "price": 650, "power": 1.0, "perfect": 1.7, "good": 1.3,
		"about": "Slow and precise, pierces four zombies. Rewards perfect timing."},
	{"weapon": 43, "slot": "primary", "price": 900, "power": 1.0, "perfect": 1.5, "good": 1.25,
		"about": "Lobbed explosives that break up a horde."},
	{"weapon": 44, "slot": "primary", "price": 1300, "power": 1.0, "perfect": 1.5, "good": 1.25,
		"about": "One rocket, a huge blast. Make it count."},
	# --- Secondary ---
	{"weapon": 2, "slot": "secondary", "price": 0, "power": 0.85, "perfect": 1.5, "good": 1.25,
		"about": "A small pocket pistol. Light, quick and not very scary."},
	{"weapon": 0, "slot": "secondary", "price": 150, "power": 1.0, "perfect": 1.5, "good": 1.25,
		"about": "A reliable service pistol."},
	{"weapon": 6, "slot": "secondary", "price": 300, "power": 1.1, "perfect": 1.5, "good": 1.25,
		"about": "A heavy pistol that hits harder."},
	{"weapon": 7, "slot": "secondary", "price": 500, "power": 1.0, "perfect": 1.6, "good": 1.3,
		"about": "Six heavy rounds that pierce two zombies."},
	{"weapon": 19, "slot": "secondary", "price": 700, "power": 1.15, "perfect": 1.6, "good": 1.3,
		"about": "A long revolver for long shots."},
]

const PERK_SLOTS := 3

const PERKS: Array[Dictionary] = [
	{"id": "adrenaline", "name": "ADRENALINE", "price": 0,
		"about": "Health starts coming back sooner and faster.",
		"params": {"regen_delay": 2.4, "regen_rate": 55.0}},
	{"id": "quick_hands", "name": "QUICK HANDS", "price": 250,
		"about": "Reload 40% faster.",
		"params": {"reload_mult": 0.6}},
	{"id": "thick_skin", "name": "THICK SKIN", "price": 400,
		"about": "Take a lot more punishment: 150 health.",
		"params": {"max_health": 150.0}},
	{"id": "stage_dive", "name": "STAGE DIVE", "price": 450,
		"about": "A slide on the beat blasts the zombies around you away.",
		"params": {"radius": 96.0, "damage": 45.0}},
	{"id": "perfect_pitch", "name": "PERFECT PITCH", "price": 600,
		"about": "Wider timing windows for on-beat shots and slides.",
		"params": {"window_mult": 1.25}},
	{"id": "encore", "name": "ENCORE", "price": 700,
		"about": "Frenzy drains half as fast, and misses cost half as much.",
		"params": {"drain_mult": 0.5}},
]


static func weapons_for(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in WEAPONS:
		if w.slot == slot:
			out.append(w)
	return out


## Arsenal entry of a catalog weapon ({} if it is not in the arsenal).
static func weapon_entry(index: int) -> Dictionary:
	for w in WEAPONS:
		if int(w.weapon) == index:
			return w
	return {}


static func starter_weapon(slot: String) -> int:
	for w in WEAPONS:
		if w.slot == slot and int(w.price) == 0:
			return int(w.weapon)
	return int(weapons_for(slot)[0].weapon)


static func perk(id: String) -> Dictionary:
	for p in PERKS:
		if p.id == id:
			return p
	return {}


static func starter_perks() -> Array[String]:
	var out: Array[String] = []
	for p in PERKS:
		if int(p.price) == 0:
			out.append(String(p.id))
	return out
