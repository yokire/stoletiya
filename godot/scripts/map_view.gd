class_name MapView
extends Node2D
## Карта: окраска земель, бумага, границы, названия стран с флагами, войска в городах.
## Двигается мышью или пальцем, колесо и два пальца приближают.

signal province_clicked(pid: int, sub: int, right: bool)
signal army_clicked(aid: int)
signal army_dragged(aid: int, sub: int)
signal garrison_clicked(pid: int)
signal garrison_dragged(pid: int, sub: int)
signal armies_boxed(ids: Array, add: bool)

const CELL := WorldGen.CELL
const SEA_SHALLOW := Color("#5f93ab")
const SEA_DEEP := Color("#2a4c66")
const FREE_TINT := Color("#d6c496")

var world: Dictionary
var game: Game
var camera: Camera2D
var selected := -1
var hover := -1
var sel_armies: Array = []          # выбранные войска
var preview: Array = []             # путь под курсором (номера поселений)
var preview_bad := false
var preview_from := -1
var _img: Image
var _sub_l: Array = []
var _gtok: Array = []               # войска в городах: {kind, id, pos(world), r(экран)}
var _atok: Array = []               # войска в поле
var _static_rect := Rect2()
var _sub_r: Array = []
var _prov_r: Array = []
var _coast_r: Array = []
var _nation_r: Array = []
var _static_zoom := 0.0
var _borders_dirty := false
var _borders_at := 0.0
var _drag_tok: Dictionary = {}
var _drag_now := Vector2.ZERO
var sel_sub := -1
var _sub_sel_l: Array = []
var _box_from := Vector2.ZERO
var _box_to := Vector2.ZERO
var _boxing := false

var _tex: ImageTexture
var _paper: Sprite2D
var _coast := PackedVector2Array()
var _nation_b := PackedVector2Array()
var _prov_b := PackedVector2Array()
var _sel_b := PackedVector2Array()
# Гладкие линии (цепочки отрезков после сглаживания)
var _coast_l: Array = []
var _nation_l: Array = []
var _prov_l: Array = []
var _sel_l: Array = []
var _labels: Array = []
var _font: Font

# Ввод
var _dragging := false
var _pan_btn := false
## Рамка выбора левой кнопкой (во время игры); при выборе страны левая кнопка двигает карту
var mode_select := false
var _press_pos := Vector2.ZERO
var _moved := false
var _touches := {}
var _pinch_d := 0.0


func setup(w: Dictionary, g: Game, cam: Camera2D) -> void:
	world = w
	game = g
	camera = cam
	# Шрифт с полем расстояний: надписи на карте чёткие при любом приближении
	_font = ThemeDB.fallback_font.duplicate()
	if _font is FontFile:
		_font.multichannel_signed_distance_field = true
	_build_texture()
	_build_fog()
	_build_sub_borders()
	_build_borders()
	_build_labels()
	_build_paper()
	fit_view()
	queue_redraw()


func map_size() -> Vector2:
	return Vector2(world["W"] * CELL, world["H"] * CELL)


# ---------- Окраска ----------

func _build_texture() -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	var N := W * H
	var po: PackedInt32Array = world["prov_of"]
	var P: Array = world["provinces"]
	var nations: Array = world["nations"]
	# Глубина моря: шаги от берега
	var dist := PackedInt32Array()
	dist.resize(N)
	dist.fill(99)
	var front: Array = []
	for i in N:
		if po[i] >= 0:
			dist[i] = 0
			front.append(i)
	for d in range(1, 16):
		var nxt: Array = []
		for i in front:
			var x: int = i % W
			for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
				if j >= 0 and j < N and dist[j] == 99:
					dist[j] = d
					nxt.append(j)
		front = nxt
	var tint := FastNoiseLite.new()
	tint.seed = int(world["seed"]) + 3
	tint.frequency = 0.05
	var has_biome := world.has("biome")
	var biome: PackedByteArray = world.get("biome", PackedByteArray())
	var relief: PackedFloat32Array = world.get("relief", PackedFloat32Array())
	_base = PackedColorArray()
	_base.resize(N)
	var data := PackedByteArray()
	data.resize(N * 3)
	for i in N:
		var p := po[i]
		var c: Color
		if p < 0:
			c = SEA_SHALLOW.lerp(SEA_DEEP, clampf(dist[i] / 14.0, 0.0, 1.0))
			# Линии воды вдоль берегов, как на старых картах
			if has_biome and (dist[i] == 2 or dist[i] == 5):
				c = c.lightened(0.07 if dist[i] == 2 else 0.04)
		elif has_biome:
			c = WorldGen.TERRAIN[WorldPresetGen.ORDER[biome[i]]]["color"]
			c = c.darkened(tint.get_noise_2d(i % W, i / W) * 0.07)
			# Тень рельефа: свет с северо-запада, снег на вершинах
			var x0: int = i % W
			var h0: float = relief[i]
			var hn: float = relief[i - W - 1] if x0 > 0 and i >= W + 1 else h0
			var slope := (h0 - hn) * 9.0
			c = c.lightened(clampf(slope, 0.0, 0.35)) if slope > 0 else c.darkened(clampf(-slope, 0.0, 0.4))
			if h0 > 0.78:
				c = c.lerp(Color("#f4f1ea"), clampf((h0 - 0.78) * 4.0, 0.0, 0.8))
		else:
			var pr: Dictionary = P[p]
			c = WorldGen.TERRAIN[pr.terrain]["color"]
			c = c.darkened(tint.get_noise_2d(i % W, i / W) * 0.08)
		_base[i] = c
		if p >= 0:
			c = _cell_color(i, p)
		data[i * 3] = int(clampf(c.r, 0, 1) * 255)
		data[i * 3 + 1] = int(clampf(c.g, 0, 1) * 255)
		data[i * 3 + 2] = int(clampf(c.b, 0, 1) * 255)
	_img = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, data)
	_tex = ImageTexture.create_from_image(_img)


var _base := PackedColorArray()


func _cell_color(i: int, p: int) -> Color:
	var c: Color = _base[i]
	var o := _owner_of(p)
	var relief_map := world.has("biome")
	if o >= 0:
		c = c.lerp(world["nations"][o]["color"], 0.46 if relief_map else 0.62)
	elif o == -1:
		c = c.lerp(FREE_TINT, 0.18 if relief_map else 0.35)
	var so: PackedInt32Array = world["sub_of"]
	var sb: int = so[i]
	if sb >= 0 and _vis(p):
		var occ: int = world["subs"][sb].occ
		var W: int = world["W"]
		if occ >= 0 and ((i % W + i / W) % 6) < 3:
			c = c.lerp(world["nations"][occ]["color"], 0.75)
	return c


func _owner_of(pid: int) -> int:
	return game.sim.shown_owner(pid) if game and world.has("vis") else world["provinces"][pid].owner


func _vis(pid: int) -> bool:
	return not game or not world.has("vis") or game.sim.region_visible(pid)


func _explored(pid: int) -> bool:
	return not game or not world.has("vis") or game.sim.region_explored(pid)


# ---------- Туман войны: серый, как в Crusader Kings; контуры видны ----------
var _fog_img: Image
var _fog_tex: ImageTexture


func _fog_color(pid: int) -> Color:
	if _vis(pid):
		return Color(0, 0, 0, 0)
	if _explored(pid):
		return Color(0.33, 0.33, 0.33, 0.58)
	return Color(0.27, 0.27, 0.27, 0.72)


func _build_fog() -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	_fog_img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	_fog_img.fill(Color(0, 0, 0, 0))
	for p in world["provinces"]:
		var c := _fog_color(p.id)
		for i in world["cells_of"][p.id]:
			_fog_img.set_pixel(i % W, i / W, c)
	_fog_tex = ImageTexture.create_from_image(_fog_img)


## Изменилась видимость областей: перекрасить их и туман
func update_fog(regions: Array) -> void:
	var W: int = world["W"]
	for pid in regions:
		var c := _fog_color(pid)
		for i in world["cells_of"][pid]:
			_fog_img.set_pixel(i % W, i / W, c)
			_img.set_pixel(i % W, i / W, _cell_color(i, pid))
	_fog_tex.update(_fog_img)
	_tex.update(_img)
	_borders_dirty = true
	_redraw()


## Перекрасить провинцию после захвата или занятия деревень
func update_province(pid: int, owner_changed := false) -> void:
	for i in world["cells_of"][pid]:
		_img.set_pixel(i % int(world["W"]), i / int(world["W"]), _cell_color(i, pid))
	_tex.update(_img)
	if owner_changed:
		_borders_dirty = true
		_light_dirty = true
	if selected == pid:
		_sel_b = _province_outline(pid)
		_sel_l = _smooth_chains(_sel_b)
	_redraw()


func _process(_delta: float) -> void:
	# Карту можно двигать клавишами WASD и стрелками
	var fo := get_viewport().gui_get_focus_owner()
	if camera and not (fo is LineEdit or fo is TextEdit):
		var dir := Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			dir.x += 1
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			dir.y -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			dir.y += 1
		if dir != Vector2.ZERO:
			camera.position += dir.normalized() * 700.0 * _delta / camera.zoom.x
			_clamp()
	if _borders_dirty and Time.get_ticks_msec() / 1000.0 - _borders_at > 1.0:
		_borders_dirty = false
		_borders_at = Time.get_ticks_msec() / 1000.0
		var _tb := Time.get_ticks_usec()
		_build_borders()
		_build_labels()
		if light_mode != "" and _light_dirty:
			_light_dirty = false
			_build_light()
		_bench_add("borders_us", Time.get_ticks_usec() - _tb)
	if game and not game.paused:
		_redraw_dyn()
	# Камера ушла за запас неподвижного слоя — перерисовать его
	if camera and _static_zoom > 0:
		var v := _view_rect()
		if not _static_rect.encloses(v) or absf(_static_zoom - camera.zoom.x) > 0.0001:
			var top := get_node_or_null("Top")
			if top:
				top.queue_redraw()
				_static_zoom = camera.zoom.x


## Границы поселений внутри провинций: видны при сильном приближении
func _build_sub_borders() -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	var so: PackedInt32Array = world["sub_of"]
	var po: PackedInt32Array = world["prov_of"]
	var segs := PackedVector2Array()
	for y in H:
		for x in W:
			var i := y * W + x
			var a := so[i]
			if a < 0:
				continue
			if x + 1 < W and so[i + 1] >= 0 and so[i + 1] != a and po[i + 1] == po[i]:
				segs.append(Vector2(x + 1, y) * CELL)
				segs.append(Vector2(x + 1, y + 1) * CELL)
			if y + 1 < H and so[i + W] >= 0 and so[i + W] != a and po[i + W] == po[i]:
				segs.append(Vector2(x, y + 1) * CELL)
				segs.append(Vector2(x + 1, y + 1) * CELL)
	_sub_l = _smooth_chains(segs)
	_sub_r = _rects(_sub_l)


## Бумага: пятна и волокна старого пергамента, умножаются на краски
func _build_paper() -> void:
	if _paper:
		_paper.queue_free()
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 0.02
	nz.fractal_octaves = 4
	var grain := FastNoiseLite.new()
	grain.seed = 5
	grain.noise_type = FastNoiseLite.TYPE_VALUE
	grain.frequency = 0.9
	for y in S:
		for x in S:
			# Бесшовный узор: смешиваем четыре сдвинутые копии
			var fx := float(x) / S
			var fy := float(y) / S
			var v := nz.get_noise_2d(x, y) * (1 - fx) * (1 - fy) + nz.get_noise_2d(x - S, y) * fx * (1 - fy) \
				+ nz.get_noise_2d(x, y - S) * (1 - fx) * fy + nz.get_noise_2d(x - S, y - S) * fx * fy
			var g := grain.get_noise_2d(x, y) * 0.03
			var base := Color("#efdfb6")
			img.set_pixel(x, y, base.darkened(v * 0.18 + 0.02 + g))
	var tex := ImageTexture.create_from_image(img)
	_paper = Sprite2D.new()
	_paper.texture = tex
	_paper.centered = false
	_paper.region_enabled = true
	_paper.region_rect = Rect2(Vector2.ZERO, map_size())
	_paper.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_paper.material = mat
	_paper.z_index = 1
	add_child(_paper)
	# Границы и надписи поверх бумаги
	var top := Node2D.new()
	top.name = "Top"
	top.z_index = 2
	top.draw.connect(_draw_top.bind(top))
	add_child(top)
	var dyn := Node2D.new()
	dyn.name = "Dyn"
	dyn.z_index = 3
	dyn.draw.connect(_draw_dyn.bind(dyn))
	add_child(dyn)


# ---------- Границы ----------

## Линии между каждой парой соседних областей считаются один раз при загрузке.
## Когда меняется хозяин земли, линии только переносятся между «границами стран» и «границами областей».
var _pairs: Dictionary = {}          # ключ пары → {a, b, l: цепочки, r: рамки}


func _build_pairs() -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	var po: PackedInt32Array = world["prov_of"]
	var segs := {}
	for y in H:
		for x in W:
			var i := y * W + x
			var a := po[i]
			if x + 1 < W:
				var b := po[i + 1]
				if a != b:
					_pair_seg(segs, a, b, Vector2(x + 1, y) * CELL, Vector2(x + 1, y + 1) * CELL)
			if y + 1 < H:
				var b2 := po[i + W]
				if a != b2:
					_pair_seg(segs, a, b2, Vector2(x, y + 1) * CELL, Vector2(x + 1, y + 1) * CELL)
	_pairs.clear()
	for key in segs:
		var e: Dictionary = segs[key]
		var l := _smooth_chains(e.s)
		_pairs[key] = {"a": e.a, "b": e.b, "l": l, "r": _rects(l)}


func _pair_seg(segs: Dictionary, a: int, b: int, v1: Vector2, v2: Vector2) -> void:
	var lo := mini(a, b)
	var hi := maxi(a, b)
	var key := (lo + 1) * 8192 + hi + 1
	if not segs.has(key):
		segs[key] = {"a": lo, "b": hi, "s": PackedVector2Array()}
	var arr: PackedVector2Array = segs[key].s
	arr.append(v1)
	arr.append(v2)
	segs[key].s = arr


func _build_borders() -> void:
	if _pairs.is_empty():
		_build_pairs()
	_coast_l = []
	_nation_l = []
	_prov_l = []
	_coast_r = []
	_nation_r = []
	_prov_r = []
	for key in _pairs:
		var e: Dictionary = _pairs[key]
		if e.a < 0:
			_coast_l.append_array(e.l)
			_coast_r.append_array(e.r)
		elif _owner_of(e.a) != _owner_of(e.b):
			_nation_l.append_array(e.l)
			_nation_r.append_array(e.r)
		else:
			_prov_l.append_array(e.l)
			_prov_r.append_array(e.r)


## Отрезки клеток → цепочки → сглаживание Чайкина: границы без «лесенки»
func _smooth_chains(segs: PackedVector2Array) -> Array:
	var at := {}
	var n := segs.size() / 2
	for s in n:
		for e in 2:
			var v := segs[s * 2 + e]
			var key := int(v.x) * 65536 + int(v.y)
			if not at.has(key):
				at[key] = []
			at[key].append(s)
	var used := PackedByteArray()
	used.resize(n)
	var out: Array = []
	for s0 in n:
		if used[s0] == 1:
			continue
		used[s0] = 1
		var line: Array = [segs[s0 * 2], segs[s0 * 2 + 1]]
		for dir in 2:
			while true:
				var tip: Vector2 = line[line.size() - 1] if dir == 0 else line[0]
				var key := int(tip.x) * 65536 + int(tip.y)
				var nxt := -1
				for c in at[key]:
					if used[c] == 0:
						nxt = c
						break
				if nxt < 0:
					break
				used[nxt] = 1
				var a := segs[nxt * 2]
				var b := segs[nxt * 2 + 1]
				var far := b if a.is_equal_approx(tip) else a
				if dir == 0:
					line.append(far)
				else:
					line.push_front(far)
		var pts := _simplify(PackedVector2Array(line), CELL * 0.75)
		for _it in 3:
			pts = _chaikin(pts)
		out.append(pts)
	return out


## Упрощение Рамера — Дугласа — Пекера: убирает ступеньки клеток
func _simplify(pts: PackedVector2Array, eps: float) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var keep := PackedByteArray()
	keep.resize(pts.size())
	keep[0] = 1
	keep[pts.size() - 1] = 1
	var stack: Array = [Vector2i(0, pts.size() - 1)]
	while stack.size() > 0:
		var seg: Vector2i = stack.pop_back()
		var a := pts[seg.x]
		var b := pts[seg.y]
		var best := -1
		var best_d := eps
		for i in range(seg.x + 1, seg.y):
			var d: float
			if a.is_equal_approx(b):
				d = pts[i].distance_to(a)
			else:
				d = absf((b - a).cross(pts[i] - a)) / a.distance_to(b)
			if d > best_d:
				best_d = d
				best = i
		if best >= 0:
			keep[best] = 1
			stack.append(Vector2i(seg.x, best))
			stack.append(Vector2i(best, seg.y))
	var out := PackedVector2Array()
	for i in pts.size():
		if keep[i] == 1:
			out.append(pts[i])
	return out


func _chaikin(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var closed := pts[0].is_equal_approx(pts[pts.size() - 1])
	var r := PackedVector2Array()
	if not closed:
		r.append(pts[0])
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		r.append(a.lerp(b, 0.25))
		r.append(a.lerp(b, 0.75))
	if closed:
		r.append(r[0])
	else:
		r.append(pts[pts.size() - 1])
	return r


func _edge(a: int, b: int, p1: Vector2, p2: Vector2, P: Array) -> void:
	if a == b:
		return
	var v1 := p1 * CELL
	var v2 := p2 * CELL
	if a < 0 or b < 0:
		_coast.append(v1)
		_coast.append(v2)
	elif _owner_of(a) != _owner_of(b):
		_nation_b.append(v1)
		_nation_b.append(v2)
	else:
		_prov_b.append(v1)
		_prov_b.append(v2)


func _province_outline(pid: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pid < 0:
		return out
	var W: int = world["W"]
	var H: int = world["H"]
	var po: PackedInt32Array = world["prov_of"]
	var p: Dictionary = world["provinces"][pid]
	var r := int(sqrt(p.cells) * 3) + 10
	for y in range(maxi(0, p.y - r), mini(H, p.y + r)):
		for x in range(maxi(0, p.x - r), mini(W, p.x + r)):
			if po[y * W + x] != pid:
				continue
			if x == 0 or po[y * W + x - 1] != pid:
				out.append_array([Vector2(x, y) * CELL, Vector2(x, y + 1) * CELL])
			if x == W - 1 or po[y * W + x + 1] != pid:
				out.append_array([Vector2(x + 1, y) * CELL, Vector2(x + 1, y + 1) * CELL])
			if y == 0 or po[(y - 1) * W + x] != pid:
				out.append_array([Vector2(x, y) * CELL, Vector2(x + 1, y) * CELL])
			if y == H - 1 or po[(y + 1) * W + x] != pid:
				out.append_array([Vector2(x, y + 1) * CELL, Vector2(x + 1, y + 1) * CELL])
	return out


func select(pid: int) -> void:
	selected = pid
	_sel_b = _province_outline(pid)
	_sel_l = _smooth_chains(_sel_b)
	_redraw()


# ---------- Надписи ----------

func _build_labels() -> void:
	_labels.clear()
	var sums := {}
	for p in world["provinces"]:
		var o := _owner_of(p.id)
		if o < 0:
			continue
		if not sums.has(o):
			sums[o] = [0.0, 0.0, 0]
		sums[o][0] += p.x * p.cells
		sums[o][1] += p.y * p.cells
		sums[o][2] += p.cells
	for id in sums.keys():
		var s: Array = sums[id]
		var c := Vector2(s[0] / s[2], s[1] / s[2]) * CELL + Vector2(CELL, CELL) * 0.5
		_labels.append({"id": id, "pos": c, "size": clampf(sqrt(float(s[2])) * 0.55, 9.0, 34.0)})


# ---------- Рисование ----------

func _redraw() -> void:
	queue_redraw()
	var top := get_node_or_null("Top")
	if top:
		top.queue_redraw()
	_redraw_dyn()


## Перерисовать только войска и пути
func _redraw_dyn() -> void:
	var dyn := get_node_or_null("Dyn")
	if dyn:
		dyn.queue_redraw()


func _draw() -> void:
	if not _tex:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, map_size()), false)
	if _fog_tex:
		draw_texture_rect(_fog_tex, Rect2(Vector2.ZERO, map_size()), false)
	if _light_tex and light_mode != "":
		draw_texture_rect(_light_tex, Rect2(Vector2.ZERO, map_size()), false)


func _zoom() -> float:
	return camera.zoom.x if camera else 1.0


var bench := {}


func _bench_add(k: String, us: int) -> void:
	var b: Array = bench.get(k, [0, 0])
	bench[k] = [b[0] + 1, b[1] + us]


func _draw_top(ci: CanvasItem) -> void:
	var _t0 := Time.get_ticks_usec()
	_draw_top_real(ci)
	_bench_add("top_us", Time.get_ticks_usec() - _t0)


func _draw_top_real(ci: CanvasItem) -> void:
	if not _tex:
		return
	var z := _zoom()
	var k := 1.0 / z
	# Неподвижный слой рисуется с запасом вокруг экрана и не перерисовывается при каждом сдвиге
	var view := _view_rect().grow(_view_rect().size.x * 0.6)
	_static_rect = view
	_static_zoom = z

	# Рамка листа со шкалой
	var ms := map_size()
	var b := 10.0
	ci.draw_rect(Rect2(-b, -b, ms.x + 2 * b, ms.y + 2 * b), Color("#3b2a17"), false, 1.4 * k)
	ci.draw_rect(Rect2(Vector2.ZERO, ms), Color("#3b2a17"), false, 1.2 * k)
	var seg := ms.x / 48.0
	var i := 0
	while i * seg < ms.x:
		ci.draw_rect(Rect2(i * seg, -b, seg, b * 0.45), Color("#3b2a17"))
		ci.draw_rect(Rect2(i * seg, ms.y + b * 0.55, seg, b * 0.45), Color("#3b2a17"))
		i += 2
	# Сетка широт и долгот
	var cols := 12
	var rows := int(round(cols * ms.y / ms.x))
	for c in range(1, cols):
		ci.draw_dashed_line(Vector2(ms.x * c / cols, 0), Vector2(ms.x * c / cols, ms.y), Color(0.31, 0.2, 0.08, 0.25), 0.9 * k, 6 * k)
	for r in range(1, rows):
		ci.draw_dashed_line(Vector2(0, ms.y * r / rows), Vector2(ms.x, ms.y * r / rows), Color(0.31, 0.2, 0.08, 0.25), 0.9 * k, 6 * k)
	# Границы: провинции тонко, берега темнее, страны со светлой каймой
	# Провинции внутри области: тонкая линия всегда
	var pa := clampf((z - 0.6) / 1.2, 0.25, 0.6)
	for li in _sub_l.size():
		if not view.intersects(_sub_r[li]):
			continue
		var l: PackedVector2Array = _sub_l[li]
		ci.draw_polyline(l, Color(0.2, 0.15, 0.1, pa), -1.0, false)
	# Области: светлая кайма и тёмная линия
	for li in _prov_l.size():
		if not view.intersects(_prov_r[li]):
			continue
		var l: PackedVector2Array = _prov_l[li]
		ci.draw_polyline(l, Color(1, 0.97, 0.88, 0.3), 2.6 * k, false)
		ci.draw_polyline(l, Color(0.16, 0.11, 0.07, 0.75), 1.25 * k, true)
	for li in _coast_l.size():
		if not view.intersects(_coast_r[li]):
			continue
		var l: PackedVector2Array = _coast_l[li]
		ci.draw_polyline(l, Color(0.24, 0.17, 0.1, 0.85), 1.4 * k, true)
	for li in _nation_l.size():
		if not view.intersects(_nation_r[li]):
			continue
		var l: PackedVector2Array = _nation_l[li]
		ci.draw_polyline(l, Color(1, 0.97, 0.89, 0.5), 3.8 * k, true)
		ci.draw_polyline(l, Color(0.16, 0.12, 0.1, 0.95), 1.8 * k, true)
	for l in _sub_sel_l:
		ci.draw_polyline(l, Color(1, 1, 1, 0.9), 1.8 * k, true)
	for l in _sel_l:
		ci.draw_polyline(l, Color(0, 0, 0, 0.5), 4.5 * k, true)
		ci.draw_polyline(l, Color("#ffd84a"), 2.4 * k, true)
	_draw_peaks(ci, view, z)
	if light_mode != "":
		_draw_light(ci, view, z, k)
	_gtok.clear()
	var P: Array = world["provinces"]
	var S: Array = world["subs"]
	# Ресурсы областей: значок в кружке
	if z >= 1.15:
		for p in P:
			if p.get("res", "") == "" or not _explored(p.id):
				continue
			var cs0: Dictionary = S[p.city]
			var rp := Vector2(p.x + 0.5, p.y + 0.5) * CELL
			if not view.has_point(rp):
				continue
			ci.draw_set_transform(rp + Vector2(16, -16) * k, 0, Vector2(k, k))
			var R: Dictionary = Sim.RESOURCES[p.res]
			var bg := Color(1, 0.96, 0.84, 0.95) if R.kind == "luxury" else (Color(0.88, 0.95, 1, 0.95) if R.kind == "food" else Color(0.93, 0.94, 0.96, 0.95))
			ci.draw_circle(Vector2.ZERO, 9, bg)
			ci.draw_arc(Vector2.ZERO, 9, 0, TAU, 24, Color("#d9a520") if p.get("mine", 0) > 0 else Color(0.16, 0.12, 0.08, 0.6), 2.0 if p.get("mine", 0) > 0 else 1.0, true)
			var it := Icons.tex(p.res, 32, 2.4)
			if it:
				var tint := Color("#7a4f0e") if R.kind == "luxury" else (Color("#1d5a7a") if R.kind == "food" else Color("#2e2a26"))
				ci.draw_texture_rect(it, Rect2(Vector2(-6.5, -6.5), Vector2(13, 13)), false, tint)
			var _unused = cs0
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Названия областей и провинций
	if z >= 1.5:
		for p in P:
			var rp2 := Vector2(p.x + 0.5, p.y + 0.5) * CELL
			if not view.has_point(rp2) or z >= 4.2 or not _explored(p.id):
				continue
			_label(ci, rp2 + Vector2(0, -22) * k, p.name.to_upper(), 11, k, Color(0.2, 0.14, 0.08, 0.85), true)
	if z >= 3.0:
		for sb0 in S:
			var sp0 := Vector2(sb0.x + 0.5, sb0.y + 0.5) * CELL
			if not view.has_point(sp0) or not _explored(sb0.region):
				continue
			_label(ci, sp0 + Vector2(0, 13) * k, sb0.name, 10, k, Color(0.15, 0.1, 0.06, 0.9), false)
	# Поселения: дома у стран, юрты и типи у вольных племён
	if z >= 2.4:
		for sb in S:
			var pos := Vector2(sb.x + 0.5, sb.y + 0.5) * CELL
			if not view.has_point(pos):
				continue
			var spied: bool = sb.kind == "city" and game.sim.spied_city(sb.region)
			if not _explored(sb.region) and not spied:
				continue
			ci.draw_set_transform(pos, 0, Vector2(k, k) * clampf(z / 2.2, 1.2, 2.2))
			if spied and not _vis(sb.region):
				ci.draw_arc(Vector2.ZERO, 15, 0, TAU, 32, Color(1, 0.85, 0.3, 0.9), 1.6, true)
			_draw_settlement(ci, sb, P[sb.region])
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Войска в городах: значок у города, при приближении
	if z >= 1.3:
		var fs := 12
		for p in P:
			if p.army <= 0:
				continue
			var cs: Dictionary = S[p.city]
			var pos := Vector2(cs.x + 0.5, cs.y + 0.5) * CELL + Vector2(0, 12 * k)
			if not view.has_point(pos):
				continue
			if not _vis(p.id) and not game.sim.spied_city(p.id):
				continue
			var is_cap: bool = p.owner >= 0 and world["nations"][p.owner]["capital"] == p.id
			var txt := ("★ " if is_cap else "") + "%dк" % p.army
			var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var oc: Color = world["nations"][p.owner]["color"] if p.owner >= 0 else Color("#8b7d5a")
			ci.draw_set_transform(pos, 0, Vector2(k, k))
			var rect := Rect2(Vector2(-tw / 2 - 6, -9), Vector2(tw + 12, 18))
			ci.draw_rect(rect, Color(1, 0.98, 0.93, 0.95))
			ci.draw_rect(rect, oc.darkened(0.2), false, 1.6)
			ci.draw_string(_font, Vector2(-tw / 2, 4.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.12, 0.09, 0.06))
			_gtok.append({"kind": "garrison", "id": p.id, "pos": pos, "r": maxf(14.0, tw / 2 + 6)})
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	_draw_geo(ci, view, z, k)
	# Названия стран с флагами
	for l in _labels:
		var n: Dictionary = world["nations"][l.id]
		var size: float = l.size
		var screen_size := size * z
		if screen_size < 8 or z >= 1.6:
			continue
		var fsz := int(size)
		var text: String = " ".join(n.base.to_upper().split(""))
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var pos: Vector2 = l.pos - Vector2(tw / 2, -fsz * 0.35)
		ci.draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, maxi(2, int(fsz / 6.0)), Color(1, 0.98, 0.92, 0.55))
		ci.draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.16, 0.12, 0.08, 0.8))
		var fh := size * 0.7
		Flags.draw(ci, world, l.id, Rect2(pos + Vector2(-fh * 1.5 - fh * 0.4, -fsz * 0.7 - fh * 0.05), Vector2(fh * 1.5, fh)))


## Подвижный слой: войска в поле, пути, рамка выбора. Перерисовывается каждый кадр, пока идёт время
func _draw_dyn(ci: CanvasItem) -> void:
	if not _tex:
		return
	var _t0 := Time.get_ticks_usec()
	var z := _zoom()
	var k := 1.0 / z
	var view := _view_rect()
	_atok.clear()
	# Путь выбранных войск и предпросмотр пути
	for aid in sel_armies:
		var a: Dictionary = game.sim.army_by_id(aid)
		if a.is_empty() or a.path.is_empty():
			continue
		var pts := PackedVector2Array([army_pos(a)])
		for sid in a.path:
			pts.append(_sub_pos(sid))
		ci.draw_polyline(pts, Color(0, 0, 0, 0.4), 4.5 * k, true)
		_dashed(ci, pts, Color("#fff3c4"), 2.4 * k, 9 * k)
	if preview.size() > 0 and preview_from >= 0:
		var pts2 := PackedVector2Array([_sub_pos(preview_from)])
		for sid in preview:
			pts2.append(_sub_pos(sid))
		_dashed(ci, pts2, Color(1, 0.47, 0.47, 0.95) if preview_bad else Color(0.67, 1, 0.75, 0.95), 2.6 * k, 7 * k)
		ci.draw_circle(pts2[pts2.size() - 1], 5 * k, Color(1, 0.47, 0.47) if preview_bad else Color(0.67, 1, 0.75))
	# Войска в поле: фигурки цвета страны
	for a in world.get("armies", []):
		var pos := army_pos(a)
		if not view.grow(40 * k).has_point(pos):
			continue
		if a.owner != game.player and not _vis(world["subs"][a.at].region):
			continue
		var n: Dictionary = world["nations"][a.owner]
		var picked: bool = sel_armies.has(a.id)
		var fsc := clampf(z / 2.2, 1.0, 1.7)
		ci.draw_set_transform(pos, 0, Vector2(k, k) * fsc)
		_draw_pawn(ci, n.color, picked, _troop_kind(a))
		ci.draw_set_transform(pos, 0, Vector2(k, k))
		var txt := "%dк" % a.units
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var rect := Rect2(Vector2(-tw / 2 - 5, 8), Vector2(tw + 10, 16))
		ci.draw_rect(rect, Color("#fff3c4") if picked else Color(1, 0.98, 0.93, 0.95))
		ci.draw_rect(rect, (n.color as Color).darkened(0.25), false, 1.6)
		ci.draw_string(_font, Vector2(-tw / 2, 20.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.12, 0.09, 0.06))
		_atok.append({"kind": "army", "id": a.id, "pos": pos, "r": 18.0})
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if not _drag_tok.is_empty():
		var start: Vector2 = _drag_tok.pos
		ci.draw_line(start, _drag_now, Color(1, 0.85, 0.3, 0.8), 2 * k, true)
	if _boxing:
		var r0 := Rect2(_screen_to_world(_box_from), Vector2.ZERO).expand(_screen_to_world(_box_to))
		ci.draw_rect(r0, Color(1, 0.85, 0.3, 0.12))
		ci.draw_rect(r0, Color(1, 0.85, 0.3, 0.9), false, 1.2 * k)
	_bench_add("dyn_us", Time.get_ticks_usec() - _t0)


# ---------- Камера ----------

func fit_view() -> void:
	if not camera:
		return
	var vs := get_viewport_rect().size
	var ms := map_size()
	var z := minf(vs.x / ms.x, vs.y / ms.y) * 0.95
	camera.zoom = Vector2(z, z)
	camera.position = ms / 2
	_redraw()


func zoom_at(factor: float, screen_pos: Vector2) -> void:
	var vs := get_viewport_rect().size
	var ms := map_size()
	var min_z := minf(vs.x / ms.x, vs.y / ms.y) * 0.6
	var old := camera.zoom.x
	var nz := clampf(old * factor, min_z, 10.0)
	var before := _screen_to_world(screen_pos)
	camera.zoom = Vector2(nz, nz)
	var after := _screen_to_world(screen_pos)
	camera.position += before - after
	_clamp()
	_redraw()


func _screen_to_world(sp: Vector2) -> Vector2:
	var vs := get_viewport_rect().size
	return camera.position + (sp - vs / 2) / camera.zoom.x


func _clamp() -> void:
	var ms := map_size()
	camera.position = camera.position.clamp(Vector2.ZERO, ms)


func province_at_screen(sp: Vector2) -> int:
	var wp := _screen_to_world(sp)
	var x := int(wp.x / CELL)
	var y := int(wp.y / CELL)
	var W: int = world["W"]
	var H: int = world["H"]
	if x < 0 or y < 0 or x >= W or y >= H:
		return -1
	return world["prov_of"][y * W + x]


func _unhandled_input(event: InputEvent) -> void:
	if not camera or world.is_empty():
		return
	# Два пальца: приближение
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		_pinch_d = 0.0
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var d: float = pts[0].distance_to(pts[1])
			if _pinch_d > 0:
				zoom_at(d / _pinch_d, (pts[0] + pts[1]) / 2)
			_pinch_d = d
			_moved = true
		return
	if event is InputEventMagnifyGesture:
		zoom_at(event.factor, event.position)
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_at(1.15, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_at(1 / 1.15, event.position)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				_dragging = true
				_moved = false
				_press_pos = event.position
				_drag_tok = {}
				_boxing = false
				_pan_btn = event.button_index != MOUSE_BUTTON_LEFT
				if event.button_index == MOUSE_BUTTON_LEFT:
					var t := token_at(event.position)
					var touch: bool = event.device == InputEvent.DEVICE_ID_EMULATION
					if _own_token(t) and not event.shift_pressed:
						_drag_tok = t
					elif not touch and mode_select:
						# Как на рабочем столе: левой кнопкой обвести рамкой свои войска
						_boxing = true
						_box_from = event.position
						_box_to = event.position
					else:
						_pan_btn = true
			else:
				_dragging = false
				var tok := _drag_tok
				_drag_tok = {}
				if _touches.size() >= 2:
					return
				if _boxing:
					_boxing = false
					if _moved:
						var rr := Rect2(_screen_to_world(_box_from), Vector2.ZERO).expand(_screen_to_world(_box_to))
						var ids: Array = []
						for a in world.get("armies", []):
							if a.owner == game.player and rr.has_point(army_pos(a)):
								ids.append(a.id)
						armies_boxed.emit(ids, event.shift_pressed)
						_redraw_dyn()
						return
				if not _moved and event.shift_pressed:
					var ts := token_at(event.position)
					if not ts.is_empty() and ts.kind == "army" and _own_token(ts):
						armies_boxed.emit([ts.id], true)
						return
				if not tok.is_empty() and _moved:
					var sub := sub_at_screen(event.position)
					preview = []
					if tok.kind == "army":
						army_dragged.emit(tok.id, sub)
					else:
						garrison_dragged.emit(tok.id, sub)
				elif not _moved:
					var right: bool = event.button_index == MOUSE_BUTTON_RIGHT
					var t2 := token_at(event.position)
					if not right and not t2.is_empty():
						if t2.kind == "army":
							army_clicked.emit(t2.id)
						else:
							garrison_clicked.emit(t2.id)
					elif event.button_index != MOUSE_BUTTON_MIDDLE:
						province_clicked.emit(province_at_screen(event.position), sub_at_screen(event.position), right)
				_redraw()
	elif event is InputEventMouseMotion:
		if _dragging and _touches.size() < 2:
			if event.position.distance_to(_press_pos) > 8:
				_moved = true
			if _moved and _boxing:
				_box_to = event.position
				_redraw_dyn()
			elif _moved:
				if not _drag_tok.is_empty():
					_drag_now = _screen_to_world(event.position)
					_update_preview_from_token(_drag_tok, sub_at_screen(event.position))
				elif _pan_btn:
					camera.position -= event.relative / camera.zoom.x
					_clamp()
				_redraw_dyn()
		elif sel_armies.size() > 0:
			var h := sub_at_screen(event.position)
			if h != hover:
				hover = h
				_update_preview_from_army(h)


func _update_preview_from_token(t: Dictionary, sub: int) -> void:
	if t.kind == "army":
		var a: Dictionary = game.sim.army_by_id(t.id)
		if a.is_empty():
			return
		_set_preview(a.owner, a.at, sub)
	else:
		var p: Dictionary = world["provinces"][t.id]
		_set_preview(p.owner, p.city, sub)


func _update_preview_from_army(sub: int) -> void:
	if sel_armies.is_empty():
		preview = []
		return
	var a: Dictionary = game.sim.army_by_id(sel_armies[0])
	if a.is_empty():
		preview = []
		return
	_set_preview(a.owner, a.at, sub)


func _set_preview(owner: int, from: int, sub: int) -> void:
	preview_from = from
	if sub < 0 or sub == from:
		preview = []
		return
	var path: Array = game.sim.find_path(owner, from, sub)
	preview_bad = path.is_empty()
	preview = path if not path.is_empty() else [sub]
	_redraw_dyn()


func _label(ci: CanvasItem, pos: Vector2, text: String, fs: int, k: float, col: Color, spaced: bool) -> void:
	var t := " ".join(text.split("")) if spaced else text
	var tw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_set_transform(pos, 0, Vector2(k, k))
	ci.draw_string_outline(_font, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(1, 0.97, 0.9, 0.6))
	ci.draw_string(_font, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Выделить одну провинцию внутри области
func select_sub(sid: int) -> void:
	sel_sub = sid
	_sub_sel_l = []
	if sid >= 0:
		var W: int = world["W"]
		var H: int = world["H"]
		var so: PackedInt32Array = world["sub_of"]
		var sb: Dictionary = world["subs"][sid]
		var segs := PackedVector2Array()
		var r := 40
		for y in range(maxi(0, sb.y - r), mini(H, sb.y + r)):
			for x in range(maxi(0, sb.x - r), mini(W, sb.x + r)):
				if so[y * W + x] != sid:
					continue
				if x == 0 or so[y * W + x - 1] != sid:
					segs.append_array([Vector2(x, y) * CELL, Vector2(x, y + 1) * CELL])
				if x == W - 1 or so[y * W + x + 1] != sid:
					segs.append_array([Vector2(x + 1, y) * CELL, Vector2(x + 1, y + 1) * CELL])
				if y == 0 or so[(y - 1) * W + x] != sid:
					segs.append_array([Vector2(x, y) * CELL, Vector2(x + 1, y) * CELL])
				if y == H - 1 or so[(y + 1) * W + x] != sid:
					segs.append_array([Vector2(x, y + 1) * CELL, Vector2(x + 1, y + 1) * CELL])
		_sub_sel_l = _smooth_chains(segs)
	_redraw()


func _sub_pos(sid: int) -> Vector2:
	var sb: Dictionary = world["subs"][sid]
	return Vector2(sb.x + 0.5, sb.y + 0.5) * CELL


func army_pos(a: Dictionary) -> Vector2:
	var p0 := _sub_pos(a.at)
	if a.path.is_empty():
		return p0
	var f := clampf((float(a.prog) + game.hour_fraction()) / maxf(1.0, float(a.edge)), 0.0, 1.0)
	return p0.lerp(_sub_pos(a.path[0]), f)


func _view_rect() -> Rect2:
	var vs := get_viewport_rect().size / camera.zoom.x
	return Rect2(camera.position - vs / 2, vs)


func _dashed(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float, dash: float) -> void:
	for i in pts.size() - 1:
		ci.draw_dashed_line(pts[i], pts[i + 1], col, width, dash, true)


## Объёмная фигурка войска, как в браузерной версии: шахматная пешка с оружием рода войск
## (мечник, копейщик, лучник, арбалетчик) или шахматный конь для конницы
func _troop_kind(a: Dictionary) -> String:
	var n: Dictionary = world["nations"][a.owner]
	var kinds := ["sword", "spear", "bow", "xbow", "horse"]
	if n.get("culture", "") == "steppe":
		kinds = ["horse", "horse", "bow", "horse", "spear"]
	elif n.gov == "tribes":
		kinds = ["spear", "bow", "sword", "horse", "spear"]
	return kinds[(int(a.id) * 7 + int(a.owner)) % kinds.size()]


func _shade(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1), c.a)


func _ell(c: Vector2, rx: float, ry: float, n := 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _draw_pawn(ci: CanvasItem, col: Color, picked: bool, kind := "sword") -> void:
	var line := Color(0.1, 0.08, 0.05, 0.9)
	var metal := Color("#d3d8df")
	var wood := Color("#5a3d22")
	# Тень и подставка
	ci.draw_colored_polygon(_ell(Vector2(2, 2), 10, 4), Color(0.06, 0.05, 0.03, 0.35))
	ci.draw_colored_polygon(_ell(Vector2(0, 1.6), 9, 3.6), _shade(col, 0.6))
	ci.draw_colored_polygon(_ell(Vector2(0, 0), 9, 3.6), col)
	if picked:
		ci.draw_polyline(_ell(Vector2(0, 0), 11, 4.6, 24) + PackedVector2Array([Vector2(11, 0)]), Color("#fff3c4"), 2.0, true)
	if kind == "spear":
		ci.draw_line(Vector2(5.5, -1), Vector2(5.5, -24), wood, 1.3)
		var tip := PackedVector2Array([Vector2(4.2, -23), Vector2(5.5, -28), Vector2(6.8, -23)])
		ci.draw_colored_polygon(tip, metal)
		ci.draw_polyline(tip + PackedVector2Array([tip[0]]), line, 0.6, true)
	# Основание фигуры: слева светлее, справа темнее — объём
	var light := _shade(col, 1.45)
	var mid := _shade(col, 1.05)
	var dark := _shade(col, 0.62)
	var base := PackedVector2Array([Vector2(-7, -0.5), Vector2(-6, -3.2), Vector2(6, -3.2), Vector2(7, -0.5)])
	ci.draw_polygon(base, PackedColorArray([light, light, dark, dark]))
	ci.draw_polyline(base + PackedVector2Array([base[0]]), line, 0.9, true)
	if kind == "horse":
		var body := PackedVector2Array([Vector2(-5, -3.2), Vector2(-4.2, -10), Vector2(-4.6, -14), Vector2(-3.2, -18),
			Vector2(-0.5, -21), Vector2(1, -23), Vector2(2.2, -20.5), Vector2(5, -18.8), Vector2(7, -13.5),
			Vector2(5.2, -12), Vector2(1.5, -14.2), Vector2(1.9, -10), Vector2(3.2, -6.5), Vector2(5, -3.2)])
		var bc := PackedColorArray()
		for p in body:
			bc.append(light.lerp(dark, clampf((p.x + 5.0) / 12.0, 0, 1)))
		ci.draw_polygon(body, bc)
		ci.draw_polyline(body + PackedVector2Array([body[0]]), line, 0.9, true)
		ci.draw_circle(Vector2(2.3, -17.6), 0.8, line)
		ci.draw_polyline(PackedVector2Array([Vector2(-1.5, -19.5), Vector2(-3.8, -15), Vector2(-3.3, -8)]), _shade(col, 0.5), 1.0, true)
		return
	# Пешка: тело, воротник, круглая голова с бликом
	var body2 := PackedVector2Array([Vector2(-5.2, -3.2), Vector2(-3.2, -6), Vector2(-2.2, -9), Vector2(-2, -12),
		Vector2(2, -12), Vector2(2.2, -9), Vector2(3.2, -6), Vector2(5.2, -3.2)])
	var bc2 := PackedColorArray()
	for p in body2:
		bc2.append(light.lerp(dark, clampf((p.x + 5.2) / 10.4, 0, 1)))
	ci.draw_polygon(body2, bc2)
	ci.draw_polyline(body2 + PackedVector2Array([body2[0]]), line, 0.9, true)
	ci.draw_colored_polygon(_ell(Vector2(0, -12.3), 4.2, 1.5, 16), mid)
	ci.draw_polyline(_ell(Vector2(0, -12.3), 4.2, 1.5, 16) + PackedVector2Array([Vector2(4.2, -12.3)]), line, 0.8, true)
	ci.draw_circle(Vector2(0, -16.4), 3.7, _shade(col, 0.8))
	ci.draw_circle(Vector2(-0.6, -17.0), 2.8, mid)
	ci.draw_circle(Vector2(-1.3, -17.6), 1.3, _shade(col, 1.6))
	ci.draw_arc(Vector2(0, -16.4), 3.7, 0, TAU, 20, line, 0.9, true)
	match kind:
		"bow":
			ci.draw_arc(Vector2(-4, -10), 6, -PI / 2.4, PI / 2.4, 12, wood, 1.2, true)
			ci.draw_line(Vector2(-2.2, -15.6), Vector2(-2.2, -4.4), Color("#efe6cf"), 0.6)
		"xbow":
			ci.draw_line(Vector2(-1, -8), Vector2(8, -8), wood, 1.2)
			ci.draw_arc(Vector2(5, -8), 3.6, -PI / 2.2, PI / 2.2, 10, metal, 1.1, true)
		"sword":
			ci.draw_line(Vector2(3, -5), Vector2(8.5, -15), metal, 1.3)
			ci.draw_line(Vector2(2.2, -7.6), Vector2(5.4, -5.8), Color("#7a5a2a"), 1.2)


func _draw_settlement(ci: CanvasItem, sb: Dictionary, p: Dictionary) -> void:
	var owner: int = _owner_of(p.id)
	if owner == Sim.UNKNOWN:
		owner = p.owner
	if owner < 0:
		var yurt: bool = p.terrain == "plains"
		var n := 3 if sb.kind == "city" else (2 if sb.kind == "town" else 1)
		for i in n:
			var off := Vector2((i - (n - 1) / 2.0) * 9, (i % 2) * 3)
			if yurt:
				ci.draw_rect(Rect2(off + Vector2(-4, -3), Vector2(8, 4)), Color("#ece0c2"))
				ci.draw_colored_polygon(PackedVector2Array([off + Vector2(-4, -3), off + Vector2(0, -7), off + Vector2(4, -3)]), Color("#d6c39a"))
				ci.draw_line(off + Vector2(-4, -3), off + Vector2(4, -3), Color("#9a3b22"), 1.0)
				ci.draw_rect(Rect2(off + Vector2(-0.8, -2), Vector2(1.6, 3)), Color("#7a2e1a"))
			else:
				ci.draw_colored_polygon(PackedVector2Array([off + Vector2(0, -9), off + Vector2(5, 1), off + Vector2(-5, 1)]), Color("#e2cda2"))
				ci.draw_line(off + Vector2(-3.4, -2), off + Vector2(3.4, -2), Color("#9a3b22"), 1.2)
				ci.draw_line(off + Vector2(-1.5, -11), off + Vector2(1.5, -7), Color("#5a3a1e"), 0.8)
				ci.draw_line(off + Vector2(1.5, -11), off + Vector2(-1.5, -7), Color("#5a3a1e"), 0.8)
		return
	var roof: Color = world["nations"][owner]["color"]
	var spots: Array = [Vector2(0, 0)]
	if sb.kind == "city":
		spots = [Vector2(-7, 2), Vector2(7, 2), Vector2(-3, -4), Vector2(4, -4), Vector2(0, 6)].slice(0, mini(5, p.dev + 1))
	elif sb.kind == "town":
		spots = [Vector2(-4, 0), Vector2(4, 1), Vector2(0, -4)]
	for o in spots:
		ci.draw_rect(Rect2(o + Vector2(-3, -2), Vector2(6, 4)), Color("#efe4cc"))
		ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-4, -2), o + Vector2(0, -6), o + Vector2(4, -2)]), roof)
		ci.draw_rect(Rect2(o + Vector2(-3, -2), Vector2(6, 4)), Color(0.2, 0.15, 0.1, 0.8), false, 0.7)
	if sb.kind == "city":
		ci.draw_rect(Rect2(Vector2(-2.5, -11), Vector2(5, 10)), Color("#e6dccb"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-3.5, -11), Vector2(0, -16), Vector2(3.5, -11)]), roof)
		if p.fort > 0:
			ci.draw_arc(Vector2(0, 0), 13, 0, TAU, 28, Color(0.35, 0.3, 0.25, 0.9), 1.6, true)
		if world["nations"][owner]["capital"] == p.id:
			ci.draw_line(Vector2(0, -16), Vector2(0, -26), Color(0.15, 0.1, 0.06), 1.0)
			Flags.draw(ci, world, owner, Rect2(Vector2(0, -26), Vector2(10.5, 7)))
	if sb.occ >= 0:
		ci.draw_line(Vector2(7, 2), Vector2(7, -9), Color(0.15, 0.1, 0.06), 1.0)
		Flags.draw(ci, world, sb.occ, Rect2(Vector2(7, -9), Vector2(7.5, 5)))


func token_at(sp: Vector2) -> Dictionary:
	var wp := _screen_to_world(sp)
	var k := 1.0 / camera.zoom.x
	var best: Dictionary = {}
	var best_d := INF
	var all: Array = _gtok + _atok
	for i in range(all.size() - 1, -1, -1):
		var t: Dictionary = all[i]
		var d: float = wp.distance_to(t.pos) / k
		if d < t.r + 6 and d < best_d:
			best_d = d
			best = t
	return best


func sub_at_screen(sp: Vector2) -> int:
	var wp := _screen_to_world(sp)
	var x := int(wp.x / CELL)
	var y := int(wp.y / CELL)
	var W: int = world["W"]
	var H: int = world["H"]
	if x < 0 or y < 0 or x >= W or y >= H:
		return -1
	return world["sub_of"][y * W + x]


func _own_token(t: Dictionary) -> bool:
	if t.is_empty() or game.player < 0:
		return false
	if t.kind == "army":
		var a: Dictionary = game.sim.army_by_id(t.id)
		return not a.is_empty() and a.owner == game.player
	return world["provinces"][t.id].owner == game.player


# ---------- Горы и подписи «Мира Столетий» ----------

## Горы рисуются значками, как на старой карте: светлый и тёмный скат, снег на вершине
func _draw_peaks(ci: CanvasItem, view: Rect2, z: float) -> void:
	if not world.has("peaks"):
		return
	var pk: PackedVector3Array = world["peaks"]
	var po: PackedInt32Array = world["prov_of"]
	var W: int = world["W"]
	for v in pk:
		var pos := Vector2(v.x, v.y) * CELL
		if not view.grow(20).has_point(pos):
			continue
		if z < 0.6 and (int(v.x) + int(v.y)) % 2 != 0:
			continue
		var h := (10.0 + v.z * 9.0) / maxf(z, 1.1)
		var wdt := h * 1.1
		var top := pos + Vector2(0, -h)
		var lft := pos + Vector2(-wdt, 2)
		var rgt := pos + Vector2(wdt, 2)
		var pid := po[int(v.y) * W + int(v.x)]
		var dim := 1.0 if pid < 0 or _vis(pid) else 0.55
		ci.draw_colored_polygon(PackedVector2Array([lft, top, pos + Vector2(0, 2)]), Color(0.84, 0.78, 0.66, 0.92 * dim))
		ci.draw_colored_polygon(PackedVector2Array([top, rgt, pos + Vector2(0, 2)]), Color(0.45, 0.39, 0.32, 0.92 * dim))
		if v.z > 0.62:
			var s1 := top.lerp(lft, 0.32)
			var s2 := top.lerp(rgt, 0.32)
			ci.draw_colored_polygon(PackedVector2Array([s1, top, s2, top.lerp(pos, 0.38)]), Color(0.98, 0.97, 0.94, 0.95 * dim))
		ci.draw_polyline(PackedVector2Array([lft, top, rgt]), Color(0.22, 0.16, 0.1, 0.85 * dim), 1.0 / maxf(z, 0.8), true)


## Подписи морей, материков, гор, озёр, пустынь и степей
func _draw_geo(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
	if not world.has("geo"):
		return
	for g in world["geo"]:
		var pos := Vector2(g.x, g.y) * CELL
		if not view.grow(200).has_point(pos):
			continue
		var text: String = g.t
		match g.kind:
			"continent", "isle":
				if z >= 1.0 or _nation_named(text):
					continue
				_label(ci, pos, text.to_upper(), 30, 1.0, Color(0.25, 0.17, 0.08, 0.28), true)
			"sea":
				var fs := 13 if z < 1.2 else 11
				_label(ci, pos, text, fs, k, Color(0.86, 0.93, 0.98, 0.75), true)
			"ridge":
				if z < 0.7 or z >= 4.0:
					continue
				_label(ci, pos, text, 10, k, Color(0.3, 0.2, 0.1, 0.85), false)
			"lake":
				if z < 0.9:
					continue
				_label(ci, pos, text, 10, k, Color(0.1, 0.27, 0.42, 0.9), false)
			"zone":
				if z < 0.7 or z >= 4.0:
					continue
				_label(ci, pos, text.to_upper(), 11, k, Color(0.4, 0.25, 0.08, 0.6), true)


func _nation_named(text: String) -> bool:
	for n in world["nations"]:
		if n.base == text and n.alive:
			return true
	return false


# ---------- Подсветка: дипломатия и стройки ----------
## dip: выбранная страна светится золотом, союзники синим, враги красным, остальной мир темнеет.
## build: светятся только ваши земли и постройки в них.
var light_mode := ""
var _light_dirty := false
var light_focus := -1
var _light_img: Image
var _light_tex: ImageTexture
var _glow_focus: Array = []
var _glow_allies: Array = []
var _glow_enemies: Array = []


func set_light(mode: String, focus: int) -> void:
	if mode == light_mode and focus == light_focus:
		return
	light_mode = mode
	light_focus = focus
	if mode != "":
		_build_light()
	_redraw()


func _light_role(o: int) -> int:
	if o < 0 or light_focus < 0:
		return 0
	if o == light_focus:
		return 1
	if light_mode == "build":
		return 0
	if game.sim.allied(light_focus, o):
		return 2
	if game.sim.at_war(light_focus, o):
		return 3
	return 0


func _build_light() -> void:
	var W: int = world["W"]
	var H: int = world["H"]
	var po: PackedInt32Array = world["prov_of"]
	var role := PackedByteArray()
	role.resize(world["provinces"].size())
	for p in world["provinces"]:
		role[p.id] = _light_role(_owner_of(p.id))
	var cols := [Color(0.02, 0.02, 0.04, 0.52), Color(1, 0.86, 0.35, 0.08), Color(0.22, 0.45, 1, 0.34), Color(0.95, 0.12, 0.08, 0.36)]
	var data := PackedByteArray()
	data.resize(W * H * 4)
	var sea := Color(0.02, 0.02, 0.05, 0.42)
	for i in W * H:
		var p := po[i]
		var c: Color = sea if p < 0 else cols[role[p]]
		data[i * 4] = int(c.r * 255)
		data[i * 4 + 1] = int(c.g * 255)
		data[i * 4 + 2] = int(c.b * 255)
		data[i * 4 + 3] = int(c.a * 255)
	_light_img = Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	if _light_tex:
		_light_tex.update(_light_img)
	else:
		_light_tex = ImageTexture.create_from_image(_light_img)
	# Светящиеся края: граница каждой роли с внешним миром (по готовым линиям между областями)
	var chains := [[], [], [], []]
	for key in _pairs:
		var e: Dictionary = _pairs[key]
		var ra: int = role[e.a] if e.a >= 0 else 0
		var rb: int = role[e.b] if e.b >= 0 else 0
		if ra == rb:
			continue
		if ra != 0:
			chains[ra].append_array(e.l)
		if rb != 0:
			chains[rb].append_array(e.l)
	_glow_focus = chains[1]
	_glow_allies = chains[2]
	_glow_enemies = chains[3]


func _glow(ci: CanvasItem, chains: Array, col: Color, k: float) -> void:
	for l in chains:
		ci.draw_polyline(l, Color(col.r, col.g, col.b, 0.16), 11 * k, true)
		ci.draw_polyline(l, Color(col.r, col.g, col.b, 0.32), 6 * k, true)
		ci.draw_polyline(l, col.lightened(0.35), 2.0 * k, true)


func _draw_light(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
	_glow(ci, _glow_enemies, Color(1, 0.25, 0.18), k)
	_glow(ci, _glow_allies, Color(0.35, 0.6, 1), k)
	_glow(ci, _glow_focus, Color(1, 0.82, 0.3), k)
	if light_mode == "dip":
		_draw_bloc_names(ci, view, z, k)
	elif light_mode == "build":
		_draw_build_glow(ci, view, z, k)


## Названия союзов над их землями
func _draw_bloc_names(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
	for b in world.get("blocs", []):
		var sx := 0.0
		var sy := 0.0
		var n := 0
		var mine := false
		for m in b.members:
			if int(m) == light_focus:
				mine = true
		# Подпись над самым большим членом союза
		var by := {}
		for p in world["provinces"]:
			var o := _owner_of(p.id)
			if b.members.has(o):
				if not by.has(o):
					by[o] = [0.0, 0.0, 0]
				by[o][0] += p.x * p.cells
				by[o][1] += p.y * p.cells
				by[o][2] += p.cells
		for o in by:
			if by[o][2] > n:
				sx = by[o][0]
				sy = by[o][1]
				n = by[o][2]
		if n == 0:
			continue
		var pos := Vector2(sx / n, sy / n) * CELL + Vector2(0, 30 * k)
		var col := Color(1, 0.88, 0.45) if mine else Color(0.68, 0.82, 1)
		var enemy := false
		if not mine:
			for m in b.members:
				if light_focus >= 0 and game.sim.at_war(light_focus, int(m)):
					enemy = true
		if enemy:
			col = Color(1, 0.6, 0.55)
		var text: String = "«%s»" % b.name
		var fs := 15
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_set_transform(pos, 0, Vector2(k, k))
		ci.draw_string_outline(_font, Vector2(-tw / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.04, 0.03, 0.06, 0.85))
		ci.draw_string(_font, Vector2(-tw / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Постройки светятся: у каждого вашего города сияние, значки построек и ход стройки
func _draw_build_glow(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
	var S: Array = world["subs"]
	for p in world["provinces"]:
		if p.owner != light_focus:
			continue
		var cs: Dictionary = S[p.city]
		var pos := Vector2(cs.x + 0.5, cs.y + 0.5) * CELL
		if not view.grow(60 * k).has_point(pos):
			continue
		var built: int = int(p.fort) + int(p.get("farm", 0)) + (1 if p.get("mine", 0) > 0 else 0) + maxi(0, int(p.dev) - 2)
		var r := (14.0 + built * 3.0) * k
		for j in 4:
			ci.draw_circle(pos, r * (1.6 - j * 0.3), Color(1, 0.85, 0.35, 0.05 + j * 0.03))
		ci.draw_set_transform(pos + Vector2(0, -26) * k, 0, Vector2(k, k))
		var marks: Array = []
		for _f in int(p.fort):
			marks.append("fort")
		for _f in int(p.get("farm", 0)):
			marks.append("farm")
		if p.get("mine", 0) > 0 and p.get("res", "") != "":
			marks.append("mine")
		var x0 := -marks.size() * 7.0 + 7.0
		for m in marks:
			ci.draw_circle(Vector2(x0, 0), 6.5, Color(0.08, 0.06, 0.03, 0.85))
			ci.draw_arc(Vector2(x0, 0), 6.5, 0, TAU, 16, Color("#f5c518"), 1.2, true)
			match m:
				"fort":
					ci.draw_rect(Rect2(x0 - 3, -2.5, 6, 5.5), Color("#ffe9a8"))
					for t in 3:
						ci.draw_rect(Rect2(x0 - 3 + t * 2.2, -4.2, 1.4, 1.8), Color("#ffe9a8"))
				"farm":
					for t in 3:
						ci.draw_line(Vector2(x0 - 2.5 + t * 2.5, 3.5), Vector2(x0 - 2.5 + t * 2.5, -3.5), Color("#c8e67a"), 1.2)
				"mine":
					var it := Icons.tex(p.res, 24, 2.4)
					if it:
						ci.draw_texture_rect(it, Rect2(Vector2(x0 - 4.5, -4.5), Vector2(9, 9)), false, Color("#ffe9a8"))
			x0 += 14.0
		if p.get("build"):
			var total: int = int(p.build.get("total", 4))
			var done := 1.0 - float(p.build.left) / maxf(1.0, total)
			ci.draw_rect(Rect2(-14, 9, 28, 4), Color(0.08, 0.06, 0.03, 0.9))
			ci.draw_rect(Rect2(-14, 9, 28 * done, 4), Color("#7fd38a"))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Рамки линий границ: что вне экрана, не рисуется
func _rects(chains: Array) -> Array:
	var out: Array = []
	for l in chains:
		var r := Rect2(l[0], Vector2.ZERO)
		for p in l:
			r = r.expand(p)
		out.append(r.grow(4))
	return out
