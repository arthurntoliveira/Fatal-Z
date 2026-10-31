extends Node
## Distant lightning: every now and then the scene lights up for an instant
## (one or two quick flashes). Visual only, does not affect gameplay.

## The scene CanvasModulate (the "night color").
@export var night_tint_path: NodePath = ^"../NightTint"
## Random interval between lightning strikes, in seconds.
@export var min_interval: float = 14.0
@export var max_interval: float = 38.0
## Flash color (applied to the CanvasModulate).
@export var flash_color: Color = Color(0.95, 0.98, 1.15)

var _tint: CanvasModulate
var _base := Color.WHITE
var _timer := 0.0


func _ready() -> void:
	_tint = get_node_or_null(night_tint_path) as CanvasModulate
	if _tint:
		_base = _tint.color
	_timer = randf_range(6.0, 12.0)


func _process(delta: float) -> void:
	if _tint == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(min_interval, max_interval)
		_flash()


func _flash() -> void:
	var t := create_tween()
	var strong := _base.lerp(flash_color, randf_range(0.45, 0.7))
	var weak := _base.lerp(flash_color, randf_range(0.2, 0.35))
	t.tween_property(_tint, "color", strong, 0.04)
	t.tween_property(_tint, "color", _base, 0.12)
	if randf() < 0.65:
		t.tween_interval(randf_range(0.08, 0.2))
		t.tween_property(_tint, "color", weak, 0.05)
		t.tween_property(_tint, "color", _base, 0.45)
