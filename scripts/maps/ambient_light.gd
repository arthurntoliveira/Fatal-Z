@tool
extends PointLight2D
## Ambient light with varying intensity, for atmosphere only.
## STEADY = constant, FLICKER = fire / failing bulb, PULSE = pulsing glow,
## BROKEN = bad contact (mostly on with short blackouts).

## SIREN = rotating beacon (blinks; use phase to alternate two lights).
## SWEEP = searchlight sweeping an ellipse around its starting position.
enum Mode { STEADY, FLICKER, PULSE, BROKEN, SIREN, SWEEP }

@export var mode: Mode = Mode.STEADY
@export var base_energy: float = 1.0
@export_range(0.0, 1.0) var amount: float = 0.25
@export var speed: float = 1.0
## Phase offset (0-1) for SIREN / SWEEP.
@export_range(0.0, 1.0) var phase: float = 0.0
## Sweep radius in px (SWEEP).
@export var sweep_radius: Vector2 = Vector2(220, 130)

var _t := 0.0
var _noise := FastNoiseLite.new()
var _origin := Vector2.ZERO


func _ready() -> void:
	_t = randf() * 100.0 if mode not in [Mode.SIREN, Mode.SWEEP] else 0.0
	_noise.seed = randi()
	_noise.frequency = 1.0
	_origin = position
	energy = base_energy


func _process(delta: float) -> void:
	_t += delta * speed
	match mode:
		Mode.STEADY:
			energy = base_energy
		Mode.FLICKER:
			var n := _noise.get_noise_1d(_t * 8.0)
			energy = base_energy * (1.0 + n * amount * 2.0)
		Mode.PULSE:
			energy = base_energy * (1.0 - amount + amount * (0.5 + 0.5 * sin(_t * TAU * 0.5)))
		Mode.BROKEN:
			# Bulb with a bad contact: on most of the time, with short blackouts.
			var n := _noise.get_noise_1d(_t * 3.0)
			energy = base_energy * (0.08 if n > 0.35 else 1.0)
		Mode.SIREN:
			var s := sin((_t + phase) * TAU)
			energy = base_energy if s > 0.0 else base_energy * 0.04
		Mode.SWEEP:
			if Engine.is_editor_hint():
				return
			var a := (_t + phase) * TAU * 0.12
			position = _origin + Vector2(cos(a) * sweep_radius.x, sin(a * 1.7) * sweep_radius.y)
