shader_type canvas_item;
// Névoa densa nas bordas do mapa: esconde o "fim do mundo" e dá a sensação
// de que a cidade continua para além das barricadas.

uniform vec4 fog_color : source_color = vec4(0.16, 0.18, 0.24, 1.0);
uniform vec2 world_size = vec2(5760.0, 4224.0);
// Área jogável dentro do retângulo (em px a partir da origem do ColorRect).
uniform vec4 play_rect = vec4(192.0, 288.0, 5760.0, 4224.0);
uniform float falloff = 420.0;   // distância (px) em que a névoa vai de 0 a máx.
uniform float max_alpha : hint_range(0.0, 1.0) = 0.72;
uniform sampler2D noise : repeat_enable, filter_linear;

void fragment() {
	vec2 p = UV * world_size;
	vec2 lo = play_rect.xy;
	vec2 hi = play_rect.xy + play_rect.zw;
	float dx = min(p.x - lo.x, hi.x - p.x);
	float dy = min(p.y - lo.y, hi.y - p.y);
	float d = min(dx, dy);
	float n = texture(noise, p / 700.0 + vec2(TIME * 0.01, TIME * 0.006)).r;
	float a = 1.0 - smoothstep(0.0, falloff * (0.7 + n * 0.6), d);
	COLOR = vec4(fog_color.rgb, a * max_alpha);
}
