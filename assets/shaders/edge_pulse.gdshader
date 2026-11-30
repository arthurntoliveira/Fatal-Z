shader_type canvas_item;
render_mode unshaded;
// Heartbeat rush on the screen edges (low health, menus). A smoky band that hugs
// the screen border, broken up by slow noise and dithered on a 3 px grid so it
// matches the pixel art instead of looking like a smooth glow.

uniform vec4 tint : source_color = vec4(0.9, 0.2, 0.12, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Where the band starts (0 = screen center, 1 = border).
uniform float inner : hint_range(0.0, 1.0) = 0.66;
uniform float pixel_size = 3.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int index = x + y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[index]) + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / pixel_size);
	vec2 uv = (cell * pixel_size + pixel_size * 0.5) * SCREEN_PIXEL_SIZE;
	// Rounded-rectangle distance to the border: 0 center, 1 on the edge.
	vec2 e = abs(uv - 0.5) * 2.0;
	float d = pow(pow(e.x, 5.0) + pow(e.y, 5.0), 0.2);
	float band = smoothstep(inner, 1.08, d);
	float smoke = value_noise(cell * 0.035 + vec2(TIME * 0.25, -TIME * 0.18));
	float a = band * intensity * (0.55 + 0.9 * smoke);
	// Ordered dithering in 4 steps keeps the edge chunky and gritty.
	float steps = 4.0;
	float q = floor(a * steps + bayer4(cell)) / steps;
	COLOR = vec4(tint.rgb, clamp(q, 0.0, 0.85));
}
