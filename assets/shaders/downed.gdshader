shader_type canvas_item;
render_mode unshaded;
// Down on the ground: the color drains out of the world, the edges go dark,
// and every heartbeat throbs through the picture (a hair of zoom, a darker
// edge, a red cast). Drawn under the bleeding edges and the HUD.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
// How much of the color is gone (0 = normal).
uniform float amount : hint_range(0.0, 1.0) = 0.0;
// The throb of the last heartbeat (1 right on it).
uniform float beat : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.5, 0.04, 0.03, 1.0);

void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	vec2 uv = 0.5 + c * (1.0 - beat * amount * 0.01);
	vec3 col = texture(screen, uv).rgb;
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	// Not quite grey: an old photo, a little warm.
	vec3 washed = mix(col, vec3(grey) * vec3(1.06, 0.95, 0.9), amount * 0.82);
	float d = length(c * vec2(1.0, 0.8));
	washed *= 1.0 - amount * smoothstep(0.2, 0.72, d) * (0.5 + 0.2 * beat);
	washed = mix(washed, tint.rgb * grey * 2.0, amount * beat * 0.18);
	COLOR = vec4(washed, 1.0);
}
