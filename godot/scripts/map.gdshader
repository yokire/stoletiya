shader_type canvas_item;
// Политическая карта на видеокарте: цвет стран, туман, подсветка, объём областей и все границы.
// Границы считаются из тех же клеток, что и заливка, поэтому линия всегда идёт ровно по краю цвета.

uniform sampler2D ids : filter_nearest;   // RG — номер области + 1, BA — номер провинции + 1
uniform sampler2D pal : filter_nearest;
uniform sampler2D biome : filter_nearest; // R — вид местности + 1, 0 — море
uniform bool detail_on = true;   // строка 0: цвет хозяина; 1: код хозяина, туман, роль подсветки; 2: занятые провинции
uniform vec2 cells = vec2(1.0);
uniform float zoom = 1.0;
uniform int sel_region = -1;
uniform int sel_sub = -1;
uniform bool light_on = false;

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

vec3 terrain_detail(vec3 col, vec2 q, int b, float k) {
	if (b == 0) {
		// Море: медленные волны и блики
		float slow = fbm(q * 0.12 + vec2(TIME * 0.01, 0.0));
		col *= 0.96 + 0.08 * slow;
		float wv = vn(vec2(q.x * 0.55 + TIME * 0.18, q.y * 1.9 - TIME * 0.05) + slow * 3.0);
		float crest = smoothstep(0.7, 0.78, wv) * (1.0 - smoothstep(0.8, 0.9, wv));
		return mix(col, col + vec3(0.1, 0.13, 0.14), crest * k);
	}
	float m = 1.0;
	vec3 add = vec3(0.0);
	if (b == 1) {
		// Равнина: трава пятнами и поля полосами
		m += 0.12 * (fbm(q * 0.9) - 0.5) + 0.07 * (vn(q * 3.1) - 0.5);
		float farm = smoothstep(0.58, 0.66, vn(q * 0.22 + 11.0));
		float strip = sin((q.x * 0.62 + q.y * 0.31) * 6.2832 * 1.2);
		add += farm * vec3(0.05, 0.035, -0.01) * strip;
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
	} else if (b == 6) {
		// Степь: сухая трава ветром
		m += 0.11 * (vn(vec2(q.x * 0.5, q.y * 2.6)) - 0.5) + 0.06 * (vn(q * 3.3) - 0.5);
		add += vec3(0.02, 0.015, -0.01);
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
	}
	return mix(col, col * m + add, k);
}

int biome_at(vec2 q) {
	vec2 j = vec2(vn(q * 0.9), vn(q * 0.9 + 17.0)) - 0.5;
	ivec2 c = clamp(ivec2(floor(q + j * 0.9)), ivec2(0), ivec2(cells) - 1);
	return int(round(texelFetch(biome, c, 0).r * 255.0));
}

vec3 with_detail(vec3 col, vec2 uv) {
	if (!detail_on) return col;
	vec2 q = uv * cells;
	int b = biome_at(q);
	float k = smoothstep(1.3, 2.6, zoom);
	if (b == 0) {
		return terrain_detail(col, q, 0, smoothstep(1.0, 2.2, zoom));
	}
	if (b == 4) {
		// Горы видны всегда, даже издалека
		return terrain_detail(col, q, 4, 0.55 + 0.45 * smoothstep(0.6, 2.0, zoom));
	}
	if (k <= 0.0) return col;
	return terrain_detail(col, q, b, k);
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
			col0 = mix(col0, tint0.rgb, min(0.85, tint0.a * (1.0 + 0.3 * (1.0 - smoothstep(0.9, 2.2, zoom)))));
			vec4 occ0 = palv(2, s0);
			ivec2 cell0 = ivec2(floor(UV * cells));
			if (occ0.a > 0.5 && (cell0.x + cell0.y) % 6 < 3) {
				col0 = mix(col0, occ0.rgb, 0.75);
			}
		}
		float fa = r0 >= 0 ? info0.g : 0.0;
		col0 = mix(col0, vec3(fa > 0.65 ? 0.27 : 0.33), fa);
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
		float farc = 1.0 - smoothstep(0.9, 2.2, zoom);
		col = mix(col, tint.rgb, min(0.85, tint.a * (1.0 + 0.3 * farc)));
		// Занятые врагом провинции — штриховка
		vec4 occ = palv(2, sb);
		ivec2 cell = ivec2(floor(UV * cells));
		if (occ.a > 0.5 && (cell.x + cell.y) % 6 < 3) {
			col = mix(col, occ.rgb, 0.75);
		}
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
	float gray = fog_a > 0.65 ? 0.27 : 0.33;
	col = mix(col, vec3(gray), fog_a);
	// Подсветка дипломатии и строек
	if (light_on && lc.a > 0.0) {
		col = col * (1.0 - lc.a) + lc.rgb;
	}
	// Границы провинций внутри области
	float pa = clamp((zoom - 0.6) / 1.2, 0.25, 0.6);
	if (sb != ss && rb == rs && rb >= 0) {
		col = mix(col, vec3(0.2, 0.15, 0.1), line(ds, 0.9) * pa);
	}
	if (rb != rs) {
		bool coast = rb < 0 || rs < 0;
		if (coast) {
			col = mix(col, vec3(0.24, 0.17, 0.1), line(dr, 1.4) * 0.85);
		} else if (ob == os) {
			col = mix(col, vec3(1.0, 0.97, 0.88), line(dr, 2.6) * 0.3);
			col = mix(col, vec3(0.16, 0.11, 0.07), line(dr, 1.25) * 0.75);
		}
	}
	if (ob != os && ob != 0 && os != 0) {
		// Издалека границы стран ярче и шире: светящаяся кайма цвета страны
		float far = 1.0 - smoothstep(0.9, 2.2, zoom);
		if (far > 0.0 && rb >= 0) {
			vec3 nc = palv(0, rb).rgb;
			col = mix(col, nc * 1.25 + 0.08, line(dn, 9.0) * 0.45 * far);
		}
		col = mix(col, vec3(1.0, 0.97, 0.89), line(dn, 3.8 + far * 1.6) * (0.5 + far * 0.35));
		col = mix(col, vec3(0.16, 0.12, 0.1), line(dn, 1.8 + far * 0.8) * 0.95);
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
