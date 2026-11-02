class_name Currency
extends RefCounted
## FRAGMENTS: the permanent currency, earned at the end of a run and spent on
## weapons and perks. Separate from the score points of a run.
## The balance can never go negative; every change is saved right away.

const NAME := "FRAGMENTS"


static func balance() -> int:
	return int(Save.data.get("fragments", 0))


static func can_afford(amount: int) -> bool:
	return amount >= 0 and balance() >= amount


static func add(amount: int) -> void:
	if amount <= 0:
		return
	Save.data.fragments = balance() + amount
	Save.data.lifetime.fragments_earned = int(Save.data.lifetime.fragments_earned) + amount
	Save.save()


## Spends Fragments. False (and nothing changes) if the balance is too low.
static func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	Save.data.fragments = balance() - amount
	Save.save()
	return true
