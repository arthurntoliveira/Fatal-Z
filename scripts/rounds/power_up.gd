class_name PowerUp
extends Node2D
## A power-up dropped by a zombie (CoD Zombies style): a glowing pixel icon
## that pops out of the zombie, bounces on the ground, then floats and throbs over its own shadow,
## picked up by walking over it. It blinks
## before it disappears (Rounds.DROP_LIFETIME). The Round Director applies the
## effect (activate_power_up()). Multiplayer: every copy shows it; the host
## sees who walks over it and tells the others it was taken (take()).
##
##   max_ammo        every carried weapon full
##   insta_kill      every hit kills (not the mini-boss), for a while
##   double_points   points x2, for a while
##   nuke            every zombie on the map dies

signal collected(kind: String)

const COLOR := Color(0.55, 1.0, 0.45)
const CELL := 3.0
const PICKUP_RADIUS := 30.0
## The pop out of the zombie: how long it flies and how high.
const POP_TIME := 0.55
const POP_HEIGHT := 34.0
## 9x9 art-pixel icons ("#" = light, "+" = shade).
const ICONS := {
	"max_ammo": [
		"..#...#..", ".###.###.", ".###.###.", ".###.###.", ".###.###.",
		".+++.+++.", ".###.###.", ".###.###.", "........."],
	"insta_kill": [
		"..#####..", ".#######.", "##..#..##", "##..#..##", ".#######.",
		"..##.##..", "..#####..", "..#.#.#..", "........."],
	"double_points": [
		"......###", ".......+#", "#...#..#.", ".#.#..#..", "..#..####",
		".#.#.....", "#...#....", ".........", "........."],
	"nuke": [
		"....#....", "...#.#...", "..#####..", ".#######.", ".##+#+##.",
		".#######.", "..#####..", "...###...", "........."],
}

var kind := "max_ammo"

var _t := 0.0
var _light: PointLight2D
var _taken := false


func _ready() -> void:
	z_index = 5
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	_light = PointLight2D.new()
	_light.texture = WeaponFX.light_texture()
	_light.texture_scale = 0.3
	_light.color = COLOR
	_light.energy = 0.7
	_light.position = Vector2(0, -18)
	add_child(_light)
	Sfx.play_at(&"power_up_drop", global_position, 0.0, 1.0, 0.0)
	# A low drone hangs over it while it waits.
	add_child(LoopSound.make(&"power_up_hum", 380.0))


func _process(delta: float) -> void:
	_t += delta
	if _t >= Rounds.DROP_LIFETIME:
		queue_free()
		return
	var left := Rounds.DROP_LIFETIME - _t
	var blink := left < 6.0 and fmod(_t, 0.3 if left < 2.5 else 0.5) < 0.15
	visible = not blink
	_light.energy = 0.5 + 0.4 * Pulse.heartbeat()
	queue_redraw()
	if not _taken and Net.is_host() and _someone_on_it():
		take()
		collected.emit(kind)


## A player on their feet is standing on it (host).
func _someone_on_it() -> bool:
	var players: Array = NetGame.instance.standing_players() if NetGame.instance \
		else get_tree().get_nodes_in_group(&"player")
	for p in players:
		if (p as Player).is_standing() and (p as Node2D).global_position.distance_to(global_position) < PICKUP_RADIUS:
			return true
	return false


## Picked up: sparks, sound, gone.
func take() -> void:
	if _taken:
		return
	_taken = true
	Sfx.play(&"power_up", 0.0, 1.0, 0.0)
	WeaponFX.sparks(global_position + Vector2(0, -18), Vector2.UP, 14, 220.0, 0.3, COLOR)
	WeaponFX.shockwave(global_position + Vector2(0, -2), 46.0, COLOR, COLOR.lightened(0.6), 0.35)
	WeaponFX.flash_light(global_position + Vector2(0, -18), 1.2, 1.2, COLOR, 0.3)
	queue_free()


## Height above its resting place: a hop out of the zombie and one small
## bounce on landing (0 after that).
func _pop() -> float:
	if _t < POP_TIME:
		return -sin(PI * _t / POP_TIME) * POP_HEIGHT
	var b := (_t - POP_TIME) / 0.22
	return -sin(PI * b) * 7.0 if b < 1.0 else 0.0


func _draw() -> void:
	var hb := Pulse.heartbeat()
	var pop := _pop()
	var landed := _t >= POP_TIME + 0.22
	var bob := roundf(sin(_t * 3.0) * 2.0 - hb * 2.0) if landed else roundf(pop / CELL) * CELL
	var origin := Vector2(-4.5, -9.0 - 9.0) * CELL + Vector2(0, bob)
	# Its shadow on the ground, smaller while it is up in the air.
	var shadow := 1.0 - clampf(-pop / POP_HEIGHT, 0.0, 1.0) * 0.5
	for x in range(-3, 4):
		var w := 1 if absi(x) == 3 else 2
		draw_rect(Rect2(Vector2(x * shadow, -w * 0.5).round() * CELL, Vector2(CELL, CELL * w)), Color(0.0, 0.0, 0.0, 0.35))
	# Ground glow (dithered ring).
	for i in 12:
		var a := TAU * i / 12.0
		var p := (Vector2(cos(a) * 12.0, sin(a) * 5.0) / CELL).round() * CELL
		draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(COLOR, 0.35 + 0.3 * hb))
	var rows: Array = ICONS.get(kind, ICONS["max_ammo"])
	var glow := Color(COLOR, 0.25 + 0.2 * hb)
	for y in rows.size():
		for x in 9:
			if rows[y][x] != ".":
				draw_rect(Rect2(origin + Vector2(x - 1, y - 1) * CELL, Vector2(CELL * 3, CELL * 3)), glow)
	for y in rows.size():
		for x in 9:
			var c: String = rows[y][x]
			if c == "#":
				draw_rect(Rect2(origin + Vector2(x, y) * CELL, Vector2(CELL, CELL)), COLOR.lerp(Color.WHITE, 0.35 + 0.3 * hb))
			elif c == "+":
				draw_rect(Rect2(origin + Vector2(x, y) * CELL, Vector2(CELL, CELL)), COLOR.darkened(0.45))
