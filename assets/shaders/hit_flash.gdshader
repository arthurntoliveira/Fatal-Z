shader_type canvas_item;
// Hit flash for characters: blends the sprite toward a flat color for a few
// frames when it takes a hit (keeps the alpha, so the pixel silhouette pops).
// cut_y: nothing below this line (sprite-local y) is drawn: a zombie
// clawing its way out of the ground shows only what is above it.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float cut_y = 100000.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	if (local_y > cut_y) {
		discard;
	}
	vec4 c = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(c.rgb, flash_color.rgb, flash), c.a);
}
