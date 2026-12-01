class_name DownedFX
extends Node
## How a player who is down looks and sounds, on every copy of the game:
##
## - Blood pools on the ground under the body and spreads (BloodPool, on the
##   map's decal layer, so it stays behind when they crawl or get up). Crawling
##   drags it along: a new pool starts every few steps, leaving a smear.
## - ring(): the ring at their feet that tells the time, drawn by the HUD over
##   the drained colors of the screen. Bleeding out (multiplayer) it is blood
##   red and drains, blinking at the end; while this copy's player holds F on
##   them it fills pale green; getting up alone (solo, RECOVERY) it fills in
##   the syringe's color.
## - The local player hears their own heart: faster as they bleed out, or
##   harder as the adrenaline comes when they get up alone. beat (0..1) is the
##   throb of the last beat, for the screen and the body (GameHUD, Player).
## - get_up(): dust thrown out around them, the body springs up, a gasp.

## The ring, in art pixels (ART world px each) around the feet.
const ART := 2.0
const RING_RADIUS := Vector2(13, 5)
const RING_CELLS := 40
const BLEED_COLOR := Color(0.85, 0.12, 0.08)
## How far the body crawls from the pool before a new one starts (world px).
const POOL_STEP := 10.0

var beat := 0.0

var _player: Player
var _pool: BloodPool
var _beat_in := 0.0
var _second_beat := -1.0
var _t := 0.0


func _ready() -> void:
	_player = get_parent() as Player
	_player.state_changed.connect(_on_state_changed)


func _on_state_changed(old: int, new: int) -> void:
	if new == Player.State.DOWNED:
		_beat_in = 0.25
		_new_pool()
	elif old == Player.State.DOWNED:
		beat = 0.0
		if is_instance_valid(_pool):
			_pool.stop()
		_pool = null
		if new == Player.State.MOVE:
			get_up()


func _process(delta: float) -> void:
	beat = maxf(beat - delta * 3.5, 0.0)
	if not _player.is_down():
		return
	_t += delta
	if not is_instance_valid(_pool) or _pool.global_position.distance_to(_player.global_position) > POOL_STEP:
		if is_instance_valid(_pool):
			_pool.stop()
		_new_pool()
	if _player.is_local:
		_heartbeat(delta)


func _new_pool() -> void:
	var layer := WeaponFX.decals()
	if layer == null:
		return
	_pool = BloodPool.new()
	layer.add_child(_pool)
	_pool.global_position = _player.global_position.snappedf(ART)


## Lub-dub. Bleeding out it speeds up as time runs out; getting up alone it
## gets faster and harder as the adrenaline comes.
func _heartbeat(delta: float) -> void:
	if _second_beat >= 0.0:
		_second_beat -= delta
		if _second_beat < 0.0:
			Sfx.play(&"heartbeat", -9.0 + 4.0 * _urgency(), 0.82, 0.0)
	_beat_in -= delta
	if _beat_in > 0.0:
		return
	var k := _urgency()
	_beat_in = lerpf(1.05, 0.42, k)
	_second_beat = lerpf(0.26, 0.15, k)
	beat = 1.0
	Sfx.play(&"heartbeat", -4.0 + 4.0 * k, 1.0, 0.0)


## 0 at the start of the fall, 1 when it is about to end (either way).
func _urgency() -> float:
	if _player.self_reviving:
		return 1.0 - clampf(_player.bleed / Perks.SELF_REVIVE_TIME, 0.0, 1.0)
	return 1.0 - clampf(_player.bleed / Player.BLEED_TIME, 0.0, 1.0)


## Back on their feet: the dust they kick up, a spring in the body, a gasp.
func get_up() -> void:
	var at := _player.global_position
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2(-1, -1), Vector2(1, -1)]:
		WeaponFX.dust(at + Vector2(0, -2), d.normalized(), 3, 0.5)
	_player._play_squash(Vector2(0.8, 1.22), 0.4)
	if _player.is_local:
		Sfx.play(&"get_up", -2.0, 1.0, 0.0)


## The ring at the feet: [filled fraction, color, alpha of the empty part].
func ring() -> Array:
	var reviving := _revive_progress()
	if reviving >= 0.0:
		return [reviving, PowerUp.COLOR, 0.25]
	if _player.self_reviving:
		var k := 1.0 - clampf(_player.bleed / Perks.SELF_REVIVE_TIME, 0.0, 1.0)
		# Brighter as the adrenaline comes.
		return [k, Perks.get_perk("adrenaline").get("color", Color.WHITE), 0.2 + 0.15 * k]
	var color := BLEED_COLOR
	# The last seconds blink.
	if _player.bleed < 8.0 and fposmod(_t, 0.5) < 0.18:
		color = color.lightened(0.45)
	return [clampf(_player.bleed / Player.BLEED_TIME, 0.0, 1.0), color, 0.25]


## 0..1 while this copy's player holds F to revive this one; -1 otherwise.
func _revive_progress() -> float:
	if _player.is_local:
		return -1.0
	var interactor := get_tree().get_first_node_in_group(&"interactor") as Interactor
	if interactor == null or interactor.current() != _player:
		return -1.0
	return interactor.hold_progress()
