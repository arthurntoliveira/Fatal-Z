shader_type canvas_item;
render_mode unshaded;
// A weapon drawn in chalk on a wall (wall weapons): the outline of the gun
// sprite in pale chalk, the inside barely filled, with worn-out gaps. Glows a
// little brighter when the player is near.

uniform vec4 chalk : source_color = vec4(0.92, 0.9, 0.82, 1.0);
uniform float fill = 0.14;
uniform float glow = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float a = texture(TEXTURE, UV).a;
	float n = texture(TEXTURE, UV + vec2(px.x, 0.0)).a * texture(TEXTURE, UV - vec2(px.x, 0.0)).a
		* texture(TEXTURE, UV + vec2(0.0, px.y)).a * texture(TEXTURE, UV - vec2(0.0, px.y)).a;
	bool inside = a > 0.5;
	bool edge = inside && n < 0.5;
	float worn = step(0.16, hash(floor(UV / px)));
	float alpha = edge ? 0.85 * worn : (inside ? fill : 0.0);
	COLOR = vec4(chalk.rgb * (1.0 + glow * 0.35), alpha * (0.7 + 0.3 * glow));
}
