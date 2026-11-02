shader_type canvas_item;
// Dense fog at the map edges: hides the "end of the world" and suggests
// that the city goes on beyond the barricades.
// Pixel art: art pixel grid (2 world px), posterized with ordered dithering.

uniform vec4 fog_color : source_color = vec4(0.16, 0.18, 0.24, 1.0);
uniform vec2 world_size = vec2(5760.0, 4224.0);
// Playable area inside the rectangle (px from the ColorRect origin).
uniform vec4 play_rect = vec4(192.0, 288.0, 5760.0, 4224.0);
uniform float falloff = 420.0;   // distance (px) over which the fog goes from 0 to max.
uniform float max_alpha : hint_range(0.0, 1.0) = 0.72;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float pixel = 2.0;
uniform float steps = 10.0;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[x + y * 4]) + 0.5) / 16.0;
}

void fragment() {
	vec2 cell = floor(UV * world_size / pixel);
	vec2 p = (cell + 0.5) * pixel;
	vec2 lo = play_rect.xy;
	vec2 hi = play_rect.xy + play_rect.zw;
	float dx = min(p.x - lo.x, hi.x - p.x);
	float dy = min(p.y - lo.y, hi.y - p.y);
	float d = min(dx, dy);
	float n = texture(noise, p / 700.0 + vec2(TIME * 0.01, TIME * 0.006)).r;
	float a = 1.0 - smoothstep(0.0, falloff * (0.7 + n * 0.6), d);
	a = floor(a * steps + bayer4(cell)) / steps;
	COLOR = vec4(fog_color.rgb, a * max_alpha);
}
