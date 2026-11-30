shader_type canvas_item;
// Over the city behind the menus: darkens it (more on the left, where the
// menu rows are, and at the edges), in a few flat steps with ordered
// dithering on the pixel grid, like the rest of the game's shading.

uniform vec4 ink : source_color = vec4(0.02, 0.015, 0.025, 1.0);
uniform float pixel_size = 3.0;
uniform float base = 0.42;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / pixel_size);
	float left = smoothstep(0.66, 0.02, UV.x) * 0.5;
	vec2 c = (UV - 0.5) * vec2(1.0, 1.3);
	float edge = smoothstep(0.32, 0.8, length(c)) * 0.55;
	float bottom = smoothstep(0.78, 1.0, UV.y) * 0.35;
	float a = clamp(base + left + edge + bottom, 0.0, 0.96);
	float steps = 8.0;
	a = floor(a * steps + bayer4(cell)) / steps;
	COLOR = vec4(ink.rgb, a);
}
