extends MenuScreen
## Run preparation (and, with arsenal_mode, the ARSENAL screen of the main
## menu): primary and secondary weapons, three perk slots and, before a run,
## the difficulty.
##
## A/D browse everything, owned or not. Browsing to an owned item equips it
## right away; a locked one shows its price, and Enter buys it with Fragments
## (then it is equipped). Perk slots can be left EMPTY; a perk can only sit in
## one slot. Enter on START begins the run.

@export var arsenal_mode := false

## Item browsed in each row (index into that row's options).
var _browse := {}


func _setup() -> void:
	if arsenal_mode:
		set_header("ARSENAL", "WHAT YOU TAKE INTO THE NIGHT",
			"W / S  select      A / D  browse      ENTER  unlock      ESC  back")
	else:
		set_header(Game.stage.title, "GEAR UP",
			"W / S  select      A / D  browse      ENTER  unlock / start      ESC  back")
	for r in _rows():
		_browse[r] = _equipped_option(r)


func _rows() -> Array:
	var rows := ["PRIMARY", "SECONDARY"]
	for i in Arsenal.PERK_SLOTS:
		rows.append("PERK %d" % (i + 1))
	if arsenal_mode:
		rows.append("BACK")
	else:
		rows.append_array(["DIFFICULTY", "START"])
	return rows


# --- Options of each row -----------------------------------------------------------

## Values a row can take: catalog indices (weapons), perk ids ("" = empty) or
## difficulty levels.
func _options(r: String) -> Array:
	match r:
		"PRIMARY", "SECONDARY":
			return Arsenal.weapons_for(r.to_lower()).map(func(w: Dictionary) -> int: return int(w.weapon))
		"DIFFICULTY":
			return range(Difficulty.count())
	if r.begins_with("PERK"):
		var ids: Array = [""]
		for p in Arsenal.PERKS:
			ids.append(String(p.id))
		return ids
	return []


func _equipped_option(r: String) -> int:
	var opts := _options(r)
	match r:
		"PRIMARY", "SECONDARY":
			return maxi(opts.find(Unlocks.equipped(r.to_lower())), 0)
		"DIFFICULTY":
			return Game.difficulty
	if r.begins_with("PERK"):
		return maxi(opts.find(Unlocks.perk_in_slot(_perk_slot(r))), 0)
	return 0


func _perk_slot(r: String) -> int:
	return int(r.trim_prefix("PERK ")) - 1


func _browsed(r: String) -> Variant:
	var opts := _options(r)
	return opts[clampi(int(_browse.get(r, 0)), 0, opts.size() - 1)] if not opts.is_empty() else null


func _owned(r: String, v: Variant) -> bool:
	match r:
		"PRIMARY", "SECONDARY":
			return Unlocks.has_weapon(int(v))
		"DIFFICULTY":
			return true
	return String(v) == "" or Unlocks.has_perk(String(v))


func _price(r: String, v: Variant) -> int:
	if r == "PRIMARY" or r == "SECONDARY":
		return int(Arsenal.weapon_entry(int(v)).price)
	if r.begins_with("PERK") and String(v) != "":
		return int(Arsenal.perk(String(v)).price)
	return 0


func _item_name(r: String, v: Variant) -> String:
	match r:
		"PRIMARY", "SECONDARY":
			return String(WeaponCatalog.get_weapon(int(v)).name).to_upper()
		"DIFFICULTY":
			return Difficulty.get_level(int(v)).name
	return "EMPTY" if String(v) == "" else String(Arsenal.perk(String(v)).name)


# --- Rows ---------------------------------------------------------------------------

func _row_count() -> int:
	return _rows().size()


func _row_label(i: int) -> String:
	return _rows()[i]


func _row_value(i: int) -> String:
	var r: String = _rows()[i]
	if r in ["START", "BACK"]:
		return ""
	var v: Variant = _browsed(r)
	var text := _item_name(r, v)
	if not _owned(r, v):
		text += "   %d" % _price(r, v)
	return text


func _row_value_color(i: int) -> Color:
	var r: String = _rows()[i]
	if r in ["START", "BACK"]:
		return BONE
	var v: Variant = _browsed(r)
	if not _owned(r, v):
		return GOLD if Currency.can_afford(_price(r, v)) else LOCKED
	return BONE


func _on_change(i: int, step: int) -> void:
	var r: String = _rows()[i]
	var opts := _options(r)
	if opts.is_empty():
		return
	_browse[r] = posmod(int(_browse.get(r, 0)) + step, opts.size())
	var v: Variant = _browsed(r)
	if _owned(r, v):
		_equip(r, v)


func _equip(r: String, v: Variant) -> void:
	match r:
		"PRIMARY", "SECONDARY":
			Unlocks.equip_weapon(int(v))
		"DIFFICULTY":
			Game.difficulty = int(v)
		_:
			if r.begins_with("PERK"):
				var moved := Unlocks.perk_in_slot(_perk_slot(r)) != String(v) and String(v) in Unlocks.equipped_perks()
				Unlocks.set_perk_slot(_perk_slot(r), String(v))
				if moved:
					# The perk left another slot: keep those rows in sync.
					for other in _rows():
						if String(other).begins_with("PERK") and other != r:
							_browse[other] = _equipped_option(other)


func _on_accept(i: int) -> void:
	var r: String = _rows()[i]
	match r:
		"START":
			_start()
			return
		"BACK":
			_on_back()
			return
	var v: Variant = _browsed(r)
	if _owned(r, v):
		if not arsenal_mode:
			select(_rows().find("START"))
		return
	var price := _price(r, v)
	if not Currency.can_afford(price):
		notify("NOT ENOUGH %s  ·  %d MORE" % [Currency.NAME, price - Currency.balance()], BLOOD)
		return
	var bought := Unlocks.buy_weapon(int(v)) if (r == "PRIMARY" or r == "SECONDARY") else Unlocks.buy_perk(String(v))
	if bought:
		_equip(r, v)
		notify("UNLOCKED  %s" % _item_name(r, v), GOLD)
		_refresh()


func _on_back() -> void:
	leave_to(Game.MENU_SCENE if arsenal_mode else Game.STAGES_SCENE)


func _start() -> void:
	if _leaving:
		return
	_leaving = true
	Beat.stop_song(0.5)
	fade(0.0, 1.0, 0.5)
	get_tree().create_timer(0.55).timeout.connect(Game.start_run.bind(Game.stage))


# --- Details --------------------------------------------------------------------------

func _refresh_detail() -> void:
	var r: String = _rows()[row]
	match r:
		"PRIMARY", "SECONDARY":
			_weapon_detail(int(_browsed(r)))
		"DIFFICULTY":
			var d := Difficulty.get_level(int(_browsed(r)))
			detail_title.text = String(d.name)
			var w := float(d.window) * Game.perk_param("perfect_pitch", "window_mult", 1.0)
			detail_text.text = "%s\n\nTIMING  PERFECT +-%d ms   GOOD +-%d ms\nZOMBIE HEALTH  x%.2f\nDAMAGE TAKEN  x%.2f\nHORDE SIZE  x%.2f\nSCORE  x%.2f\n%s  x%.2f" % [
				d.about, roundi(Beat.perfect_window * w * 1000.0), roundi(Beat.good_window * w * 1000.0),
				d.enemy_hp, d.enemy_damage, d.enemy_count, d.score, Currency.NAME, d.reward]
		"START", "BACK":
			_summary()
		_:
			var id := String(_browsed(r))
			if id == "":
				detail_title.text = "EMPTY SLOT"
				detail_text.text = "No perk in this slot. Browse with A / D."
			else:
				var p := Arsenal.perk(id)
				detail_title.text = String(p.name)
				detail_text.text = String(p.about) + _status(r, id)


func _weapon_detail(index: int) -> void:
	var data := WeaponCatalog.get_weapon(index)
	var entry := Arsenal.weapon_entry(index)
	show_icon(data.texture, Rect2(data.used))
	detail_icon.modulate = Color.WHITE if Unlocks.has_weapon(index) else Color(0.35, 0.35, 0.38)
	detail_title.text = String(data.name).to_upper()
	var damage := float(data.damage) * float(entry.power)
	var pellets := "  x%d" % int(data.pellets) if int(data.pellets) > 1 else ""
	var accuracy := clampi(roundi(100.0 - float(data.spread) * 2.5), 10, 100)
	detail_text.text = "%s\n\nDAMAGE  %d%s      RATE  %.1f / s\nACCURACY  %d%%      MAGAZINE  %d\nRELOAD  %.1f s      PIERCE  %d\nON BEAT  PERFECT x%.2f   GOOD x%.2f%s" % [
		entry.about, roundi(damage), pellets, float(data.rate), accuracy, int(data.mag), float(data.reload),
		int(data.pierce), float(entry.perfect), float(entry.good), _status(_rows()[row], index)]


func _status(r: String, v: Variant) -> String:
	if _owned(r, v):
		return "\n\nOWNED"
	var price := _price(r, v)
	if Currency.can_afford(price):
		return "\n\nLOCKED  ·  %d %s  ·  ENTER TO UNLOCK" % [price, Currency.NAME]
	return "\n\nLOCKED  ·  %d %s  (you have %d)" % [price, Currency.NAME, Currency.balance()]


func _summary() -> void:
	var perks := []
	for p in Unlocks.equipped_perks():
		if String(p) != "":
			perks.append(String(Arsenal.perk(String(p)).name))
	var gear := "%s\n%s\n%s" % [String(WeaponCatalog.get_weapon(Unlocks.equipped("primary")).name).to_upper(),
		String(WeaponCatalog.get_weapon(Unlocks.equipped("secondary")).name).to_upper(),
		"  +  ".join(perks) if not perks.is_empty() else "NO PERKS"]
	if arsenal_mode:
		detail_title.text = "LOADOUT"
		detail_text.text = gear
	else:
		detail_title.text = "START THE SHOW"
		detail_text.text = "%s   ·   %s\n\n%s" % [Game.stage.title, Game.difficulty_data().name, gear]
