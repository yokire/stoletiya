shader_type canvas_item;
// Политическая карта на видеокарте: цвет стран, туман, подсветка, объём областей и все границы.
// Границы считаются из тех же клеток, что и заливка, поэтому линия всегда идёт ровно по краю цвета.

uniform sampler2D ids : filter_nearest;   // RG — номер области + 1, BA — номер провинции + 1
uniform sampler2D pal : filter_nearest;
uniform sampler2D biome : filter_nearest; // R — вид местности + 1, 0 — море, 20 — озеро
uniform sampler2D shore : filter_linear;  // R — расстояние до берега: 0.5 — берег, меньше — вода, больше — суша
uniform bool detail_on = true;   // строка 0: цвет хозяина; 1: код хозяина, туман, роль подсветки; 2: занятые провинции
uniform vec2 cells = vec2(1.0);
uniform float zoom = 1.0;
uniform int sel_region = -1;
uniform int sel_sub = -1;
uniform bool light_on = false;
uniform bool borders_on = true;
uniform sampler2DArray terr : filter_linear_mipmap_anisotropic, repeat_enable; // текстуры местности
uniform sampler2D hgt : filter_linear;   // R горы, G неровность, B лес, A пашни
uniform bool has_terr = false;
uniform int hover_region = -1;
uniform int sel_owner = -1;               // код хозяина выбранной страны (как в палитре)

int region_at(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(cells) - 1);
	vec4 t = texelFetch(ids, cc, 0);
	return int(round(t.r * 255.0)) + int(round(t.g * 255.0)) * 256 - 1;
}

int sub_at(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(cells) - 1);
	vec4 t = texelFetch(ids, cc, 0);
	return int(round(t.b * 255.0)) + int(round(t.a * 255.0)) * 256 - 1;
}

vec4 palv(int row, int i) {
	if (i < 0) {
		return vec4(0.0);
	}
	return texelFetch(pal, ivec2(i, row), 0);
}

// Ключи (область, хозяин, провинция) с весами накапливаются; лучший и второй дают границу:
// запас 0 — ровно на границе. Сглаживающее ядро 4×4 клетки даёт плавные края без ступенек.
void add_key(inout int keys[4], inout float sums[4], inout int n, int k, float w) {
	for (int i = 0; i < 4; i++) {
		if (i < n && keys[i] == k) {
			sums[i] += w;
			return;
		}
	}
	if (n < 4) {
		keys[n] = k;
		sums[n] = w;
		n += 1;
	}
}

void best2(int keys[4], float sums[4], int n, out int best, out int second, out float bsum, out float margin) {
	int bi = 0;
	for (int i = 1; i < 4; i++) {
		if (i < n && sums[i] > sums[bi]) bi = i;
	}
	best = keys[bi];
	bsum = sums[bi];
	float s2 = 0.0;
	second = best;
	for (int i = 0; i < 4; i++) {
		if (i < n && i != bi && sums[i] > s2) {
			s2 = sums[i];
			second = keys[i];
		}
	}
	margin = sums[bi] - s2;
}

float px_dist(float margin) {
	return margin / max(fwidth(margin), 1e-5);
}

float line(float d, float width) {
	return clamp(width * 0.5 + 0.5 - d, 0.0, 1.0);
}

vec4 role_color(int r) {
	if (r == 1) return vec4(1.0, 0.86, 0.35, 0.08);
	if (r == 2) return vec4(0.22, 0.45, 1.0, 0.34);
	if (r == 3) return vec4(0.95, 0.12, 0.08, 0.36);
	if (r == 4) return vec4(0.02, 0.02, 0.05, 0.42);
	return vec4(0.02, 0.02, 0.04, 0.52);
}

vec3 glow_color(int r) {
	if (r == 2) return vec3(0.35, 0.6, 1.0);
	if (r == 3) return vec3(1.0, 0.25, 0.18);
	return vec3(1.0, 0.82, 0.3);
}


// ---------- Текстуры местности: рисуются прямо здесь, без картинок ----------
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	return vn(p) * 0.6 + vn(p * 2.03 + 7.1) * 0.3 + vn(p * 4.1 + 3.3) * 0.1;
}

// Кроны деревьев: круглые шапки со светом сверху слева и тенью между ними.
// Деревья стоят вразброс, нижние на карте заслоняют верхние; dens — доля мест, где растёт дерево
float crowns(vec2 q, float s, float r, float gap, float dens) {
	vec2 g = q / s;
	vec2 id = floor(g);
	float best = gap;
	float front = -1e9;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 cid = id + o;
			if (h21(cid + 5.1) > dens) continue;
			vec2 c = o + vec2(0.15) + vec2(h21(cid), h21(cid + 3.7)) * 0.7;
			float rr = r * (0.75 + 0.5 * h21(cid + 1.3));
			vec2 dv = (g - id) - c;
			float d = length(dv) / rr;
			if (d < 1.0 && c.y > front) {
				front = c.y;
				best = 1.06 + 0.12 * (h21(cid + 8.8) - 0.5) - 0.24 * dot(dv / rr, vec2(0.7071)) - 0.16 * d * d;
			}
		}
	}
	return best;
}

float seg_d(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * t);
}

// Расстояние до берега в клетках: меньше нуля — вода, больше — суша
float shore_at(vec2 uv) {
	return (texture(shore, uv).r * 255.0 - 128.0) / 16.0;
}

// Кустики травы, которые качает ветер. Возвращает силу штриха (0…1)
float grass_tufts(vec2 q, float dens, float t) {
	vec2 g = q * 1.25;
	vec2 id = floor(g);
	float best = 0.0;
	for (int j = 0; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 cid = id + vec2(float(i), float(j));
			if (h21(cid + 2.2) > dens) continue;
			vec2 base = cid + vec2(0.2 + 0.6 * h21(cid), 0.55 + 0.35 * h21(cid + 4.4));
			float sway = sin(t * 1.6 + cid.x * 0.8 + cid.y * 0.35) * 0.07;
			vec2 p = g - base;
			float d = seg_d(p, vec2(0.0), vec2(-0.16 + sway, -0.32));
			d = min(d, seg_d(p, vec2(0.0), vec2(sway * 1.3, -0.42)));
			d = min(d, seg_d(p, vec2(0.0), vec2(0.17 + sway, -0.3)));
			best = max(best, 1.0 - smoothstep(0.022, 0.05, d));
		}
	}
	return best;
}

// Камыш: тонкие стебли с тёмной головкой
float reeds(vec2 q, float dens, float t) {
	vec2 g = q * vec2(3.2, 1.8);
	vec2 id = floor(g);
	float best = 0.0;
	for (int i = -1; i <= 1; i++) {
		vec2 cid = id + vec2(float(i), 0.0);
		if (h21(cid + 9.1) > dens) continue;
		vec2 base = cid + vec2(0.5 + 0.3 * (h21(cid) - 0.5), 0.92);
		float sway = sin(t * 1.3 + cid.x * 1.1) * 0.05;
		vec2 p = g - base;
		vec2 tip = vec2(sway, -0.75 - 0.15 * h21(cid + 3.0));
		float d = seg_d(p, vec2(0.0), tip);
		best = max(best, 1.0 - smoothstep(0.03, 0.07, d));
		float head = length((p - tip * 0.9) * vec2(2.4, 1.0));
		best = max(best, (1.0 - smoothstep(0.08, 0.12, head)) * 1.4);
	}
	return best;
}

vec3 terrain_detail(vec3 col, vec2 q, int b, float k) {
	if (b == 0 || b == 20) {
		// Море и озёра: медленные волны и блики, у берега мель, прибой и пена
		bool lake = b == 20;
		float sd = shore_at(q / cells);
		float slow = fbm(q * 0.12 + vec2(TIME * 0.01, 0.0));
		col *= 0.96 + 0.08 * slow;
		float shallow = smoothstep(-2.2, 0.0, sd);
		col = mix(col, col * vec3(0.92, 1.06, 1.04) + vec3(0.02, 0.05, 0.05), shallow * 0.45);
		float sc = lake ? 1.7 : 1.0;
		float wv = vn(vec2(q.x * 0.55 * sc + TIME * 0.18, q.y * 1.9 * sc - TIME * 0.05) + slow * 3.0);
		float crest = smoothstep(0.7, 0.78, wv) * (1.0 - smoothstep(0.8, 0.9, wv));
		col = mix(col, col + vec3(0.06, 0.08, 0.09), crest * k * (lake ? 0.4 : 0.6));
		// Солнечные искры на воде
		vec2 sg = q * 1.6 + vec2(floor(TIME * 1.5) * 7.0, 0.0);
		float sp = h21(floor(sg));
		float spd = 1.0 - smoothstep(0.05, 0.16, length(fract(sg) - 0.5));
		col += vec3(0.12, 0.13, 0.13) * step(0.998, sp) * spd * k * 0.6;
		if (!lake) {
			// Волны бегут к берегу полосами пены и разбиваются у кромки
			float br = vn(q * 0.6 + vec2(0.0, TIME * 0.05));
			float ph = fract(-sd * 0.42 + TIME * 0.13 + br * 0.35);
			float band = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.05, 0.16, ph));
			float near = smoothstep(-3.2, -0.6, sd) * (1.0 - smoothstep(-0.25, 0.2, sd));
			float kf = max(k, 0.55 * smoothstep(0.7, 1.4, zoom));
			col = mix(col, vec3(0.92, 0.96, 0.97), band * near * (0.45 + 0.45 * br) * kf);
			float surf = smoothstep(-0.75, -0.2, sd) * (0.55 + 0.45 * sin(TIME * 1.7 + q.x * 0.9 + q.y * 0.6));
			col = mix(col, vec3(0.95, 0.97, 0.98), surf * (0.45 + 0.5 * vn(q * 1.7 + TIME * 0.3)) * kf);
		} else {
			// Озеро: круги на воде и тростник у берега
			float rr = vn(q * 0.4);
			float ring = sin(length(fract(q * 0.18 + rr) - 0.5) * 40.0 - TIME * 2.5);
			col += vec3(0.05, 0.06, 0.06) * smoothstep(0.85, 1.0, ring) * k * (1.0 - shallow);
			float rd = reeds(q, 0.5, TIME) * smoothstep(-1.4, -0.4, sd) * k;
			col = mix(col, vec3(0.33, 0.42, 0.22), clamp(rd, 0.0, 1.0) * 0.85);
		}
		return col;
	}
	float m = 1.0;
	vec3 add = vec3(0.0);
	if (b == 1) {
		// Равнина: трава пятнами и поля полосами
		m += 0.12 * (fbm(q * 0.9) - 0.5) + 0.07 * (vn(q * 3.1) - 0.5);
		float farm = smoothstep(0.58, 0.66, vn(q * 0.22 + 11.0));
		float strip = sin((q.x * 0.62 + q.y * 0.31) * 6.2832 * 1.2);
		add += farm * vec3(0.05, 0.035, -0.01) * strip;
		// Вблизи: кустики травы под ветром и полевые цветы
		float kk = smoothstep(2.0, 3.2, zoom);
		if (kk > 0.0) {
			float tf = grass_tufts(q, 0.55 * (1.0 - farm), TIME);
			col = mix(col, vec3(0.42, 0.5, 0.24), tf * kk * 0.75);
			float fl = h21(floor(q * 3.0) + 7.7);
			if (fl > 0.985 && farm < 0.5) {
				vec2 f = fract(q * 3.0) - 0.5;
				float dot0 = 1.0 - smoothstep(0.1, 0.18, length(f));
				vec3 fc = fl > 0.993 ? vec3(0.95, 0.86, 0.3) : (fl > 0.989 ? vec3(0.85, 0.3, 0.3) : vec3(0.95, 0.95, 0.95));
				col = mix(col, fc, dot0 * kk);
			}
		}
	} else if (b == 2) {
		// Лес
		m *= crowns(q, 1.7, 0.62, 0.72, 0.55 + 0.4 * vn(q * 0.2));
		add += vec3(-0.02, 0.01, -0.02);
	} else if (b == 3) {
		// Холмы: мягкие бугры с тенью
		float h = vn(q * 0.7);
		float sh = (h - vn(q * 0.7 + vec2(0.2))) * 1.6;
		m += sh * 0.35 + 0.06 * (vn(q * 2.5) - 0.5);
	} else if (b == 4) {
		// Горы: острые гребни, тени склонов и снег на вершинах — непроходимый хребет
		float r = 1.0 - abs(2.0 * vn(q * 0.55) - 1.0);
		float r2 = 1.0 - abs(2.0 * vn(q * 1.3 + 5.0) - 1.0);
		float r3 = 1.0 - abs(2.0 * vn(q * 2.9 + 9.0) - 1.0);
		float ridge = r * r * 0.6 + r2 * r2 * 0.3 + r3 * 0.1;
		float sh = (vn(q * 0.55) - vn(q * 0.55 + vec2(0.12))) * 3.0 + (vn(q * 1.3 + 5.0) - vn(q * 1.3 + 5.12)) * 1.5;
		m = 0.7 + 0.5 * ridge + sh * 0.35;
		float snow = smoothstep(0.62, 0.8, ridge);
		col = mix(col, vec3(0.94, 0.94, 0.97), snow * 0.75);
		add += vec3(-0.03, -0.03, -0.01) * (1.0 - ridge);
	} else if (b == 5) {
		// Пустыня: барханы
		float t = q.x * 0.55 + q.y * 0.3 + 2.4 * vn(q * 0.25);
		float band = fract(t * 0.5);
		m = 0.93 + 0.14 * smoothstep(0.0, 0.85, band) - 0.2 * smoothstep(0.85, 1.0, band);
		m += 0.04 * (vn(q * 4.0) - 0.5);
		// Рябь песка поперёк ветра
		float rip = sin((q.x * 2.1 - q.y * 1.3) * 3.1416 * 1.6 + vn(q * 0.8) * 5.0);
		m += 0.035 * rip * smoothstep(1.8, 3.0, zoom);
		add += vec3(0.03, 0.015, -0.01);
	} else if (b == 6) {
		// Степь: сухая трава ветром
		m += 0.11 * (vn(vec2(q.x * 0.5, q.y * 2.6)) - 0.5) + 0.06 * (vn(q * 3.3) - 0.5);
		add += vec3(0.02, 0.015, -0.01);
		float kk = smoothstep(2.2, 3.6, zoom);
		if (kk > 0.0) {
			col = mix(col, vec3(0.55, 0.5, 0.3), grass_tufts(q * 0.9, 0.3, TIME * 1.3) * kk * 0.7);
		}
	} else if (b == 7) {
		// Тундра: снег пятнами, мох, блёстки
		float snow = smoothstep(0.45, 0.62, fbm(q * 0.6));
		col = mix(col, vec3(0.93, 0.95, 0.98), snow * 0.5 * k);
		m += 0.06 * (vn(q * 2.8) - 0.5);
		if (snow > 0.5 && h21(floor(q * 3.0)) > 0.97) {
			add += vec3(0.12);
		}
	} else if (b == 8) {
		// Тайга: мелкие тёмные ели и снежная пыль
		m *= crowns(q, 1.2, 0.5, 0.72, 0.6 + 0.35 * vn(q * 0.25));
		add += vec3(0.02, 0.03, 0.04) * smoothstep(0.55, 0.7, vn(q * 0.5));
	} else if (b == 9) {
		// Джунгли: крупные сочные кроны, глубокая тень
		m *= crowns(q, 2.0, 0.7, 0.66, 0.9);
		add += vec3(-0.02, 0.03, -0.02);
	} else if (b == 10) {
		// Болото: кочки, тёмная стоячая вода с бликами, камыш и редкие кривые деревца
		float hum = fbm(q * 0.9);
		m += 0.16 * (hum - 0.5) + 0.06 * (vn(q * 3.4) - 0.5);
		col = mix(col, vec3(0.55, 0.56, 0.36), smoothstep(0.55, 0.75, hum) * 0.35);
		float pud = fbm(q * 0.32 + 4.0) + 0.18 * vn(q * 1.6);
		float wet = smoothstep(0.59, 0.63, pud);
		vec3 wc = vec3(0.25, 0.36, 0.36) + vec3(0.04, 0.05, 0.05) * vn(q * 1.2 + vec2(TIME * 0.15, 0.0));
		float gl = smoothstep(0.75, 0.95, vn(vec2(q.x * 0.9 + TIME * 0.25, q.y * 2.2)));
		wc += vec3(0.08, 0.1, 0.09) * gl;
		col = mix(col, wc, wet * (0.55 + 0.45 * k));
		float rim = smoothstep(0.54, 0.59, pud) * (1.0 - wet);
		add += vec3(-0.05, -0.03, -0.05) * rim;
		float kk = smoothstep(1.8, 3.2, zoom);
		if (kk > 0.0) {
			float rd = reeds(q, 0.55, TIME) * (1.0 - wet) * smoothstep(0.45, 0.55, pud);
			col = mix(col, vec3(0.32, 0.36, 0.18), clamp(rd, 0.0, 1.0) * 0.8 * kk);
		}
		m *= mix(1.0, crowns(q, 3.2, 0.45, 1.0, 0.18), 1.0 - wet);
	}
	return mix(col, col * m + add, k);
}

// Доля болота вокруг точки: плавный край вместо ступенек по клеткам
float swamp_w(vec2 q) {
	vec2 p = q - 0.5 + (vec2(vn(q * 0.7), vn(q * 0.7 + 9.0)) - 0.5) * 1.4;
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	ivec2 mx = ivec2(cells) - 1;
	float a = texelFetch(biome, clamp(ivec2(i), ivec2(0), mx), 0).r * 255.0 > 9.5 && texelFetch(biome, clamp(ivec2(i), ivec2(0), mx), 0).r * 255.0 < 10.5 ? 1.0 : 0.0;
	float b = abs(texelFetch(biome, clamp(ivec2(i) + ivec2(1, 0), ivec2(0), mx), 0).r * 255.0 - 10.0) < 0.5 ? 1.0 : 0.0;
	float c = abs(texelFetch(biome, clamp(ivec2(i) + ivec2(0, 1), ivec2(0), mx), 0).r * 255.0 - 10.0) < 0.5 ? 1.0 : 0.0;
	float d = abs(texelFetch(biome, clamp(ivec2(i) + ivec2(1, 1), ivec2(0), mx), 0).r * 255.0 - 10.0) < 0.5 ? 1.0 : 0.0;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

int biome_at(vec2 q) {
	vec2 j = vec2(vn(q * 0.9), vn(q * 0.9 + 17.0)) - 0.5;
	ivec2 c = clamp(ivec2(floor(q + j * 0.9)), ivec2(0), ivec2(cells) - 1);
	return int(round(texelFetch(biome, c, 0).r * 255.0));
}

// ---------- Земля: текстуры, рельеф с тенями, снег, скалы, пашни ----------
int mat_of(int b) {
	if (b == 2) return 1;      // лес
	if (b == 4) return 3;      // горы — камень
	if (b == 5) return 4;      // пустыня — песок
	if (b == 6) return 6;      // степь
	if (b == 7) return 8;      // тундра
	if (b == 8) return 2;      // тайга — хвоя
	if (b == 9) return 9;      // джунгли
	if (b == 10) return 7;     // болото
	return 0;                  // равнина и холмы — трава
}

vec3 tex_l(int l, vec2 q) {
	vec2 u = q / 22.0;
	vec3 a = texture(terr, vec3(u, float(l))).rgb;
	// вторая выборка под другим углом и масштабом: повторы плитки не видны
	vec2 u2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * u * 0.61 + vec2(0.37, 0.71);
	vec3 c = texture(terr, vec3(u2, float(l))).rgb;
	return mix(a, c, 0.25 + 0.5 * vn(q * 0.07));
}

float height_at(vec2 q) {
	vec4 h = texture(hgt, q / cells);
	float ridge = 1.0 - abs(2.0 * vn(q * 0.42) - 1.0);
	float ridge2 = 1.0 - abs(2.0 * vn(q * 1.05 + 3.0) - 1.0);
	float hill = smoothstep(0.25, 0.6, h.g);
	float mnt = h.r * (1.6 + 1.2 * ridge * ridge) + hill * (ridge * ridge * 0.55 + ridge2 * ridge2 * 0.2) + h.g * 0.45 * vn(q * 0.3);
	return mnt + 0.12 * vn(q * 0.11) + 0.03 * vn(q * 0.9) + h.b * 0.18;
}

vec3 land(vec3 base, vec2 uv) {
	vec2 q = uv * cells;
	// Смесь видов местности по четырём соседним клеткам, край размыт шумом
	vec2 p = q - 0.5 + (vec2(vn(q * 0.55), vn(q * 0.55 + 9.0)) - 0.5) * 1.3 + (vec2(vn(q * 2.1 + 4.0), vn(q * 2.1 + 1.0)) - 0.5) * 0.35;
	ivec2 i0 = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	ivec2 mx = ivec2(cells) - 1;
	int bs[4];
	float ws[4];
	bs[0] = int(round(texelFetch(biome, clamp(i0, ivec2(0), mx), 0).r * 255.0));
	bs[1] = int(round(texelFetch(biome, clamp(i0 + ivec2(1, 0), ivec2(0), mx), 0).r * 255.0));
	bs[2] = int(round(texelFetch(biome, clamp(i0 + ivec2(0, 1), ivec2(0), mx), 0).r * 255.0));
	bs[3] = int(round(texelFetch(biome, clamp(i0 + ivec2(1, 1), ivec2(0), mx), 0).r * 255.0));
	ws[0] = (1.0 - f.x) * (1.0 - f.y);
	ws[1] = f.x * (1.0 - f.y);
	ws[2] = (1.0 - f.x) * f.y;
	ws[3] = f.x * f.y;
	vec3 col = vec3(0.0);
	float wsum = 0.0;
	for (int k = 0; k < 4; k++) {
		int b = bs[k];
		if (b == 0 || b >= 20) continue;
		float w = ws[k];
		// одинаковые виды местности берём один раз
		for (int m = k + 1; m < 4; m++) {
			if (bs[m] == b) { w += ws[m]; bs[m] = -1; }
		}
		if (w <= 0.001) continue;
		col += tex_l(mat_of(b), q) * w;
		wsum += w;
	}
	col = wsum > 0.0 ? col / wsum : base;
	vec4 hv = texture(hgt, uv);
	// Пашни вокруг поселений: лоскуты полей на равнине
	// лоскуты полей вокруг поселений: каждый участок — своя полоса, между ними межи
	if (hv.a > 0.05 && hv.b < 0.6) {
		vec2 fq = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * q * 0.85;
		fq += (vec2(vn(q * 0.4), vn(q * 0.4 + 5.0)) - 0.5) * 0.5;
		vec2 cid = floor(fq);
		vec2 fl = fract(fq);
		float rnd = h21(cid + 13.0);
		if (rnd < hv.a * 0.95) {
			float hue = h21(cid + 2.0);
			vec2 tuv = (rnd < hv.a * 0.5 ? fq.yx : fq) / 6.0;
			vec3 fc = texture(terr, vec3(tuv, 10.0)).rgb * mix(vec3(1.06, 1.0, 0.82), vec3(0.85, 1.0, 0.8), hue);
			float edge = min(min(fl.x, 1.0 - fl.x), min(fl.y, 1.0 - fl.y));
			float hedge = 1.0 - smoothstep(0.02, 0.08, edge);
			float fa = smoothstep(0.0, 0.25, hv.a - rnd * 0.9) * (1.0 - hv.b);
			col = mix(col, fc, fa * 0.8);
			col = mix(col, col * 0.7, hedge * fa * 0.6 * smoothstep(1.6, 2.6, zoom));
		}
	}
	// Рельеф: свет с северо-запада, тень в долинах
	float e = 0.45;
	float h0 = height_at(q);
	float hx = height_at(q + vec2(e, 0.0));
	float hy = height_at(q + vec2(0.0, e));
	vec2 g = vec2(hx - h0, hy - h0) / e;
	vec3 n = normalize(vec3(-g * 1.25, 1.0));
	vec3 L = normalize(vec3(-0.62, -0.68, 0.62));
	float dif = dot(n, L);
	float flat_dif = L.z;
	float slope = length(g);
	// Склоны гор — голый камень, вершины — снег
	float rocky = smoothstep(0.55, 1.2, slope) * smoothstep(0.15, 0.4, hv.g);
	if (rocky > 0.01) col = mix(col, tex_l(3, q * 1.3), rocky * 0.8);
	float snow_line = 2.55 - 0.3 * vn(q * 0.3);
	float snow = smoothstep(snow_line, snow_line + 0.35, h0) * (1.0 - smoothstep(1.6, 2.6, slope) * 0.5);
	int b0 = int(round(texelFetch(biome, clamp(ivec2(q), ivec2(0), mx), 0).r * 255.0));
	if (b0 == 7) snow = max(snow, smoothstep(0.5, 0.68, fbm(q * 0.25)) * 0.7);
	if (snow > 0.01) col = mix(col, tex_l(5, q), clamp(snow, 0.0, 1.0));
	float light = 1.0 + (dif - flat_dif) * 0.95;
	col *= clamp(light, 0.5, 1.35);
	// тень леса на поле с юго-востока
	float wood_nw = texture(hgt, (q + vec2(-0.7, -0.75)) / cells).b;
	col *= 1.0 - clamp(wood_nw - hv.b, 0.0, 1.0) * 0.35;
	// воздушная дымка над низинами и лёгкая тёплая гамма
	col = mix(col, col * vec3(1.04, 1.0, 0.93), 0.5);
	return col;
}

vec3 with_detail(vec3 col, vec2 uv) {
	if (!detail_on) return col;
	vec2 q = uv * cells;
	int b = biome_at(q);
	float k = smoothstep(1.3, 2.6, zoom);
	if (b == 0 || b == 20) {
		return terrain_detail(col, q, b, smoothstep(1.0, 2.2, zoom));
	}
	if (has_terr) {
		vec3 lc = land(col, uv);
		// пляж у моря
		float sd = shore_at(uv);
		if (b == 1 || b == 5 || b == 6) {
			float bw = 0.5 + 0.3 * vn(q * 0.7);
			float sand = (1.0 - smoothstep(bw - 0.25, bw, sd)) * smoothstep(-0.1, 0.12, sd);
			if (sand > 0.01) lc = mix(lc, tex_l(4, q) * 1.05, sand * 0.75);
		}
		// мокрая тёмная кромка у самой воды
		lc *= 0.82 + 0.18 * smoothstep(0.0, 0.25, sd);
		// вблизи — трава под ветром и камыш
		float kk = smoothstep(2.4, 3.6, zoom);
		if (kk > 0.0 && b == 1) {
			lc = mix(lc, lc * vec3(0.8, 0.9, 0.7), grass_tufts(q, 0.35, TIME) * kk * 0.6);
		}
		return lc;
	}
	// Песчаный пляж вдоль моря
	if (b == 1 || b == 2 || b == 5 || b == 6 || b == 9) {
		float sd = shore_at(uv);
		float bw = 0.55 + 0.35 * vn(q * 0.7);
		float sand = (1.0 - smoothstep(bw - 0.25, bw, sd)) * smoothstep(-0.1, 0.15, sd);
		if (sand > 0.0 && texelFetch(biome, ivec2(clamp(q, vec2(0.0), cells - 1.0)), 0).r * 255.0 < 19.5) {
			col = mix(col, vec3(0.9, 0.84, 0.64) * (0.95 + 0.1 * vn(q * 5.0)), sand * 0.7);
		}
	}
	if (b == 4) {
		// Горы видны всегда, даже издалека
		return terrain_detail(col, q, 4, 0.55 + 0.45 * smoothstep(0.6, 2.0, zoom));
	}
	// Болото видно и издалека: окна воды, кочки, камыш; край болота плавный
	float sw = swamp_w(q);
	if (sw > 0.001) {
		vec3 under = (b == 10 || k <= 0.0) ? col : terrain_detail(col, q, b, k);
		return mix(under, terrain_detail(col, q, 10, 0.4 + 0.6 * k), smoothstep(0.15, 0.85, sw));
	}
	if (k <= 0.0) return col;
	return terrain_detail(col, q, b, k);
}

// Оккупация: косая штриховка цветом оккупанта поверх цвета владельца
vec3 hatch(vec3 col, vec4 occ, vec2 q) {
	if (occ.a < 0.5) return col;
	float st = fract((q.x + q.y) * 0.3);
	float stripe = smoothstep(0.0, 0.07, st) * (1.0 - smoothstep(0.36, 0.43, st));
	col = mix(col, occ.rgb, 0.16);
	return mix(col, occ.rgb * 0.92, stripe * 0.62);
}

// Цвет страны: издалека — заливка, как на политической карте; вблизи — лёгкий оттенок поверх природы
float tint_k(float a) {
	float k = mix(1.3, 0.3, smoothstep(0.8, 3.4, zoom));
	return min(0.82, a * k);
}

// Туман: природа видна, но тускло и без цвета стран; неразведанное — темнее
vec3 fog_mix(vec3 col, float fa) {
	if (fa <= 0.0) return col;
	float l = dot(col, vec3(0.3, 0.55, 0.15));
	vec3 g = mix(vec3(l), col, 0.25) * (fa > 0.65 ? 0.55 : 0.7) + vec3(0.05, 0.05, 0.06);
	return mix(col, g, clamp(fa * 1.3, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * cells - 0.5;
	ivec2 c0 = ivec2(floor(p)) - ivec2(1);
	// Быстрый путь: вокруг точки одна и та же провинция — границ рядом нет
	int r0 = region_at(c0 + ivec2(1, 1));
	int s0 = sub_at(c0 + ivec2(1, 1));
	bool same = true;
	for (int j = 0; j < 4 && same; j++) {
		for (int i = 0; i < 4; i++) {
			if (sub_at(c0 + ivec2(i, j)) != s0) {
				same = false;
				break;
			}
		}
	}
	if (same) {
		vec3 col0 = with_detail(texture(TEXTURE, UV).rgb, UV);
		vec4 info0 = palv(1, r0);
		if (r0 >= 0) {
			vec4 tint0 = palv(0, r0);
			vec4 so0 = palv(3, s0);
			if (so0.a > 0.0) tint0 = so0;
			col0 = mix(col0, tint0.rgb, tint_k(tint0.a));
			col0 = hatch(col0, palv(2, s0), UV * cells);
		}
		float fa = r0 >= 0 ? info0.g : 0.0;
		col0 = fog_mix(col0, fa);
		if (r0 >= 0 && r0 == hover_region) col0 = mix(col0, vec3(1.0, 0.96, 0.85), 0.12);
		int own0 = palv(4, s0).a > 0.5 ? int(round(palv(4, s0).r * 255.0)) : int(round(info0.r * 255.0));
		if (sel_owner >= 0 && r0 >= 0 && own0 == sel_owner) col0 = mix(col0, vec3(1.0, 0.9, 0.55), 0.1);
		if (light_on) {
			vec4 l0 = role_color(r0 < 0 ? 4 : int(round(info0.b * 4.0)));
			col0 = mix(col0, l0.rgb, l0.a);
		}
		COLOR = vec4(col0, 1.0);
	} else {
	int rkeys[4]; float rsum[4]; int rn = 0;
	int okeys[4]; float osum[4]; int on = 0;
	int skeys[4]; float ssum[4]; int sn = 0;
	int lkeys[4]; float lsum[4]; int ln = 0;
	float fog_a = 0.0;
	vec4 lc = vec4(0.0);
	float wsel = 0.0;
	float wsub = 0.0;
	float wt = 0.0;
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			ivec2 c = c0 + ivec2(i, j);
			float d = length(p - vec2(c)) / 1.7;
			float w = max(0.0, 1.0 - d * d);
			w *= w;
			if (w <= 0.0) continue;
			int r = region_at(c);
			int sb0 = sub_at(c);
			vec4 info = palv(1, r);
			int o = r < 0 ? 0 : int(round(info.r * 255.0));
			vec4 sov = palv(4, sb0);
			if (r >= 0 && sov.a > 0.5) o = int(round(sov.r * 255.0));
			int l = r < 0 ? 0 : int(round(info.b * 4.0));
			add_key(rkeys, rsum, rn, r, w);
			add_key(okeys, osum, on, o, w);
			add_key(skeys, ssum, sn, sb0, w);
			add_key(lkeys, lsum, ln, l, w);
			fog_a += info.g * w;
			vec4 rc = role_color(r < 0 ? 4 : l);
			lc += vec4(rc.rgb * rc.a, rc.a) * w;
			if (r == sel_region && sel_region >= 0) wsel += w;
			if (sb0 == sel_sub && sel_sub >= 0) wsub += w;
			wt += w;
		}
	}
	for (int i = 0; i < 4; i++) {
		rsum[i] /= wt; osum[i] /= wt; ssum[i] /= wt; lsum[i] /= wt;
	}
	fog_a /= wt;
	lc /= wt;
	wsel /= wt;
	wsub /= wt;
	int rb; int rs; float wr; float rm;
	best2(rkeys, rsum, rn, rb, rs, wr, rm);
	int ob; int os; float wo; float om;
	best2(okeys, osum, on, ob, os, wo, om);
	int sb; int ss; float wsb; float sm;
	best2(skeys, ssum, sn, sb, ss, wsb, sm);
	float dr = px_dist(rm);
	float dn = px_dist(om);
	float ds = px_dist(sm);

	vec3 col = with_detail(texture(TEXTURE, UV).rgb, UV);
	if (rb >= 0) {
		// Цвет хозяина
		vec4 tint = palv(0, rb);
		vec4 sot = palv(3, sb);
		if (sot.a > 0.0) tint = sot;
		col = mix(col, tint.rgb, tint_k(tint.a));
		// Занятые врагом провинции — штриховка
		col = hatch(col, palv(2, sb), UV * cells);
		// Объём: каждая область — приподнятая плитка, свет сверху слева
		vec2 gr = vec2(dFdx(wr), dFdy(wr));
		vec2 go = vec2(dFdx(wo), dFdy(wo));
		float br = (1.0 - clamp(dr / 7.0, 0.0, 1.0)) * dot(normalize(gr + vec2(1e-6)), vec2(0.7071));
		float bn = (1.0 - clamp(dn / 11.0, 0.0, 1.0)) * dot(normalize(go + vec2(1e-6)), vec2(0.7071));
		col *= 1.0 + 0.13 * br;
		if (ob != os) {
			col *= 1.0 + 0.2 * bn;
		}
	}
	// Туман войны: серый, контуры видны
	col = fog_mix(col, fog_a);
	if (rb >= 0 && rb == hover_region) col = mix(col, vec3(1.0, 0.96, 0.85), 0.12);
	// Подсветка дипломатии и строек
	if (light_on && lc.a > 0.0) {
		col = col * (1.0 - lc.a) + lc.rgb;
	}
	// Границы провинций внутри области
	float pa = clamp((zoom - 0.6) / 1.2, 0.25, 0.6);
	// Границы поселений внутри области — тонкий пунктир; границы областей — сплошные и заметнее
	if (borders_on && sb != ss && rb == rs && rb >= 0) {
		vec2 qq = UV * cells;
		float dsh = step(0.42, fract((qq.x + qq.y * 1.37) * 0.9));
		col = mix(col, vec3(0.22, 0.17, 0.11), line(ds, 0.8) * pa * 0.85 * dsh);
	}
	if (rb != rs && borders_on) {
		bool coast = rb < 0 || rs < 0;
		if (coast) {
			col = mix(col, vec3(0.24, 0.17, 0.1), line(dr, 1.4) * 0.85);
		} else if (ob == os) {
			col = mix(col, vec3(1.0, 0.97, 0.88), line(dr, 3.0) * 0.35);
			col = mix(col, vec3(0.14, 0.1, 0.06), line(dr, 1.6) * 0.9);
		}
	}
	if (borders_on && ob != os && ob != 0 && os != 0) {
		// Граница страны: внутри полоса её цвета (вблизи шире), светлая кайма и тёмная линия
		float far = 1.0 - smoothstep(0.9, 2.2, zoom);
		if (rb >= 0) {
			vec4 nc = palv(3, sb).a > 0.0 ? palv(3, sb) : palv(0, rb);
			float bw = mix(9.0, 16.0, 1.0 - far);
			float band_a = nc.a > 0.3 ? 0.55 : 0.25;
			float gb = pow(clamp(1.0 - dn / bw, 0.0, 1.0), 1.4);
			col = mix(col, nc.rgb * 1.1 + 0.04, gb * band_a);
		}
		col = mix(col, vec3(1.0, 0.96, 0.86), line(dn, 3.6 + far * 1.4) * (0.4 + far * 0.3));
		col = mix(col, vec3(0.13, 0.1, 0.08), line(dn, 1.7 + far * 0.8) * 0.95);
		if (sel_owner >= 0 && (ob == sel_owner || os == sel_owner)) {
			col = mix(col, vec3(1.0, 0.85, 0.35), line(dn, 6.0) * 0.55);
			col = mix(col, vec3(1.0, 0.93, 0.6), line(dn, 2.2) * 0.9);
		}
	}
	// Светящиеся края в подсветке
	if (light_on) {
		int lb; int ls; float lw; float lm;
		best2(lkeys, lsum, ln, lb, ls, lw, lm);
		if (lb != ls) {
			int r = max(lb, ls);
			float dl = px_dist(lm);
			vec3 g = glow_color(r);
			col = mix(col, g, line(dl, 11.0) * 0.16);
			col = mix(col, g, line(dl, 6.0) * 0.32);
			col = mix(col, mix(g, vec3(1.0), 0.35), line(dl, 2.0));
		}
	}
	// Выбранная провинция и область
	if (sel_sub >= 0) {
		float d = abs(wsub - 0.5) / max(fwidth(wsub), 1e-5);
		if (wsub > 0.0 && wsub < 1.0) col = mix(col, vec3(1.0), line(d, 1.8) * 0.9);
	}
	if (sel_region >= 0 && wsel > 0.0 && wsel < 1.0) {
		float d = abs(wsel - 0.5) / max(fwidth(wsel), 1e-5);
		col = mix(col, vec3(0.0), line(d, 4.5) * 0.5);
		col = mix(col, vec3(1.0, 0.847, 0.29), line(d, 2.4));
	}
	COLOR = vec4(col, 1.0);
	}
}
