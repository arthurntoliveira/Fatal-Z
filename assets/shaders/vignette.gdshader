shader_type canvas_item;
render_mode unshaded;
// Screen vignette + light film grain, to add weight to the atmosphere.
// Pixel art: computed on a 3 px screen grid (one art pixel on screen) and
// posterized with ordered dithering instead of a smooth gradient.

uniform vec4 tint : source_color = vec4(0.02, 0.02, 0.04, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform float radius : hint_range(0.1, 1.5) = 0.78;
uniform float softness : hint_range(0.01, 1.0) = 0.55;
uniform float grain : hint_range(0.0, 0.2) = 0.035;
uniform float pixel_size = 3.0;
uniform float steps = 12.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[x + y * 4]) + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / pixel_size);
	vec2 uv = (cell * pixel_size + pixel_size * 0.5) * SCREEN_PIXEL_SIZE - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length(uv) / 0.75;
	float v = smoothstep(radius, radius - softness, d);
	float a = (1.0 - v) * strength;
	a = floor(a * steps + bayer4(cell)) / steps;
	float n = hash(cell + fract(TIME) * 61.0) - 0.5;
	a += n * grain;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0));
}
