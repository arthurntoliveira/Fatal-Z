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
##   Sfx.shot(weapon_type, ...)                  the gun sound for a weapon
##   Sfx.reload_start(type) / reload_end(type)   the steps of a reload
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
## Positional sounds: heard up to this far (world px).
const HEAR := 1500.0

## Level of each sound in the mix (dB, default 0).
const LEVEL := {
	"shot_smg": -2.0, "shot_suppressed": -4.0, "shot_sniper": 1.0, "shot_shotgun": 1.0, "shot_sawed_off": 1.5,
	"empty": -8.0, "hit": -9.0, "kill": -4.0, "step": -21.0, "hurt": -3.0, "slide": -9.0,
	"melee_swing": -9.0, "melee_hit": -3.0,
	"mag_out": -9.0, "mag_in": -7.0, "rack": -7.0, "slide_drop": -7.0, "cyl_open": -8.0, "cyl_close": -7.0,
	"shells_drop": -15.0, "shell_in": -8.0, "pump": -5.0, "break_open": -7.0, "break_close": -6.0,
	"bolt_open": -7.0, "bolt_close": -6.0, "tube_open": -8.0, "tube_load": -6.0,
	"explosion": 2.0, "zmoan": -11.0, "zgrowl": -7.0, "zscreech": -6.0, "zhork": -8.0, "ztank": -4.0,
	"zdeath": -10.0, "boss_roar": 1.0, "spawn": -9.0, "slam": 0.0,
	"heartbeat": 0.0, "get_up": -5.0, "heal": -15.0, "syringe_cap": -11.0, "syringe_stab": -7.0,
	"syringe_push": -13.0, "syringe_rush": -3.0, "vend": -6.0,
	"power_up_drop": -7.0, "power_up": -1.0, "power_up_end": -7.0, "coins": -8.0,
	"part_pickup": -5.0, "wrench": -7.0, "repair": -3.0, "power_on": 0.0,
	"barricade_crash": -1.0, "rubble": -12.0, "box_tick": -11.0, "box_open": -5.0, "box_laugh": -3.0,
	"box_offer": -6.0, "round_start": 0.0, "round_end": -4.0, "game_over": 0.0,
	"laser_light": -3.0, "laser_heavy": -1.0, "alien_upgrade": -3.0,
	"groan": 0.0, "far_moan": -10.0, "far_shot": -9.0, "far_boom": -8.0, "far_scream": -14.0,
	"metal_creak": -13.0, "crow": -14.0,
	"fire_loop": -15.0, "generator_loop": -7.0, "machine_hum": -22.0, "infestor_loop": -15.0,
	"power_up_hum": -16.0,
	"ui_move": -11.0, "ui_select": -7.0, "ui_back": -9.0, "ui_type": -13.0, "ui_error": -8.0, "ui_buy": -7.0,
}
## Shortest time between two of the same sound (s, default MIN_GAP).
const GAP := {"zmoan": 0.45, "zgrowl": 0.15, "zdeath": 0.12, "hit": 0.025, "step": 0.08,
	"spawn": 0.2, "rubble": 0.08, "zscreech": 0.2}
## Which bus a sound goes to (default "World").
const BUS := {"ui_move": &"UI", "ui_select": &"UI", "ui_back": &"UI", "ui_type": &"UI", "ui_error": &"UI",
	"ui_buy": &"UI", "groan": &"Far", "far_moan": &"Far", "far_shot": &"Far", "far_boom": &"Far",
	"far_scream": &"Far", "metal_creak": &"Far", "crow": &"Far", "heartbeat": &"UI"}
## Reloads: what is heard when one starts and when it ends, [sound, delay].
const RELOADS := {
	"pistol": [[["mag_out", 0.0]], [["mag_in", 0.0], ["slide_drop", 0.16]]],
	"smg": [[["mag_out", 0.0]], [["mag_in", 0.0], ["rack", 0.14]]],
	"rifle": [[["mag_out", 0.0]], [["mag_in", 0.0], ["rack", 0.16]]],
	"lmg": [[["break_open", 0.0], ["mag_out", 0.2]], [["mag_in", 0.0], ["break_close", 0.2], ["rack", 0.42]]],
	"revolver": [[["cyl_open", 0.0], ["shells_drop", 0.14]], [["cyl_close", 0.0]]],
	"shotgun": [[["shell_in", 0.0], ["shell_in", 0.32]], [["shell_in", 0.0], ["pump", 0.2]]],
	"sawed_off": [[["break_open", 0.0], ["shells_drop", 0.12]], [["shell_in", 0.0], ["break_close", 0.16]]],
	"sniper": [[["bolt_open", 0.0], ["mag_out", 0.22]], [["mag_in", 0.0], ["bolt_close", 0.2]]],
	"rocket": [[["tube_open", 0.0]], [["tube_load", 0.0]]],
	"grenade": [[["tube_open", 0.0]], [["tube_load", 0.0]]],
}

var _bank := {}
var _last_variant := {}
var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _next := 0
var _next_2d := 0
var _last := {}
var _task := -1
var _abort := false
var _mutex := Mutex.new()
var _made: Array = []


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
		p.attenuation = 1.4
		p.panning_strength = 0.7
		add_child(p)
		_players_2d.append(p)
	var lab := SoundLab.new()
	for entry in lab.ui_catalog():
		_bank[StringName(entry[0])] = _make(entry)
	_task = WorkerThreadPool.add_task(_build_world, false, "Sfx: making the sounds")


func _exit_tree() -> void:
	_abort = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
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
		if _abort:
			return
		var variants := _make(entry)
		_mutex.lock()
		_made.append([StringName(entry[0]), variants])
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
	return MASTER_DB + float(LEVEL.get(String(id), 0.0))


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
	p.volume_db = level(id) + volume_db
	p.pitch_scale = maxf(pitch * randf_range(1.0 - vary, 1.0 + vary), 0.05)
	p.play()


## The shot of a weapon type. weapon (its catalog index) gives every gun a
## voice of its own; at: where a teammate fired (null: this player's gun).
func shot(weapon_type: String, volume_db := 0.0, alien := false, weapon := -1, at: Variant = null) -> void:
	var id := StringName("shot_" + weapon_type)
	var pitch := 1.0
	if alien:
		id = &"laser_heavy" if weapon_type in ["shotgun", "sawed_off", "sniper", "rocket", "grenade", "revolver"] \
			else &"laser_light"
	elif weapon >= 0:
		if String(WeaponCatalog.get_weapon(weapon).get("name", "")).begins_with("Suppressed"):
			id = &"shot_suppressed"
		pitch = 1.0 + float(posmod(hash(weapon * 31), 9) - 4) * 0.015
	if at is Vector2:
		play_at(id, at, volume_db, pitch, 0.03)
	else:
		play(id, volume_db, pitch, 0.03)


func reload_start(weapon_type: String, volume_db := 0.0) -> void:
	_sequence(RELOADS.get(weapon_type, RELOADS["pistol"])[0], volume_db)


func reload_end(weapon_type: String, volume_db := 0.0) -> void:
	_sequence(RELOADS.get(weapon_type, RELOADS["pistol"])[1], volume_db)


func _sequence(steps: Array, volume_db: float) -> void:
	for s: Array in steps:
		var id := StringName(s[0])
		if float(s[1]) <= 0.0:
			play(id, volume_db)
		else:
			get_tree().create_timer(float(s[1]), true, false, true).timeout.connect(play.bind(id, volume_db))
