extends Node2D
## Ash drifting down over the city: small grey pixel flakes that sway in the
## wind around the camera. Lit by the scene (they catch the street lights and
## the fires) and drawn above the characters, below the edge fog.
##
## Added at runtime by city_playtest.gd; follows the active camera.

@export var amount: int = 90
@export var area: Vector2 = Vector2(1100, 700)
@export var color: Color = Color(0.72, 0.7, 0.68, 0.75)

var _particles: CPUParticles2D


func _ready() -> void:
	z_index = 15
	_particles = CPUParticles2D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_particles.texture = ImageTexture.create_from_image(img)
	_particles.amount = amount
	_particles.lifetime = 7.0
	_particles.preprocess = 7.0
	_particles.local_coords = false
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = area / 2.0
	_particles.direction = Vector2(0.4, 1.0)
	_particles.spread = 25.0
	_particles.gravity = Vector2(6, 10)
	_particles.initial_velocity_min = 6.0
	_particles.initial_velocity_max = 18.0
	_particles.angular_velocity_min = 0.0
	_particles.angular_velocity_max = 0.0
	_particles.scale_amount_min = 1.0
	_particles.scale_amount_max = 1.0
	# Some flakes are a single art pixel, some are two (scale stays whole).
	_particles.split_scale = false
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color, 0.0))
	ramp.add_point(0.15, color)
	ramp.add_point(0.8, color)
	ramp.set_color(ramp.get_point_count() - 1, Color(color, 0.0))
	_particles.color_ramp = ramp
	# Sideways sway, like flakes caught by the wind.
	_particles.orbit_velocity_min = 0.0
	_particles.orbit_velocity_max = 0.0
	_particles.tangential_accel_min = -6.0
	_particles.tangential_accel_max = 6.0
	add_child(_particles)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam:
		global_position = cam.get_screen_center_position()
