shader_type canvas_item;
render_mode unshaded;
varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec4 skin = texture(TEXTURE, UV);
	float vein = smoothstep(0.65, 0.9, skin.r);
	float pulse = 0.5 + 0.5 * sin(TIME * 3.6 - UV.x * 12.0);
	vec3 living = skin.rgb * (0.78 + 0.12 * pulse);
	living += vec3(0.18, 0.08, 0.23) * vein * pulse;
	COLOR = vec4(living, skin.a) * item_tint;
}
