class_name Perks
extends RefCounted
## Perk effects. Perks will be bought from the perk machines in the city
## (not in the game yet); the code that applies each effect already asks for
## them through Game.has_perk() / Game.perk_param(), so a machine only has to
## add the id to Game.perks.
##
## All the numbers of a perk live in its "params".

const LIST: Array[Dictionary] = [
	{"id": "adrenaline", "name": "ADRENALINE",
		"about": "Health starts coming back sooner and faster.",
		"params": {"regen_delay": 2.4, "regen_rate": 55.0}},
	{"id": "quick_hands", "name": "QUICK HANDS",
		"about": "Reload 40% faster.",
		"params": {"reload_mult": 0.6}},
	{"id": "thick_skin", "name": "THICK SKIN",
		"about": "Take a lot more punishment: 150 health.",
		"params": {"max_health": 150.0}},
]


static func get_perk(id: String) -> Dictionary:
	for p in LIST:
		if p.id == id:
			return p
	return {}
