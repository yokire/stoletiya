// Главное меню: карта за окном размыта и затемнена по краям
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float radius = 3.2;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * radius;
	vec3 c = vec3(0.0);
	float ws = 0.0;
	for (int x = -5; x <= 5; x++) {
		for (int y = -5; y <= 5; y++) {
			float w = exp(-float(x * x + y * y) / 14.0);
			c += texture(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * px).rgb * w;
			ws += w;
		}
	}
	c /= ws;
	vec2 d = (UV - 0.5) * vec2(1.25, 1.0);
	float vig = smoothstep(0.2, 0.8, length(d));
	c = mix(c * 0.8, c * 0.18, vig);
	// лёгкий холодный оттенок, как ночью
	c = mix(c, c * vec3(0.8, 0.88, 1.08), 0.35);
	COLOR = vec4(c, 1.0);
}
