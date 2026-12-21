class_name WorldGen
extends RefCounted
## Создание мира: материки, крупные и мелкие острова, провинции, рельеф и страны.
## Карта хранится сеткой клеток W×H; на экране одна клетка — CELL пикселей.

const CELL := 2

const SIZES := {
	"small": {"name": "Малый", "w": 500, "h": 310, "provinces": 100, "nations": 9, "continents": 3},
	"medium": {"name": "Средний", "w": 610, "h": 380, "provinces": 150, "nations": 14, "continents": 4},
	"large": {"name": "Большой", "w": 720, "h": 450, "provinces": 220, "nations": 20, "continents": 5},
	"global": {"name": "Глобальный", "w": 950, "h": 590, "provinces": 360, "nations": 30, "continents": 7},
	"stoletiya": {"name": "Мир Столетий", "w": 760, "h": 470, "provinces": 235, "nations": 17, "continents": 3},
}
const SIZE_ORDER := ["small", "medium", "large", "global"]

const TERRAIN := {
	"plains": {"name": "Равнина", "dev": 3, "color": Color(0.80, 0.74, 0.52)},
	"forest": {"name": "Лес", "dev": 2, "color": Color(0.55, 0.64, 0.42)},
	"hills": {"name": "Холмы", "dev": 2, "color": Color(0.66, 0.58, 0.42)},
	"mountains": {"name": "Горы", "dev": 1, "color": Color(0.55, 0.52, 0.48)},
	"desert": {"name": "Пустыня", "dev": 1, "color": Color(0.90, 0.80, 0.55)},
	"steppe": {"name": "Степь", "dev": 2, "color": Color(0.80, 0.77, 0.50)},
	"tundra": {"name": "Тундра", "dev": 1, "color": Color(0.74, 0.76, 0.70)},
	"taiga": {"name": "Тайга", "dev": 2, "color": Color(0.42, 0.55, 0.43)},
	"jungle": {"name": "Джунгли", "dev": 2, "color": Color(0.36, 0.56, 0.32)},
	"swamp": {"name": "Болото", "dev": 1, "color": Color(0.42, 0.48, 0.34)},
}

const GOVS := {
	"monarchy": {"name": "Монархия", "title": "Королевство", "note": "Порядок растёт быстрее"},
	"republic": {"name": "Республика", "title": "Республика", "note": "Доход больше на 15%"},
	"tribes": {"name": "Союз племён", "title": "Союз племён", "note": "Воины дешевле, людей больше"},
	"theocracy": {"name": "Теократия", "title": "Священная земля", "note": "Порядок растёт, единоверцы дружнее"},
}

const SYL_START := ["Ал", "Бер", "Вал", "Гор", "Дан", "Ел", "Жар", "Зор", "Ил", "Кар", "Лор", "Мир",
	"Нор", "Ор", "Пел", "Рав", "Сол", "Тар", "Ул", "Фер", "Хал", "Шал", "Эр", "Яр", "Вес", "Дор",
	"Кел", "Мар", "Сев", "Тир", "Бра", "Гле", "Дра", "Кра", "Ста", "Тре", "Вла", "Ас", "Об", "Ин"]
const SYL_MID := ["а", "о", "е", "и", "ан", "ен", "ор", "ар", "ил", "ер", "ав", "ин", "ол", "", "", ""]
const SYL_END := ["ия", "ов", "ин", "ар", "ад", "ен", "ель", "ор", "ск", "град", "мир", "вин", "ния",
	"ра", "та", "ло", "ан", "он", "ея", "ис", "ум", "ет"]
const VOWELS := "аоеиуыэюяё"

var rng := RandomNumberGenerator.new()
var used_names := {}
var preset := {}


func make_name() -> String:
	for _t in 50:
		var s: String = SYL_START[rng.randi() % SYL_START.size()]
		var m: String = SYL_MID[rng.randi() % SYL_MID.size()]
		var e: String = SYL_END[rng.randi() % SYL_END.size()]
		if m != "" and VOWELS.find(m[0]) >= 0 and VOWELS.find(s[s.length() - 1]) >= 0:
			m = m.substr(1)
		var name := s + m + e
		if name.length() >= 4 and name.length() <= 10 and not used_names.has(name):
			used_names[name] = true
			return name
	return "Земля%d" % used_names.size()


## Главная функция: возвращает словарь мира
func generate(seed_value: int, size_key: String) -> Dictionary:
	var size: Dictionary = SIZES.get(size_key, SIZES["medium"])
	if size_key == WorldPreset.KEY:
		seed_value = WorldPreset.SEED
	rng.seed = seed_value
	var W: int = size["w"]
	var H: int = size["h"]
	var N := W * H

	var L: Dictionary = WorldPresetGen.land(self, W, H) if size_key == WorldPreset.KEY else _random_land(seed_value, size, W, H)
	var land: PackedByteArray = L.land
	var land_count: int = L.count
	var islands: Array = L.islands
	var elev: PackedFloat32Array = L.elev
	var thr: float = L.thr

	# Центры провинций и раздача клеток ближайшему центру
	var step := sqrt(float(land_count) / size["provinces"]) * 0.97
	var seeds: Array[Vector2i] = []
	var gw := int(ceil(W / step))
	var gh := int(ceil(H / step))
	for gy in gh:
		for gx in gw:
			var x := int((gx + 0.5 + (rng.randf() - 0.5) * 0.85) * step)
			var y := int((gy + 0.5 + (rng.randf() - 0.5) * 0.85) * step)
			if x >= 0 and y >= 0 and x < W and y < H and land[y * W + x] == 1:
				seeds.append(Vector2i(x, y))
	for isl in islands:
		if land[isl.y * W + isl.x] == 1:
			var near := false
			for p in seeds:
				if Vector2(p - isl).length() < step * 0.6:
					near = true
					break
			if not near:
				seeds.append(isl)

	var bw := gw + 1
	var buckets: Array = []
	buckets.resize(bw * (gh + 1))
	for si in seeds.size():
		var b := int(seeds[si].y / step) * bw + int(seeds[si].x / step)
		if buckets[b] == null:
			buckets[b] = []
		buckets[b].append(si)
	var max_d := (step * 2.4) * (step * 2.4)
	var prov_of := PackedInt32Array()
	prov_of.resize(N)
	prov_of.fill(-1)
	for y in H:
		var by := int(y / step)
		for x in W:
			var idx := y * W + x
			if land[idx] == 0:
				continue
			var bx := int(x / step)
			var best := -1
			var best_d := INF
			for oy in range(-2, 3):
				var yy := by + oy
				if yy < 0 or yy > gh:
					continue
				for ox in range(-2, 3):
					var xx := bx + ox
					if xx < 0 or xx >= bw:
						continue
					var list = buckets[yy * bw + xx]
					if list == null:
						continue
					for si in list:
						var dx := seeds[si].x - x
						var dy := seeds[si].y - y
						var dd := float(dx * dx + dy * dy)
						if dd < best_d:
							best_d = dd
							best = si
			if best < 0 or best_d > max_d:
				land[idx] = 0
				continue
			prov_of[idx] = best

	# Размеры и соседи
	var count := seeds.size()
	var cells := PackedInt32Array()
	cells.resize(count)
	var nbs: Array = []
	for _p in count:
		nbs.append({})
	for y in H:
		for x in W:
			var idx := y * W + x
			var p := prov_of[idx]
			if p < 0:
				continue
			cells[p] += 1
			if x + 1 < W:
				var q := prov_of[idx + 1]
				if q >= 0 and q != p:
					nbs[p][q] = true
					nbs[q][p] = true
			if y + 1 < H:
				var q2 := prov_of[idx + W]
				if q2 >= 0 and q2 != p:
					nbs[p][q2] = true
					nbs[q2][p] = true

	# Слишком маленькие провинции присоединяем к соседям
	var avg: float = float(land_count) / maxi(1, count)
	var remap := PackedInt32Array()
	remap.resize(count)
	for p in count:
		remap[p] = p
	var order: Array = range(count)
	order.sort_custom(func(a, b): return cells[a] < cells[b])
	var size2 := cells.duplicate()
	var root := func(p: int) -> int:
		while p >= 0 and remap[p] != p:
			p = remap[p]
		return p
	for p in order:
		if remap[p] != p or size2[p] == 0 or size2[p] >= avg * 0.4:
			continue
		var best_n := -1
		var best_s := 1 << 30
		for q in nbs[p].keys():
			var r: int = root.call(q)
			if r != p and r >= 0 and size2[r] < best_s:
				best_s = size2[r]
				best_n = r
		if best_n >= 0:
			remap[p] = best_n
			size2[best_n] += size2[p]
			size2[p] = 0
		elif size2[p] < avg * 0.15:
			remap[p] = -1
	var new_id := PackedInt32Array()
	new_id.resize(count)
	new_id.fill(-1)
	var nxt := 0
	for p in count:
		if remap[p] == p and cells[p] > 0:
			new_id[p] = nxt
			nxt += 1
	for idx in N:
		var p := prov_of[idx]
		if p < 0:
			continue
		var r: int = root.call(p)
		if r < 0 or new_id[r] < 0:
			prov_of[idx] = -1
			land[idx] = 0
		else:
			prov_of[idx] = new_id[r]
	count = nxt

	# Провинции: центр, соседи, берег, рельеф
	var sumx := PackedFloat64Array()
	var sumy := PackedFloat64Array()
	var ncell := PackedInt32Array()
	var esum := PackedFloat64Array()
	var coastal := PackedByteArray()
	sumx.resize(count)
	sumy.resize(count)
	ncell.resize(count)
	esum.resize(count)
	coastal.resize(count)
	var adj: Array = []
	for _p in count:
		adj.append({})
	for y in H:
		for x in W:
			var idx := y * W + x
			var p := prov_of[idx]
			if p < 0:
				continue
			sumx[p] += x
			sumy[p] += y
			ncell[p] += 1
			esum[p] += elev[idx]
			for nidx in [idx - 1 if x > 0 else -1, idx + 1 if x < W - 1 else -1, idx - W if y > 0 else -1, idx + W if y < H - 1 else -1]:
				if nidx < 0:
					coastal[p] = 1
					continue
				var q := prov_of[nidx]
				if q < 0:
					coastal[p] = 1
				elif q != p:
					adj[p][q] = true

	var cells_by: Array = []
	if not preset.is_empty():
		for _p in count:
			cells_by.append(PackedInt32Array())
		for idx in N:
			if prov_of[idx] >= 0:
				cells_by[prov_of[idx]].append(idx)
	var moist := FastNoiseLite.new()
	moist.seed = seed_value + 99
	moist.frequency = 5.0 / W
	var provinces: Array = []
	for p in count:
		var c := Vector2(sumx[p] / ncell[p], sumy[p] / ncell[p])
		# Центр должен лежать на своей земле
		var ci := Vector2i(int(c.x), int(c.y))
		if prov_of[ci.y * W + ci.x] != p:
			var best_d := INF
			for idx in range(0, N, 3):
				if prov_of[idx] == p:
					var v := Vector2(idx % W, idx / W)
					var dd := v.distance_squared_to(c)
					if dd < best_d:
						best_d = dd
						ci = Vector2i(int(v.x), int(v.y))
		var e_rel := esum[p] / ncell[p] - thr
		var mo := moist.get_noise_2d(ci.x, ci.y)
		var terrain := "plains"
		if e_rel > 0.62:
			terrain = "mountains"
		elif e_rel > 0.38:
			terrain = "hills"
		elif mo > 0.08:
			terrain = "forest"
		if not preset.is_empty():
			terrain = WorldPresetGen.region_terrain(preset.biome, cells_by[p])
		var dev: int = TERRAIN[terrain]["dev"] + (1 if rng.randf() < 0.35 else 0)
		var nb: Array = adj[p].keys()
		provinces.append({
			"id": p, "x": ci.x, "y": ci.y, "cells": ncell[p], "nb": nb,
			"terrain": terrain, "name": make_name(), "dev": dev, "coastal": coastal[p] == 1,
			"owner": -1, "army": 0, "pop": 0, "fort": 0,
		})

	var world := {
		"seed": seed_value, "size": size_key, "W": W, "H": H,
		"prov_of": prov_of, "land": land, "provinces": provinces, "nations": [],
	}
	if not preset.is_empty():
		world["biome"] = preset.biome
		world["relief"] = preset.relief
		world["peaks"] = preset.peaks
		world["rivers"] = preset.rivers
		world["lake"] = preset.lake
		world["geo"] = preset.geo
	_make_subs(world)
	if size_key == WorldPreset.KEY:
		WorldPresetGen.place_nations(self, world)
	else:
		_place_nations(world, size)
	return world


## Случайная суша: материки-пятна, крупные и мелкие острова
func _random_land(seed_value: int, size: Dictionary, W: int, H: int) -> Dictionary:
	var N := W * H
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.frequency = 3.2 / W

	# Материки: пятна, разнесённые по карте
	var conts: Array = []
	var k: int = size["continents"] + rng.randi() % 2
	for _i in k:
		var best := Vector2.ZERO
		var best_d := -1.0
		for _t in 30:
			var c := Vector2(W * (0.16 + rng.randf() * 0.68), H * (0.2 + rng.randf() * 0.6))
			var dmin := INF
			for o in conts:
				dmin = min(dmin, Vector2((c.x - o.x) / W, (c.y - o.y) / H).length())
			if dmin > best_d:
				best_d = dmin
				best = c
		conts.append({"x": best.x, "y": best.y, "r": W * (0.12 + rng.randf() * 0.07),
			"sx": 0.75 + rng.randf() * 0.6, "sy": 0.75 + rng.randf() * 0.6, "isle": false})
	# Крупные острова: маленькие «материки» вдали от больших
	var big_k := 1 + (1 if int(size["continents"]) >= 4 else 0) + (1 if rng.randf() < 0.5 else 0)
	for _i in big_k:
		var best := Vector2.ZERO
		var best_d := -1.0
		for _t in 40:
			var c := Vector2(W * (0.12 + rng.randf() * 0.76), H * (0.14 + rng.randf() * 0.72))
			var dmin := INF
			for o in conts:
				var d := Vector2((c.x - o.x) / W, (c.y - o.y) / H).length()
				if not o.isle:
					d -= o.r / W * 0.6
				dmin = min(dmin, d)
			if dmin > best_d:
				best_d = dmin
				best = c
		conts.append({"x": best.x, "y": best.y, "r": W * (0.05 + rng.randf() * 0.02),
			"sx": 0.8 + rng.randf() * 0.5, "sy": 0.8 + rng.randf() * 0.5, "isle": true})

	# Высота суши
	var elev := PackedFloat32Array()
	elev.resize(N)
	var edge := W * 0.12
	var cx := PackedFloat32Array()
	var cy := PackedFloat32Array()
	var cr := PackedFloat32Array()
	var csx := PackedFloat32Array()
	var csy := PackedFloat32Array()
	for c in conts:
		cx.append(c.x)
		cy.append(c.y)
		cr.append(c.r)
		csx.append(c.sx)
		csy.append(c.sy)
	var cn := conts.size()
	for y in H:
		for x in W:
			var best := -9.0
			var second := -9.0
			for ci in cn:
				var dx := (x - cx[ci]) / csx[ci]
				var dy := (y - cy[ci]) / csy[ci]
				var v := 1.0 - sqrt(dx * dx + dy * dy) / cr[ci]
				if v > best:
					second = best
					best = v
				elif v > second:
					second = v
			var e := best + noise.get_noise_2d(x, y) * 0.95
			var gap := best - second
			if gap < 0.3:
				e -= (1.0 - gap / 0.3) * 0.45
			var d: float = min(min(x, y), min(W - 1 - x, H - 1 - y))
			if d < edge:
				var f := 1.0 - d / edge
				e -= f * f * 1.6
			elev[y * W + x] = e

	# Порог суши
	var sample: Array = []
	var i := 0
	while i < N:
		sample.append(elev[i])
		i += 37
	sample.sort()
	var thr: float = sample[int(sample.size() * 0.61)]
	var land := PackedByteArray()
	land.resize(N)
	var land_count := 0
	for j in N:
		if elev[j] > thr:
			land[j] = 1
			land_count += 1

	# Мелкие острова у берегов каждого материка
	var s0 := sqrt(float(land_count) / size["provinces"]) * 0.97
	var islands: Array = []
	var rough := FastNoiseLite.new()
	rough.seed = seed_value + 7
	rough.frequency = 10.0 / W

	var water_around := func(px: float, py: float, dist: float) -> bool:
		var m := 6.0
		if px < m + dist or py < m + dist or px > W - 1 - m - dist or py > H - 1 - m - dist:
			return false
		for ring in 4:
			var rr := dist * ring / 3.0
			var steps := 1 if ring == 0 else 10 + ring * 6
			for a in steps:
				var ang := float(a) / steps * TAU
				var qx := int(round(px + cos(ang) * rr))
				var qy := int(round(py + sin(ang) * rr))
				if land[qy * W + qx] == 1:
					return false
		return true

	var stamp := func(px: float, py: float, r: float, rgh: float) -> void:
		var sx := 0.8 + rng.randf() * 0.45
		var sy := 0.8 + rng.randf() * 0.45
		var ext := int(ceil(r * 1.6))
		for yy in range(max(0, int(py) - ext), min(H, int(py) + ext + 1)):
			for xx in range(max(0, int(px) - ext), min(W, int(px) + ext + 1)):
				var dd := Vector2((xx - px) / sx, (yy - py) / sy).length() / r
				var v := 1.0 - dd + rough.get_noise_2d(xx, yy) * rgh
				var q := yy * W + xx
				if v > 0.0 and land[q] == 0:
					land[q] = 1
					land_count += 1

	for c in conts:
		var want := 1 if c.isle else 3 + rng.randi() % 3
		var made := 0
		for _t in 250:
			if made >= want:
				break
			var r := s0 * (0.55 + rng.randf() * 0.3)
			var ang := rng.randf() * TAU
			var far: float = c.r * (0.9 + rng.randf() * 1.0)
			var px: float = c.x + cos(ang) * far * c.sx
			var py: float = c.y + sin(ang) * far * c.sy
			if water_around.call(px, py, r * 1.2 + s0 * 0.55):
				var parts := 2 + rng.randi() % 2
				var a0 := rng.randf() * TAU
				stamp.call(px, py, r * 0.8, 0.9)
				for q in range(1, parts):
					var a := a0 + q * (TAU / parts) + (rng.randf() - 0.5)
					stamp.call(px + cos(a) * r * 0.55, py + sin(a) * r * 0.55, r * (0.45 + rng.randf() * 0.25), 0.9)
				islands.append(Vector2i(int(px), int(py)))
				made += 1

	return {"land": land, "count": land_count, "islands": islands, "elev": elev, "thr": thr}


func _color_for(id: int, seed_value: int) -> Color:
	var hue := fmod(id * 137.508 + float(seed_value % 360), 360.0) / 360.0
	return Color.from_hsv(hue, 0.55 + (id % 3) * 0.08, 0.72 + (id % 2) * 0.08)


func _place_nations(world: Dictionary, size: Dictionary) -> void:
	var P: Array = world["provinces"]
	# Участки суши: на маленьких островах столиц нет
	var comp := PackedInt32Array()
	comp.resize(P.size())
	comp.fill(-1)
	var comp_size: Array = []
	for p in P:
		if comp[p.id] >= 0:
			continue
		var c := comp_size.size()
		var n := 0
		var stack: Array = [p.id]
		comp[p.id] = c
		while stack.size() > 0:
			var q: int = stack.pop_back()
			n += 1
			for r in P[q].nb:
				if comp[r] < 0:
					comp[r] = c
					stack.append(r)
		comp_size.append(n)
	var candidates: Array = []
	for p in P:
		if comp_size[comp[p.id]] >= 5:
			candidates.append(p)
	var caps: Array = []
	var n_count: int = min(size["nations"], max(3, candidates.size() / 4))
	if candidates.size() > 0:
		caps.append(candidates[rng.randi() % candidates.size()].id)
	while caps.size() < n_count and caps.size() < candidates.size():
		var best := -1
		var best_d := -1.0
		for p in candidates:
			if caps.has(p.id):
				continue
			var dmin := INF
			for c in caps:
				dmin = min(dmin, Vector2(P[c].x - p.x, P[c].y - p.y).length_squared())
			dmin *= 0.75 + rng.randf() * 0.5
			if dmin > best_d:
				best_d = dmin
				best = p.id
		caps.append(best)

	var gov_keys: Array = GOVS.keys()
	var nations: Array = world["nations"]
	for i in caps.size():
		var gov: String = gov_keys[rng.randi() % gov_keys.size()]
		var base := make_name()
		nations.append({
			"id": i, "base": base, "name": GOVS[gov]["title"] + " " + base, "gov": gov,
			"color": _color_for(i, world["seed"]), "capital": caps[i], "alive": true,
			"gold": 400.0, "stability": 60.0, "mood": 20.0,
		})
		P[caps[i]].owner = i
	# Страны растут от столиц, часть земель остаётся вольной
	var targets: Array = []
	for _n in nations:
		targets.append(3 + rng.randi() % 6)
	var grew := true
	while grew:
		grew = false
		for i in nations.size():
			var own := 0
			var frontier: Array = []
			for p in P:
				if p.owner == i:
					own += 1
					for q in p.nb:
						if P[q].owner == -1:
							frontier.append(q)
			if own < targets[i] and frontier.size() > 0:
				P[frontier[rng.randi() % frontier.size()]].owner = i
				grew = true
	finish_nations(world)


## Войско и народ в областях после раздела земель
func finish_nations(world: Dictionary) -> void:
	var P: Array = world["provinces"]
	var nations: Array = world["nations"]
	for p in P:
		if p.owner >= 0:
			p.army = 2 + p.dev
			if nations[p.owner].capital == p.id:
				p.army += 6
				p.dev = min(6, p.dev + 1)
				p.fort = 1
		else:
			p.army = 1 + p.dev
		p.pop = int((p.dev * 1800 + p.cells * 4) * (0.8 + rng.randf() * 0.4))


## Поселения: в каждой провинции город, посёлки и деревни. Клетки делятся между ними
func _make_subs(world: Dictionary) -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	var N := W * H
	var po: PackedInt32Array = world["prov_of"]
	var P: Array = world["provinces"]
	var cells_of: Array = []
	for _p in P.size():
		cells_of.append(PackedInt32Array())
	for i in N:
		if po[i] >= 0:
			cells_of[po[i]].append(i)
	var total := 0
	for p in P:
		total += p.cells
	var avg := float(total) / maxi(1, P.size())
	# Сколько шагов от каждой клетки до края её области: города и деревни ставим не у самой границы
	var bd := PackedInt32Array()
	bd.resize(N)
	bd.fill(-1)
	var front: Array = []
	for i in N:
		var pi := po[i]
		if pi < 0:
			continue
		var x := i % W
		var edge := x == 0 or x == W - 1 or i < W or i >= N - W
		if not edge:
			for j in [i - 1, i + 1, i - W, i + W]:
				if po[j] != pi:
					edge = true
					break
		if edge:
			bd[i] = 0
			front.append(i)
	var dstep := 0
	while front.size() > 0:
		dstep += 1
		var nxt: Array = []
		for i: int in front:
			var x: int = i % W
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
				if j >= 0 and j < N and bd[j] < 0 and po[j] == po[i]:
					bd[j] = dstep
					nxt.append(j)
		front = nxt
	var subs: Array = []
	var seeds_of: Array = []
	for p in P:
		var cl_all: PackedInt32Array = cells_of[p.id]
		var maxd := 0
		var sx := 0.0
		var sy := 0.0
		for c in cl_all:
			maxd = maxi(maxd, bd[c])
			sx += c % W
			sy += c / W
		var need := clampi(int(maxd * 0.4), 1, 4)
		var cl := PackedInt32Array()
		for c in cl_all:
			if bd[c] >= need:
				cl.append(c)
		if cl.is_empty():
			cl = cl_all
		# Главный город — у середины области, чуть в сторону наугад
		var cxm := sx / maxf(1.0, cl_all.size()) + rng.randf_range(-0.3, 0.3) * maxd
		var cym := sy / maxf(1.0, cl_all.size()) + rng.randf_range(-0.3, 0.3) * maxd
		var city_c: int = cl[0]
		var city_d := INF
		for c in cl:
			var dd := Vector2(c % W - cxm, c / W - cym).length_squared() - bd[c] * 0.5
			if dd < city_d:
				city_d = dd
				city_c = c
		# В области 5–7 провинций, смотря по её размеру; на малых островах меньше
		var k := 5
		if p.cells > avg * 1.35:
			k = 7
		elif p.cells > avg * 0.95:
			k = 6
		if p.cells < avg * 0.35:
			k = clampi(int(p.cells / 22), 1, 4)
		var chosen: Array = [city_c]
		var stepc := maxi(1, cl.size() / 300)
		while chosen.size() < k:
			var best := -1
			var best_d := -1.0
			var ci := 0
			while ci < cl.size():
				var c: int = cl[ci]
				var cx := c % W
				var cy := c / W
				var dmin := INF
				for q in chosen:
					var dx: int = cx - q % W
					var dy: int = cy - q / W
					dmin = minf(dmin, float(dx * dx + dy * dy))
				# Немного случайности, чтобы деревни не стояли по линейке
				dmin *= 0.8 + rng.randf() * 0.4
				if dmin > best_d:
					best_d = dmin
					best = c
				ci += stepc
			if best < 0 or best_d < 9:
				break
			chosen.append(best)
		p.subs = []
		var seed_ids: Array = []
		for j in chosen.size():
			var kind := "city" if j == 0 else ("town" if j == 1 and chosen.size() >= 3 else "village")
			var sid := subs.size()
			var c: int = chosen[j]
			subs.append({"id": sid, "region": p.id, "kind": kind, "x": c % W, "y": c / W,
				"name": make_name(), "occ": -1, "nb": []})
			p.subs.append(sid)
			seed_ids.append(sid)
		p.city = p.subs[0]
		seeds_of.append(seed_ids)
	var sub_of := PackedInt32Array()
	sub_of.resize(N)
	sub_of.fill(-1)
	for p in P:
		var ids: Array = seeds_of[p.id]
		for c in cells_of[p.id]:
			var cx: int = c % W
			var cy: int = c / W
			var best: int = ids[0]
			var best_d := INF
			for sid in ids:
				var dx: int = cx - subs[sid].x
				var dy: int = cy - subs[sid].y
				var dd := float(dx * dx + dy * dy)
				if dd < best_d:
					best_d = dd
					best = sid
			sub_of[c] = best
	# Соседи поселений по суше
	var nbs: Array = []
	for _s in subs.size():
		nbs.append({})
	for y in H:
		for x in W:
			var i := y * W + x
			var a := sub_of[i]
			if a < 0:
				continue
			if x + 1 < W:
				var b := sub_of[i + 1]
				if b >= 0 and b != a:
					nbs[a][b] = true
					nbs[b][a] = true
			if y + 1 < H:
				var b2 := sub_of[i + W]
				if b2 >= 0 and b2 != a:
					nbs[a][b2] = true
					nbs[b2][a] = true
	for sb in subs:
		sb.nb = nbs[sb.id].keys()
	world["subs"] = subs
	world["sub_of"] = sub_of
	world["cells_of"] = cells_of
	_assign_resources(P)


## Ресурс области зависит от местности: в горах руда и камень, в лесах лес и меха,
## на равнинах лошади, вино, соль и редкие шёлк с пряностями, у моря рыба
func _assign_resources(P: Array) -> void:
	for p in P:
		p.res = ""
		p.mine = 0
		if rng.randf() >= 0.68:
			continue
		var table: Array
		match p.terrain:
			"mountains":
				table = [["iron", 5], ["stone", 4], ["silver", 3], ["gold", 2], ["diamond", 1.2]]
			"hills":
				table = [["iron", 5], ["stone", 4], ["silver", 2], ["gold", 1.5], ["wine", 2], ["horses", 1.5], ["diamond", 0.5]]
			"forest":
				table = [["wood", 6], ["furs", 4], ["iron", 1.5], ["horses", 1]]
			"taiga":
				table = [["wood", 6], ["furs", 6], ["iron", 1]]
			"tundra":
				table = [["furs", 6], ["fish", 3], ["silver", 1], ["diamond", 0.5]]
			"steppe":
				table = [["horses", 8], ["salt", 2], ["wine", 1]]
			"desert":
				table = [["salt", 4], ["spices", 3], ["gold", 2], ["stone", 2], ["silk", 1.5]]
			"jungle":
				table = [["spices", 5], ["silk", 3], ["wood", 4], ["gold", 1], ["diamond", 0.8]]
			"swamp":
				table = [["fish", 5], ["furs", 4], ["wood", 3], ["salt", 1.5], ["iron", 1]]
			_:
				table = [["horses", 5], ["wine", 3], ["salt", 2.5], ["wood", 1.5], ["stone", 1], ["spices", 1], ["silk", 0.8]]
		if p.coastal:
			table = table + [["fish", 4], ["salt", 1.5]]
		var sum := 0.0
		for t in table:
			sum += t[1]
		var v := rng.randf() * sum
		for t in table:
			v -= t[1]
			if v <= 0:
				p.res = t[0]
				break
