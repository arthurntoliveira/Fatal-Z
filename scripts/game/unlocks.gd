class_name Unlocks
extends RefCounted
## What the player owns: weapons, perks and stages, and buying them with
## Fragments. Also the loadout (equipped weapons and perks), which may only
## hold owned items.


static func has_weapon(index: int) -> bool:
	return index in Save.data.unlocked_weapons


static func has_perk(id: String) -> bool:
	return id in Save.data.unlocked_perks


## Buys a weapon. False if already owned, unknown or not affordable.
static func buy_weapon(index: int) -> bool:
	var entry := Arsenal.weapon_entry(index)
	if entry.is_empty() or has_weapon(index) or not Currency.spend(int(entry.price)):
		return false
	Save.data.unlocked_weapons.append(index)
	Save.save()
	return true


static func buy_perk(id: String) -> bool:
	var entry := Arsenal.perk(id)
	if entry.is_empty() or has_perk(id) or not Currency.spend(int(entry.price)):
		return false
	Save.data.unlocked_perks.append(id)
	Save.save()
	return true


## A stage is open when it needs nothing, or its required stage is completed.
static func stage_unlocked(stage: StageData) -> bool:
	return stage.unlock_after == "" or stage.unlock_after in Save.data.completed_stages


static func stage_completed(id: String) -> bool:
	return id in Save.data.completed_stages


static func complete_stage(id: String) -> void:
	if not stage_completed(id):
		Save.data.completed_stages.append(id)


# --- Loadout -----------------------------------------------------------------------

static func equipped(slot: String) -> int:
	return int(Save.data.loadout[slot])


static func equip_weapon(index: int) -> bool:
	var entry := Arsenal.weapon_entry(index)
	if entry.is_empty() or not has_weapon(index):
		return false
	Save.data.loadout[String(entry.slot)] = index
	Save.save()
	return true


static func equipped_perks() -> Array:
	return Save.data.loadout.perks


## Puts a perk in a slot (0..PERK_SLOTS-1); "" empties it. A perk already in
## another slot moves here.
static func set_perk_slot(slot: int, id: String) -> bool:
	if slot < 0 or slot >= Arsenal.PERK_SLOTS or (id != "" and not has_perk(id)):
		return false
	var perks: Array = []
	for i in Arsenal.PERK_SLOTS:
		perks.append(Save.data.loadout.perks[i] if i < Save.data.loadout.perks.size() else "")
	if id != "":
		var at := perks.find(id)
		if at >= 0:
			perks[at] = ""
	perks[slot] = id
	Save.data.loadout.perks = perks
	Save.save()
	return true


## Perk in a slot ("" = empty).
static func perk_in_slot(slot: int) -> String:
	var perks: Array = Save.data.loadout.perks
	return String(perks[slot]) if slot < perks.size() else ""
