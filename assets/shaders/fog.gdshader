shader_type canvas_item;
// Neblina 2D em espaço de mundo: duas camadas de ruído deslizando em
// direções diferentes. Fica sob a iluminação 2D, então clareia perto das luzes.

uniform sampler2D noise_a : repeat_enable, filter_linear;
uniform sampler2D noise_b : repeat_enable, filter_linear;
uniform vec4 fog_color : source_color = vec4(0.62, 0.66, 0.72, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.32;
uniform vec2 world_size = vec2(3840.0, 2880.0);
uniform float tile_world = 900.0; // tamanho em px de uma repetição do ruído
uniform vec2 drift_a = vec2(0.012, 0.004);
uniform vec2 drift_b = vec2(-0.007, 0.006);
uniform float low = 0.38;
uniform float high = 0.85;

void fragment() {
	vec2 wp = UV * world_size / tile_world;
	float a = texture(noise_a, wp + TIME * drift_a).r;
	float b = texture(noise_b, wp * 1.9 + TIME * drift_b).r;
	float f = smoothstep(low, high, a * 0.65 + b * 0.35);
	COLOR = vec4(fog_color.rgb, f * density);
}
