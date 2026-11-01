shader_type canvas_item;
// Screen punch for big impacts: radial chromatic aberration that grows toward
// the screen edges, plus a light barrel "bulge". amount = 0 means no effect
// (the node is hidden then, so it costs nothing).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	float edge = dot(d, d) * 4.0;
	uv -= d * amount * 0.035 * (1.0 - edge);
	vec2 off = d * amount * 0.03 * (0.4 + edge);
	float r = texture(screen_tex, uv + off).r;
	float g = texture(screen_tex, uv).g;
	float b = texture(screen_tex, uv - off).b;
	COLOR = vec4(r, g, b, 1.0);
}
