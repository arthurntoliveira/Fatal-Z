shader_type canvas_item;
// World-space 2D fog: two noise layers drifting in different
// directions. It is affected by 2D lighting, so it brightens near lights.
// Pixel art: sampled on the art pixel grid (2 world px) and posterized into a
// few tones with ordered dithering, like hand-drawn fog.

uniform sampler2D noise_a : repeat_enable, filter_linear;
uniform sampler2D noise_b : repeat_enable, filter_linear;
uniform vec4 fog_color : source_color = vec4(0.62, 0.66, 0.72, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.32;
uniform vec2 world_size = vec2(3840.0, 2880.0);
uniform float tile_world = 900.0; // size in px of one noise repetition
uniform vec2 drift_a = vec2(0.012, 0.004);
uniform vec2 drift_b = vec2(-0.007, 0.006);
uniform float low = 0.38;
uniform float high = 0.85;
uniform float pixel = 2.0;      // world px per fog pixel
uniform float steps = 10.0;     // tones between clear and full fog

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[x + y * 4]) + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(UV * world_size / pixel);
	vec2 wp = (cell + 0.5) * pixel / tile_world;
	float a = texture(noise_a, wp + TIME * drift_a).r;
	float b = texture(noise_b, wp * 1.9 + TIME * drift_b).r;
	float f = smoothstep(low, high, a * 0.65 + b * 0.35);
	f = floor(f * steps + bayer4(cell)) / steps;
	COLOR = vec4(fog_color.rgb, f * density);
}
