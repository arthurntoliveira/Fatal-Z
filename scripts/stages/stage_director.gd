class_name StageDirector
extends Node
## Plays a stage (StageData) along its song. The song is the clock: everything
## is driven by the Beat autoload and the song sections (songs.json).
##
## - STAGE: the song plays once through. On every beat the encounter of the
##   current section decides whether a zombie comes out (its intensity sets
##   how many beats apart and how many at once; its mix sets which kind). A
##   section marked mini_boss brings a bigger tank once. Zombies get tougher
##   along the song (StageData.health_ramp).
## - BOSS: from the boss section on (the last one by default) the stage boss
##   crawls out; the song keeps looping until it falls, with a lighter horde.
## - The run ends when the boss dies (stage complete) or the player dies; both
##   go through Game.finish_run() (once) and then to the results screen.
##
## Difficulty (Difficulty table) scales health, damage, count, speed and
## aggression. Points: 10 per hit and the zombie's value per kill, multiplied
## by the Frenzy tier. Stats for the results are kept in Game.stats.
##
## Debug: F1 walker, F2 tank, F3 leaper, F4 spitter spawn nearby; F5 skips to
## the boss.

signal section_started(section: Dictionary, index: int)
signal boss_spawned(boss: Zombie)
signal notice(text: String, color: Color)
signal points_changed(total: int, delta: int)
signal run_finished(completed: bool)

enum Phase { WAITING, STAGE, BOSS, OVER }

@export var city_path: NodePath = ^"../City"
## Zombies alive at once at the calmest and at the most intense moments.
@export var max_alive_calm: int = 4
@export var max_alive_peak: int = 11
## Seconds between spawns at the calmest and at the most intense moments.
## Spawns always land on a beat (rounded to whole beats), so the pacing is the
## same at 90 or 200 BPM.
@export var interval_calm: float = 2.6
@export var interval_peak: float = 1.0
## Pressure at the start of the stage (it ramps up to full by the boss).
@export var warmup: float = 0.6
## How hard the boss phase pushes compared with a chorus.
@export var boss_horde: float = 0.55
## Health back for a kill whose last hit was PERFECT, and for any kill while
## the Frenzy tier is FRENZY (x4) or higher. Playing on the beat keeps you alive.
@export var heal_perfect_kill: float = 6.0
@export var heal_frenzy_kill: float = 2.0
## Hitstop (a tiny freeze) on kills whose last hit was PERFECT: real seconds,
## and the shortest time between two of them.
@export var hitstop_time: float = 0.045
@export var hitstop_gap: float = 0.3
@export var debug_keys: bool = true

var phase := Phase.WAITING
var stage: StageData
var song := {}
var section_index := -1
var points := 0
var alive := 0
var boss: Zombie
var spawner: SpawnService

var _sections: Array[Dictionary] = []
var _boss_time := 0.0
var _beat_count := 0
var _mini_bosses := {}
var _player: Player
var _last_grade := {}
var _last_hitstop := -10.0


func _ready() -> void:
	add_to_group(&"stage_director")
	stage = Game.stage
	song = stage.song()
	_sections = song.sections
	_boss_time = _find_boss_time()
	Game.reset_stats()
	Game.apply_run_modifiers()
	Frenzy.reset()
	spawner = SpawnService.new()
	spawner.name = "SpawnService"
	add_child(spawner)
	spawner.spawned.connect(_on_spawned)
	Beat.beat.connect(_on_beat)
	Beat.judged.connect(_on_judged)
	# The player is moved into the map on the first frame (city_playtest.gd).
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	if _player == null:
		return
	_player.died.connect(_on_player_died)
	_apply_player_perks()
	spawner.setup(get_node_or_null(city_path), _player)
	Beat.start_song(song, 0.0, 0.0, true)
	phase = Phase.STAGE
	if int(Save.data.lifetime.runs) < 2:
		_first_run_hints()
	points_changed.emit(0, 0)


func _process(delta: float) -> void:
	if phase == Phase.OVER or phase == Phase.WAITING:
		return
	Game.stats.time += delta
	Game.stats.max_tier = maxi(int(Game.stats.max_tier), Frenzy.tier)
	if Frenzy.tier >= 2:
		Game.stats.high_frenzy_time += delta
	var t := Beat.song_position()
	_update_section(Beat.song_position_in_loop())
	if phase == Phase.STAGE:
		Game.stats.progress = clampf(t / maxf(_boss_time, 1.0), 0.0, 1.0) * 0.85
		if t >= _boss_time:
			_start_boss()


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var kinds := {KEY_F1: "walker", KEY_F2: "tank", KEY_F3: "leaper", KEY_F4: "spitter"}
	var key: int = (event as InputEventKey).physical_keycode
	if kinds.has(key):
		_spawn(kinds[key])
	elif key == KEY_F5 and phase == Phase.STAGE:
		_start_boss()


## Progress along the stage, 0..1 (the boss fight is the last stretch).
func progress() -> float:
	return float(Game.stats.get("progress", 0.0))


## Seconds of song until the boss (for the HUD).
func boss_time() -> float:
	return _boss_time


func current_section() -> Dictionary:
	return _sections[section_index] if section_index >= 0 and section_index < _sections.size() else {}


# --- Song and encounters ---------------------------------------------------------

func _find_boss_time() -> float:
	if _sections.is_empty():
		return float(song.length) * 0.85
	var idx := stage.boss_section if stage.boss_section >= 0 else _sections.size() - 1
	idx = clampi(idx, 1, _sections.size() - 1) if _sections.size() > 1 else 0
	return float(_sections[idx].start)


func _update_section(t: float) -> void:
	if _sections.is_empty():
		return
	var idx := 0
	while idx + 1 < _sections.size() and t >= float(_sections[idx + 1].start):
		idx += 1
	if idx == section_index:
		return
	section_index = idx
	var section := _sections[idx]
	section_started.emit(section, idx)
	if phase == Phase.STAGE and stage.encounter(String(section.name)).get("mini_boss", false) \
			and not _mini_bosses.has(idx) and _mini_bosses.size() < stage.mini_boss_limit \
			and progress() / 0.85 >= stage.mini_boss_after:
		_mini_bosses[idx] = true
		_spawn("tank", true)
		notice.emit("SOMETHING BIG", Color(0.86, 0.47, 0.18))


## Zombies come out on the beat. The encounter of the section sets the pace.
func _on_beat(_index: int) -> void:
	if phase != Phase.STAGE and phase != Phase.BOSS:
		return
	var enc := stage.encounter(String(current_section().get("name", "verse")))
	var ramp := lerpf(warmup, 1.0, clampf(progress() / 0.85, 0.0, 1.0))
	var pressure := clampf(float(enc.get("intensity", 0.5)) * ramp * stage.pace * Game.diff("enemy_count"), 0.0, 1.2)
	if phase == Phase.BOSS:
		pressure *= boss_horde
	_beat_count += 1
	var seconds := lerpf(interval_calm, interval_peak, clampf(pressure, 0.0, 1.0))
	if _beat_count < maxi(roundi(seconds / Beat.seconds_per_beat()), 1):
		return
	var cap := roundi(lerpf(max_alive_calm, max_alive_peak, clampf(pressure, 0.0, 1.0)) * Game.diff("enemy_count"))
	if alive + spawner.pending >= cap:
		return
	_beat_count = 0
	var kind := _pick(enc.get("mix", {"walker": 1.0}))
	if phase == Phase.BOSS and kind in ["tank", "spitter"]:
		kind = "walker"
	_spawn(kind)


func _pick(mix: Dictionary) -> String:
	var total := 0.0
	for w in mix.values():
		total += float(w)
	var r := randf() * total
	for k in mix:
		r -= float(mix[k])
		if r <= 0.0:
			return String(k)
	return "walker"


func _spawn(kind: String, mini_boss := false) -> void:
	var ramp := lerpf(1.0, stage.health_ramp, clampf(progress() / 0.85, 0.0, 1.0))
	spawner.spawn(kind, _setup_zombie.bind(Game.diff("enemy_hp") * ramp,
		Game.diff("enemy_speed") * (1.0 + 0.12 * progress()), mini_boss), mini_boss)


func _setup_zombie(z: Zombie, door: Dictionary, hp_mult: float, speed_mult: float, mini_boss: bool) -> void:
	z.setup(z.kind, hp_mult, speed_mult, door, mini_boss)
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")


func _on_spawned(z: Zombie) -> void:
	alive += 1
	z.hurt.connect(_on_zombie_hurt)
	z.died.connect(_on_zombie_died)


# --- Boss ----------------------------------------------------------------------------

func _start_boss() -> void:
	phase = Phase.BOSS
	Game.stats.progress = 0.85
	notice.emit("%s IS COMING" % stage.boss_name, Color(0.74, 0.08, 0.06))
	Sfx.play(&"boss_roar", 0.0, 1.0, 0.0)
	spawner.spawn_boss(stage.boss_kind, _setup_boss)


func _setup_boss(z: Zombie, door: Dictionary) -> void:
	z.setup(stage.boss_kind, Game.diff("enemy_hp") * stage.boss_health, Game.diff("enemy_speed"), door)
	z.damage *= Game.diff("enemy_damage")
	z.aggression = Game.diff("aggression")
	boss = z
	z.tree_entered.connect(func() -> void:
		get_tree().call_group(&"player_camera", &"add_trauma", 0.6)
		Sfx.play(&"boss_roar", 3.0, 0.85, 0.0)
		boss_spawned.emit(z), CONNECT_ONE_SHOT)


# --- End of the run --------------------------------------------------------------

func _on_boss_down() -> void:
	phase = Phase.OVER
	Game.stats.progress = 1.0
	_collapse_horde()
	Engine.time_scale = 0.35
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(0.6)
	t.tween_property(Engine, "time_scale", 1.0, 0.8)
	Beat.stop_song(3.0)
	Game.finish_run(true)
	run_finished.emit(true)


func _on_player_died() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	Beat.stop_song(2.5)
	Game.finish_run(false)
	run_finished.emit(false)


func _collapse_horde() -> void:
	var zombies := get_tree().get_nodes_in_group(&"zombies")
	for i in zombies.size():
		get_tree().create_timer(i * 0.04, false).timeout.connect(_fell.bind(zombies[i]))


func _fell(z: Node) -> void:
	if is_instance_valid(z):
		(z as Zombie).take_hit(99999.0, Vector2.UP, (z as Node2D).global_position + Vector2(0, -18))


# --- Player perks ----------------------------------------------------------------

## Perks that change the player (Arsenal params, read through Game).
func _apply_player_perks() -> void:
	_player.max_health = Game.perk_param("thick_skin", "max_health", _player.max_health)
	_player.health = _player.max_health
	_player.regen_delay = Game.perk_param("adrenaline", "regen_delay", _player.regen_delay)
	_player.regen_rate = Game.perk_param("adrenaline", "regen_rate", _player.regen_rate)


# --- Score and stats ---------------------------------------------------------------

func _on_judged(grade: Beat.Grade, _offset: float) -> void:
	if phase == Phase.OVER or phase == Phase.WAITING:
		return
	match grade:
		Beat.Grade.PERFECT:
			Game.stats.perfect += 1
		Beat.Grade.GOOD:
			Game.stats.good += 1
		Beat.Grade.MISS:
			Game.stats.miss += 1


func _on_zombie_hurt(z: Zombie, damage: float, grade: Beat.Grade) -> void:
	if phase == Phase.OVER:
		return
	_last_grade[z.get_instance_id()] = grade
	Game.stats.damage_dealt += minf(damage, 5000.0)
	_add_points(10)


func _on_zombie_died(z: Zombie) -> void:
	alive -= 1
	if phase == Phase.OVER:
		return
	Game.stats.kills += 1
	_add_points(int(z.stats.points) * (3 if z.boss else 1))
	var heal := 0.0
	if _last_grade.get(z.get_instance_id(), Beat.Grade.NONE) == Beat.Grade.PERFECT:
		heal += heal_perfect_kill
		if z != boss:
			_hitstop()
	if Frenzy.tier >= 2:
		heal += heal_frenzy_kill
	_last_grade.erase(z.get_instance_id())
	if heal > 0.0 and is_instance_valid(_player):
		_player.heal(heal)
	if z == boss:
		_on_boss_down()


func _add_points(base: int) -> void:
	var delta := base * Frenzy.multiplier()
	points += delta
	Game.stats.points = points
	points_changed.emit(points, delta)


# --- Feel ----------------------------------------------------------------------------

## A tiny freeze on a PERFECT kill (not during slow motion or the end).
func _hitstop() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_hitstop < hitstop_gap or Engine.time_scale < 1.0 or phase == Phase.OVER:
		return
	_last_hitstop = now
	Engine.time_scale = 0.05
	get_tree().create_timer(hitstop_time, true, false, true).timeout.connect(func() -> void:
		if phase != Phase.OVER:
			Engine.time_scale = 1.0)


## The first runs teach the rhythm with a few notices.
func _first_run_hints() -> void:
	var hints := [
		[3.0, "SHOOT WHEN THE MARKS MEET THE CROSSHAIR", Color(0.91, 0.86, 0.74)],
		[8.0, "ON THE BEAT: MORE DAMAGE, MORE POINTS, MORE FRENZY", Color(1.0, 0.74, 0.32)],
		[14.0, "PERFECT KILLS HEAL YOU", Color(0.6, 0.95, 0.6)],
		[20.0, "SPACE: SLIDE  -  ON THE BEAT IT COUNTS TOO", Color(0.91, 0.86, 0.74)],
	]
	for h in hints:
		get_tree().create_timer(h[0], false).timeout.connect(func() -> void:
			if phase == Phase.STAGE:
				notice.emit(h[1], h[2]))
