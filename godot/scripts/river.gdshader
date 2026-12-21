shader_type canvas_item;
// Река: вода с тёмными берегами, рябь бежит вниз по течению, блики на стрежне.
// Линия реки — Line2D с растянутой текстурой: UV.x идёт от истока к устью, UV.y — поперёк.

uniform float len = 100.0;      // длина реки в пикселях мира
uniform float zoom = 1.0;
uniform vec3 water : source_color = vec3(0.30, 0.53, 0.66);
uniform vec3 bank : source_color = vec3(0.24, 0.30, 0.26);
// Туман войны: те же текстуры, что у карты. Под туманом река серая, как и земля вокруг
uniform sampler2D ids : filter_nearest;
uniform sampler2D pal : filter_nearest;
uniform vec2 cells = vec2(1.0);
uniform float cell_px = 2.0;

varying vec2 wpos;

void vertex() {
	wpos = VERTEX;
}

float fog_at(vec2 p) {
	ivec2 c = clamp(ivec2(floor(p / cell_px)), ivec2(0), ivec2(cells) - 1);
	vec4 t = texelFetch(ids, c, 0);
	int r = int(round(t.r * 255.0)) + int(round(t.g * 255.0)) * 256 - 1;
	if (r < 0) return 0.0;
	return texelFetch(pal, ivec2(r, 1), 0).g;
}

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float across = UV.y * 2.0 - 1.0;
	float e = abs(across);
	float along = UV.x * len;
	// Глубже посередине
	vec3 c = mix(water * 1.12, water * 0.82, e * e);
	// Рябь вниз по течению: вытянутые штрихи, которые плывут
	float k = smoothstep(0.9, 2.4, zoom);
	float flow = vn(vec2(along * 0.55 - TIME * 2.2, across * 2.5 + 3.0));
	float streak = smoothstep(0.62, 0.8, flow) * (1.0 - e);
	c += vec3(0.10, 0.13, 0.13) * streak * (0.35 + 0.65 * k);
	// Искорки солнца
	float sp = h21(floor(vec2(along * 1.4 - TIME * 3.0, across * 3.0)));
	c += vec3(0.25) * step(0.985, sp) * (1.0 - e) * k;
	// Берег: тонкая тёмная кайма и мягкий край
	c = mix(c, bank, smoothstep(0.62, 0.9, e) * 0.75);
	float fa = fog_at(wpos);
	c = mix(c, vec3(fa > 0.65 ? 0.27 : 0.33), fa);
	float a = 1.0 - smoothstep(0.86, 1.0, e);
	COLOR = vec4(c, a * COLOR.a);
}
