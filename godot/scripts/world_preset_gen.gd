class_name WorldPresetGen
extends RefCounted
## Строит сушу «Мира Столетий» по описанию из WorldPreset: материки с заливами,
## острова, озёра, хребты и климат. Местность хранится для каждой клетки.

const ORDER := ["plains", "forest", "hills", "mountains", "desert", "steppe", "tundra", "taiga", "jungle", "swamp"]


static func _pt(a: Array, W: int, H: int) -> Vector2:
	return Vector2(a[0] * W, a[1] * H)


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func land(gen, W: int, H: int) -> Dictionary:
	var N := W * H
	var rng: RandomNumberGenerator = gen.rng
	var coast := FastNoiseLite.new()
	coast.seed = WorldPreset.SEED
	coast.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	coast.fractal_type = FastNoiseLite.FRACTAL_FBM
	coast.fractal_octaves = 5
	coast.frequency = 8.5 / W
	coast.domain_warp_enabled = true
	coast.domain_warp_amplitude = 18.0
	coast.domain_warp_frequency = 6.0 / W
	var fine := FastNoiseLite.new()
	fine.seed = WorldPreset.SEED + 5
	fine.frequency = 18.0 / W
	var moist := FastNoiseLite.new()
	moist.seed = WorldPreset.SEED + 9
	moist.frequency = 9.0 / W

	var lobes: Array = []
	for c in WorldPreset.CONTINENTS:
		for l in c.lobes:
			lobes.append(l)
	var shape := PackedFloat32Array()
	shape.resize(N)
	var land := PackedByteArray()
	land.resize(N)
	var count := 0
	var edge := W * 0.03
	for y in H:
		var fy := float(y) / H
		for x in W:
			var fx := float(x) / W
			var best := -9.0
			for l in lobes:
				var dx: float = (fx - l[0]) / l[2]
				var dy: float = (fy - l[1]) / l[3]
				best = maxf(best, 1.0 - sqrt(dx * dx + dy * dy))
			var v := best + coast.get_noise_2d(x, y) * 0.55 + fine.get_noise_2d(x, y) * 0.12
			var d: float = min(min(x, y), min(W - 1 - x, H - 1 - y))
			if d < edge:
				v -= (1.0 - d / edge) * 1.5
			var i := y * W + x
			shape[i] = best
			if v > 0.1:
				land[i] = 1
				count += 1
	# Мелкие острова
	var islands: Array = []
	for isl in WorldPreset.ISLES:
		var c := _pt(isl, W, H)
		var r: float = isl[2]
		var parts := 1 + rng.randi() % 3
		var spots: Array = [[c, r]]
		for q in parts:
			var a := rng.randf() * TAU
			spots.append([c + Vector2(cos(a), sin(a)) * r * 0.9, r * (0.45 + rng.randf() * 0.3)])
		for sp in spots:
			var sc: Vector2 = sp[0]
			var sr: float = sp[1]
			for yy in range(maxi(1, int(sc.y - sr * 1.6)), mini(H - 1, int(sc.y + sr * 1.6) + 1)):
				for xx in range(maxi(1, int(sc.x - sr * 1.6)), mini(W - 1, int(sc.x + sr * 1.6) + 1)):
					var dd := Vector2(xx, yy).distance_to(sc) / sr
					var i := yy * W + xx
					if 1.0 - dd + fine.get_noise_2d(xx, yy) * 0.6 > 0.0 and land[i] == 0:
						land[i] = 1
						count += 1
		islands.append(Vector2i(int(c.x), int(c.y)))
	# Хребты
	var mount := PackedFloat32Array()
	mount.resize(N)
	for rd in WorldPreset.RIDGES:
		var pts: Array = []
		for a in rd.pts:
			pts.append(_pt(a, W, H))
		var wd: float = rd.w
		var bb := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			bb = bb.expand(p)
		bb = bb.grow(wd * 2.2)
		for y in range(maxi(0, int(bb.position.y)), mini(H, int(bb.end.y) + 1)):
			for x in range(maxi(0, int(bb.position.x)), mini(W, int(bb.end.x) + 1)):
				var p := Vector2(x, y)
				var dmin := INF
				for k in pts.size() - 1:
					dmin = minf(dmin, _seg_dist(p, pts[k], pts[k + 1]))
				var ww := wd * (0.75 + fine.get_noise_2d(x * 1.7, y * 1.7) * 0.5 + 0.25)
				var m := 1.0 - dmin / ww
				var i := y * W + x
				if m > mount[i]:
					mount[i] = m
	# Озёра: вода внутри суши
	for lk in WorldPreset.LAKES:
		var c := _pt(lk, W, H)
		var r: float = lk[2]
		for y in range(int(c.y - r * 1.5), int(c.y + r * 1.5) + 1):
			for x in range(int(c.x - r * 1.5), int(c.x + r * 1.5) + 1):
				var i := y * W + x
				var dd := Vector2(x, y).distance_to(c) / r
				if 1.0 - dd + fine.get_noise_2d(x * 2, y * 2) * 0.35 > 0.0 and land[i] == 1:
					land[i] = 0
					count -= 1
					mount[i] = 0.0
	# Местность каждой клетки и высота для тени
	var biome := PackedByteArray()
	biome.resize(N)
	var relief := PackedFloat32Array()
	relief.resize(N)
	for y in H:
		var fy := float(y) / H
		for x in W:
			var i := y * W + x
			if land[i] == 0:
				continue
			var m := mount[i]
			var t := "plains"
			if m > 0.5:
				t = "mountains"
			elif m > 0.16:
				t = "hills"
			else:
				var zone := ""
				for z in WorldPreset.ZONES:
					var dx: float = (float(x) / W - z[0]) / z[2]
					var dy: float = (fy - z[1]) / z[3]
					if sqrt(dx * dx + dy * dy) + coast.get_noise_2d(x * 1.5, y * 1.5) * 0.3 < 1.0:
						zone = z[4]
						break
				var lat := fy + fine.get_noise_2d(x, y) * 0.025
				if zone != "":
					t = zone
				elif lat < 0.125:
					t = "tundra"
				elif lat < 0.235:
					t = "taiga"
				elif moist.get_noise_2d(x, y) > 0.1:
					t = "forest"
			biome[i] = ORDER.find(t)
			relief[i] = clampf(maxf(0.0, m) * 0.95 + maxf(0.0, shape[i]) * 0.2 + fine.get_noise_2d(x * 3, y * 3) * 0.06, 0.0, 1.0)
	# Реки: текут с гор и холмов к морю, сливаются, проходят через озёра
	var rv := rivers(land, mount, biome, W, H)
	# Вершины для рисунка гор
	var peaks := PackedVector3Array()
	var step := 6
	for y in range(2, H - 3, step):
		for x in range(2 + (y / step % 2) * 3, W - 3, step):
			var ox := x + rng.randi_range(-2, 2)
			var oy := y + rng.randi_range(-2, 2)
			var i := oy * W + ox
			if land[i] == 1 and mount[i] > 0.42:
				peaks.append(Vector3(ox, oy, clampf(mount[i] * (0.8 + rng.randf() * 0.4), 0.0, 1.0)))
	# Подписи
	var geo: Array = []
	for c in WorldPreset.CONTINENTS:
		geo.append({"t": c.name, "x": c.label[0] * W, "y": c.label[1] * H, "kind": "isle" if c.get("isle", false) else "continent"})
	for s in WorldPreset.SEAS:
		geo.append({"t": s[2], "x": s[0] * W, "y": s[1] * H, "kind": "sea"})
	for rd in WorldPreset.RIDGES:
		var mid: Array = rd.pts[rd.pts.size() / 2]
		geo.append({"t": rd.name, "x": mid[0] * W + 8, "y": mid[1] * H + 9, "kind": "ridge"})
	for lk in WorldPreset.LAKES:
		geo.append({"t": lk[3], "x": lk[0] * W, "y": lk[1] * H + lk[2] + 4, "kind": "lake"})
	for z in WorldPreset.ZONES:
		if z[5] != "":
			geo.append({"t": z[5], "x": z[0] * W, "y": z[1] * H, "kind": "zone"})
	for r in rv.named:
		geo.append({"t": r.t, "x": r.x, "y": r.y, "kind": "river"})
	gen.preset = {"biome": biome, "relief": relief, "peaks": peaks, "geo": geo, "rivers": rv.lines, "lake": rv.lake}
	return {"land": land, "count": count, "islands": islands, "elev": shape, "thr": 0.0}


## Местность области — по большинству её клеток, горы и холмы важнее
static func region_terrain(biome: PackedByteArray, cells: PackedInt32Array) -> String:
	var cnt := PackedInt32Array()
	cnt.resize(ORDER.size())
	for c in cells:
		cnt[biome[c]] += 1
	var n := maxi(1, cells.size())
	if cnt[3] >= n * 0.28:
		return "mountains"
	if cnt[2] + cnt[3] >= n * 0.4:
		return "hills"
	var best := 0
	for k in ORDER.size():
		if k != 2 and k != 3 and cnt[k] > cnt[best]:
			best = k
	return ORDER[best]


## Страны «Мира Столетий»: столицы там, где сказано, земли растут вокруг столиц
static func place_nations(gen, world: Dictionary) -> void:
	var P: Array = world["provinces"]
	var rng: RandomNumberGenerator = gen.rng
	var W: int = world["W"]
	var H: int = world["H"]
	var nations: Array = world["nations"]
	var taken := {}
	for i in WorldPreset.NATIONS.size():
		var d: Dictionary = WorldPreset.NATIONS[i]
		var target := Vector2(d.cap[0] * W, d.cap[1] * H)
		var best := -1
		var best_d := INF
		for p in P:
			if taken.has(p.id) or p.terrain == "mountains":
				continue
			var dd := Vector2(p.x, p.y).distance_squared_to(target)
			if dd < best_d:
				best_d = dd
				best = p.id
		taken[best] = true
		P[best].owner = i
		var past: Array = []
		for r in d.past:
			past.append({"name": r[0], "female": r[1], "from": r[2], "to": r[3], "text": r[4]})
		nations.append({
			"id": i, "base": d.base, "name": d.name, "gov": d.gov, "color": Color(d.color),
			"capital": best, "alive": true, "gold": 400.0, "stability": 60.0, "mood": 20.0,
			"skin": d.skin, "culture": d.culture,
			"lore": {"founded": d.founded, "desc": d.desc, "past": past},
			"start_ruler": {"name": d.ruler[0], "female": d.ruler[1], "age": d.ruler[2]},
		})
	# Рост от столиц: каждый раз берём ближайшую к столице свободную соседнюю область
	var grew := true
	while grew:
		grew = false
		for i in nations.size():
			var want: int = int(round(WorldPreset.NATIONS[i].size * 1.6))
			var own: Array = P.filter(func(p): return p.owner == i)
			if own.size() >= want:
				continue
			var cap: Dictionary = P[nations[i].capital]
			var best := -1
			var best_d := INF
			for p in own:
				for q in p.nb:
					if P[q].owner != -1:
						continue
					var dd := Vector2(P[q].x - cap.x, P[q].y - cap.y).length() * (0.85 + rng.randf() * 0.3)
					if dd < best_d:
						best_d = dd
						best = q
			if best >= 0:
				P[best].owner = i
				grew = true
	gen.finish_nations(world)
	# Союзы в начале игры
	var blocs: Array = []
	for b in WorldPreset.BLOCS:
		blocs.append({"name": b.name, "members": b.members.duplicate(), "since": b.since})
	world["start_blocs"] = blocs


## Реки «Мира Столетий». Своя случайность (не трогает gen.rng), поэтому страны и имена не меняются.
## Считаем на сетке 2×2 клетки: расстояние до моря шагами (горы непроходимы), потом от истоков
## идём вниз по расстоянию, выбирая шаг по шуму — так русла петляют. Река кончается в море
## или впадает в другую реку; через озеро проходит насквозь.
## Возвращает lines: [{pts: PackedVector2Array (клетки), w: PackedFloat32Array (ширина в клетках)}],
## lake: PackedByteArray (1 — озеро), named: подписи.
static func rivers(land: PackedByteArray, mount: PackedFloat32Array, biome: PackedByteArray, W: int, H: int) -> Dictionary:
	var N := W * H
	# Море — вода, связанная с краем карты; остальная вода — озёра
	var ocean := PackedByteArray()
	ocean.resize(N)
	var st: Array[int] = []
	for x in W:
		for y in [0, H - 1]:
			var i: int = y * W + x
			if land[i] == 0 and ocean[i] == 0:
				ocean[i] = 1
				st.append(i)
	for y in H:
		for x in [0, W - 1]:
			var i: int = y * W + x
			if land[i] == 0 and ocean[i] == 0:
				ocean[i] = 1
				st.append(i)
	while not st.is_empty():
		var i: int = st.pop_back()
		var x := i % W
		for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if j >= 0 and j < N and land[j] == 0 and ocean[j] == 0:
				ocean[j] = 1
				st.append(j)
	var lake := PackedByteArray()
	lake.resize(N)
	for i in N:
		if land[i] == 0 and ocean[i] == 0:
			lake[i] = 1
	# Грубая сетка: 0 — суша, 1 — море, 2 — озеро, 3 — горы
	var G := 2
	var CW := W / G
	var CH := H / G
	var CN := CW * CH
	var kind := PackedByteArray()
	kind.resize(CN)
	var dry := PackedByteArray()
	dry.resize(CN)
	var ci_ord: int = ORDER.find("desert")
	var cs_ord: int = ORDER.find("steppe")
	var cm_ord: int = ORDER.find("mountains")
	for cy in CH:
		for cx in CW:
			var nsea := 0
			var nlake := 0
			var mmax := 0.0
			var ndry := 0
			for dy in G:
				for dx in G:
					var i := (cy * G + dy) * W + cx * G + dx
					if ocean[i] == 1:
						nsea += 1
					elif lake[i] == 1:
						nlake += 1
					else:
						mmax = maxf(mmax, mount[i])
						if biome[i] == ci_ord or biome[i] == cs_ord:
							ndry += 1
			var c := cy * CW + cx
			if nsea >= 2:
				kind[c] = 1
			elif nlake >= 2:
				kind[c] = 2
			elif mmax > 0.5:
				kind[c] = 3
			dry[c] = 1 if ndry >= 2 else 0
	# «Цена пути» до моря (Дейкстра, 8 соседей), горы не проходим. Цена клетки зависит от
	# плавного шума: реки обходят «бугры» и поэтому петляют
	var meander := FastNoiseLite.new()
	meander.seed = WorldPreset.SEED + 31
	meander.frequency = 0.11
	meander.fractal_octaves = 3
	var cost := PackedFloat32Array()
	cost.resize(CN)
	for c in CN:
		cost[c] = 1.0 + 1.6 * (meander.get_noise_2d(c % CW, c / CW) + 1.0)
		if kind[c] == 2:
			cost[c] = 0.4
	var D := PackedFloat32Array()
	D.resize(CN)
	D.fill(1e9)
	var hk := PackedFloat32Array()
	var hv := PackedInt32Array()
	for c in CN:
		if kind[c] == 1:
			D[c] = 0.0
			_hpush(hk, hv, 0.0, c)
	var NB := [[-1, 0, 1.0], [1, 0, 1.0], [0, -1, 1.0], [0, 1, 1.0], [-1, -1, 1.414], [1, -1, 1.414], [-1, 1, 1.414], [1, 1, 1.414]]
	var nxt := PackedInt32Array()
	nxt.resize(CN)
	nxt.fill(-1)
	while hv.size() > 0:
		var dk: float = hk[0]
		var c: int = _hpop(hk, hv)
		if dk > D[c]:
			continue
		var cx := c % CW
		var cy := c / CW
		for o in NB:
			var nx: int = cx + o[0]
			var ny: int = cy + o[1]
			if nx < 0 or ny < 0 or nx >= CW or ny >= CH:
				continue
			var n := ny * CW + nx
			if kind[n] == 3 or kind[n] == 1:
				continue
			var nd: float = D[c] + cost[n] * o[2]
			if nd < D[n]:
				D[n] = nd
				nxt[n] = c
				_hpush(hk, hv, nd, n)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldPreset.SEED + 77
	# Истоки: склоны гор и холмы, а также дальние от моря леса и равнины; в пустыне и степи рек мало
	var cand: Array = []
	for cy in range(1, CH - 1):
		for cx in range(1, CW - 1):
			var c := cy * CW + cx
			if kind[c] != 0 or D[c] >= 1e8 or D[c] < 22.0:
				continue
			var near_m := false
			for o in NB:
				if kind[(cy + o[1]) * CW + cx + o[0]] == 3:
					near_m = true
			var score := D[c] / 2.6 + (14.0 if near_m else 0.0) + rng.randf() * 10.0
			if dry[c] == 1:
				score -= 26.0
			cand.append([score, c])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	var sources: Array[int] = []
	for e in cand:
		if sources.size() >= 30:
			break
		var c: int = e[1]
		var ok := true
		for s0 in sources:
			var ddx: int = s0 % CW - c % CW
			var ddy: int = s0 / CW - c / CW
			if ddx * ddx + ddy * ddy < 15 * 15:
				ok = false
				break
		if ok and e[0] > 8.0:
			sources.append(c)
	# Вытекающие из озёр реки (кроме оазисов в пустыне)
	for lk in WorldPreset.LAKES:
		var cx := int(lk[0] * W) / G
		var cy := int(lk[1] * H) / G
		var c := cy * CW + cx
		if c >= 0 and c < CN and kind[c] == 2 and dry[c] == 0:
			sources.append(c)
	# Русла: от истока по дереву кратчайших путей к морю; встретив другую реку — впадаем в неё
	var on := PackedByteArray()
	on.resize(CN)
	var paths: Array = []
	for s0 in sources:
		if on[s0] == 1:
			continue
		var path: Array[int] = [s0]
		on[s0] = 1
		var c := s0
		var guard := 0
		while guard < 900:
			guard += 1
			var n := nxt[c]
			if n < 0:
				break
			path.append(n)
			if kind[n] == 1 or on[n] == 1:
				break
			on[n] = 1
			c = n
		if path.size() >= 4:
			paths.append(path)
		else:
			for c2 in path:
				on[c2] = 0
	# Сколько русла выше по течению (ширина реки)
	var flow := PackedFloat32Array()
	flow.resize(CN)
	for path in paths:
		for c in path:
			if kind[c] != 0 and kind[c] != 3:
				continue
			var k: int = c
			var g2 := 0
			while k >= 0 and g2 < 800:
				flow[k] += 1.0
				k = nxt[k]
				g2 += 1
	# Линии: части русла на суше; в озере и в море не рисуем
	var lines: Array = []
	var named: Array = []
	var used := {}
	for path in paths:
		var pts := PackedVector2Array()
		var ws := PackedFloat32Array()
		var segs: Array = []
		for j in path.size():
			var c: int = path[j]
			var p := Vector2((c % CW) * G + G * 0.5, (c / CW) * G + G * 0.5)
			var wet := kind[c] == 1 or kind[c] == 2
			if wet:
				if pts.size() > 0:
					# Довести русло до самой воды
					pts.append(p)
					ws.append(ws[ws.size() - 1])
					segs.append([pts, ws])
					pts = PackedVector2Array()
					ws = PackedFloat32Array()
				if kind[c] == 1:
					break
				continue
			if pts.size() == 0 and j > 0 and (kind[path[j - 1]] == 2):
				var pp: int = path[j - 1]
				pts.append(Vector2((pp % CW) * G + G * 0.5, (pp / CW) * G + G * 0.5))
				ws.append(0.9 + sqrt(flow[c]) * 0.16)
			pts.append(p)
			ws.append(minf(3.2, 0.55 + sqrt(flow[c]) * 0.2))
			if j == path.size() - 1 and pts.size() > 1:
				# Впадает в другую реку
				segs.append([pts, ws])
				pts = PackedVector2Array()
		for sg in segs:
			var sp: PackedVector2Array = sg[0]
			if sp.size() >= 3:
				var wg := _wiggle(sp, sg[1], meander, lines.size())
				sg[0] = wg[0]
				lines.append({"pts": wg[0], "w": wg[1]})
		# Имя самой длинной части — по ближайшей столице
		var longest: Array = []
		for sg in segs:
			if longest.is_empty() or (sg[0] as PackedVector2Array).size() > (longest[0] as PackedVector2Array).size():
				longest = sg
		if longest.is_empty() or (longest[0] as PackedVector2Array).size() < 14:
			continue
		var lp: PackedVector2Array = longest[0]
		var mid := lp[lp.size() / 2]
		var bestn := ""
		var bd := INF
		for nd in WorldPreset.NATIONS:
			var dd := Vector2(nd.cap[0] * W, nd.cap[1] * H).distance_squared_to(mid)
			if dd < bd:
				bd = dd
				bestn = nd.base
		var names: Array = WorldPreset.RIVER_NAMES.get(bestn, [])
		var k2: int = used.get(bestn, 0)
		if k2 < names.size():
			used[bestn] = k2 + 1
			var lpt := lp[mini(lp.size() - 1, lp.size() / 2 + 2)]
			named.append({"t": names[k2], "x": lpt.x + 3.0, "y": lpt.y - 3.0})
	return {"lines": lines, "lake": lake, "named": named}


static func _hpush(hk: PackedFloat32Array, hv: PackedInt32Array, k: float, v: int) -> void:
	hk.append(k)
	hv.append(v)
	var i := hk.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hk[p] <= hk[i]:
			break
		var tk := hk[p]
		hk[p] = hk[i]
		hk[i] = tk
		var tv := hv[p]
		hv[p] = hv[i]
		hv[i] = tv
		i = p


static func _hpop(hk: PackedFloat32Array, hv: PackedInt32Array) -> int:
	var top := hv[0]
	var last := hk.size() - 1
	hk[0] = hk[last]
	hv[0] = hv[last]
	hk.resize(last)
	hv.resize(last)
	var i := 0
	while true:
		var l := i * 2 + 1
		if l >= last:
			break
		var m := l
		if l + 1 < last and hk[l + 1] < hk[l]:
			m = l + 1
		if hk[i] <= hk[m]:
			break
		var tk := hk[m]
		hk[m] = hk[i]
		hk[i] = tk
		var tv := hv[m]
		hv[m] = hv[i]
		hv[i] = tv
		i = m
	return top


## Изгибы русла: точки через каждую клетку, сдвиг поперёк течения по шуму. Концы не двигаем,
## чтобы река касалась моря, озера или другой реки
static func _wiggle(pts: PackedVector2Array, ws: PackedFloat32Array, nz: FastNoiseLite, k: int) -> Array:
	var outp := PackedVector2Array()
	var outw := PackedFloat32Array()
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var s := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var L := a.distance_to(b)
		var n := maxi(1, int(L / 0.9))
		var dir := (b - a) / maxf(L, 0.001)
		var perp := Vector2(-dir.y, dir.x)
		for j in n:
			var t := float(j) / n
			var ss := s + L * t
			var taper := clampf(minf(ss, total - ss) / 3.0, 0.0, 1.0)
			var off := (nz.get_noise_2d(ss * 2.2, k * 37.0) * 1.7 + sin(ss * 0.9 + k) * 0.45) * taper
			outp.append(a.lerp(b, t) + perp * off)
			outw.append(lerpf(ws[i], ws[i + 1], t))
		s += L
	outp.append(pts[pts.size() - 1])
	outw.append(ws[ws.size() - 1])
	return [outp, outw]
