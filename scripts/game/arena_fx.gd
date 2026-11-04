class_name ArenaFX
extends RefCounted
## Shared map effects (pixel art, see PixelArt):
## - Beacon: a pale pillar of light (over the Mystery Box), visible from afar.


## Pillar of pale light over the next arena.
class Beacon extends Node2D:
	var _t := 0.0
	var _light: PointLight2D

	func _ready() -> void:
		_light = PointLight2D.new()
		_light.texture = WeaponFX.light_texture()
		_light.texture_scale = 1.1
		_light.color = Color(0.75, 0.9, 1.0)
		_light.energy = 0.5
		var w := WeaponFX.world()
		if w:
			w.add_child(_light)
			_light.global_position = global_position

	func _exit_tree() -> void:
		if is_instance_valid(_light):
			_light.queue_free()

	func _process(delta: float) -> void:
		_t += delta
		if is_instance_valid(_light):
			_light.energy = 0.45 + 0.25 * Pulse.heartbeat()
		queue_redraw()

	func _draw() -> void:
		var cell := PixelArt.FX_PIXEL
		var hb := Pulse.heartbeat()
		for k in 120:
			var f := float(k) / 120.0
			var w := (10.0 - f * 6.0 + hb * 2.0)
			var a := (1.0 - f) * 0.55
			for x in range(-int(w), int(w) + 1, int(cell)):
				var edge := absf(x) / maxf(w, 1.0)
				if edge > 0.6 and PixelArt.bayer(int(x / cell), k) > (1.0 - edge) * 1.6:
					continue
				draw_rect(Rect2(Vector2(x, -k * cell * 2.0), Vector2(cell, cell * 2.0)),
					Color(0.8, 0.92, 1.0, a * (1.0 - edge * 0.6)))
		# Motes rising in the beam.
		for i in 10:
			var life := fposmod(_t * 0.35 + i * 0.1, 1.0)
			var p := PixelArt.snap(Vector2(sin(i * 2.3 + _t) * 6.0, -life * 220.0), cell)
			draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.9, 0.97, 1.0, 1.0 - life))
