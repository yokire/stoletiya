shader_type canvas_item;
// Атмосфера поверх карты: вблизи свет мягче и темнее, по краям экрана тень, тёплый свет сверху слева.
// Рисуется одним прямоугольником без чтения экрана — быстро даже на встроенной видеокарте.

uniform float close = 0.0;     // 0 — карта издалека, 1 — совсем близко
uniform float aspect = 1.78;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(aspect, 1.0);
	float r = length(c) / (0.5 * length(vec2(aspect, 1.0)));
	// Тень по краям экрана
	float vig = smoothstep(0.35, 1.05, r);
	// Тёплый свет сверху слева, вечерняя синева справа снизу
	float lightside = clamp(dot(normalize(vec2(-1.0, -1.0)), (uv - 0.5) * 2.0) * 0.5 + 0.5, 0.0, 1.0);
	vec3 shade = mix(vec3(0.05, 0.06, 0.12), vec3(0.06, 0.04, 0.02), lightside);
	float a = close * (0.12 + vig * 0.55) + (1.0 - close) * vig * 0.12;
	a *= 1.0 - lightside * 0.35 * close;
	COLOR = vec4(shade, clamp(a, 0.0, 0.75));
}
