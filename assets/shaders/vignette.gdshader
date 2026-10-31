shader_type canvas_item;
render_mode unshaded;
// Screen vignette + light film grain, to add weight to the atmosphere.

uniform vec4 tint : source_color = vec4(0.02, 0.02, 0.04, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform float radius : hint_range(0.1, 1.5) = 0.78;
uniform float softness : hint_range(0.01, 1.0) = 0.55;
uniform float grain : hint_range(0.0, 0.2) = 0.035;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length(uv) / 0.75;
	float v = smoothstep(radius, radius - softness, d);
	float n = hash(floor(FRAGCOORD.xy / 2.0) + fract(TIME) * 61.0) - 0.5;
	float a = (1.0 - v) * strength + n * grain;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0));
}
