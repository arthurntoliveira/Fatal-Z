class_name Arsenal
extends RefCounted
## Weapon rules of the Zombies mode, on top of the WeaponCatalog (art and
## firing profiles):
## - the STARTER pistol every game begins with, and how many guns fit in the
##   hands at once;
## - the Mystery Box price and pool (weights per weapon type: launchers and
##   snipers come up less);
## - ammo reserves per weapon type (spare magazines).
##
## Wall weapons and their prices are set per map (MapData.wall_buys).

## Service Pistol.
const STARTER := 0
## Weapons carried at once (a third one replaces the one in the hands).
const MAX_CARRIED := 2
const BOX_PRICE := 950

## Spare magazines per weapon type: reserve = magazine × this.
const RESERVE_MAGS := {
	"pistol": 6, "revolver": 6, "smg": 5, "rifle": 5, "shotgun": 6, "sawed_off": 12,
	"lmg": 3, "sniper": 6, "rocket": 10, "grenade": 6,
}

## Mystery Box weight per weapon type (higher = more common).
const BOX_WEIGHTS := {
	"pistol": 0.5, "revolver": 1.0, "smg": 1.0, "rifle": 1.0, "shotgun": 1.0, "sawed_off": 0.7,
	"lmg": 0.8, "sniper": 0.6, "rocket": 0.35, "grenade": 0.45,
}


static func reserve_for(index: int) -> int:
	var d := WeaponCatalog.get_weapon(index)
	return int(d.mag) * int(RESERVE_MAGS.get(String(d.type), 5))


## A random weapon from the Mystery Box, never one in `exclude`.
static func roll_box(exclude: Array = []) -> int:
	var options: Array[int] = []
	var weights: Array[float] = []
	var total := 0.0
	for i in WeaponCatalog.count():
		if i == STARTER or i in exclude:
			continue
		var w := float(BOX_WEIGHTS.get(String(WeaponCatalog.WEAPONS[i][2]), 1.0))
		options.append(i)
		weights.append(w)
		total += w
	var r := randf() * total
	for k in options.size():
		r -= weights[k]
		if r <= 0.0:
			return options[k]
	return options[-1] if not options.is_empty() else STARTER


## Any weapon but `not_this` (the spinning icons of the box).
static func random_weapon(not_this := -1) -> int:
	var i := randi() % WeaponCatalog.count()
	if i == not_this or i == STARTER:
		i = (i + 1 + randi() % (WeaponCatalog.count() - 2)) % WeaponCatalog.count()
	return i
