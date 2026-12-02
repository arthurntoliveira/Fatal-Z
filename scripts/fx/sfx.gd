extends Node
## Sound effects, registered as the "Sfx" autoload. Every sound is made at
## startup by SoundLab (no audio files): the menu sounds right away, the rest
## on a worker thread while the menus are up (a sound not made yet is just
## skipped). Each sound comes in a few variants and one is picked at random,
## never the same twice in a row, so repeats do not sound robotic.
##
##   Sfx.play(&"hit", volume_db, pitch)          from the player's own spot
##   Sfx.play_at(&"zmoan", position, volume_db)  from a place in the world
##                                               (panned, quieter far away)
##   Sfx.shot(weapon_type, ..., weapon)          the shot of that gun: every gun
##                                               has a voice of its own
##   Sfx.reload(type, seconds, weapon)           a reload, step by step
##   Sfx.stream(&"fire_loop")                    a loop, for a player of
##                                               one's own (fires, engines)
##
## Mix: LEVEL sets each sound's level (SoundLab evens out their loudness),
## GAP how soon the same sound may play again. Buses made here: "World"
## (a touch of street reverb), "Far" (dark and far, lots of reverb: the
## ambience) and "UI" (dry); a limiter on Master keeps big fights clean.

const VOICES := 24
const VOICES_2D := 24
const MIN_GAP := 0.03
## Overall effects level.
const MASTER_DB := -7.0
## Lift over LEVEL (dB): the quiet and middle sounds (-12 and under) come up
## LIFT_QUIET, the loud ones (0 and over) only LIFT_LOUD, in between a slope,
## so the order of the mix stays the same and the loud ones do not crowd it.
## The menus' sounds come up less (UI_LIFT of it), to stay soft.
const LIFT_QUIET := 3.0
const LIFT_LOUD := 1.0
const UI_LIFT := 0.6
## Positional sounds: heard up to this far (world px), fading with distance
## at ATTENUATION (the curve of AudioStreamPlayer2D).
const HEAR := 1500.0
const ATTENUATION := 1.4
## Sounds that carry: they fade less with distance (times ATTENUATION).
const CARRY := {"explosion": 0.7}

## Level of each sound in the mix (dB, default 0). Zombies and wind sit
## under the steps and the fires, so the street can be heard.
const LEVEL := {
	# The grenade launcher's thoomp is mostly low end, which the ear hardly
	# counts: it needs more level to sit with the other guns.
	"shot_grenade": 7.5,
	"shot_smg": -2.0, "shot_suppressed": -4.0, "shot_sniper": 1.0, "shot_shotgun": 1.0, "shot_sawed_off": 1.5,
	"empty": -8.0, "hit": -9.0, "kill": -5.0, "step": -14.0, "hurt": -3.0, "slide": -9.0,
	"melee_swing": -9.0, "melee_hit": -3.0,
	"mag_out": -9.0, "mag_in": -7.0, "rack": -7.0, "slide_drop": -7.0, "cyl_open": -8.0, "cyl_close": -7.0,
	"shell_in": -8.0, "pump": -5.0, "break_open": -7.0, "break_close": -6.0,
	"bolt_open": -7.0, "bolt_close": -6.0, "tube_open": -8.0, "tube_load": -6.0,
	"rustle": -15.0, "mag_tap": -9.0, "belt": -11.0, "cart_in": -10.0, "cyl_spin": -11.0, "rocket_slide": -9.0,
	"explosion": 3.0, "zmoan": -19.0, "zgrowl": -13.0, "zscreech": -11.0, "zhork": -13.0, "ztank": -9.0,
	"zdeath": -16.0, "boss_roar": -2.0, "spawn": -14.0, "slam": -3.0,
	"heartbeat": 0.0, "get_up": -5.0, "heal": -15.0, "syringe_cap": -11.0, "syringe_stab": -7.0,
	"syringe_push": -13.0, "syringe_rush": -3.0, "vend": -6.0,
	"power_up_drop": -7.0, "power_up": -1.0, "power_up_end": -7.0, "coins": -8.0,
	"part_pickup": -5.0, "wrench": -7.0, "repair": -3.0, "power_on": 0.0,
	"barricade_crash": -3.0, "rubble": -12.0, "box_tick": -11.0, "box_open": -5.0, "box_laugh": -3.0,
	"box_offer": -6.0, "round_start": 0.0, "round_end": -4.0, "game_over": 0.0,
	"laser_light": -3.0, "laser_heavy": -1.0, "alien_upgrade": -3.0,
	"groan": 0.0, "far_moan": -15.0, "far_shot": -12.0, "far_boom": -12.0, "far_scream": -17.0,
	"metal_creak": -15.0, "crow": -16.0,
	"fire_loop": -8.0, "generator_loop": -7.0, "machine_hum": -22.0, "infestor_loop": -15.0,
	"power_up_hum": -16.0,
	"ui_move": -11.0, "ui_select": -7.0, "ui_back": -9.0, "ui_type": -13.0, "ui_error": -8.0, "ui_buy": -7.0,
	"cash": -8.0,
}
## Shortest time between two of the same sound (s, default MIN_GAP).
const GAP := {"zmoan": 1.0, "zgrowl": 0.3, "zdeath": 0.25, "hit": 0.025, "step": 0.08,
	"spawn": 0.3, "rubble": 0.08, "zscreech": 0.3, "explosion": 0.12}
## Which bus a sound goes to (default "World").
const BUS := {"ui_move": &"UI", "ui_select": &"UI", "ui_back": &"UI", "ui_type": &"UI", "ui_error": &"UI",
	"ui_buy": &"UI", "cash": &"UI", "groan": &"Far", "far_moan": &"Far", "far_shot": &"Far", "far_boom": &"Far",
	"far_scream": &"Far", "metal_creak": &"Far", "crow": &"Far", "heartbeat": &"UI"}
## Reloads, step by step: [sound, when (fraction of the reload time)]. The
## last step lands just before the gun is ready.
const RELOADS := {
	"pistol": [["mag_out", 0.0], ["rustle", 0.22], ["mag_in", 0.55], ["mag_tap", 0.64], ["slide_drop", 0.86]],
	"smg": [["mag_out", 0.0], ["rustle", 0.22], ["mag_in", 0.52], ["mag_tap", 0.6], ["rack", 0.8]],
	"rifle": [["mag_out", 0.0], ["rustle", 0.25], ["mag_in", 0.52], ["mag_tap", 0.62], ["rack", 0.82]],
	"lmg": [["break_open", 0.0], ["belt", 0.12], ["mag_out", 0.3], ["rustle", 0.42], ["mag_in", 0.56],
		["belt", 0.66], ["break_close", 0.8], ["rack", 0.92]],
	"revolver": [["cyl_open", 0.0], ["cart_in", 0.3], ["cart_in", 0.4], ["cart_in", 0.5], ["cart_in", 0.6],
		["cyl_spin", 0.7], ["cyl_close", 0.88]],
	"shotgun": [["shell_in", 0.05], ["shell_in", 0.27], ["shell_in", 0.49], ["shell_in", 0.7], ["pump", 0.86]],
	"sawed_off": [["break_open", 0.0], ["rustle", 0.2], ["shell_in", 0.45], ["shell_in", 0.62], ["break_close", 0.86]],
	"sniper": [["bolt_open", 0.0], ["mag_out", 0.18], ["rustle", 0.36], ["mag_in", 0.58], ["mag_tap", 0.66],
		["bolt_close", 0.84]],
	"rocket": [["tube_open", 0.0], ["rustle", 0.3], ["rocket_slide", 0.5], ["tube_load", 0.85]],
	"grenade": [["break_open", 0.0], ["cart_in", 0.3], ["cyl_spin", 0.4], ["cart_in", 0.52], ["cyl_spin", 0.62],
		["tube_load", 0.88]],
}

var _bank := {}
var _last_variant := {}
var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _next := 0
var _next_2d := 0
var _last := {}
var _tasks: Array[int] = []
var _abort := false
var _mutex := Mutex.new()
var _made: Array = []
## Guns waiting for their own voice (catalog indices, the next first) and
## the ones asked for already. Shared with the worker thread (_mutex).
var _gun_queue: Array[int] = []
var _gun_asked := {}
var _working := false
## Bumped by every reload and cancel: steps of an older reload stay quiet.
var _reload_id := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for i in VOICES_2D:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = HEAR
		p.attenuation = ATTENUATION
		p.panning_strength = 0.7
		add_child(p)
		_players_2d.append(p)
	var lab := SoundLab.new()
	for entry in lab.ui_catalog():
		_bank[StringName(entry[0])] = _make(entry)
	# The starting pistol's own voice first, then everything else; the other
	# guns' voices are made after the rest (or as soon as one is picked up).
	prepare_weapon(Arsenal.STARTER)
	_mutex.lock()
	_working = true
	_mutex.unlock()
	_tasks.append(WorkerThreadPool.add_task(_build_world, false, "Sfx: making the sounds"))


func _exit_tree() -> void:
	_abort = true
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()
	for p in _players:
		p.stop()
		p.stream = null
	for p in _players_2d:
		p.stop()
		p.stream = null
	_bank.clear()


## Hands the sounds made on the worker thread over to the bank.
func _process(_delta: float) -> void:
	if _made.is_empty():
		return
	_mutex.lock()
	for entry in _made:
		_bank[entry[0]] = entry[1]
	_made.clear()
	_mutex.unlock()


func _build_world() -> void:
	var lab := SoundLab.new()
	for entry in lab.catalog():
		_make_guns(lab)
		if _abort:
			return
		_publish(StringName(entry[0]), _make(entry))
	# Then every gun's voice, so a gun picked up later already has it.
	_mutex.lock()
	for i in WeaponCatalog.count():
		if not _gun_asked.has(i):
			_gun_asked[i] = true
			_gun_queue.append(i)
	_mutex.unlock()
	_make_guns(lab)
	_mutex.lock()
	_working = false
	_mutex.unlock()


## Makes the guns waiting in the queue (worker thread).
func _make_guns(lab: SoundLab) -> void:
	while not _abort:
		_mutex.lock()
		var i: int = _gun_queue.pop_front() if not _gun_queue.is_empty() else -1
		_mutex.unlock()
		if i < 0:
			return
		var voice := SoundLab.weapon_voice(i)
		if voice.is_empty():
			continue
		var id := "gun_%d" % i
		_publish(StringName(id), _make([id, SoundLab.HI, 2, lab.gun.bind(voice), false]))


func _publish(id: StringName, variants: Array) -> void:
	_mutex.lock()
	_made.append([id, variants])
	_mutex.unlock()


## Asks for a gun's own voice to be made next (it is in the hands now).
func prepare_weapon(i: int) -> void:
	if i < 0:
		return
	_mutex.lock()
	var asked := _gun_asked.has(i)
	if not asked:
		_gun_asked[i] = true
		_gun_queue.push_front(i)
	var idle := not _working
	if not asked and idle:
		_working = true
	_mutex.unlock()
	if not asked and idle:
		_tasks.append(WorkerThreadPool.add_task(_drain_guns, false, "Sfx: a gun's voice"))


func _drain_guns() -> void:
	_make_guns(SoundLab.new())
	_mutex.lock()
	_working = false
	_mutex.unlock()


func _make(entry: Array) -> Array:
	var out := []
	var rate: int = entry[1]
	var recipe: Callable = entry[3]
	for v in int(entry[2]):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(entry[0])) + v * 7919
		out.append(SoundLab.to_wav(recipe.call(v, rng, rate), rate, bool(entry[4])))
	return out

func _setup_buses() -> void:
	if AudioServer.get_bus_index(&"World") >= 0:
		return
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.4
	reverb.damping = 0.6
	reverb.spread = 0.8
	reverb.hipass = 0.15
	reverb.predelay_msec = 40.0
	reverb.predelay_feedback = 0.25
	reverb.dry = 1.0
	reverb.wet = 0.1
	_add_bus(&"World", [reverb])
	var far_lp := AudioEffectLowPassFilter.new()
	far_lp.cutoff_hz = 1600.0
	var far_reverb := AudioEffectReverb.new()
	far_reverb.room_size = 0.85
	far_reverb.damping = 0.7
	far_reverb.spread = 1.0
	far_reverb.predelay_msec = 90.0
	far_reverb.dry = 0.7
	far_reverb.wet = 0.45
	_add_bus(&"Far", [far_lp, far_reverb])
	_add_bus(&"UI", [])
	if ClassDB.class_exists(&"AudioEffectHardLimiter"):
		var limiter: AudioEffect = ClassDB.instantiate(&"AudioEffectHardLimiter")
		AudioServer.add_bus_effect(0, limiter)


func _add_bus(bus_name: StringName, effects: Array) -> void:
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, &"Master")
	for e: AudioEffect in effects:
		AudioServer.add_bus_effect(i, e)


func has(id: StringName) -> bool:
	return _bank.has(id)


## A loop (fire_loop, generator_loop, ...) for an AudioStreamPlayer of one's
## own; null while it is still being made.
func stream(id: StringName) -> AudioStreamWAV:
	var bank: Array = _bank.get(id, [])
	return bank[0] if not bank.is_empty() else null


## The level of a sound in the mix (dB), for players of one's own.
func level(id: StringName) -> float:
	var key := String(id)
	var lv := float(LEVEL.get(key, 0.0))
	var lift := lerpf(LIFT_QUIET, LIFT_LOUD, clampf((lv + 12.0) / 12.0, 0.0, 1.0))
	if BUS.get(key, &"World") == &"UI":
		lift *= UI_LIFT
	return MASTER_DB + lv + lift


## The wind of the menus (and the streets).
func wind() -> AudioStreamWAV:
	return stream(&"wind")


func _pick(id: StringName) -> AudioStreamWAV:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(id, -10.0)) < float(GAP.get(String(id), MIN_GAP)):
		return null
	var bank: Array = _bank.get(id, [])
	if bank.is_empty():
		return null
	_last[id] = now
	var k := randi() % bank.size()
	if bank.size() > 1 and k == int(_last_variant.get(id, -1)):
		k = (k + 1) % bank.size()
	_last_variant[id] = k
	return bank[k]


## A sound from the player's own spot (their gun, their body, the menus).
func play(id: StringName, volume_db := 0.0, pitch := 1.0, vary := 0.04) -> void:
	var s := _pick(id)
	if s == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = s
	p.bus = BUS.get(String(id), &"World")
	p.volume_db = level(id) + volume_db
	p.pitch_scale = maxf(pitch * randf_range(1.0 - vary, 1.0 + vary), 0.05)
	p.play()


## A sound from a place in the world: panned and quieter the farther it is
## from the camera, silent past HEAR.
func play_at(id: StringName, pos: Vector2, volume_db := 0.0, pitch := 1.0, vary := 0.05) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam and cam.get_screen_center_position().distance_to(pos) > HEAR:
		return
	var s := _pick(id)
	if s == null:
		return
	var p := _players_2d[_next_2d]
	_next_2d = (_next_2d + 1) % VOICES_2D
	p.stream = s
	p.bus = BUS.get(String(id), &"World")
	p.global_position = pos
	p.attenuation = ATTENUATION * float(CARRY.get(String(id), 1.0))
	p.volume_db = level(id) + volume_db
	p.pitch_scale = maxf(pitch * randf_range(1.0 - vary, 1.0 + vary), 0.05)
	p.play()


## The shot of a gun: its own voice (weapon: its catalog index) once made,
## the sound of its type until then. at: where a teammate fired (null: this
## player's gun).
func shot(weapon_type: String, volume_db := 0.0, alien := false, weapon := -1, at: Variant = null) -> void:
	var id := StringName("shot_" + weapon_type)
	if alien:
		id = &"laser_heavy" if weapon_type in ["shotgun", "sawed_off", "sniper", "rocket", "grenade", "revolver"] \
			else &"laser_light"
	elif weapon >= 0:
		var own := StringName("gun_%d" % weapon)
		if _bank.has(own):
			id = own
		else:
			prepare_weapon(weapon)
			if String(WeaponCatalog.WEAPONS[posmod(weapon, WeaponCatalog.count())][0]).begins_with("Suppressed"):
				id = &"shot_suppressed"
	if at is Vector2:
		play_at(id, at, volume_db, 1.0, 0.03)
	else:
		play(id, volume_db, 1.0, 0.03)


## A reload, step by step over its seconds (RELOADS). Each gun's hands
## sound a little different (weapon: its catalog index).
func reload(weapon_type: String, seconds: float, weapon := -1) -> void:
	_reload_id += 1
	var token := _reload_id
	var pitch := 1.0
	if weapon >= 0:
		pitch = 1.0 + float(posmod(hash(WeaponCatalog.WEAPONS[posmod(weapon, WeaponCatalog.count())][0]), 7) - 3) * 0.025
	for s: Array in RELOADS.get(weapon_type, RELOADS["pistol"]):
		var at := float(s[1]) * seconds
		# Hands are never on a grid: each step a touch early or late (later
		# only a little, the last step still lands before the gun is ready).
		if at > 0.0:
			at = maxf(at + randf_range(-0.025, 0.012) * seconds, 0.01)
		if at <= 0.0:
			play(StringName(s[0]), 0.0, pitch)
		else:
			get_tree().create_timer(at, true, false, true).timeout.connect(_reload_step.bind(token, StringName(s[0]), pitch))


## The reload stopped (gun switched, went down...): its steps stay quiet.
func cancel_reload() -> void:
	_reload_id += 1


func _reload_step(token: int, id: StringName, pitch: float) -> void:
	if token == _reload_id:
		play(id, 0.0, pitch)