extends CanvasLayer
## Game HUD of the Zombies mode.
##
## - Top left: the round (chalk tally marks for rounds 1 to 5, then the
##   number, in blood red; it blinks between rounds), the name of the area
##   for a moment when the player walks into it, the health bar with a
##   beating pixel heart (Pulse), the points (the money: "+N" when earned,
##   "-N" when spent) and, until the power is on, the generator parts.
##   Kept clean on purpose: no score, no slide timer, no zombie count (the
##   score is on the results screen and in the pause menu).
## - Bottom left: the syringes held (the one being applied fills in).
## - Bottom center: what F does right now (buy a wall weapon, roll the box,
##   take a gun) with its price (gold when affordable, red when not), and the
##   timed power-ups running (INSTA-KILL, DOUBLE POINTS) with their seconds.
## - Center: the round callouts, director notices and the game over banner.
## - Edge markers for nearby zombies off screen (colored by kind) and for the
##   Mystery Box, plus a small arrow around the player pointing to the box.
## - The mini-boss health bar while it is alive.
## - The screen edges bleed as health drops; at low health they throb with the
##   heartbeat.
## - Multiplayer: the teammates (name, points, down / dead) in the top right,
##   name tags over their heads (Player), edge markers for teammates who are
##   down, the revive bar while holding F, and while down or dead a banner
##   (bleeding out / watching a teammate until the next round).
## - Multiplayer buy requests: "T ASK THE SQUAD" next to a price the player
##   cannot pay, and the teammates' requests under the team list (Y pays).
## - Bottom center, over the power-ups: the spitter's STENCH while it lasts
##   (a direct hit: the zombies around smell the player), with its seconds.
## - When nobody is left standing, GAME OVER shows, then the results screen.
## - Pause menu (Esc): resume, restart, quit to menu. In multiplayer the game
##   does not stop: resume or leave the game.

const INK := Color(0.02, 0.02, 0.04, 0.9)
const BLOOD := Color(0.74, 0.08, 0.06)
const BONE := Color(0.91, 0.86, 0.74)
const BONE_DIM := Color(0.58, 0.55, 0.49)
## The spitter's sick green (as its edge markers).
const STENCH := Color(0.7, 0.85, 0.25)
const RUST := Color(0.86, 0.47, 0.18)
const GOLD := Color(1.0, 0.8, 0.4)
const DAMAGE_LAYER := 5
const GeneratorPartScript := preload("res://scripts/maps/generator_part.gd")
## Seconds (real time) between the death and the results screen.
const RESULTS_DELAY := 4.2
## Arrow around the player pointing to the Mystery Box when it is off screen:
## distance from the player (screen px) and height of the player's center
## above their feet (world px).
const BOX_ARROW_RADIUS := 58.0
const BOX_ARROW_LIFT := 18.0
const HEART := [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]
const EDGE_COLORS := {"walker": Color(0.75, 0.72, 0.66), "leaper": Color(1.0, 0.74, 0.32),
	"spitter": Color(0.7, 0.85, 0.25), "tank": Color(0.92, 0.25, 0.15), "boss": Color(0.92, 0.12, 0.1)}

@export var director_path: NodePath = ^"../RoundDirector"
@export var interactor_path: NodePath = ^"../Interactor"
@export var bar_width: float = 280.0

var _director: RoundDirector
var _interactor: Interactor
var _player: Player
var _round_box: Control
var _round_number: Label
var _info: Label
var _points_label: Label
var _points_pop: Label
var _generator_goal: Label
## The four generator parts under the objective: dark until found.
var _parts_row: HBoxContainer
var _parts_shown := PackedInt32Array()
## The area the player is in: its name shows for a moment on the way in.
var _area_name := ""
var _area_t := 0.0
var _perk_box: VBoxContainer
var _perk_row: HBoxContainer
var _perk_key := ""
var _known_perks: Array[String] = []
var _callout: Label
var _callout_sub: Label
var _notice: Label
var _prompt_box: HBoxContainer
var _prompt_text: Label
var _prompt_price: Label
var _power_label: Label
var _stench_label: Label
var _boss_box: VBoxContainer
var _boss_bar: Control
var _boss: Zombie
var _damage_mat: ShaderMaterial
var _damage_rect: ColorRect
## Down: the world loses its color and throbs with the heart (downed.gdshader).
var _downed_mat: ShaderMaterial
var _downed_rect: ColorRect
var _downed := 0.0
var _shade: ColorRect
var _flash_rect: ColorRect
var _health_bar: Control
var _edge: Control
var _trail := 1.0
var _hit_flash := 0.0
var _over := false
var _round := 0
var _between := true
var _t := 0.0
var _shake := 0.0
var _pop_tween: Tween
var _callout_tween: Tween
var _notice_tween: Tween
var _team: Label
var _requests: Label
var _status: Label
var _status_sub: Label
var _hold_bar: Control
var _hub: NetGame


func _ready() -> void:
	_build()
	_build_damage_layer()
	# Keeps working while the game is paused (the pause menu lives here).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_director = get_node_or_null(director_path) as RoundDirector
	_interactor = get_node_or_null(interactor_path) as Interactor
	if _director:
		_director.round_started.connect(_on_round_started)
		_director.round_ended.connect(_on_round_ended)
		_director.points_changed.connect(_on_points_changed)
		_director.boss_spawned.connect(_on_boss_spawned)
		_director.notice.connect(_show_notice)
		_director.power_up_started.connect(_on_power_up)
		_director.purchase_failed.connect(func() -> void: _shake = 1.0)
		_director.game_over.connect(_on_game_over)
	_hub = NetGame.instance
	if _hub:
		_hub.power.changed.connect(_update_generator_goal)
		_update_generator_goal()
	if _director:
		_director.team_points_changed.connect(_update_team)
	await get_tree().process_frame
	_player = _hub.local_player if _hub else null
	if _player:
		_player.damaged.connect(func(_a: float) -> void: _hit_flash = 1.0)
	if _hub:
		for p in _hub.all_players():
			p.state_changed.connect(_on_player_state.bind(p))
		_hub.player_removed.connect(func(_id: int) -> void: _update_team())
	_update_team()


func _process(delta: float) -> void:
	_t += delta
	_hit_flash = maxf(_hit_flash - delta * 2.5, 0.0)
	_shake = maxf(_shake - delta * 3.0, 0.0)
	_flash_rect.color.a = maxf(_flash_rect.color.a - delta * 1.5, 0.0)
	_health_bar.queue_redraw()
	_edge.queue_redraw()
	_hold_bar.queue_redraw()
	_round_box.queue_redraw()
	_update_round_label()
	_update_info()
	_update_perks()
	_update_prompt()
	_update_power_ups()
	_update_stench()
	_update_status()
	if _hub and NetGame.online() and Engine.get_process_frames() % 10 == 0:
		_update_team()
	_update_requests()
	_points_label.position.x = sin(_t * 60.0) * 6.0 * _shake
	_points_label.label_settings.font_color = BONE.lerp(BLOOD, minf(_shake * 2.0, 1.0))
	if _player:
		var k := _player.health / _player.max_health
		_trail = move_toward(_trail, k, delta * 0.35) if _trail > k else k
	_boss_box.visible = is_instance_valid(_boss) and _boss.state != Zombie.State.DEAD and not _over
	if _boss_box.visible:
		_boss_bar.queue_redraw()
	var missing := 0.0
	if _player:
		missing = 1.0 - _player.health / _player.max_health
	var amount := pow(missing, 0.8) * 0.7 + _hit_flash * 0.35
	if _player and _player.is_standing() and missing > 0.6:
		amount += Pulse.heartbeat() * 0.25
	if _player and not _player.is_standing():
		amount = 0.6 + 0.3 * (_player.downed_fx.beat if _player.downed_fx else 0.0)
	_update_downed(delta)
	_damage_mat.set_shader_parameter(&"intensity", clampf(amount, 0.0, 1.0))
	_damage_rect.visible = amount > 0.01


# --- Build ---------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var box := VBoxContainer.new()
	box.position = Vector2(28, 12)
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_round_box = Control.new()
	_round_box.custom_minimum_size = Vector2(bar_width, 72)
	_round_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round_box.draw.connect(_draw_round)
	box.add_child(_round_box)
	_round_number = _label(80, BLOOD)
	_round_number.position = Vector2(0, -14)
	_round_box.add_child(_round_number)
	_info = _label(20, BONE_DIM)
	box.add_child(_info)
	_health_bar = Control.new()
	_health_bar.custom_minimum_size = Vector2(bar_width, 24)
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.draw.connect(_draw_health)
	box.add_child(_health_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(130, 44)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(holder)
	_points_label = _label(40, BONE)
	_points_label.text = "0"
	holder.add_child(_points_label)
	_points_pop = _label(30, GOLD)
	_points_pop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_points_pop.modulate.a = 0.0
	row.add_child(_points_pop)
	_generator_goal = _label(19, GOLD)
	box.add_child(_generator_goal)
	_parts_row = HBoxContainer.new()
	_parts_row.add_theme_constant_override("separation", 10)
	_parts_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_parts_row)
	for i in CityPower.PART_NAMES.size():
		var icon := TextureRect.new()
		icon.texture = GeneratorPartScript.sprite(i)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(48, 34)
		icon.pivot_offset = Vector2(24, 17)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_parts_row.add_child(icon)
		# A gold mark under the ones found.
		var mark := ColorRect.new()
		mark.name = "Found"
		mark.color = GOLD
		mark.position = Vector2(10, 34)
		mark.size = Vector2(28, 2)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(mark)

	# Bottom left: acquired syringes, in purchase order, and the application.
	_perk_box = VBoxContainer.new()
	_perk_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_perk_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_perk_box.offset_left = 28
	_perk_box.offset_bottom = -70
	_perk_box.add_theme_constant_override("separation", 5)
	_perk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perk_box.visible = false
	root.add_child(_perk_box)
	_perk_row = HBoxContainer.new()
	_perk_row.add_theme_constant_override("separation", 8)
	_perk_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perk_box.add_child(_perk_row)

	_boss_box = VBoxContainer.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_box.offset_top = 18
	_boss_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	root.add_child(_boss_box)
	var boss_name := _label(40, BLOOD)
	boss_name.text = "PATIENT ZERO"
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(boss_name)
	_boss_bar = Control.new()
	_boss_bar.custom_minimum_size = Vector2(520, 16)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.draw.connect(_draw_boss_bar)
	_boss_box.add_child(_boss_bar)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 150
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_callout = _label(80, BLOOD)
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.modulate.a = 0.0
	center.add_child(_callout)
	_callout_sub = _label(30, BONE_DIM)
	_callout_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_sub.modulate.a = 0.0
	center.add_child(_callout_sub)

	# Bottom center: notices, the timed power-ups and the F prompt.
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -150
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 6)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	_notice = _label(30, BONE)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.modulate.a = 0.0
	bottom.add_child(_notice)
	_stench_label = _label(30, STENCH)
	_stench_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stench_label.visible = false
	bottom.add_child(_stench_label)
	_power_label = _label(30, PowerUp.COLOR)
	_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_power_label)
	_prompt_box = HBoxContainer.new()
	_prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_box.add_theme_constant_override("separation", 14)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_prompt_box)
	_prompt_text = _label(30, BONE)
	_prompt_box.add_child(_prompt_text)
	_prompt_price = _label(30, GOLD)
	_prompt_box.add_child(_prompt_price)
	_hold_bar = Control.new()
	_hold_bar.custom_minimum_size = Vector2(320, 12)
	_hold_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hold_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_bar.draw.connect(_draw_hold)
	bottom.add_child(_hold_bar)

	# Top right: the teammates (multiplayer).
	_team = _label(20, BONE)
	_team.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_team.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_team.offset_right = -28
	_team.offset_top = 16
	_team.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_team)
	# Under it: the teammates' buy requests.
	_requests = _label(22, GOLD)
	_requests.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_requests.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_requests.offset_right = -28
	_requests.offset_top = 130
	_requests.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_requests)

	# Center: down / dead banner (multiplayer).
	var status_box := VBoxContainer.new()
	status_box.set_anchors_preset(Control.PRESET_CENTER)
	status_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	status_box.offset_top = 120
	status_box.alignment = BoxContainer.ALIGNMENT_CENTER
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status_box)
	_status = _label(50, BLOOD)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_box.add_child(_status)
	_status_sub = _label(24, BONE_DIM)
	_status_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_box.add_child(_status_sub)

	_edge = Control.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.draw.connect(_draw_edge)
	root.add_child(_edge)

	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(1.0, 0.97, 0.9, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash_rect)
	root.move_child(_flash_rect, 0)

	_shade = ColorRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.01, 0.0, 0.0, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)
	root.move_child(_shade, 0)


func _build_damage_layer() -> void:
	var vignette := CanvasLayer.new()
	vignette.name = "DamageVignette"
	vignette.layer = DAMAGE_LAYER
	add_child(vignette)
	_damage_rect = ColorRect.new()
	_damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = preload("res://assets/shaders/edge_pulse.gdshader")
	_damage_mat.set_shader_parameter(&"tint", Color(0.42, 0.0, 0.01))
	_damage_mat.set_shader_parameter(&"inner", 0.42)
	_damage_rect.material = _damage_mat
	_damage_rect.visible = false
	_downed_rect = ColorRect.new()
	_downed_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_downed_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_downed_mat = ShaderMaterial.new()
	_downed_mat.shader = preload("res://assets/shaders/downed.gdshader")
	_downed_rect.material = _downed_mat
	_downed_rect.visible = false
	vignette.add_child(_downed_rect)
	vignette.add_child(_damage_rect)


## The color drains while down (getting up alone it seeps back in as the
## adrenaline comes) and stays low while dead watching a teammate.
func _update_downed(delta: float) -> void:
	var target := 0.0
	if _player and not _over:
		if _player.is_down():
			target = 1.0
			if _player.self_reviving:
				target -= 0.6 * (1.0 - clampf(_player.bleed / Perks.SELF_REVIVE_TIME, 0.0, 1.0))
		elif _player.is_dead() and NetGame.online():
			target = 0.55
	_downed = move_toward(_downed, target, delta * (0.9 if target > _downed else 2.2))
	_downed_rect.visible = _downed > 0.005
	if _downed_rect.visible:
		_downed_mat.set_shader_parameter(&"amount", _downed)
		_downed_mat.set_shader_parameter(&"beat", _player.downed_fx.beat if _player and _player.downed_fx else 0.0)


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = maxi(4, roundi(size / 5.0))
	ls.outline_color = INK
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# --- Round ----------------------------------------------------------------------

## Rounds 1 to 5: chalk tally marks (the fifth one slashes the other four).
## From round 6 on: the number. Between rounds it blinks.
func _draw_round() -> void:
	if _round < 1 or _round > 5:
		return
	var col := _round_color()
	var cell := 4.0
	for i in mini(_round, 4):
		var x := 6.0 + i * 22.0
		for k in 14:
			var wob := roundf(sin(k * 1.7 + i * 3.1) * 0.6)
			var p := Vector2(x + wob * cell * 0.5 + k * 0.35 * cell * 0.25, 6.0 + k * cell)
			_round_box.draw_rect(Rect2(p - Vector2(2, 2), Vector2(cell + 4, cell + 4)), INK)
	for i in mini(_round, 4):
		var x := 6.0 + i * 22.0
		for k in 14:
			var wob := roundf(sin(k * 1.7 + i * 3.1) * 0.6)
			var p := Vector2(x + wob * cell * 0.5 + k * 0.35 * cell * 0.25, 6.0 + k * cell)
			_round_box.draw_rect(Rect2(p, Vector2(cell, cell)), col)
	if _round == 5:
		for k in 24:
			var p := Vector2(-4.0 + k * cell * 1.15, 50.0 - k * cell * 0.4).round()
			_round_box.draw_rect(Rect2(p - Vector2(2, 2), Vector2(cell + 4, cell + 4)), INK)
		for k in 24:
			var p := Vector2(-4.0 + k * cell * 1.15, 50.0 - k * cell * 0.4).round()
			_round_box.draw_rect(Rect2(p, Vector2(cell, cell)), col)


func _round_color() -> Color:
	if _between and _round > 0 and not _over:
		# Blinks white between rounds, like chalk being rubbed out.
		return BLOOD.lerp(BONE, 0.5 + 0.5 * sin(_t * 6.0))
	return BLOOD.lerp(Color(1.0, 0.3, 0.25), Pulse.heartbeat() * 0.3)


func _update_round_label() -> void:
	_round_number.visible = _round > 5
	if _round > 5:
		_round_number.text = str(_round)
		_round_number.label_settings.font_color = _round_color()


## The name of the area shows when the player walks into it, then fades.
func _update_info() -> void:
	var area_name := String(Game.map.title)
	var areas := get_tree().get_first_node_in_group(&"map_areas") as MapAreas
	if areas and _player:
		var here := areas.area_at(_player.global_position)
		if not here.is_empty():
			area_name = String(here.get("name", area_name))
	if area_name != _area_name:
		_area_name = area_name
		_area_t = 0.0
		_info.text = area_name
	_area_t += get_process_delta_time()
	_info.modulate.a = clampf(1.0 - (_area_t - 3.0) / 0.8, 0.0, 1.0)


func _on_round_started(n: int) -> void:
	_round = n
	_between = false
	if Rounds.is_boss_round(n):
		_show_callout("ROUND %d" % n, BLOOD, "PATIENT ZERO IS NEAR")
	else:
		_show_callout("ROUND %d" % n, BLOOD, "")


func _on_round_ended(n: int) -> void:
	_between = true
	_show_notice("ROUND %d SURVIVED" % n, BONE)


# --- Syringe inventory ---------------------------------------------------------------

func _update_perks() -> void:
	_perk_box.visible = is_instance_valid(_player) and _player.armed and not _over \
		and (not _player.perks.is_empty() or _player.is_injecting())
	if not is_instance_valid(_player):
		return
	var ids := PackedStringArray(_player.perks)
	if _player.is_injecting():
		ids.append(_player.pending_perk)
	var key := ",".join(ids) + ":" + _player.pending_perk
	if key != _perk_key:
		_perk_key = key
		for child in _perk_row.get_children():
			var was := String(child.name).trim_prefix("Syringe_")
			_perk_row.remove_child(child)
			if was not in ids and was in _known_perks:
				_drop_card(child as Control)
			else:
				child.queue_free()
		for id in ids:
			_add_perk_icon(id, id == _player.pending_perk)
		for id in _player.perks:
			if id not in _known_perks:
				var data := Perks.get_perk(id)
				_show_notice("%s ACTIVE" % data.name, data.color)
		_known_perks.assign(_player.perks)
	# The syringe being applied fills in as the dose goes in.
	if _player.is_injecting():
		var card := _perk_row.get_node_or_null(NodePath("Syringe_" + _player.pending_perk)) as Control
		if card:
			card.modulate.a = 0.3 + 0.6 * (1.0 - _player.injection_remaining / Perks.INJECTION_TIME)


## A syringe lost (going down): its card turns red and falls off the HUD.
func _drop_card(card: Control) -> void:
	var at := _perk_row.global_position + card.position
	_perk_box.get_parent().add_child(card)
	card.global_position = at
	card.pivot_offset = card.size / 2.0
	card.modulate = Color(1.0, 0.35, 0.3)
	var t := card.create_tween().set_parallel(true)
	t.tween_property(card, "position:y", card.position.y + 90.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(card, "rotation", randf_range(-0.9, 0.9), 0.8)
	t.tween_property(card, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(card.queue_free)


func _add_perk_icon(id: String, pending: bool) -> void:
	var data := Perks.get_perk(id)
	if data.is_empty():
		return
	var card := VBoxContainer.new()
	card.name = "Syringe_" + id
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_constant_override("separation", 1)
	_perk_row.add_child(card)
	var icon := TextureRect.new()
	icon.texture = Perks.icon(id)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(44, 44)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(icon)
	var caption := _label(15, data.color)
	caption.text = "..." if pending else String(data.short)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(caption)
	card.modulate.a = 0.45 if pending else 1.0
	if not pending:
		icon.pivot_offset = Vector2(22, 22)
		icon.scale = Vector2.ONE * 1.2
		create_tween().tween_property(icon, "scale", Vector2.ONE, 0.2)


# --- Health -----------------------------------------------------------------------

## Pixel heart + health bar. The heart beats (Pulse), redder
## when health is low.
func _draw_health() -> void:
	if _player == null:
		return
	var k := clampf(_player.health / _player.max_health, 0.0, 1.0)
	var low := k < 0.35
	var hb := Pulse.heartbeat()
	var cell := 2.0 + (2.0 if hb > 0.5 and (low or hb > 0.85) else 0.0)
	var heart_c := BLOOD.lerp(Color(1.0, 0.35, 0.3), hb * (1.0 if low else 0.4))
	var origin := Vector2(10, 12) - Vector2(3.5, 3.0) * cell
	for y in HEART.size():
		for x in 7:
			if HEART[y][x] == "X":
				_health_bar.draw_rect(Rect2(origin + Vector2(x, y) * cell - Vector2(2, 2), Vector2(cell + 4, cell + 4)), INK)
	for y in HEART.size():
		for x in 7:
			if HEART[y][x] == "X":
				_health_bar.draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell)), heart_c)
	var x0 := 28.0
	var w := roundf((bar_width - 40.0) * clampf(_player.max_health / 100.0, 0.6, 1.4) / 2.0) * 2.0
	var y := 8.0
	var h := 8.0
	_health_bar.draw_rect(Rect2(x0 - 2, y - 2, w + 4, h + 4), INK)
	_health_bar.draw_rect(Rect2(x0, y, w, h), Color(0.22, 0.03, 0.03))
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * _trail / 2.0) * 2.0, h), Color(0.95, 0.9, 0.85, 0.8))
	var fill := BLOOD.lerp(Color(1.0, 0.3, 0.25), hb * 0.6) if low else Color(0.78, 0.12, 0.1)
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * k / 2.0) * 2.0, h), fill)
	_health_bar.draw_rect(Rect2(x0, y, roundf(w * k / 2.0) * 2.0, 2), Color(1.0, 0.45, 0.4, 0.6))
	for i in range(1, int(_player.max_health / 25.0)):
		_health_bar.draw_rect(Rect2(x0 + roundf(w * i * 25.0 / _player.max_health), y, 2, h), Color(INK, 0.7))


# --- Edge markers -------------------------------------------------------------------

## Markers on the screen edge for zombies close by but off screen, and for
## the Mystery Box wherever it is.
func _draw_edge() -> void:
	if _player == null or _over:
		return
	var view := get_viewport().get_visible_rect()
	var inner := view.grow(-26.0)
	var xf := get_viewport().get_canvas_transform()
	var center := inner.get_center()
	for p in (_hub.all_players() if _hub else [_player]):
		if is_instance_valid(p) and (p as Player).is_down():
			_draw_down_ring(p, xf)
	for z in get_tree().get_nodes_in_group(&"zombies"):
		var zn := z as Zombie
		if zn.state == Zombie.State.EMERGE:
			continue
		var d := zn.global_position.distance_to(_player.global_position)
		if d > 760.0:
			continue
		var sp: Vector2 = xf * (zn.global_position + Vector2(0, -20))
		if view.has_point(sp):
			continue
		var p := _edge_point(sp, inner, center)
		var dir := (sp - center).normalized()
		var big := zn.kind == "tank" or zn.kind == "boss"
		var s := (12.0 if big else 8.0) * (1.0 + 0.6 * (1.0 - d / 760.0))
		var col: Color = EDGE_COLORS.get(zn.kind, BONE)
		col.a = lerpf(0.9, 0.35, d / 760.0)
		_arrow(p, dir, s, col)
	# Teammates who are down: a red cross on the edge, pointing at them.
	if _hub:
		for p in _hub.all_players():
			if p == _player or not p.is_down():
				continue
			var sp: Vector2 = xf * (p.global_position + Vector2(0, -20))
			var col := Color(1.0, 0.3, 0.25, 0.6 + 0.4 * Pulse.heartbeat())
			if view.has_point(sp):
				_cross(sp + Vector2(0, -44), col)
			else:
				var p2 := _edge_point(sp, inner, center)
				_arrow(p2, (sp - center).normalized(), 9.0, col)
				_cross(p2 - (sp - center).normalized() * 22.0, col)
	var box := get_tree().get_first_node_in_group(&"mystery_box") as MysteryBox
	if box and box.visible and box.state != MysteryBox.State.AWAY:
		var sp: Vector2 = xf * (box.global_position + Vector2(0, -24))
		if not view.has_point(sp):
			var p := _edge_point(sp, inner, center)
			var col := Color(MysteryBox.PAINT, 0.6 + 0.4 * Pulse.heartbeat())
			# A small arrow circling the player points the way to the box.
			var me: Vector2 = xf * (_player.global_position + Vector2(0, -BOX_ARROW_LIFT))
			var to_box := (sp - me).normalized()
			_arrow((me + to_box * BOX_ARROW_RADIUS).round(), to_box, 6.0, Color(MysteryBox.PAINT, 0.55 + 0.35 * Pulse.heartbeat()))
			_edge.draw_rect(Rect2(p - Vector2(11, 11), Vector2(22, 22)), INK)
			_edge.draw_rect(Rect2(p - Vector2(8, 8), Vector2(16, 16)), Color(0.05, 0.12, 0.12, 0.9))
			var glyph := MysteryBox.GLYPH
			for y in glyph.size():
				for x in 5:
					if glyph[y][x] == "#":
						_edge.draw_rect(Rect2(p + Vector2(x * 2 - 5, y * 2 - 7), Vector2(2, 2)), col)


## The ring of time at the feet of a player who is down (DownedFX.ring()),
## drawn here so it keeps its color over the drained screen. The cells behind
## the legs are left out, so it lies on the ground around them.
func _draw_down_ring(p: Player, xf: Transform2D) -> void:
	var r: Array = p.downed_fx.ring()
	var k: float = r[0]
	var color: Color = r[1]
	var dim: float = r[2]
	var cell := roundf(DownedFX.ART * xf.get_scale().x)
	var origin: Vector2 = (xf * (p.global_position + Vector2(0, -2))).round()
	var lit := roundi(k * DownedFX.RING_CELLS)
	var pulse := 0.85 + 0.15 * p.downed_fx.beat
	var cells: Array[Vector2] = []
	var shown: Array[bool] = []
	for i in DownedFX.RING_CELLS:
		var a := -PI / 2.0 + TAU * i / DownedFX.RING_CELLS
		var q := (Vector2(cos(a), sin(a)) * DownedFX.RING_RADIUS).round()
		cells.append(origin + q * cell - Vector2.ONE * cell / 2.0)
		shown.append(not (q.y < 0.0 and absf(q.x) < 5.0))
	for i in cells.size():
		if shown[i]:
			_edge.draw_rect(Rect2(cells[i] - Vector2.ONE * cell * 0.5, Vector2.ONE * cell * 2.0), Color(INK, 0.5 * pulse))
	for i in cells.size():
		if shown[i]:
			_edge.draw_rect(Rect2(cells[i], Vector2.ONE * cell), Color(color, (0.95 if i < lit else dim) * pulse))
	# The head of the ring, where it is filling or draining.
	if lit > 0 and lit < cells.size() and shown[lit - 1]:
		_edge.draw_rect(Rect2(cells[lit - 1], Vector2.ONE * cell), color.lightened(0.6))


## A pixel cross (a teammate is down here).
func _cross(p: Vector2, col: Color) -> void:
	p = p.round()
	_edge.draw_rect(Rect2(p - Vector2(9, 3), Vector2(18, 6)).grow(2.0), Color(INK, col.a))
	_edge.draw_rect(Rect2(p - Vector2(3, 9), Vector2(6, 18)).grow(2.0), Color(INK, col.a))
	_edge.draw_rect(Rect2(p - Vector2(9, 3), Vector2(18, 6)), col)
	_edge.draw_rect(Rect2(p - Vector2(3, 9), Vector2(6, 18)), col)


func _edge_point(sp: Vector2, inner: Rect2, center: Vector2) -> Vector2:
	var dir := (sp - center).normalized()
	var t := INF
	if dir.x != 0.0:
		t = minf(t, ((inner.end.x if dir.x > 0.0 else inner.position.x) - center.x) / dir.x)
	if dir.y != 0.0:
		t = minf(t, ((inner.end.y if dir.y > 0.0 else inner.position.y) - center.y) / dir.y)
	return (center + dir * t).round()


func _arrow(p: Vector2, dir: Vector2, s: float, col: Color) -> void:
	var side := dir.orthogonal()
	var tri := PackedVector2Array([p + dir * s, p - dir * s * 0.5 + side * s * 0.7, p - dir * s * 0.5 - side * s * 0.7])
	var out := PackedVector2Array([p + dir * (s + 4.0), p - dir * (s * 0.5 + 3.0) + side * (s * 0.7 + 4.0), p - dir * (s * 0.5 + 3.0) - side * (s * 0.7 + 4.0)])
	_edge.draw_colored_polygon(out, Color(INK, col.a))
	_edge.draw_colored_polygon(tri, col)


func _draw_boss_bar() -> void:
	if not is_instance_valid(_boss):
		return
	var w := _boss_bar.size.x
	var k := clampf(_boss.health / _boss.max_health, 0.0, 1.0)
	_boss_bar.draw_rect(Rect2(-4, -4, w + 8, 20), INK)
	_boss_bar.draw_rect(Rect2(0, 0, w, 12), Color(0.25, 0.03, 0.03))
	_boss_bar.draw_rect(Rect2(0, 0, roundf(w * k / 2.0) * 2.0, 12), BLOOD.lerp(Color(1.0, 0.4, 0.3), Pulse.heartbeat() * 0.4))
	for i in range(1, 10):
		_boss_bar.draw_rect(Rect2(roundf(w * i / 10.0), 0, 2, 12), Color(INK, 0.6))


# --- Prompt and power-ups -----------------------------------------------------------

func _update_generator_goal() -> void:
	_generator_goal.text = _hub.power.objective()
	_generator_goal.visible = not _generator_goal.text.is_empty()
	var grid := _hub.power
	_parts_row.visible = grid.stage == CityPower.Stage.BROKEN
	for i in _parts_row.get_child_count():
		var icon := _parts_row.get_child(i) as TextureRect
		var found := i in grid.collected
		icon.get_node(^"Found").visible = found
		if not found:
			# Not found yet: a faded shape of it, like a gap on a tool board.
			icon.modulate = Color(0.22, 0.22, 0.22, 0.4)
			continue
		icon.modulate = Color.WHITE
		if i in _parts_shown:
			continue
		# Just found: it drops into its place with a flash.
		icon.scale = Vector2.ONE * 1.6
		icon.modulate = Color(2.2, 2.0, 1.6)
		var t := icon.create_tween().set_parallel(true)
		t.tween_property(icon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(icon, "modulate", Color.WHITE, 0.5)
	_parts_shown = grid.collected.duplicate()


func _update_prompt() -> void:
	var p: Dictionary = _interactor.prompt() if _interactor and not _over else {}
	_prompt_box.visible = not p.is_empty()
	if p.is_empty():
		return
	var info := bool(p.get("info", false))
	_prompt_text.text = String(p.text) if info else "%s   %s" % [Settings.key_name(&"interact"), String(p.text)]
	_prompt_text.label_settings.font_color = BONE_DIM if info else BONE
	if float(p.get("hold", 0.0)) > 0.0:
		_prompt_text.text = "HOLD %s   %s" % [Settings.key_name(&"interact"), String(p.text)]
	var price := int(p.get("price", 0))
	_prompt_price.visible = price > 0
	_prompt_price.text = _thousands(price)
	var affordable := _director != null and _director.can_afford(price)
	_prompt_price.label_settings.font_color = GOLD if affordable else BLOOD
	if _interactor.can_request():
		_prompt_text.text += "   ·   %s  ASK THE SQUAD" % Settings.key_name(&"request_buy")


## The teammates' buy requests (newest last: Y pays for it).
func _update_requests() -> void:
	_requests.visible = false
	if _director == null or _over or not NetGame.online():
		return
	var open := _director.open_requests()
	if open.is_empty():
		return
	var lines := []
	for r in open:
		lines.append("%s ASKS: %s   %s   %d" % [Net.player_name(int(r.from)), String(r.text),
			_thousands(int(r.price)), ceili(maxf(float(r.left), 0.0))])
	lines.append("%s   PAY FOR %s" % [Settings.key_name(&"accept_request"), Net.player_name(int(open[-1].from))])
	_requests.text = "\n".join(lines)
	_requests.visible = true


## Fills while F is held next to a downed teammate.
func _draw_hold() -> void:
	var k := _interactor.hold_progress() if _interactor and not _over else -1.0
	if k < 0.0:
		return
	var w := _hold_bar.size.x
	_hold_bar.draw_rect(Rect2(-3, -3, w + 6, 18), INK)
	_hold_bar.draw_rect(Rect2(0, 0, w, 12), Color(0.1, 0.2, 0.08))
	_hold_bar.draw_rect(Rect2(0, 0, roundf(w * k / 2.0) * 2.0, 12), PowerUp.COLOR)


# --- Team (multiplayer) --------------------------------------------------------------

## Teammates in the top right: name, points, and DOWN / DEAD.
func _update_team() -> void:
	if _team == null:
		return
	if _hub == null or not NetGame.online():
		_team.text = ""
		return
	var lines := []
	for p in _hub.all_players():
		if p == _player:
			continue
		var tag := ""
		if p.is_down():
			tag = "   DOWN %d" % ceili(p.bleed)
		elif p.is_dead():
			tag = "   DEAD"
		var pts := _director.player_points(p.peer_id) if _director else 0
		lines.append("%s   %s%s" % [Net.player_name(p.peer_id), _thousands(pts), tag])
	_team.text = "\n".join(lines)


func _on_player_state(_old: int, new: int, p: Player) -> void:
	if _over:
		return
	var who: String = Net.player_name(p.peer_id)
	if new == Player.State.DOWNED:
		# Down yourself: the screen and the banner say it already.
		if p != _player:
			_show_notice("%s IS DOWN" % who, BLOOD)
	elif new == Player.State.DEAD and p != _player and NetGame.online():
		_show_notice("%s BLED OUT" % who, BLOOD)
	_update_team()


## Down: bleeding out. Dead: watching a teammate until the next round.
func _update_status() -> void:
	_status.visible = false
	_status_sub.visible = false
	if _over or _player == null or not (NetGame.online() or _player.self_reviving):
		return
	if _player.is_down():
		_status.visible = true
		_status_sub.visible = true
		_status.text = "DOWN   %d" % ceili(_player.bleed)
		_status.modulate.a = 0.6 + 0.4 * Pulse.heartbeat()
		_status_sub.text = "RECOVERY: GETTING BACK UP" if _player.self_reviving \
			else "HOLD ON: A TEAMMATE CAN REVIVE YOU"
	elif _player.is_dead():
		_status.visible = true
		_status_sub.visible = true
		_status.text = "YOU BLED OUT"
		_status.modulate.a = 1.0
		var mate := _player.spectating()
		_status_sub.text = ("WATCHING %s   ·   BACK NEXT ROUND" % Net.player_name(mate.peer_id)) if mate \
			else "BACK NEXT ROUND"
		if mate and _hub and _hub.standing_players().size() > 1:
			_status_sub.text += "\n%s / %s / %s   SWITCH PLAYER" % [Settings.key_name(&"shoot"),
				Settings.key_name(&"previous_weapon"), Settings.key_name(&"next_weapon")]
		if Tuning.DEATH_POINTS_LOST > 0.0:
			_status_sub.text += "\nLOST %d%% OF YOUR POINTS" % roundi(Tuning.DEATH_POINTS_LOST * 100.0)


## The spitter's stench on this copy's player: its seconds, blinking near the end.
func _update_stench() -> void:
	var left: float = _player.stench if is_instance_valid(_player) and _player.is_standing() else 0.0
	_stench_label.visible = left > 0.0
	if left > 0.0:
		_stench_label.text = "YOU REEK  ·  THE DEAD SMELL YOU  %d" % ceili(left)
		_stench_label.modulate.a = 0.35 if left < 2.0 and fmod(_t, 0.4) < 0.2 else 1.0


func _update_power_ups() -> void:
	if _director == null:
		return
	var parts := []
	for kind in ["insta_kill", "double_points"]:
		var left := _director.power_up_left(kind)
		if left > 0.0:
			parts.append("%s  %d" % [RoundDirector.POWER_UP_NAMES[kind], ceili(left)])
	_power_label.text = "      ".join(parts)
	var low := false
	for kind in ["insta_kill", "double_points"]:
		var left := _director.power_up_left(kind)
		low = low or (left > 0.0 and left < 5.0)
	_power_label.modulate.a = 0.35 if low and fmod(_t, 0.4) < 0.2 else 1.0


func _on_power_up(kind: String, _duration: float) -> void:
	if kind == "nuke":
		_flash_rect.color = Color(1.0, 0.97, 0.9, 0.85)
	else:
		_flash_rect.color = Color(PowerUp.COLOR, 0.18)


# --- Events --------------------------------------------------------------------------

func _on_boss_spawned(b: Zombie) -> void:
	_boss = b
	_show_callout("PATIENT ZERO", BLOOD, "where it all began")


func _on_game_over() -> void:
	_over = true
	var rounds := int(Game.last_result.get("round", _round))
	_show_callout("GAME OVER", BLOOD, "YOU SURVIVED %d ROUND%s" % [rounds, "" if rounds == 1 else "S"])
	Engine.time_scale = 0.3
	var slow := create_tween().set_ignore_time_scale(true)
	slow.tween_interval(0.5)
	slow.tween_property(Engine, "time_scale", 1.0, 1.4)
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(RESULTS_DELAY - 0.8)
	t.tween_property(_shade, "color:a", 1.0, 0.8)
	t.tween_callback(Game.go.bind(Game.RESULTS_SCENE))


func _show_callout(text: String, color: Color, sub := "") -> void:
	_callout.text = text
	_callout.label_settings.font_color = color
	_callout_sub.text = sub
	_callout.reset_size()
	_callout.pivot_offset = _callout.size / 2.0
	_callout.scale = Vector2.ONE * 1.4
	if _callout_tween:
		_callout_tween.kill()
	_callout_tween = create_tween().set_ignore_time_scale(true)
	_callout_tween.set_parallel()
	_callout_tween.tween_property(_callout, "modulate:a", 1.0, 0.2)
	_callout_tween.tween_property(_callout_sub, "modulate:a", 1.0, 0.3)
	_callout_tween.tween_property(_callout, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _over:
		return
	_callout_tween.chain().tween_interval(1.6)
	_callout_tween.chain().tween_property(_callout, "modulate:a", 0.0, 0.6)
	_callout_tween.parallel().tween_property(_callout_sub, "modulate:a", 0.0, 0.6)


func _show_notice(text: String, color: Color) -> void:
	_notice.text = text
	_notice.label_settings.font_color = color
	_notice.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.8)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.5)


func _on_points_changed(total: int, delta: int) -> void:
	_points_label.text = _thousands(total)
	if delta == 0:
		return
	_points_pop.text = ("+%d" % delta) if delta > 0 else ("-%d" % -delta)
	_points_pop.label_settings.font_color = GOLD if delta > 0 else BLOOD
	_points_pop.modulate.a = 1.0
	if _pop_tween:
		_pop_tween.kill()
	_pop_tween = create_tween()
	_pop_tween.tween_interval(0.35 if delta > 0 else 0.8)
	_pop_tween.tween_property(_points_pop, "modulate:a", 0.0, 0.4)
	_points_label.pivot_offset = Vector2(0, _points_label.size.y / 2.0)
	_points_label.scale = Vector2.ONE * 1.12
	create_tween().tween_property(_points_label, "scale", Vector2.ONE, 0.15)


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- Pause ---------------------------------------------------------------------

const PAUSE_ITEMS := ["RESUME", "CONTROLS", "SETTINGS", "RESTART", "QUIT TO MENU"]
## Multiplayer: the game goes on behind the menu.
const PAUSE_ITEMS_ONLINE := ["RESUME", "CONTROLS", "SETTINGS", "LEAVE THE GAME"]
var _pause: Control
var _pause_list: Control
## CONTROLS: the keys (ControlsSheet) in place of the list, until BACK.
var _pause_controls: Control
var _controls_open := false
## SETTINGS: the settings screen over the pause menu, until it closes.
var _settings_view: Control
const SETTINGS_LAYER := 20
var _pause_labels: Array[Label] = []
var _pause_row := 0
var _menu_open := false


func _pause_items() -> Array:
	return PAUSE_ITEMS_ONLINE if NetGame.online() else PAUSE_ITEMS


func _build_pause() -> void:
	_pause = Control.new()
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.visible = false
	add_child(_pause)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.0, 0.02, 0.72 if not NetGame.online() else 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	_pause.add_child(box)
	var title := _label(80, BLOOD)
	title.text = "MENU" if NetGame.online() else "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var where := _label(20, BONE_DIM)
	where.text = "%s   ·   ROUND %d   ·   SCORE %s" % [Game.map.title, maxi(_round, 1),
		_thousands(int(Game.stats.get("score", 0)))]
	if NetGame.online():
		where.text += "\nTHE GAME GOES ON"
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(where)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	var items := _pause_items()
	for k in items.size():
		var l := _label(40, BONE_DIM)
		l.text = items[k]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		# The mouse picks and clicks the items too.
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_entered.connect(func() -> void:
			if _pause_row != k:
				_pause_select(k))
		l.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_pause_select(k)
				_pause_accept()
				get_viewport().set_input_as_handled())
		box.add_child(l)
		_pause_labels.append(l)
	_pause_list = box
	_build_pause_controls()


func _build_pause_controls() -> void:
	var view := VBoxContainer.new()
	view.set_anchors_preset(Control.PRESET_CENTER)
	view.grow_horizontal = Control.GROW_DIRECTION_BOTH
	view.grow_vertical = Control.GROW_DIRECTION_BOTH
	view.alignment = BoxContainer.ALIGNMENT_CENTER
	view.add_theme_constant_override("separation", 22)
	view.visible = false
	_pause.add_child(view)
	var title := _label(80, BLOOD)
	title.text = "CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(title)
	var sheet := ControlsSheet.new()
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	view.add_child(sheet)
	var back := _label(40, BONE)
	back.text = "BACK"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var stroke := StyleBoxFlat.new()
	stroke.bg_color = BLOOD
	stroke.content_margin_left = 24
	stroke.content_margin_right = 24
	stroke.anti_aliasing = false
	back.add_theme_stylebox_override("normal", stroke)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_show_controls(false)
			get_viewport().set_input_as_handled())
	view.add_child(back)
	_pause_controls = view


func _show_controls(on: bool) -> void:
	_controls_open = on
	_pause_list.visible = not on
	_pause_controls.visible = on
	Sfx.play(&"ui_select" if on else &"ui_back", 0.0, 1.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	if _menu_open and is_instance_valid(_settings_view):
		# The settings screen takes the keys (it gets them first).
		get_viewport().set_input_as_handled()
		return
	if _menu_open and _controls_open:
		# The controls are open: any of these goes back to the list.
		if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept") \
				or event.is_action_pressed(&"interact"):
			_show_controls(false)
		get_viewport().set_input_as_handled()
		return
	var open := _menu_open
	if event.is_action_pressed(&"ui_cancel"):
		_set_paused(not open)
	elif open and (event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up")):
		_pause_select(_pause_row - 1)
	elif open and (event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down")):
		_pause_select(_pause_row + 1)
	elif open and (event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact")):
		_pause_accept()
	elif open:
		# The menu takes the keys (no shooting or walking behind it).
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _set_paused(on: bool) -> void:
	if _pause and on:
		# Rebuild so the round shown is the current one.
		_pause.queue_free()
		_pause = null
		_pause_labels.clear()
	_controls_open = false
	if _pause == null:
		_build_pause()
	_menu_open = on
	# Solo: everything stops. Multiplayer: only this player's controls.
	if NetGame.online():
		if _player:
			_player.controls_enabled = not on
	else:
		get_tree().paused = on
	_pause.visible = on
	Sfx.play(&"ui_back" if not on else &"ui_select", 0.0, 1.0, 0.0)
	if on:
		_pause_select(0)


func _pause_accept() -> void:
	Sfx.play(&"ui_select", 0.0, 1.0, 0.0)
	match _pause_items()[_pause_row]:
		"RESUME":
			_set_paused(false)
		"CONTROLS":
			_show_controls(true)
		"SETTINGS":
			_show_settings()
		"RESTART":
			get_tree().paused = false
			Game.retry()
		"QUIT TO MENU", "LEAVE THE GAME":
			get_tree().paused = false
			Game.back_to_menu()


func _show_settings() -> void:
	var screen: MenuScreen = load(Game.SETTINGS_SCENE).instantiate()
	screen.embedded = true
	screen.closed.connect(_settings_closed)
	# Over the gun panel (layer 10 too) and the rest of the HUD; under the
	# crosshair. Freed with the pause menu.
	var layer := CanvasLayer.new()
	layer.layer = SETTINGS_LAYER
	layer.add_child(screen)
	_pause.add_child(layer)
	_settings_view = screen
	_pause_list.visible = false


func _settings_closed() -> void:
	if is_instance_valid(_settings_view):
		_settings_view.get_parent().queue_free()
	_settings_view = null
	_pause_list.visible = true
	# The keys may have changed: the CONTROLS sheet is drawn again.
	_pause_controls.queue_free()
	_build_pause_controls()


## Selects an item: it sits on a stroke of red paint, like in the menus.
func _pause_select(i: int) -> void:
	var items := _pause_items()
	_pause_row = posmod(i, items.size())
	for k in _pause_labels.size():
		var on := k == _pause_row
		_pause_labels[k].label_settings.font_color = BONE if on else BONE_DIM
		if on:
			var stroke := StyleBoxFlat.new()
			stroke.bg_color = BLOOD
			stroke.content_margin_left = 24
			stroke.content_margin_right = 24
			stroke.anti_aliasing = false
			_pause_labels[k].add_theme_stylebox_override("normal", stroke)
		else:
			_pause_labels[k].add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	Sfx.play(&"ui_move", 0.0, 1.0, 0.1)
