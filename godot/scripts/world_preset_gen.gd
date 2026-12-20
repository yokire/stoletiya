class_name WorldPresetGen
extends RefCounted
## Строит сушу «Мира Столетий» по описанию из WorldPreset: материки с заливами,
## острова, озёра, хребты и климат. Местность хранится для каждой клетки.

const ORDER := ["plains", "forest", "hills", "mountains", "desert", "steppe", "tundra", "taiga", "jungle"]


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
	gen.preset = {"biome": biome, "relief": relief, "peaks": peaks, "geo": geo}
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
