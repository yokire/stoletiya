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
const SEA_SHALLOW := Color("#3d6f82")
const SEA_DEEP := Color("#1b354b")
const FREE_TINT := Color("#d6c496")
const LAKE_SHALLOW := Color("#6a9fae")
const LAKE_DEEP := Color("#3f6f86")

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
var _settle_zoom := 0.0
var _settle_rect := Rect2()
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
var draw_peak_icons := false
var _font: Font
var _hand: Font
var _title: Font

# Ввод
var _dragging := false
var _pan_btn := false
## Рамка выбора левой кнопкой (во время игры); при выборе страны левая кнопка двигает карту
var mode_select := false
var show_routes := false
var _sea_only := false
var last_click_world := Vector2.ZERO   # куда щёлкнули на карте: туда встанет войско
var _road_ver := -1
## Слои карты, которые можно включать и выключать
const LAYERS := {"nations": "Названия государств", "regions": "Названия областей", "cities": "Названия городов",
	"borders": "Границы", "armies": "Армии", "routes": "Торговые пути", "sea": "Морские пути", "castles": "Замки и стены",
	"ports": "Порты и корабли", "capitals": "Столицы", "roads": "Дороги"}
var layers := {"nations": true, "regions": true, "cities": true, "borders": true, "armies": true, "routes": false,
	"sea": true, "castles": true, "ports": true, "capitals": true, "roads": true}
var wasd := false
## Настройки карты (окно «Настройки → Карта»), общие для всех карт
static var smooth_zoom := true    # колёсико приближает плавно
static var zoom_step := 1.15      # на сколько приближает один щелчок
static var pan_k := 1.0           # скорость прокрутки стрелками и WASD
static var edge_pan := false      # карта едет, когда мышь у края экрана
static var bright := 1.0          # яркость карты
static var troop_anim := true     # воины шагают
static var troop_style := "chips" # как рисовать войска на карте: "chips" — фишки, как на штабной карте; "soldiers" — воины
var _zt := 0.0                    # куда идёт плавное приближение (0 — никуда)
var _za := Vector2.ZERO           # вокруг какой точки экрана
## Простая карта (простой режим): меньше мелких поселений и подписей издалека
var simple := false


## Применить настройки вида: яркость
func apply_prefs() -> void:
	modulate = Color(bright, bright, bright)


func set_layer(k: String, on: bool) -> void:
	layers[k] = on
	if k == "routes":
		show_routes = on
	if k == "borders" and material:
		(material as ShaderMaterial).set_shader_parameter("borders_on", on)
	_redraw()


func load_layers() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		return
	var l: Dictionary = cf.get_value("ui", "layers", {})
	for k in l:
		if layers.has(k):
			layers[k] = bool(l[k])
	show_routes = bool(layers.routes)
	wasd = bool(cf.get_value("ui", "wasd", false))
	if material:
		(material as ShaderMaterial).set_shader_parameter("borders_on", bool(layers.borders))
var map_mode := ""
var _mode_turn := -1
var _mode_cache := {}
var _rt_cache := {}
var _rt_ver := -1
var _press_pos := Vector2.ZERO
var _moved := false
var _touches := {}
var _pinch_d := 0.0


func setup(w: Dictionary, g: Game, cam: Camera2D) -> void:
	_roads_built = false
	_roads.clear()
	world = w
	game = g
	camera = cam
	apply_prefs()
	# Шрифт с полем расстояний: надписи на карте чёткие при любом приближении
	# Числа на значках — обычным шрифтом, остальные надписи — рукописными
	_font = UiTheme.font("hand").duplicate()
	_hand = UiTheme.font("hand").duplicate()
	_title = UiTheme.font("title").duplicate()
	for f in [_font, _hand, _title]:
		if f is FontFile or f is SystemFont:
			f.multichannel_signed_distance_field = true
	_preload_art()
	_build_texture()
	_build_rivers()
	_build_fog()
	_build_borders()
	_build_labels()
	_build_paper()
	fit_view()
	queue_redraw()


func map_size() -> Vector2:
	return Vector2(world["W"] * CELL, world["H"] * CELL)


# ---------- Окраска ----------

func _build_texture() -> void:
	# Местность не зависит от хозяев земли: строим её один раз, а цвета стран — палитрой
	if _tex:
		_build_palette()
		return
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
	# Озёра: вода, не связанная с краем карты
	var lake := PackedByteArray()
	lake.resize(N)
	var ocean := PackedByteArray()
	ocean.resize(N)
	var st: Array[int] = []
	for i in N:
		var x: int = i % W
		var y: int = i / W
		if po[i] < 0 and (x == 0 or y == 0 or x == W - 1 or y == H - 1):
			ocean[i] = 1
			st.append(i)
	while not st.is_empty():
		var i: int = st.pop_back()
		var x: int = i % W
		for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if j >= 0 and j < N and po[j] < 0 and ocean[j] == 0:
				ocean[j] = 1
				st.append(j)
	for i in N:
		if po[i] < 0 and ocean[i] == 0:
			lake[i] = 1
	# Расстояние от воды вглубь суши (для пляжей)
	var ldist := PackedInt32Array()
	ldist.resize(N)
	ldist.fill(99)
	var lf: Array = []
	for i in N:
		if po[i] < 0:
			ldist[i] = 0
			lf.append(i)
	for d in range(1, 9):
		var nxt: Array = []
		for i in lf:
			var x: int = i % W
			for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
				if j >= 0 and j < N and ldist[j] == 99:
					ldist[j] = d
					nxt.append(j)
		lf = nxt
	# Берег для шейдера: 128 — кромка, ниже — вода, выше — суша (16 на клетку)
	var sh := PackedByteArray()
	sh.resize(N)
	for i in N:
		var sdv: float = (float(mini(ldist[i], 8)) - 0.5) if po[i] >= 0 else -(float(mini(dist[i], 8)) - 0.5)
		sh[i] = clampi(int(round(128.0 + sdv * 16.0)), 0, 255)
	_shore_tex = ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_R8, sh))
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
			c = SEA_SHALLOW.lerp(SEA_DEEP, clampf(pow(dist[i] / 9.0, 0.55), 0.0, 1.0))
			if lake[i] == 1:
				c = LAKE_SHALLOW.lerp(LAKE_DEEP, clampf((dist[i] - 1) / 5.0, 0.0, 1.0))
			# Линии воды вдоль берегов, как на старых картах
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
		data[i * 3] = int(clampf(c.r, 0, 1) * 255)
		data[i * 3 + 1] = int(clampf(c.g, 0, 1) * 255)
		data[i * 3 + 2] = int(clampf(c.b, 0, 1) * 255)
	_img = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, data)
	_tex = ImageTexture.create_from_image(_img)
	# Номера областей и провинций каждой клетки — для шейдера
	var so: PackedInt32Array = world["sub_of"]
	var idd := PackedByteArray()
	idd.resize(N * 4)
	for i in N:
		var r := po[i] + 1
		var sb := so[i] + 1
		idd[i * 4] = r & 255
		idd[i * 4 + 1] = r >> 8
		idd[i * 4 + 2] = sb & 255
		idd[i * 4 + 3] = sb >> 8
	_ids_tex = ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, idd))
	# Вид местности каждой клетки — шейдер рисует по нему текстуры (лес, горы, барханы, волны)
	var bd := PackedByteArray()
	bd.resize(N)
	for i in N:
		var p := po[i]
		if p < 0:
			bd[i] = 20 if lake[i] == 1 else 0
		elif has_biome:
			bd[i] = biome[i] + 1
		else:
			bd[i] = WorldPresetGen.ORDER.find(P[p].terrain) + 1
	var biome_tex := ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_R8, bd))
	var sm := ShaderMaterial.new()
	sm.set_shader_parameter("hgt", _build_height(bd, relief, has_biome))
	var ta := terrain_textures()
	if ta:
		sm.set_shader_parameter("terr", ta)
		sm.set_shader_parameter("has_terr", true)
	sm.shader = load("res://scripts/map.gdshader")
	sm.set_shader_parameter("biome", biome_tex)
	sm.set_shader_parameter("shore", _shore_tex)
	sm.set_shader_parameter("detail_on", detail_setting())
	sm.set_shader_parameter("ids", _ids_tex)
	sm.set_shader_parameter("cells", Vector2(W, H))
	material = sm
	_build_palette()


## Высоты и покровы для рельефа (линейно сглаженные):
## R — горы (рельеф), G — неровность местности, B — густота леса, A — пашни вокруг поселений
func _build_height(bd: PackedByteArray, relief: PackedFloat32Array, has_relief: bool) -> ImageTexture:
	var W: int = world["W"]
	var H: int = world["H"]
	var N := W * H
	const ROUGH := [0.0, 0.08, 0.2, 0.55, 1.0, 0.12, 0.05, 0.18, 0.25, 0.3, 0.04]
	const WOOD := [0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.25]
	var d := PackedByteArray()
	d.resize(N * 4)
	for i in N:
		var b: int = bd[i]
		var bi: int = b if b <= 10 else 0
		var rl: float = relief[i] if has_relief else (0.6 if bi == 4 else 0.0)
		d[i * 4] = int(clampf(rl, 0.0, 1.0) * 255.0)
		d[i * 4 + 1] = int(ROUGH[bi] * 255.0)
		d[i * 4 + 2] = int(WOOD[bi] * 255.0)
	# пашни: вокруг городов шире, у деревень — маленький клочок
	for sb in world["subs"]:
		var rad := 5 if sb.kind == "city" else (3 if sb.kind == "town" else 2)
		var cx: int = sb.x
		var cy: int = sb.y
		for yy in range(maxi(0, cy - rad), mini(H, cy + rad + 1)):
			for xx in range(maxi(0, cx - rad), mini(W, cx + rad + 1)):
				var dd := Vector2(xx - cx, yy - cy).length() / float(rad)
				if dd < 1.0:
					var j := yy * W + xx
					var bj: int = bd[j]
					if bj in [1, 3, 6]:
						d[j * 4 + 3] = maxi(d[j * 4 + 3], int((1.0 - dd * dd) * 255.0))
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, d)
	# мягкие края: уменьшаем и снова увеличиваем — природа переходит плавно
	var sm := img.duplicate()
	sm.resize(W / 3, H / 3, Image.INTERPOLATE_BILINEAR)
	sm.resize(W, H, Image.INTERPOLATE_CUBIC)
	var o := PackedByteArray(img.get_data())
	var sd: PackedByteArray = sm.get_data()
	for i in N:
		# горы держим резче (половина своих), леса и пашни — мягче
		o[i * 4] = (int(o[i * 4]) + int(sd[i * 4])) / 2
		o[i * 4 + 1] = (int(o[i * 4 + 1]) + int(sd[i * 4 + 1]) * 3) / 4
		o[i * 4 + 2] = (int(o[i * 4 + 2]) + int(sd[i * 4 + 2])) / 2
		o[i * 4 + 3] = sd[i * 4 + 3]
	return ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, o))


const TERRAIN_LAYERS := ["grass", "forest", "conifer", "rock", "sand", "snow", "steppe", "marsh", "tundra", "jungle", "fields"]
static var _terr_arr: Texture2DArray


## Текстуры местности одним массивом (art/terrain): трава, лес, хвоя, камень, песок, снег, степь, болото, тундра, джунгли, пашни
static func terrain_textures() -> Texture2DArray:
	if _terr_arr:
		return _terr_arr
	var imgs: Array[Image] = []
	for nm in TERRAIN_LAYERS:
		var path := "res://art/terrain/%s.png" % nm
		if not ResourceLoader.exists(path):
			return null
		var im: Image = (load(path) as Texture2D).get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		if im.get_width() != 512:
			im.resize(512, 512, Image.INTERPOLATE_LANCZOS)
		im.generate_mipmaps()
		imgs.append(im)
	_terr_arr = Texture2DArray.new()
	_terr_arr.create_from_images(imgs)
	return _terr_arr


## Реки: гладкие линии от истока к устью, ширина растёт вниз по течению, вода течёт (river.gdshader)
func _build_rivers() -> void:
	var old := get_node_or_null("Rivers")
	if old:
		old.queue_free()
	_river_mats.clear()
	if not world.has("rivers"):
		return
	var holder := Node2D.new()
	holder.name = "Rivers"
	add_child(holder)
	var sh: Shader = load("res://scripts/river.gdshader")
	var white := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var wtex := ImageTexture.create_from_image(white)
	for r in world["rivers"]:
		var src: PackedVector2Array = r.pts
		var ws: PackedFloat32Array = r.w
		var pts := PackedVector2Array()
		for v in src:
			pts.append(v * CELL)
		pts = _chaikin(_chaikin(pts))
		if pts.size() < 2:
			continue
		var total := 0.0
		var acc := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			total += pts[i - 1].distance_to(pts[i])
			acc.append(total)
		var wmax := 0.0
		for w in ws:
			wmax = maxf(wmax, w)
		var ln := Line2D.new()
		ln.points = pts
		ln.width = wmax * CELL
		var curve := Curve.new()
		var n := ws.size()
		var steps := mini(n, 12)
		for k in steps:
			var t := float(k) / maxf(1.0, steps - 1)
			var w: float = ws[mini(n - 1, int(round(t * (n - 1))))]
			curve.add_point(Vector2(t, clampf(w / wmax, 0.05, 1.0)))
		ln.width_curve = curve
		ln.texture = wtex
		ln.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		ln.joint_mode = Line2D.LINE_JOINT_ROUND
		ln.begin_cap_mode = Line2D.LINE_CAP_ROUND
		ln.end_cap_mode = Line2D.LINE_CAP_NONE
		ln.sharp_limit = 4.0
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("len", total)
		mat.set_shader_parameter("ids", _ids_tex)
		mat.set_shader_parameter("pal", _pal_tex)
		mat.set_shader_parameter("cells", Vector2(world["W"], world["H"]))
		mat.set_shader_parameter("cell_px", float(CELL))
		ln.material = mat
		_river_mats.append(mat)
		holder.add_child(ln)


## Текстуры местности можно выключить в меню игры, если слабая видеокарта не тянет
static func detail_setting() -> bool:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		return bool(cf.get_value("graphics", "detail", true))
	return true


func set_detail(on: bool) -> void:
	if material:
		(material as ShaderMaterial).set_shader_parameter("detail_on", on)
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("graphics", "detail", on)
	cf.save("user://settings.cfg")


var _base := PackedColorArray()
var _ids_tex: ImageTexture
var _shore_tex: ImageTexture
var _river_mats: Array = []
var _pal_img: Image
var _pal_tex: ImageTexture
var _roles := PackedByteArray()


## Палитра для шейдера: строка 0 — цвет хозяина, 1 — код хозяина, туман и роль подсветки, 2 — занятые провинции
func _build_palette() -> void:
	var n := maxi(world["provinces"].size(), world["subs"].size())
	_pal_img = Image.create(n, 5, false, Image.FORMAT_RGBA8)
	_pal_img.fill(Color(0, 0, 0, 0))
	for p in world["provinces"]:
		_write_region(p.id)
	if _pal_tex:
		_pal_tex.update(_pal_img)
	else:
		_pal_tex = ImageTexture.create_from_image(_pal_img)
	(material as ShaderMaterial).set_shader_parameter("pal", _pal_tex)


func _write_region(pid: int) -> void:
	var o := _owner_of(pid)
	var relief_map := world.has("biome")
	var tint := Color(0, 0, 0, 0)
	if o >= 0:
		tint = world["nations"][o]["color"]
		tint.a = 0.46 if relief_map else 0.62
	elif o == -1:
		tint = FREE_TINT
		tint.a = 0.18 if relief_map else 0.35
	if map_mode != "" and _vis(pid):
		var mc := mode_color(pid, o)
		if mc.a > 0:
			tint = mc
	_pal_img.set_pixel(pid, 0, tint)
	var fog := 0.0
	if not _vis(pid):
		fog = 0.58 if _explored(pid) else 0.72
	var role: int = _roles[pid] if _roles.size() > pid else 0
	_pal_img.set_pixel(pid, 1, Color((o + 3) / 255.0, fog, role / 4.0, 1.0))
	var vis := _vis(pid)
	for sid in world["provinces"][pid].subs:
		# поселение, отданное другой стране по миру: свой цвет и своя граница
		var own: int = int(world["subs"][sid].get("own", -1))
		if own >= 0 and own != o and _explored(pid):
			var oc: Color = world["nations"][own]["color"]
			var mc2 := mode_color(pid, own) if map_mode != "" and _vis(pid) else Color(0, 0, 0, 0)
			oc.a = tint.a if o >= 0 else 0.46
			if mc2.a > 0:
				oc = mc2
			_pal_img.set_pixel(sid, 3, oc)
			_pal_img.set_pixel(sid, 4, Color((own + 3) / 255.0, 0, 0, 1))
		else:
			_pal_img.set_pixel(sid, 3, Color(0, 0, 0, 0))
			_pal_img.set_pixel(sid, 4, Color(0, 0, 0, 0))
		var occ: int = world["subs"][sid].occ
		if occ >= 0 and vis:
			var c: Color = world["nations"][occ]["color"]
			c.a = 1.0
			_pal_img.set_pixel(sid, 2, c)
		else:
			_pal_img.set_pixel(sid, 2, Color(0, 0, 0, 0))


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
	if _pal_img:
		_build_palette()


## Изменилась видимость областей: обновить их в палитре
func update_fog(regions: Array) -> void:
	for pid in regions:
		_write_region(pid)
	_pal_tex.update(_pal_img)
	_borders_dirty = true
	_redraw()


## Перекрасить область после захвата или занятия деревень
func update_province(pid: int, owner_changed := false) -> void:
	_write_region(pid)
	_pal_tex.update(_pal_img)
	if owner_changed:
		_borders_dirty = true
		_light_dirty = true
	_redraw()


func _process(_delta: float) -> void:
	# Кнопку мыши отпустили над панелью — карта этого не узнала. Не держим войско «на мышке»
	if _dragging and _touches.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_dragging = false
		_drag_tok = {}
		_boxing = false
		preview = []
		_redraw_dyn()
	# Карту можно двигать клавишами WASD и стрелками
	var fo := get_viewport().gui_get_focus_owner()
	if camera and not (fo is LineEdit or fo is TextEdit):
		var dir := Vector2.ZERO
		if (wasd and Input.is_physical_key_pressed(KEY_A)) or Input.is_physical_key_pressed(KEY_LEFT):
			dir.x -= 1
		if (wasd and Input.is_physical_key_pressed(KEY_D)) or Input.is_physical_key_pressed(KEY_RIGHT):
			dir.x += 1
		if (wasd and Input.is_physical_key_pressed(KEY_W)) or Input.is_physical_key_pressed(KEY_UP):
			dir.y -= 1
		if (wasd and Input.is_physical_key_pressed(KEY_S)) or Input.is_physical_key_pressed(KEY_DOWN):
			dir.y += 1
		# у края экрана (если включено в настройках и мышь над картой, а не над окном)
		if edge_pan and DisplayServer.window_is_focused():
			var mp := get_viewport().get_mouse_position()
			var vs := get_viewport_rect().size
			var e := 6.0
			if Rect2(Vector2.ZERO, vs).has_point(mp) and get_viewport().gui_get_hovered_control() == null:
				if mp.x <= e:
					dir.x -= 1
				elif mp.x >= vs.x - e:
					dir.x += 1
				if mp.y <= e:
					dir.y -= 1
				elif mp.y >= vs.y - e:
					dir.y += 1
		if dir != Vector2.ZERO:
			camera.position += dir.normalized() * 700.0 * pan_k * _delta / camera.zoom.x
			_clamp()
	# плавное приближение: каждый кадр треть пути до цели, точка под мышью остаётся на месте
	if _zt > 0.0 and camera:
		var z := camera.zoom.x
		var nz := lerpf(z, _zt, 1.0 - exp(-_delta * 14.0))
		if absf(nz - _zt) < _zt * 0.002:
			nz = _zt
			_zt = 0.0
		_zoom_light(nz / z, _za)
		# приближение закончилось — один раз перерисовать подписи и города под новый масштаб
		if _zt == 0.0:
			_redraw()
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
	_check_route_layer()
	# раз в месяц режим карты перекрашивается
	if map_mode != "" and game and int(world.get("turn", 0)) != _mode_turn:
		_mode_turn = int(world.get("turn", 0))
		_repaint_mode()
	# Камера ушла за запас неподвижного слоя — перерисовать его
	if camera and _static_zoom > 0:
		var v := _view_rect()
		# пока идёт плавное приближение, неподвижный слой не перерисовываем каждый кадр (только если
		# экран вышел за его запас) — так приближение не подтормаживает
		if not _static_rect.encloses(v) or (absf(_static_zoom - camera.zoom.x) > 0.0001 and _zt <= 0.0):
			var top := get_node_or_null("Top")
			if top:
				top.queue_redraw()
				_static_zoom = camera.zoom.x
		if int(world.get("road_ver", 0)) != _road_ver:
			_road_ver = int(world.get("road_ver", 0))
			var top2 := get_node_or_null("Top")
			if top2:
				top2.queue_redraw()
		# города и войска в городах — каждый раз, когда меняется приближение или сдвиг
		if absf(_settle_zoom - camera.zoom.x) > 0.0001 or not _settle_rect.encloses(v):
			_settle_zoom = camera.zoom.x
			_settle_rect = v.grow(v.size.x * 0.25)
			_redraw_settle()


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
	# Бумага: издалека карта как старинный лист, вблизи бумага уходит и видна природа
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nrender_mode blend_mul;\nuniform float amount = 1.0;\nvoid fragment() {\n\tCOLOR = mix(vec4(1.0), texture(TEXTURE, UV), amount);\n}\n"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_paper.material = mat
	_paper.z_index = 1
	add_child(_paper)
	# Границы и надписи поверх бумаги
	var top := Node2D.new()
	top.name = "Top"
	top.z_index = 2
	top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	top.draw.connect(_draw_top.bind(top))
	add_child(top)
	var st := Node2D.new()
	st.name = "Settle"
	st.z_index = 2
	st.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	st.draw.connect(_draw_settle_layer.bind(st))
	add_child(st)
	# Линии торговых путей: свой слой, перерисовывается только при смене приближения или путей
	var rl := Node2D.new()
	rl.name = "Routes"
	rl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rl.z_index = 3
	rl.draw.connect(_draw_route_layer.bind(rl))
	add_child(rl)
	var dyn := Node2D.new()
	dyn.name = "Dyn"
	# Пиксели солдат: вблизи чёткие квадраты, издалека — сглаженное уменьшение
	dyn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	# Границы теперь рисует шейдер карты; линии больше не нужны
	return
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


var _hover_r := -1
var hover_ms := 0          # когда мышь последний раз двигалась именно над картой
var hover_pos := Vector2.ZERO


## Подсветить страну (рамка по её границе); -1 — снять
func set_sel_nation(nid: int) -> void:
	if material:
		(material as ShaderMaterial).set_shader_parameter("sel_owner", nid + 3 if nid >= 0 else -1)


func select(pid: int) -> void:
	selected = pid
	if material:
		(material as ShaderMaterial).set_shader_parameter("sel_region", pid)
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
	_redraw_settle()
	_redraw_dyn()


func _redraw_settle() -> void:
	var st := get_node_or_null("Settle")
	if st:
		st.queue_redraw()


## Перерисовать только войска и пути
func _redraw_dyn() -> void:
	var dyn := get_node_or_null("Dyn")
	if dyn:
		dyn.queue_redraw()


func _draw() -> void:
	if not _tex:
		return
	(material as ShaderMaterial).set_shader_parameter("zoom", _zoom())
	if _paper and _paper.material is ShaderMaterial:
		(_paper.material as ShaderMaterial).set_shader_parameter("amount", lerpf(0.9, 0.18, smoothstep(0.8, 3.2, _zoom())))
	for rm in _river_mats:
		(rm as ShaderMaterial).set_shader_parameter("zoom", _zoom())
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, map_size()), false)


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
	# Границы и выделение рисует шейдер карты (map.gdshader)
	_draw_peaks(ci, view, z)
	if light_mode != "":
		_draw_light(ci, view, z, k)
	var P: Array = world["provinces"]
	var S: Array = world["subs"]
	# Дороги между городами (под поселениями и подписями)
	if layers.get("roads", true) and z >= 1.05:
		_draw_roads(ci, view, z, k)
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
	if z >= 1.5 and layers.regions:
		for p in P:
			var rp2 := Vector2(p.x + 0.5, p.y + 0.5) * CELL
			if not view.has_point(rp2) or z >= 4.2 or not _explored(p.id):
				continue
			_label(ci, rp2 + Vector2(0, -22) * k, p.name.to_upper(), 11, k, Color(0.2, 0.14, 0.08, 0.85), true)
	if z >= (3.6 if simple else 3.0) and layers.cities:
		for sb0 in S:
			var sp0 := Vector2(sb0.x + 0.5, sb0.y + 0.5) * CELL
			if not view.has_point(sp0) or not _explored(sb0.region):
				continue
			_label(ci, sp0 + Vector2(0, 13) * k, sb0.name, 10, k, Color(0.15, 0.1, 0.06, 0.9), false)
	_draw_geo(ci, view, z, k)
	# Названия стран с флагами
	for l in (_labels if layers.nations else []):
		var n: Dictionary = world["nations"][l.id]
		var size: float = l.size
		var screen_size := size * z
		if screen_size < 8 or z >= 1.6:
			continue
		# пока видны материки, названия стран бледнее и появляются по мере приближения
		var nal := smoothstep(1.05, 1.55, z / _fit_z())
		if nal <= 0.01:
			continue
		var fsz := int(size * 1.35)
		var text: String = n.base
		var tw := _title.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var pos: Vector2 = l.pos - Vector2(tw / 2, -fsz * 0.3)
		ci.draw_string_outline(_title, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, maxi(2, int(fsz / 6.0)), Color(1, 0.98, 0.92, 0.55 * nal))
		ci.draw_string(_title, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.16, 0.12, 0.08, 0.85 * nal))
		var fh := size * 0.7
		if nal > 0.6:
			Flags.draw(ci, world, l.id, Rect2(pos + Vector2(-fh * 1.5 - fh * 0.4, -fsz * 0.7 - fh * 0.05), Vector2(fh * 1.5, fh)))


## Подвижный слой: войска в поле, пути, рамка выбора. Перерисовывается каждый кадр, пока идёт время

## Поселения, звёзды столиц и войска в городах — свой слой. Он перерисовывается и во время плавного
## приближения, поэтому города и войска на экране всегда одного размера и не «едут» вместе с картой.
func _draw_settle_layer(ci: CanvasItem) -> void:
	if not _tex or world.is_empty():
		return
	var _t0 := Time.get_ticks_usec()
	var z := _zoom()
	var k := 1.0 / z
	var view := _view_rect().grow(_view_rect().size.x * 0.3)
	var P: Array = world["provinces"]
	var S: Array = world["subs"]
	_gtok.clear()
	# Поселения: появляются плавно по мере приближения — сначала столицы, потом города, посёлки и деревни
	if z >= SET_FADE["capital"][0]:
		var vis_s: Array = []
		for sb in S:
			var pos0 := Vector2(sb.x + 0.5, sb.y + 0.5) * CELL
			if not view.has_point(pos0):
				continue
			var a0 := _settle_alpha(sb, P[sb.region], z)
			if a0 <= 0.0:
				continue
			vis_s.append(sb)
		vis_s.sort_custom(func(x, y): return x.y < y.y)
		for sb in vis_s:
			var pos := Vector2(sb.x + 0.5, sb.y + 0.5) * CELL
			var spied: bool = sb.kind == "city" and game.sim.spied_city(sb.region)
			if not _explored(sb.region) and not spied:
				continue
			_settle_a = _settle_alpha(sb, P[sb.region], z)
			ci.draw_set_transform(pos, 0, Vector2(k, k) * SET_SC)
			if spied and not _vis(sb.region):
				ci.draw_arc(Vector2.ZERO, 15, 0, TAU, 32, Color(1, 0.85, 0.3, 0.9), 1.6, true)
			_draw_settlement(ci, sb, P[sb.region])
			if sb.kind == "city" and P[sb.region].owner < 0 and P[sb.region].army > 0 and _vis(sb.region):
				ci.draw_set_transform(pos + Vector2(15, 6) * k * SET_SC, 0, Vector2(k, k) * TROOP_SC * 1.3)
				_draw_militia(ci, sb, P[sb.region])
				ci.draw_set_transform(pos, 0, Vector2(k, k) * SET_SC)
			if z >= 2.4 and layers.ports and sb.get("coast", false) and _owner_of(sb.region) >= 0:
				_draw_docked(ci, sb, k * SET_SC)
			if z >= 3.0 and (sb.get("bld", []).size() > 0 or sb.get("cons")) and _owner_of(sb.region) != Sim.UNKNOWN:
				_draw_blds(ci, sb, P[sb.region])
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Столицы: золотая звезда, видна издалека
	if layers.capitals and z < SET_FADE["capital"][1]:
		for nn in world["nations"]:
			if not nn.alive or not _explored(nn.capital):
				continue
			var cpp: Dictionary = S[P[nn.capital].city]
			var cpos := Vector2(cpp.x + 0.5, cpp.y + 0.5) * CELL
			if not view.has_point(cpos):
				continue
			var sa := 1.0 - smoothstep(SET_FADE["capital"][0], SET_FADE["capital"][1], z)
			ci.draw_set_transform(cpos, 0, Vector2(k, k) * (0.6 + 0.4 * sa))
			var star := PackedVector2Array()
			for q in 10:
				var ang := -PI / 2 + q * PI / 5
				var rr := 3.4 if q % 2 == 1 else 8.0
				star.append(Vector2(cos(ang) * rr, sin(ang) * rr))
			ci.draw_colored_polygon(star, Color(0.23, 0.16, 0.09, sa))
			ci.draw_set_transform(cpos, 0, Vector2(k, k) * 0.78 * (0.6 + 0.4 * sa))
			ci.draw_colored_polygon(star, Color(1.0, 0.85, 0.29, sa))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Войска в городах: значок у города, при приближении
	if z >= 1.3 and layers.armies:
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
	_bench_add("settle_us", Time.get_ticks_usec() - _t0)

func _draw_dyn(ci: CanvasItem) -> void:
	if not _tex:
		return
	var _t0 := Time.get_ticks_usec()
	var z := _zoom()
	var k := 1.0 / z
	var view := _view_rect()
	_atok.clear()
	# Куда идут свои войска: тонкие золотые шевроны вдоль пути и точка в конце
	var tt := Time.get_ticks_msec() / 1000.0
	_sea_only = not show_routes
	_draw_routes(ci, k, tt, view)
	_sea_only = false
	if layers.armies:
		_draw_pirates(ci, k, view)
	_draw_revolts(ci, k, tt, view)
	for a in world.get("armies", []):
		if a.owner != game.player or a.path.is_empty():
			continue
		var pts := PackedVector2Array([army_pos(a)])
		for sid in a.path:
			pts.append(_sub_pos(sid))
		_chevrons(ci, pts, k, sel_armies.has(a.id), tt)
	var t := Time.get_ticks_msec() / 1000.0
	# Дым над разорёнными и горящими поселениями
	if z >= 1.2:
		var S: Array = world["subs"]
		var ssc := 1.3
		for sb in S:
			var rn: float = sb.get("ruin", 0.0)
			if rn < 0.3:
				continue
			var sp := Vector2(sb.x + 0.5, sb.y + 0.5) * CELL
			if not view.grow(40 * k).has_point(sp) or not _vis(sb.region):
				continue
			ci.draw_set_transform(sp, 0, Vector2(k, k) * ssc)
			_smoke(ci, t, sb.id, rn, sb.occ >= 0)
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Войска в поле: игрушечные солдатики цвета страны, шагают в походе
	# несколько отрядов в одном месте стоят рядком, чтобы каждый было видно и можно было выбрать
	var fsc0 := TROOP_SC
	_stacks = {}
	for a in (world.get("armies", []) if layers.armies else []):
		if a.path.is_empty() and int(a.get("battle", -1)) < 0:
			var key := "%d:%d" % [int(a.at), int(a.owner)]
			if not _stacks.has(key):
				_stacks[key] = []
			_stacks[key].append(a.id)
	var spread := {}
	for key in _stacks:
		var ids: Array = _stacks[key]
		if ids.size() < 2:
			continue
		for i in ids.size():
			var col := i % 4
			var row := i / 4
			var cnt := mini(4, ids.size() - row * 4)
			spread[ids[i]] = Vector2((col - (cnt - 1) * 0.5) * 30.0, -row * 30.0) * k * fsc0
	for a in (world.get("armies", []) if layers.armies else []):
		var pos = army_pos(a) + spread.get(a.id, Vector2.ZERO)
		if not view.grow(40 * k).has_point(pos):
			continue
		if a.owner != game.player and not _vis(world["subs"][a.at].region):
			continue
		var n: Dictionary = world["nations"][a.owner]
		var picked: bool = sel_armies.has(a.id)
		var fsc := TROOP_SC
		# войско в бою рисует сама битва; выбрать его можно по-прежнему
		if int(a.get("battle", -1)) >= 0:
			_atok.append({"kind": "army", "id": a.id, "pos": pos, "r": 18.0})
			continue
		ci.draw_set_transform(pos, 0, Vector2(k, k) * fsc)
		var moving: bool = not a.path.is_empty() and not game.paused
		_draw_squad(ci, a, n, picked, moving, t)
		ci.draw_set_transform(pos, 0, Vector2(k, k))
		var txt := "%dк" % a.units
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var rect := Rect2(Vector2(-tw / 2 - 5, 8), Vector2(tw + 10, 16))
		ci.draw_rect(rect, Color("#fff3c4") if picked else Color(1, 0.98, 0.93, 0.95))
		ci.draw_rect(rect, (n.color as Color).darkened(0.25), false, 1.6)
		ci.draw_string(_font, Vector2(-tw / 2, 20.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.12, 0.09, 0.06))
		_atok.append({"kind": "army", "id": a.id, "pos": pos, "r": 18.0})
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if layers.armies:
		_draw_battles(ci, view, z, k, t)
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


## Щелчок колёсика: сразу или плавно (цель копится, если крутить быстро)
func _wheel(factor: float, screen_pos: Vector2) -> void:
	if not smooth_zoom or not UiAnim.on():
		_zt = 0.0
		zoom_at(factor, screen_pos)
		return
	var base := _zt if _zt > 0.0 else camera.zoom.x
	_zt = clampf(base * factor, _min_zoom(), 10.0)
	_za = screen_pos


func _min_zoom() -> float:
	var vs := get_viewport_rect().size
	var ms := map_size()
	return minf(vs.x / ms.x, vs.y / ms.y) * 0.6


## Как zoom_at, но без перерисовки неподвижного слоя (для кадров плавного приближения)
func _zoom_light(factor: float, screen_pos: Vector2) -> void:
	var nz := clampf(camera.zoom.x * factor, _min_zoom(), 10.0)
	var before := _screen_to_world(screen_pos)
	camera.zoom = Vector2(nz, nz)
	var after := _screen_to_world(screen_pos)
	camera.position += before - after
	_clamp()
	queue_redraw()
	_redraw_dyn()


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
	if event is InputEventMouseMotion:
		hover_ms = Time.get_ticks_msec()
		hover_pos = event.position
	if event is InputEventMouseMotion and not _dragging:
		var hr := province_at_screen(event.position)
		if hr != _hover_r:
			_hover_r = hr
			if material:
				(material as ShaderMaterial).set_shader_parameter("hover_region", hr)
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
		# колесико над окном или панелью принадлежит окну: докрутили до края — карта не приближается
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			if get_viewport().gui_get_hovered_control() != null:
				return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_wheel(zoom_step, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_wheel(1.0 / zoom_step, event.position)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			# двойной щелчок по своему отряду — выбрать все отряды, что стоят с ним рядом
			if event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
				var dt := token_at(event.position)
				if not dt.is_empty() and dt.kind == "army" and _own_token(dt):
					armies_boxed.emit(stack_of(int(dt.id)), false)
					_dragging = false
					_redraw_dyn()
					return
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
					# Войска выбраны: нажатие на город с гарнизоном — это приказ идти туда, а не вывод гарнизона
					if sel_armies.size() > 0 and not t2.is_empty() and t2.kind == "garrison":
						t2 = {}
					if not right and not t2.is_empty():
						if t2.kind == "army":
							army_clicked.emit(t2.id)
						else:
							garrison_clicked.emit(t2.id)
					elif event.button_index != MOUSE_BUTTON_MIDDLE:
						last_click_world = _screen_to_world(event.position)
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


func _set_preview(_owner: int, _from: int, _sub: int) -> void:
	# Путь не рисуется, поэтому и не ищем его при каждом движении мыши
	preview = []

func _label(ci: CanvasItem, pos: Vector2, text: String, fs: int, k: float, col: Color, spaced: bool) -> void:
	var t := " ".join(text.split("")) if spaced else text
	var f := _title if spaced else _hand
	if spaced:
		# Прописью красивее: «Степь Ургай», а не «С Т Е П Ь»
		var words: Array = []
		for wd in text.to_lower().split(" "):
			words.append(wd.substr(0, 1).to_upper() + wd.substr(1) if wd.length() > 0 else wd)
		t = " ".join(words)
	fs = int(round(fs * (1.25 if spaced else 1.3)))
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_set_transform(pos, 0, Vector2(k, k))
	ci.draw_string_outline(f, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(1, 0.97, 0.9, 0.6))
	ci.draw_string(f, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Выделить одну провинцию внутри области
func select_sub(sid: int) -> void:
	sel_sub = sid
	if material:
		(material as ShaderMaterial).set_shader_parameter("sel_sub", sid)
	_redraw()


# ---------- Битвы, морские сражения, осады и захват на карте ----------

const KIND_OF := {"militia": "spear", "spear": "spear", "sword": "sword", "archer": "bow", "xbow": "xbow", "lcav": "horse", "hcav": "knight", "eng": "sword"}


## Рода войск стороны: до трёх самых многочисленных, как они выглядят на карте
func _side_kinds(arms: Array) -> Array:
	var tot := {}
	for a in arms:
		var r: Dictionary = game.sim.war.comp(a)
		for k in r:
			var kk: String = KIND_OF.get(k, "spear")
			tot[kk] = float(tot.get(kk, 0.0)) + float(r[k])
	var ks: Array = tot.keys()
	ks.sort_custom(func(x, y): return tot[x] > tot[y])
	if ks.is_empty():
		ks = ["spear"]
	return ks.slice(0, 3)


## Полоса шансов: слева доля первой стороны, справа — второй
func _odds_bar(ci: CanvasItem, c: Vector2, wdt: float, frac: float, ca: Color, cb: Color, left: String, right: String, title: String) -> void:
	var h := 8.0
	var r := Rect2(c - Vector2(wdt / 2, h / 2), Vector2(wdt, h))
	ci.draw_rect(r.grow(1.5), Color(0.08, 0.06, 0.04, 0.85))
	ci.draw_rect(Rect2(r.position, Vector2(wdt * frac, h)), ca)
	ci.draw_rect(Rect2(r.position + Vector2(wdt * frac, 0), Vector2(wdt * (1.0 - frac), h)), cb)
	ci.draw_line(r.position + Vector2(wdt * frac, -2), r.position + Vector2(wdt * frac, h + 2), Color(1, 0.95, 0.75), 1.4)
	ci.draw_rect(r, Color(1, 0.9, 0.6, 0.7), false, 1.0)
	var fs := 11
	if left != "":
		ci.draw_string_outline(_font, r.position + Vector2(0, -3), left, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
		ci.draw_string(_font, r.position + Vector2(0, -3), left, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.97, 0.88))
	if right != "":
		var tw := _font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string_outline(_font, r.position + Vector2(wdt - tw, -3), right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
		ci.draw_string(_font, r.position + Vector2(wdt - tw, -3), right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.97, 0.88))
	if title != "":
		var tw2 := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string_outline(_font, r.position + Vector2(wdt / 2 - tw2 / 2, h + 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
		ci.draw_string(_font, r.position + Vector2(wdt / 2 - tw2 / 2, h + 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.88, 0.5))


func _draw_battles(ci: CanvasItem, view: Rect2, z: float, k: float, t: float) -> void:
	var wr = game.sim.war
	var fsc := TROOP_SC * 1.35
	var lfsc := TROOP_SC * 1.9   # битва на суше крупнее: видно, кто теснит
	var bsc := 1.0
	# сражения на суше
	for b in wr.battles():
		var pos := _sub_pos(int(b.sub))
		if not view.grow(60 * k).has_point(pos):
			continue
		if not _vis(world["subs"][int(b.sub)].region) and int(b.ao) != game.player and int(b.do) != game.player:
			continue
		var from := _sub_pos(int(b.get("from", b.sub)))
		var dir := (pos - from).normalized() if from.distance_to(pos) > 0.1 else Vector2.RIGHT
		if absf(dir.x) < 0.3:
			dir = Vector2(signf(dir.x) if dir.x != 0 else 1.0, 0)
		dir = Vector2(signf(dir.x), 0)
		ci.draw_set_transform(pos, 0, Vector2(k, k) * lfsc)
		var att: Array = wr._side_armies(b, "att")
		var dfn: Array = wr._side_armies(b, "def")
		var terr := String(world["provinces"][int(b.get("pid", world["subs"][int(b.sub)].region))].terrain)
		var wth := String((b.get("info", {}) as Dictionary).get("weather", "clear"))
		# поле боя: местность под войсками (лес, холмы, горы, болото, пески, снег)
		_battle_ground(ci, terr, int(b.id))
		# линия фронта сдвигается к тому, кто проигрывает; у проигравшего лежат павшие
		var chb := float(b.chance) / 100.0
		var push := (chb - 0.5) * 2.0
		var front := -dir.x * -push * 9.0
		_battle_fallen(ci, -dir.x, chb, int(b.hours), int(b.id))
		_battle_fallen(ci, dir.x, 1.0 - chb, int(b.hours), int(b.id) + 7)
		ci.draw_set_transform(pos + Vector2(front * k * lfsc, 0), 0, Vector2(k, k) * lfsc)
		# пыль и дым над схваткой
		for i in 5:
			var ph := fmod(t * 0.6 + i * 0.21, 1.0)
			var dp := Vector2(sin(i * 2.3 + t) * 6.0, -4.0 - ph * 14.0)
			ci.draw_circle(dp, 3.0 + ph * 5.0, Color(0.55, 0.5, 0.42, 0.35 * (1.0 - ph)))
		_draw_side(ci, att, int(b.ao), -dir.x * 1.0, t, 0)
		_draw_side(ci, dfn, int(b.do), dir.x * 1.0, t, 3)
		# искры схватки
		for i in 4:
			var sp := Vector2(sin(t * 9.0 + i * 1.7) * 3.0, -7.0 + cos(t * 7.0 + i) * 3.0)
			if fmod(t * 4.0 + i * 0.37, 1.0) < 0.5:
				ci.draw_circle(sp, 0.9, Color(1, 0.9, 0.4, 0.9))
		ci.draw_set_transform(pos, 0, Vector2(k, k) * lfsc)
		_battle_weather(ci, wth, t)
		ci.draw_set_transform(pos, 0, Vector2(k, k) * bsc)
		var ca: Color = world["nations"][int(b.ao)]["color"]
		var cd: Color = world["nations"][int(b.do)]["color"]
		var ch := float(b.chance) / 100.0
		var left_c := ca if dir.x >= 0 else cd
		var right_c := cd if dir.x >= 0 else ca
		var left_f := ch if dir.x >= 0 else 1.0 - ch
		var ua: int = wr.side_units(b, "att")
		var ud: int = wr.side_units(b, "def")
		var lt := "%d%% · %dк" % [int(round(left_f * 100)), ua if dir.x >= 0 else ud]
		var rt := "%dк · %d%%" % [ud if dir.x >= 0 else ua, int(round((1.0 - left_f) * 100))]
		var wname: String = wr.WEATHER.get(wth, "") if wth != "clear" else ""
		_odds_bar(ci, Vector2(0, -62), 130.0, left_f, left_c, right_c, lt, rt, "")
		var info_txt := "Битва · %s%s · %d ч" % [wr.TERRAIN_RU.get(terr, terr), (" · " + wname) if wname != "" else "", int(b.hours)]
		var itw := _font.get_string_size(info_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		ci.draw_string_outline(_font, Vector2(-itw / 2, -80), info_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
		ci.draw_string(_font, Vector2(-itw / 2, -80), info_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.88, 0.5))
		# кто берёт верх — крупно над полосой
		var lead_txt := "Равный бой"
		var lead_col := Color(1, 0.95, 0.8)
		if absf(chb - 0.5) >= 0.08:
			var lw: int = int(b.ao) if chb > 0.5 else int(b.do)
			lead_txt = "%s %s" % [String(world["nations"][lw].base), "теснит врага" if absf(chb - 0.5) < 0.25 else "побеждает"]
			lead_col = (world["nations"][lw]["color"] as Color).lightened(0.35)
		var lfs := 13
		var ltw := _font.get_string_size(lead_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
		ci.draw_string_outline(_font, Vector2(-ltw / 2, -95), lead_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, 4, Color(0, 0, 0, 0.85))
		ci.draw_string(_font, Vector2(-ltw / 2, -95), lead_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, lead_col)
		Flags.draw(ci, world, int(b.ao) if dir.x >= 0 else int(b.do), Rect2(Vector2(-81, -66), Vector2(12, 8)))
		Flags.draw(ci, world, int(b.do) if dir.x >= 0 else int(b.ao), Rect2(Vector2(69, -66), Vector2(12, 8)))
	# морские сражения
	for s in wr.sea_battles():
		var pos2 := Vector2(float(s.x) + 0.5, float(s.y) + 0.5) * CELL
		if not view.grow(60 * k).has_point(pos2):
			continue
		ci.draw_set_transform(pos2, 0, Vector2(k, k) * fsc)
		_draw_fleet(ci, int(s.a), float(s.ka), -1.0, t)
		_draw_fleet(ci, int(s.b), float(s.kb), 1.0, t)
		# огненные стрелы и всплески
		for i in 3:
			var ph2 := fmod(t * 1.2 + i * 0.33, 1.0)
			var from2 := Vector2(-14, -8)
			var to2 := Vector2(14, -6)
			if i % 2 == 1:
				var tmp := from2
				from2 = to2
				to2 = tmp
			var p2 := from2.lerp(to2, ph2) + Vector2(0, -sin(ph2 * PI) * 9.0)
			ci.draw_circle(p2, 1.0, Color(1, 0.6, 0.2, 0.95))
			if ph2 > 0.85:
				ci.draw_arc(to2 + Vector2(0, 5), 2.0 + (ph2 - 0.85) * 20.0, 0, TAU, 12, Color(0.9, 0.95, 1, 0.7), 0.8)
		ci.draw_set_transform(pos2, 0, Vector2(k, k) * bsc)
		var ca2: Color = world["nations"][int(s.a)]["color"]
		var cb2: Color = world["nations"][int(s.b)]["color"]
		var ch2 := float(s.chance) / 100.0
		_odds_bar(ci, Vector2(0, -40), 120.0, ch2, ca2, cb2, "%d%% · %d кор." % [int(round(ch2 * 100)), int(ceil(float(s.ka)))], "%d кор. · %d%%" % [int(ceil(float(s.kb))), int(round((1.0 - ch2) * 100))], "Морской бой · %d ч" % int(s.hours))
	# осады: полоса — насколько город близок к падению; камни и стрелы летят в город
	for k2 in wr.D.get("sieges", {}):
		var sg: Dictionary = wr.D.sieges[k2]
		var p: Dictionary = world["provinces"][int(sg.pid)]
		var cpos := _sub_pos(p.city)
		if not view.grow(60 * k).has_point(cpos) or not _vis(p.id) and int(sg.owner) != game.player and p.owner != game.player:
			continue
		ci.draw_set_transform(cpos, 0, Vector2(k, k) * fsc)
		var heavy := false
		for e in sg.get("equip", {}):
			if float(sg.equip[e]) >= 1.0:
				heavy = true
		for i in 3:
			var ph3 := fmod(t * (0.6 if heavy else 1.4) + i * 0.33, 1.0)
			var src := Vector2(-26 + i * 6, 6)
			var dst := Vector2(-2 + i * 3, -6)
			var pp := src.lerp(dst, ph3) + Vector2(0, -sin(ph3 * PI) * (16.0 if heavy else 8.0))
			if heavy:
				ci.draw_circle(pp, 1.6, Color(0.35, 0.32, 0.3))
				if ph3 > 0.9:
					ci.draw_circle(dst, 3.0, Color(0.6, 0.55, 0.5, 0.6))
			else:
				var dv := (dst - src).normalized()
				ci.draw_line(pp, pp + dv * 3.0, Color(0.2, 0.15, 0.1), 0.8)
		ci.draw_set_transform(cpos, 0, Vector2(k, k) * bsc)
		var prog: float = wr.siege_progress(int(sg.pid))
		var oc: Color = world["nations"][int(sg.owner)]["color"]
		var dc: Color = world["nations"][p.owner]["color"] if p.owner >= 0 else Color("#8b7d5a")
		_odds_bar(ci, Vector2(0, -46), 110.0, prog, oc, dc.darkened(0.3), "осада: город падёт на %d%%" % int(prog * 100), "", "хлеба на %d дн. · %d дн. осады" % [int(sg.food), int(sg.days)])
	# захват области: какая доля поселений уже в чужих руках
	if z >= 1.2:
		var oc2 = game.sim.occup
		for p in world["provinces"]:
			if p.owner < 0 or int(world["subs"][p.city].occ) >= 0:
				continue
			var lost: float = oc2.control_lost(p)
			if lost <= 0.0:
				continue
			var cp2 := _sub_pos(p.city)
			if not view.grow(40 * k).has_point(cp2) or not _vis(p.id):
				continue
			var by := -1
			for sid in p.subs:
				if int(world["subs"][sid].occ) >= 0:
					by = int(world["subs"][sid].occ)
			ci.draw_set_transform(cp2, 0, Vector2(k, k))
			_odds_bar(ci, Vector2(0, 30), 80.0, lost, world["nations"][by]["color"] if by >= 0 else Color.RED, (world["nations"][p.owner]["color"] as Color).darkened(0.2), "захвачено %d%%" % int(lost * 100), "", "")
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Земля под битвой: овал местности с приметами — деревья, холмы, скалы, кочки, барханы, снег
func _battle_ground(ci: CanvasItem, terr: String, seed: int) -> void:
	var cols := {"plains": Color("#8fa65a"), "steppe": Color("#b9ae6a"), "forest": Color("#4f7a3c"), "taiga": Color("#46684a"),
		"hills": Color("#9a9a5e"), "mountains": Color("#8d8a80"), "desert": Color("#d8bf82"), "tundra": Color("#b7c0b0"),
		"jungle": Color("#3f7a3a"), "swamp": Color("#5f7452")}
	var gc: Color = cols.get(terr, Color("#8fa65a"))
	ci.draw_colored_polygon(_ell(Vector2(0, 1), 44, 15, 32), Color(gc.r, gc.g, gc.b, 0.0).lerp(gc, 0.35))
	ci.draw_colored_polygon(_ell(Vector2(0, 1), 38, 12, 32), Color(gc.r, gc.g, gc.b, 0.75))
	ci.draw_polyline(_ell(Vector2(0, 1), 38, 12, 32) + PackedVector2Array([Vector2(38, 1)]), gc.darkened(0.35), 0.8, true)
	var rnd := func(i: int) -> float: return fmod(absf(sin(float(seed * 31 + i) * 12.9898) * 43758.5453), 1.0)
	for i in 9:
		var ang: float = rnd.call(i) * TAU
		var rr: float = 0.55 + rnd.call(i + 50) * 0.4
		var o := Vector2(cos(ang) * 36.0 * rr, 1.0 + sin(ang) * 11.0 * rr)
		if absf(o.x) < 8.0:
			continue
		match terr:
			"forest", "jungle":
				ci.draw_line(o, o + Vector2(0, -3), Color("#4a3320"), 1.0)
				ci.draw_circle(o + Vector2(0, -5), 3.2, gc.darkened(0.25))
				ci.draw_circle(o + Vector2(-0.8, -5.8), 1.4, gc.lightened(0.15))
			"taiga":
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-3, 0), o + Vector2(0, -8), o + Vector2(3, 0)]), gc.darkened(0.35))
			"hills":
				ci.draw_colored_polygon(_ell(o, 6, 3, 12).slice(6, 12) + PackedVector2Array([o + Vector2(6, 0)]), gc.darkened(0.2))
			"mountains":
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-5, 1), o + Vector2(-0.5, -7), o + Vector2(4.5, 1)]), Color("#6d6a62"))
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-2, -4), o + Vector2(-0.5, -7), o + Vector2(1.2, -4)]), Color("#eeeeea"))
			"swamp":
				ci.draw_colored_polygon(_ell(o, 4, 1.5, 10), Color("#3d5a66"))
				ci.draw_line(o + Vector2(2, 0), o + Vector2(2.6, -4), Color("#556b2f"), 0.8)
			"desert":
				ci.draw_arc(o + Vector2(0, 3), 6.0, PI * 1.15, PI * 1.85, 8, gc.darkened(0.2), 1.2, true)
			"tundra":
				ci.draw_circle(o, 1.6, Color("#f4f6f8"))
			_:
				ci.draw_line(o, o + Vector2(-1, -3), gc.darkened(0.3), 0.8)
				ci.draw_line(o + Vector2(1.5, 0), o + Vector2(2.2, -2.5), gc.darkened(0.3), 0.8)


## Павшие на стороне side: чем хуже идут дела у стороны и чем дольше бой, тем их больше
func _battle_fallen(ci: CanvasItem, side: float, share: float, hours: int, seed: int) -> void:
	var n := clampi(int((1.0 - share) * 2.0 + hours / 6), 0, 7)
	for i in n:
		var x := side * (10.0 + fmod(float(seed * 17 + i * 23), 22.0))
		var y := 3.0 + fmod(float(seed * 7 + i * 11), 7.0) - 2.0
		var o := Vector2(x, y)
		ci.draw_line(o + Vector2(-2.5, 0), o + Vector2(2.5, 0.5), Color(0.32, 0.26, 0.2, 0.85), 1.4)
		ci.draw_circle(o + Vector2(3.0, 0.3), 0.9, Color(0.82, 0.68, 0.52, 0.85))
		if i % 3 == 0:
			ci.draw_line(o + Vector2(-1, -2), o + Vector2(1.5, 1.5), Color(0.25, 0.22, 0.2, 0.8), 0.6)


## Погода над полем боя: дождь, снег, туман, зной
func _battle_weather(ci: CanvasItem, wth: String, t: float) -> void:
	match wth:
		"rain":
			for i in 14:
				var x := fmod(i * 7.3 + t * 30.0, 70.0) - 35.0
				var y := fmod(i * 5.1 + t * 60.0, 34.0) - 30.0
				ci.draw_line(Vector2(x, y), Vector2(x - 1.2, y + 4.0), Color(0.75, 0.82, 0.95, 0.55), 0.7)
		"snow":
			for i in 14:
				var x := fmod(i * 7.3 + sin(t + i) * 3.0, 70.0) - 35.0
				var y := fmod(i * 5.1 + t * 10.0, 34.0) - 30.0
				ci.draw_circle(Vector2(x, y), 0.9, Color(1, 1, 1, 0.85))
		"fog":
			for i in 3:
				var x := sin(t * 0.3 + i * 2.0) * 10.0
				ci.draw_colored_polygon(_ell(Vector2(x, -6.0 - i * 5.0), 34.0, 4.0, 16), Color(0.9, 0.9, 0.92, 0.22))
		"heat":
			for i in 4:
				var y := -18.0 - i * 4.0 + sin(t * 2.0 + i) * 1.0
				ci.draw_line(Vector2(-26, y), Vector2(26, y), Color(1, 0.85, 0.5, 0.12), 1.2)


## Одна сторона боя: до трёх бойцов её родов войск; side — с какой стороны от центра (−1 слева)
func _draw_side(ci: CanvasItem, arms: Array, owner: int, side: float, t: float, seed: int) -> void:
	if arms.is_empty():
		return
	var units := 0
	for a in arms:
		units += int(a.units)
	var kinds := _side_kinds(arms)
	var n := clampi(1 + units / 8, 1, 3)
	var face_left := side > 0
	for i in n:
		var kind: String = kinds[i % kinds.size()]
		var lunge := sin(t * 6.0 + float(i + seed) * 1.3) * 1.6
		var o := Vector2(side * (9.0 + i * 7.0) - side * lunge, (i % 2) * 4.0 - 2.0)
		var fr := (int(t * 8.0 + i + seed) % 4) if troop_anim else 0
		var tex: Texture2D = PixelTroops.frame(world, owner, kind, fr)
		var sz := PixelTroops.draw_size(tex, kind, 26.0)
		ci.draw_colored_polygon(_ell(o + Vector2(1, 0.6), sz.x * 0.34, 1.6, 12), Color(0.05, 0.04, 0.02, 0.4))
		var r := Rect2(o - Vector2(sz.x / 2, sz.y - 1.0), sz)
		if face_left:
			r = Rect2(r.position + Vector2(sz.x, 0), Vector2(-sz.x, sz.y))
		ci.draw_texture_rect(tex, r, false)
		# лучники и арбалетчики стреляют через поле
		if kind == "bow" or kind == "xbow":
			var ph := fmod(t * 1.6 + i * 0.4, 1.0)
			var a0 := o + Vector2(0, -sz.y * 0.6)
			var a1 := Vector2(-side * 10.0, -6.0)
			var ap := a0.lerp(a1, ph) + Vector2(0, -sin(ph * PI) * 10.0)
			var dv := (a1 - a0).normalized()
			ci.draw_line(ap, ap + dv * 3.2, Color(0.2, 0.14, 0.08), 0.8)
	# знамя стороны
	var bp := Vector2(side * 26.0, 0)
	ci.draw_line(bp, bp + Vector2(0, -24), Color("#4a3320"), 1.0)
	Flags.draw(ci, world, owner, Rect2(bp + Vector2(0.5 + sin(t * 3.0 + seed) * 0.6, -23.5), Vector2(10, 6.6)))


## Корабли флота в бою: качаются на волнах
func _draw_fleet(ci: CanvasItem, owner: int, k: float, side: float, t: float) -> void:
	var sfx := PixelTroops.suffix(PixelTroops.style_of(world["nations"][owner]))
	var flip := side < 0
	var nm := "ships%s_2" % sfx
	if not _art(nm):
		nm = "ships_2"
	var tex := _art(nm + ("_m" if side > 0 else ""))
	var n := clampi(1 + int(k / 6.0), 1, 3)
	for i in n:
		var o := Vector2(side * (12.0 + i * 9.0), (i % 2) * 5.0 - 2.0 + sin(t * 2.0 + i + side) * 1.2)
		if tex:
			var hh := 18.0
			var sz := Vector2(tex.get_width(), tex.get_height()) * (hh / float(tex.get_height()))
			var r := Rect2(o - Vector2(sz.x / 2, sz.y * 0.8), sz)
			ci.draw_texture_rect(tex, r, false)
			var _f = flip
		else:
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-7, 0), o + Vector2(7, 0), o + Vector2(5, 3), o + Vector2(-5, 3)]), Color(0.4, 0.26, 0.14))
		ci.draw_arc(o + Vector2(0, 3), 6.0, 0.2, PI - 0.2, 10, Color(0.95, 0.97, 1.0, 0.5), 0.8)
	var bp := Vector2(side * 36.0, -2)
	Flags.draw(ci, world, owner, Rect2(bp + Vector2(0, -16), Vector2(10, 6.6)))


func _sub_pos(sid: int) -> Vector2:
	var sb: Dictionary = world["subs"][sid]
	return Vector2(sb.x + 0.5, sb.y + 0.5) * CELL


var _stacks := {}


## Все отряды, стоящие в одном месте с этим (тот же хозяин и то же поселение)
func stack_of(aid: int) -> Array:
	for key in _stacks:
		if _stacks[key].has(aid):
			return _stacks[key]
	return [aid]


func army_pos(a: Dictionary) -> Vector2:
	var p0 := _sub_pos(a.at)
	if a.path.is_empty():
		# стоит в той точке земли, куда его поставили
		if a.has("spot"):
			var sp: Array = a.spot
			return Vector2(float(sp[0]), float(sp[1]))
		return p0
	if a.has("from_spot"):
		var fs: Array = a.from_spot
		p0 = Vector2(float(fs[0]), float(fs[1]))
	if a.get("halt", false):
		return p0.lerp(_sub_pos(a.path[0]), clampf(float(a.prog) / maxf(1.0, float(a.edge)), 0.0, 1.0))
	var f := clampf((float(a.prog) + game.hour_fraction()) / maxf(1.0, float(a.edge)), 0.0, 1.0)
	return p0.lerp(_sub_pos(a.path[0]), f)


func _view_rect() -> Rect2:
	var vs := get_viewport_rect().size / camera.zoom.x
	return Rect2(camera.position - vs / 2, vs)


func _dashed(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float, dash: float) -> void:
	# штрихи вдоль всей ломаной: копим длину и рисуем отрезки пачкой
	var segs := PackedVector2Array()
	var on := true
	var left := dash
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var L := a.distance_to(b)
		var pos := 0.0
		while pos < L:
			var step := minf(left, L - pos)
			if on:
				segs.append(a.lerp(b, pos / L))
				segs.append(a.lerp(b, (pos + step) / L))
			pos += step
			left -= step
			if left <= 0.0001:
				on = not on
				left = dash
	if segs.size() >= 2:
		ci.draw_multiline(segs, col, width, true)


## Объёмная фигурка войска, как в браузерной версии: шахматная пешка с оружием рода войск
## (мечник, копейщик, лучник, арбалетчик) или шахматный конь для конницы
func _troop_kind(a: Dictionary) -> String:
	if game and game.sim.war and a.has("regs"):
		return game.sim.war.main_kind(a)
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


func _draw_pawn(ci: CanvasItem, col: Color, picked: bool, kind := "sword", owner := -1) -> void:
	if kind == "knight":
		kind = "horse"
	_draw_pawn_body(ci, col, picked, kind)
	if owner < 0:
		return
	var n: Dictionary = world["nations"][owner]
	var cult: String = n.get("culture", _default_culture(n))
	if kind != "horse":
		_troop_headgear(ci, cult, col)
		_troop_shield(ci, owner, col)
	else:
		_rider(ci, cult, col, owner)
	# Знамя страны за фигуркой: у каждой страны своё
	ci.draw_line(Vector2(-8.5, 1), Vector2(-8.5, -31), Color("#4a3320"), 1.1)
	ci.draw_circle(Vector2(-8.5, -31.5), 1.0, Color("#e5b83a"))
	Flags.draw(ci, world, owner, Rect2(Vector2(-8.0, -30.5), Vector2(10.5, 7)))


func _default_culture(n: Dictionary) -> String:
	match n.gov:
		"tribes":
			return "steppe"
		"theocracy":
			return "priest"
		"republic":
			return "republic"
	return "west"


## Шлем или убор на голове пешки: по народу страны
func _troop_headgear(ci: CanvasItem, cult: String, col: Color) -> void:
	var steel := Color("#c9ced6")
	var dark := Color(0.1, 0.08, 0.05, 0.9)
	var h := Vector2(0, -16.4)
	match cult:
		"west", "republic":
			# Закрытый шлем рыцаря с прорезью
			var hp := PackedVector2Array([h + Vector2(-3.9, 2.2), h + Vector2(-3.9, -2.4), h + Vector2(-2.6, -4.2), h + Vector2(2.6, -4.2), h + Vector2(3.9, -2.4), h + Vector2(3.9, 2.2)])
			ci.draw_polygon(hp, PackedColorArray([steel.lightened(0.3), steel.lightened(0.3), steel, steel, steel.darkened(0.35), steel.darkened(0.35)]))
			ci.draw_polyline(hp + PackedVector2Array([hp[0]]), dark, 0.7, true)
			ci.draw_line(h + Vector2(-2.8, -0.6), h + Vector2(2.8, -0.6), dark, 0.9)
			ci.draw_line(h + Vector2(0, -4.2), h + Vector2(0, -6.5), col, 1.6)
		"tsar":
			# Остроконечный шлем
			var hp2 := PackedVector2Array([h + Vector2(-4.0, 0.5), h + Vector2(0, -7.5), h + Vector2(4.0, 0.5)])
			ci.draw_polygon(hp2, PackedColorArray([steel.lightened(0.3), steel, steel.darkened(0.35)]))
			ci.draw_polyline(hp2 + PackedVector2Array([hp2[0]]), dark, 0.7, true)
			ci.draw_line(h + Vector2(-4.2, 0.6), h + Vector2(4.2, 0.6), Color("#e5b83a"), 1.0)
		"north", "highland":
			# Круглый шлем с наносником
			ci.draw_colored_polygon(_ell(h + Vector2(0, -0.6), 4.2, 3.6, 16).slice(8, 16) + PackedVector2Array([h + Vector2(4.2, -0.6)]), steel)
			ci.draw_arc(h + Vector2(0, -0.6), 4.2, PI, TAU, 12, dark, 0.7, true)
			ci.draw_line(h + Vector2(0, -0.6), h + Vector2(0, 2.4), steel.darkened(0.2), 1.1)
			if cult == "highland":
				ci.draw_line(h + Vector2(-4.4, 0), h + Vector2(4.4, 0), Color("#2f6b3a"), 1.2)
		"steppe":
			# Меховая шапка
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-4.2, 0), h + Vector2(-1.5, -6.5), h + Vector2(1.5, -6.5), h + Vector2(4.2, 0)]), col.darkened(0.25))
			ci.draw_rect(Rect2(h + Vector2(-4.6, -1.0), Vector2(9.2, 2.4)), Color("#8a6a42"))
		"sultan":
			# Чалма
			ci.draw_colored_polygon(_ell(h + Vector2(0, -2.2), 4.6, 3.2, 16), Color("#f2ece0"))
			ci.draw_arc(h + Vector2(0, -2.2), 4.6, 0, TAU, 16, dark, 0.6, true)
			ci.draw_circle(h + Vector2(0, -2.6), 0.9, Color("#c0263a"))
		"priest", "priest_south":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-3.6, 0), h + Vector2(-2.2, -7), h + Vector2(2.2, -7), h + Vector2(3.6, 0)]), Color("#f4eedc"))
			ci.draw_line(h + Vector2(-3.6, -0.4), h + Vector2(3.6, -0.4), Color("#e5b83a"), 1.0)
		"ashur":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-3.8, 0), h + Vector2(-3.0, -7), h + Vector2(3.0, -7), h + Vector2(3.8, 0)]), Color("#d9a520"))
			for t in 3:
				ci.draw_line(h + Vector2(-3.3, -1.8 - t * 1.8), h + Vector2(3.3, -1.8 - t * 1.8), Color("#7a5a14"), 0.6)
		"jungle":
			for t in 3:
				var a := -PI / 2 + (t - 1) * 0.45
				ci.draw_line(h + Vector2(0, -3), h + Vector2(cos(a), sin(a)) * 8.5 + Vector2(0, -3), [Color("#c0263a"), Color("#e5b83a"), Color("#2f8f4a")][t], 1.6)


## Щит на пешке: цвета флага страны
func _troop_shield(ci: CanvasItem, owner: int, col: Color) -> void:
	var sh: Array = Flags.shapes(world, owner)
	var c2: Color = sh[1].c if sh.size() > 1 else col.lightened(0.5)
	var pts := PackedVector2Array([Vector2(-7.2, -11.5), Vector2(-2.6, -11.5), Vector2(-2.6, -7.5), Vector2(-4.9, -4.2), Vector2(-7.2, -7.5)])
	ci.draw_colored_polygon(pts, col.lightened(0.1))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-4.9, -11.5), Vector2(-2.6, -11.5), Vector2(-2.6, -7.5), Vector2(-4.9, -4.2)]), c2)
	ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.1, 0.08, 0.05, 0.95), 0.8, true)


## Конница: попона в цветах флага, султан на голове коня и копьё
func _rider(ci: CanvasItem, cult: String, col: Color, owner: int) -> void:
	var sh: Array = Flags.shapes(world, owner)
	var c2: Color = sh[1].c if sh.size() > 1 else col.lightened(0.5)
	var cloth := PackedVector2Array([Vector2(-4.6, -9.5), Vector2(1.9, -10.2), Vector2(3.0, -6.3), Vector2(-4.4, -5.6)])
	ci.draw_colored_polygon(cloth, c2)
	ci.draw_polyline(cloth + PackedVector2Array([cloth[0]]), Color(0.1, 0.08, 0.05, 0.9), 0.6, true)
	var plume := Color("#c0263a") if cult in ["west", "tsar", "republic"] else (Color("#f2ece0") if cult == "sultan" else col.lightened(0.4))
	ci.draw_line(Vector2(0.5, -22), Vector2(-1.8, -26.5), plume, 1.8)
	ci.draw_line(Vector2(4.5, -15), Vector2(10, -33), Color("#5a3d22"), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(9.2, -32.5), Vector2(10.6, -36.8), Vector2(11, -32.2)]), Color("#d3d8df"))


func _draw_pawn_body(ci: CanvasItem, col: Color, picked: bool, kind := "sword") -> void:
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


## Объёмный домик: стена спереди, стена сбоку в тени, двускатная крыша цвета страны
func _house(ci: CanvasItem, o: Vector2, w: float, h: float, roof: Color, wall := Color("#efe4cc")) -> void:
	var d := w * 0.55                       # глубина дома на виде сверху-сбоку
	var dv := Vector2(d * 0.7, -d * 0.45)
	var line := Color(0.15, 0.1, 0.06, 0.85)
	# тень на земле
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-w / 2 + 1.5, 1.2), o + Vector2(w / 2 + 1.5, 1.2), o + Vector2(w / 2, 0) + dv + Vector2(2, 1), o + Vector2(-w / 2, 0) + dv + Vector2(2, 1)]), Color(0.05, 0.04, 0.02, 0.28))
	# боковая стена
	var side := PackedVector2Array([o + Vector2(w / 2, 0), o + Vector2(w / 2, 0) + dv, o + Vector2(w / 2, -h) + dv, o + Vector2(w / 2, -h)])
	ci.draw_colored_polygon(side, wall.darkened(0.3))
	# передняя стена с дверью
	ci.draw_rect(Rect2(o + Vector2(-w / 2, -h), Vector2(w, h)), wall)
	ci.draw_rect(Rect2(o + Vector2(-w * 0.12, -h * 0.55), Vector2(w * 0.24, h * 0.55)), Color("#6a4a2a"))
	# крыша: фронтон и скат
	var top := o + Vector2(0, -h - w * 0.45)
	var gable := PackedVector2Array([o + Vector2(-w / 2 - 0.6, -h), top, o + Vector2(w / 2 + 0.6, -h)])
	ci.draw_colored_polygon(gable, roof.lightened(0.12))
	var slope := PackedVector2Array([top, top + dv, o + Vector2(w / 2 + 0.6, -h) + dv, o + Vector2(w / 2 + 0.6, -h)])
	ci.draw_colored_polygon(slope, roof.darkened(0.22))
	ci.draw_polyline(PackedVector2Array([o + Vector2(-w / 2 - 0.6, -h), top, top + dv, o + Vector2(w / 2 + 0.6, -h) + dv]), line, 0.7, true)
	ci.draw_polyline(PackedVector2Array([o + Vector2(-w / 2, 0), o + Vector2(w / 2, 0), o + Vector2(w / 2, 0) + dv]), line, 0.6, true)


## Разрушенный дом: обломки стен и обгорелые балки
func _ruined(ci: CanvasItem, o: Vector2, w: float, h: float) -> void:
	ci.draw_colored_polygon(_ell(o + Vector2(1, 0.8), w * 0.7, w * 0.25, 12), Color(0.08, 0.06, 0.04, 0.4))
	var wall := Color("#a89c86")
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-w / 2, 0), o + Vector2(-w / 2, -h * 0.75), o + Vector2(-w * 0.15, -h * 0.4),
		o + Vector2(w * 0.1, -h * 0.85), o + Vector2(w / 2, -h * 0.3), o + Vector2(w / 2, 0)]), wall)
	ci.draw_line(o + Vector2(-w * 0.4, -h * 0.7), o + Vector2(w * 0.35, -h * 1.15), Color("#2a1d12"), 0.9)
	ci.draw_line(o + Vector2(-w * 0.1, -h * 0.9), o + Vector2(w * 0.45, -h * 0.5), Color("#2a1d12"), 0.9)
	ci.draw_colored_polygon(_ell(o + Vector2(0, -0.3), w * 0.45, w * 0.14, 10), Color(0.12, 0.09, 0.06, 0.7))


## Круглая башня: цилиндр со светом слева и конусная крыша
func _tower(ci: CanvasItem, o: Vector2, r: float, h: float, roof: Color) -> void:
	var stone := Color("#e6dccb")
	ci.draw_colored_polygon(_ell(o + Vector2(1.5, 1), r + 1, r * 0.45, 14), Color(0.05, 0.04, 0.02, 0.3))
	var body := PackedVector2Array([o + Vector2(-r, 0), o + Vector2(-r, -h), o + Vector2(r, -h), o + Vector2(r, 0)])
	ci.draw_polygon(body, PackedColorArray([stone.lightened(0.15), stone.lightened(0.15), stone.darkened(0.35), stone.darkened(0.35)]))
	ci.draw_colored_polygon(_ell(o, r, r * 0.4, 14), stone.darkened(0.2))
	for t in 3:
		ci.draw_rect(Rect2(o + Vector2(-r + t * r * 0.8, -h - 1.6), Vector2(r * 0.45, 1.6)), stone)
	var cone := PackedVector2Array([o + Vector2(-r - 0.8, -h - 1.4), o + Vector2(0, -h - r * 2.6), o + Vector2(r + 0.8, -h - 1.4)])
	ci.draw_polygon(cone, PackedColorArray([roof.lightened(0.15), roof, roof.darkened(0.3)]))
	ci.draw_polyline(cone + PackedVector2Array([cone[0]]), Color(0.15, 0.1, 0.06, 0.85), 0.7, true)
	ci.draw_rect(Rect2(o + Vector2(-0.6, -h * 0.65), Vector2(1.2, 2.2)), Color("#3a2a1a"))


## Стена с зубцами вокруг города, полукругом спереди
func _wall_ring(ci: CanvasItem, r: float, levels: int) -> void:
	var stone := Color("#d8ccb4")
	var hw := 2.2 + levels * 0.8
	var pts_top := PackedVector2Array()
	var pts_bot := PackedVector2Array()
	for i in 17:
		var a := PI * i / 16.0
		var p := Vector2(cos(a) * r, sin(a) * r * 0.45)
		pts_bot.append(p)
		pts_top.append(p + Vector2(0, -hw))
	var band := pts_top.duplicate()
	var rev := pts_bot.duplicate()
	rev.reverse()
	band.append_array(rev)
	ci.draw_colored_polygon(band, stone.darkened(0.18))
	ci.draw_polyline(pts_top, stone.lightened(0.2), 1.0, true)
	for i in range(0, 17, 2):
		ci.draw_rect(Rect2(pts_top[i] + Vector2(-0.9, -1.6), Vector2(1.8, 1.6)), stone)
	ci.draw_polyline(pts_bot, Color(0.15, 0.1, 0.06, 0.8), 0.7, true)


static var _art_cache := {}


## Картинка из res://art (поселения, постройки из Canva); null, если её нет
static func _art(name: String) -> Texture2D:
	if _art_cache.has(name):
		return _art_cache[name]
	# «_m» в конце — зеркальная копия (зеркалить при рисовании нельзя: часть видеокарт тогда не рисует картинку)
	if name.ends_with("_m"):
		var base := _art(name.substr(0, name.length() - 2))
		var mt: Texture2D = null
		if base:
			var mi: Image = base.get_image()
			if mi.has_mipmaps():
				mi.clear_mipmaps()
			mi.flip_x()
			mi.generate_mipmaps()
			mt = ImageTexture.create_from_image(mi)
		_art_cache[name] = mt
		return mt
	var path := "res://art/%s.png" % name
	# рисунки игрока: войска, флот и караваны лежат в art/units и заменяют прежние
	if ResourceLoader.exists("res://art/units/%s.png" % name):
		path = "res://art/units/%s.png" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		var img: Image = (load(path) as Texture2D).get_image()
		if img:
			img.decompress()
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_art_cache[name] = t
	return t


## Шевроны вдоль пути: одинаковый шаг на экране, медленно бегут вперёд
func _chevrons(ci: CanvasItem, pts: PackedVector2Array, k: float, bright: bool, t: float) -> void:
	var step := 15.0 * k
	var sz := 3.6 * k
	var col := Color(1.0, 0.86, 0.35, 0.95 if bright else 0.6)
	var dark := Color(0.08, 0.05, 0.02, 0.55 if bright else 0.35)
	var offset := fmod(t * 9.0 * k, step)
	var left := offset
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var d := (b - a) / seg
		var nrm := Vector2(-d.y, d.x)
		var pos := left
		while pos < seg:
			var c := a + d * pos
			# не рисуем у самого войска
			if i > 0 or pos > step * 0.8:
				var tip := c + d * sz * 0.6
				var arm1 := c - d * sz * 0.5 + nrm * sz * 0.75
				var arm2 := c - d * sz * 0.5 - nrm * sz * 0.75
				ci.draw_polyline(PackedVector2Array([arm1, tip, arm2]), dark, 2.6 * k, true)
				ci.draw_polyline(PackedVector2Array([arm1, tip, arm2]), col, 1.3 * k, true)
			pos += step
		left = pos - seg
	var end := pts[pts.size() - 1]
	ci.draw_circle(end, 3.2 * k, dark)
	ci.draw_circle(end, 2.2 * k, col)


## Корабли у причала: рыбацкая пристань — лодка, торговый порт — когг, военный порт — галера и большой корабль
func _draw_docked(ci: CanvasItem, sb: Dictionary, lscale: float) -> void:
	var b: Array = sb.get("bld", [])
	var ships: Array = []
	if b.has("fishery"):
		ships.append(0)
	if b.has("trade_port"):
		ships.append(1)
	if b.has("war_port"):
		ships.append(2)
		if sb.kind == "city":
			ships.append(3)
	if ships.is_empty():
		return
	if not sb.has("sea_dir"):
		sb.sea_dir = _sea_dir(sb)
	var sv: Vector2 = sb.sea_dir
	if sv == Vector2.ZERO:
		return
	var d := sv.normalized()
	# до воды и чуть дальше от берега, в единицах рисунка поселения
	var base := (sv + d * 2.5) * CELL / lscale
	var sfx := ""
	var own := _owner_of(sb.region)
	if own >= 0:
		sfx = PixelTroops.suffix(PixelTroops.style_of(world["nations"][own]))
	for i in ships.size():
		var tex := _art("ships%s_%d" % [sfx, ships[i]])
		if not tex:
			tex = _art("ships_%d" % ships[i])
		if not tex:
			continue
		# рисунки игрока вдвое крупнее прежних
		var sc := 0.21 if ResourceLoader.exists("res://art/units/ships%s_%d.png" % [sfx, ships[i]]) or ResourceLoader.exists("res://art/units/ships_%d.png" % ships[i]) else 0.42
		var sz := Vector2(tex.get_width(), tex.get_height()) * sc
		var o: Vector2 = base + d * (i * 6.0) + Vector2(d.y, -d.x) * (i - (ships.size() - 1) / 2.0) * 10.0
		# корабль только на воде: если попал на берег, отводим его дальше от суши
		var on_water := false
		for _t in 10:
			var wc := Vector2(sb.x, sb.y) + o * lscale / CELL
			var wi := int(round(wc.y)) * int(world["W"]) + int(round(wc.x))
			if wi >= 0 and wi < world["prov_of"].size() and world["prov_of"][wi] < 0:
				on_water = true
				break
			o += d * CELL / lscale
		if not on_water:
			continue
		var r := Rect2(o - Vector2(sz.x / 2, sz.y * 0.85), sz)
		if d.x < 0:
			r = Rect2(r.position, Vector2(-sz.x, sz.y))
		ci.draw_colored_polygon(_ell(o + Vector2(0, 0.5), sz.x * 0.45, 2.2, 12), Color(0.9, 0.95, 1.0, 0.35))
		ci.draw_texture_rect(tex, r, false)


## В какую сторону от поселения ближайшее море (в клетках карты), Vector2.ZERO — моря рядом нет
func _sea_dir(sb: Dictionary) -> Vector2:
	var W: int = world["W"]
	var H: int = world["H"]
	var po: PackedInt32Array = world["prov_of"]
	var lake = world.get("lake_id", PackedInt32Array())
	var best := Vector2.ZERO
	var best_d := INF
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var x: int = sb.x + dx
			var y: int = sb.y + dy
			if x < 0 or y < 0 or x >= W or y >= H:
				continue
			var i := y * W + x
			if po[i] >= 0 or (lake.size() == W * H and lake[i] >= 0):
				continue
			var dd := float(dx * dx + dy * dy)
			if dd < best_d:
				best_d = dd
				best = Vector2(dx, dy)
	return best if best_d < INF else Vector2.ZERO


## Постройки вокруг поселения: чем больше построено, тем шире разрастается город
func _draw_blds(ci: CanvasItem, sb: Dictionary, p: Dictionary) -> void:
	# Стены видны у самого города, а пристани и порты — кораблями у берега
	var docks: bool = _art("ships_0") != null and sb.get("coast", false)
	var list: Array = sb.get("bld", []).filter(func(b): return b != "wall_wood" and b != "wall_stone" \
		and not (docks and b in ["fishery", "trade_port", "war_port"]) and (layers.castles or not (b in ["castle", "fortress"])) \
		and (layers.ports or not (b in ["fishery", "trade_port", "war_port", "shipyard"])))
	var cons = sb.get("cons")
	var n := list.size() + (1 if cons else 0)
	if n == 0:
		return
	var city: bool = sb.kind == "city"
	var rx := 30.0 if city else 18.0
	var ry := 15.0 if city else 10.0
	var roof: Color = world["nations"][p.owner]["color"] if p.owner >= 0 else Color("#8b7d5a")
	var spots: Array = []
	for i in n:
		# по дуге снизу и по бокам, ближние рисуются позже
		var a := PI * 0.5 + (i - (n - 1) / 2.0) * (2.6 / maxf(1.0, n - 1.0) if n > 1 else 0.0)
		if n > 7:
			a = PI * 0.5 + (i - (n - 1) / 2.0) * (5.2 / n)
		spots.append([Vector2(cos(a) * rx, sin(a) * ry + 3), i])
	spots.sort_custom(func(u, v): return u[0].y < v[0].y)
	for sp in spots:
		var i: int = sp[1]
		var o: Vector2 = sp[0]
		if i < list.size():
			BldArt.draw_painted(ci, list[i], o + Vector2(0, 3), 13.0, roof, String(p.get("res", "")))
		else:
			# Стройка: леса из жердей и растущая стена
			var f := 1.0 - float(cons.left) / maxf(1.0, float(cons.total))
			ci.draw_rect(Rect2(o + Vector2(-4, -6 * f), Vector2(8, 6 * f)), Color("#cdbb98"))
			for x in [-4.5, 0.0, 4.5]:
				ci.draw_line(o + Vector2(x, 0), o + Vector2(x, -8), Color("#7a5532"), 0.7)
			ci.draw_line(o + Vector2(-4.5, -5), o + Vector2(4.5, -5), Color("#7a5532"), 0.6)
			ci.draw_line(o + Vector2(-4.5, -8), o + Vector2(4.5, -2), Color("#7a5532"), 0.5)


func _draw_settlement(ci: CanvasItem, sb: Dictionary, p: Dictionary) -> void:
	var owner: int = _owner_of(p.id)
	if owner == Sim.UNKNOWN:
		owner = p.owner
	if int(sb.get("own", -1)) >= 0 and owner >= 0:
		owner = int(sb.own)
	if owner < 0 and _draw_free_art(ci, sb, p):
		return
	if owner < 0:
		var yurt: bool = p.terrain in ["plains", "steppe", "desert"]
		var n := 3 if sb.kind == "city" else (2 if sb.kind == "town" else 1)
		for i in n:
			var off := Vector2((i - (n - 1) / 2.0) * 9, (i % 2) * 3)
			ci.draw_colored_polygon(_ell(off + Vector2(1.5, 1), 5, 2, 12), Color(0.05, 0.04, 0.02, 0.28))
			if yurt:
				# Юрта: войлочный цилиндр и купол со светом слева
				ci.draw_polygon(PackedVector2Array([off + Vector2(-4, 0), off + Vector2(-4, -3), off + Vector2(4, -3), off + Vector2(4, 0)]),
					PackedColorArray([Color("#f4ead0"), Color("#f4ead0"), Color("#c9b88e"), Color("#c9b88e")]))
				var dome := _ell(off + Vector2(0, -3), 4.4, 3.6, 16).slice(8, 16) + PackedVector2Array([off + Vector2(4.4, -3)])
				ci.draw_colored_polygon(dome, Color("#ddcba0"))
				ci.draw_colored_polygon(_ell(off + Vector2(-1.2, -5), 1.6, 1.0, 10), Color(1, 1, 1, 0.35))
				ci.draw_line(off + Vector2(-4, -3), off + Vector2(4, -3), Color("#9a3b22"), 1.0)
				ci.draw_rect(Rect2(off + Vector2(-0.8, -2), Vector2(1.6, 2)), Color("#7a2e1a"))
			else:
				# Типи: конус, светлый и тёмный бок
				ci.draw_colored_polygon(PackedVector2Array([off + Vector2(0, -9), off + Vector2(0, 1), off + Vector2(-5, 1)]), Color("#ead6aa"))
				ci.draw_colored_polygon(PackedVector2Array([off + Vector2(0, -9), off + Vector2(5, 1), off + Vector2(0, 1)]), Color("#bfa77a"))
				ci.draw_line(off + Vector2(-3.4, -2), off + Vector2(3.4, -2), Color("#9a3b22"), 1.2)
				ci.draw_line(off + Vector2(-1.5, -11), off + Vector2(1.5, -7), Color("#5a3a1e"), 0.8)
				ci.draw_line(off + Vector2(1.5, -11), off + Vector2(-1.5, -7), Color("#5a3a1e"), 0.8)
		return
	if _draw_settle_art(ci, sb, p, owner):
		return
	var roof: Color = world["nations"][owner]["color"]
	# Картинки поселений из Canva: западный и славянский вид, у других народов — свои рисованные
	var cult: String = world["nations"][owner].get("culture", "west")
	var style := ""
	if cult in ["west", "republic", "highland", "priest"]:
		style = "west"
	elif cult in ["tsar", "north"]:
		style = "slav"
	if style != "":
		var idx := 0 if sb.kind == "city" else (1 if sb.kind == "town" else 2)
		var tex := _art("city_%s_%d" % [style, idx])
		if tex:
			var sc: float = [0.5, 0.42, 0.38][idx]
			var sz := Vector2(tex.get_width(), tex.get_height()) * sc
			var ruin0: float = sb.get("ruin", 0.0)
			var mod := Color(1, 1, 1).lerp(Color(0.45, 0.4, 0.36), clampf(ruin0, 0.0, 1.0) * 0.8)
			var r := Rect2(Vector2(-sz.x / 2, -sz.y * 0.78), sz)
			# Одинаковые города не стоят одинаково: половина зеркально
			if (sb.id * 7919) % 2 == 1:
				r = Rect2(r.position, Vector2(-sz.x, sz.y))
			ci.draw_texture_rect(tex, r, false, mod)
			_settlement_flag(ci, sb, p, owner, Vector2(0, -sz.y * 0.78 - 2), sz.y * 0.34)
			return
	# Разрушения после занятия: часть домов в руинах, пока их не отстроят
	var ruin: float = sb.get("ruin", 0.0)
	var ruin_n := 0
	var house_i := 0
	if sb.kind == "city":
		if p.fort > 0:
			# задняя половина стены
			ci.draw_arc(Vector2.ZERO, 14, PI, TAU, 20, Color(0.5, 0.44, 0.36, 0.9), 2.0, true)
		var spots: Array = [Vector2(-8, 1), Vector2(8, 1), Vector2(-4, -5), Vector2(5, -5), Vector2(0, 6), Vector2(-10, -3), Vector2(10, -3)].slice(0, mini(7, p.dev + 2))
		spots.sort_custom(func(a, b): return a.y < b.y)
		ruin_n = int(round(ruin * spots.size()))
		var th: float = (12 + p.dev) * (1.0 - 0.45 * clampf(ruin * 1.4 - 0.4, 0.0, 1.0))
		var keep_drawn := false
		for o in spots:
			if not keep_drawn and o.y > -2:
				_tower(ci, Vector2(0, -1), 3.2, th, roof)
				keep_drawn = true
			if house_i < ruin_n:
				_ruined(ci, o, 5.5, 3.6)
			else:
				_house(ci, o, 5.5, 3.6, roof)
			house_i += 1
		if not keep_drawn:
			_tower(ci, Vector2(0, -1), 3.2, th, roof)
		if p.fort > 0:
			_wall_ring(ci, 14, int(p.fort))
		_settlement_flag(ci, sb, p, owner, Vector2(0, -14 - p.dev - 6.3))
	elif sb.kind == "town":
		ruin_n = int(round(ruin * 3))
		var hs := [[Vector2(-5, -2), 5.0, 3.4], [Vector2(5, -1), 5.0, 3.4], [Vector2(0, 3), 5.5, 3.6]]
		for i in hs.size():
			if i < ruin_n:
				_ruined(ci, hs[i][0], hs[i][1], hs[i][2])
			else:
				_house(ci, hs[i][0], hs[i][1], hs[i][2], roof)
		_settlement_flag(ci, sb, p, owner, Vector2(3, -6))
	else:
		# Деревня: домик и полоски поля
		for t in 3:
			ci.draw_line(Vector2(-9, 2 + t * 1.6), Vector2(-3, 1 + t * 1.6), Color(0.62, 0.55, 0.25, 0.7) if ruin < 0.5 else Color(0.2, 0.15, 0.1, 0.7), 1.0)
		if ruin >= 0.5:
			_ruined(ci, Vector2(1, 1), 5, 3.2)
		else:
			_house(ci, Vector2(1, 1), 5, 3.2, roof)
	if sb.occ >= 0:
		ci.draw_line(Vector2(9, 3), Vector2(9, -9), Color(0.15, 0.1, 0.06), 1.0)
		Flags.draw(ci, world, sb.occ, Rect2(Vector2(9, -9), Vector2(7.5, 5)))


## Картинки поселений и гор грузим заранее: текстура, созданная прямо во время рисования,
## может не успеть попасть в кадр, а неподвижный слой потом не перерисовывается
static func _preload_art() -> void:
	for g in ["west", "highland", "north", "tsar", "steppe", "sultan", "priest_south", "ashur", "jungle"]:
		for kd in ["capital", "fortress", "city", "port", "town", "village"]:
			_art("cities/%s_%s" % [kd, g])
		for kd in ["town", "village"]:
			_art("cities/%s_%s_m" % [kd, g])
	for st in ["west", "wood", "south"]:
		for kd in ["capital", "fortress", "city", "port", "town", "village"]:
			_art("map2d/settle/%s_%s" % [kd, st])
			_art("map2d/settle/%s_%s_m" % [kd, st])
	for i in 6:
		_art("map2d/peaks/peak_%d" % i)
	BldArt.preload_paint()
	for c in ["cog", "barge", "cart", "camel"]:
		_art("convoy/" + c)
		_art("convoy/%s_m" % c)


## Когда видно поселение: [начало появления, полная видимость] по приближению
## Поселения и войска одного размера на экране при любом приближении (как при обычном приближении 2.2)
const SET_SC := 1.16
const TROOP_SC := 1.0
const SET_FADE := {"capital": [0.95, 1.25], "city": [1.35, 1.75], "town": [2.1, 2.55], "village": [3.0, 3.6]}
var _settle_a := 1.0


func _settle_kind(sb: Dictionary, p: Dictionary) -> String:
	if sb.kind == "city":
		var o: int = p.owner
		if o >= 0 and int(world["nations"][o]["capital"]) == int(p.id):
			return "capital"
		return "city"
	return sb.kind


func _settle_alpha(sb: Dictionary, p: Dictionary, z: float) -> float:
	var kd := _settle_kind(sb, p)
	var f: Array = SET_FADE[kd]
	# простая карта: посёлки и деревни появляются ближе, издалека видны только города
	var add := 0.0
	if simple and (kd == "town" or kd == "village"):
		add = 0.6
	return smoothstep(float(f[0]) + add, float(f[1]) + add, z)


const SETTLE_STYLE := {"west": "west", "highland": "west", "republic": "west", "priest": "west",
	"tsar": "wood", "north": "wood", "jungle": "wood", "steppe": "wood", "sultan": "south", "ashur": "south"}


## Вольный город или село: те же рисованные дома, но беднее (город как посёлок, посёлок как деревня) и потемнее
func _draw_free_art(ci: CanvasItem, sb: Dictionary, p: Dictionary) -> bool:
	if _draw_city_plan(ci, sb, p, -1, true):
		return true
	var style := "south" if p.terrain in ["plains", "steppe", "desert"] else ("wood" if p.terrain in ["forest", "hills", "taiga"] else "west")
	var kind := "town" if sb.kind == "city" else "village"
	var mirror := (int(sb.id) * 7919) % 2 == 1
	var tex := _art("map2d/settle/%s_%s%s" % [kind, style, "_m" if mirror else ""])
	if not tex:
		return false
	var sc: float = 0.17 if sb.kind == "city" else (0.15 if sb.kind == "town" else 0.12)
	var sz := Vector2(tex.get_width(), tex.get_height()) * sc
	var ruin: float = sb.get("ruin", 0.0)
	var mod := Color(0.86, 0.8, 0.7).lerp(Color(0.5, 0.45, 0.4), clampf(ruin, 0.0, 1.0) * 0.75)
	mod.a = _settle_a
	ci.draw_texture_rect(tex, Rect2(Vector2(-sz.x / 2, -sz.y * 0.82), sz), false, mod)
	_draw_damage(ci, sb, p, sz)
	if sb.kind == "city" and _settle_a > 0.6:
		# рваное знамя вольного города на кривом древке
		var top := Vector2(sz.x * 0.06, -sz.y * 0.55)
		ci.draw_line(top + Vector2(0, sz.y * 0.3), top + Vector2(0.6, -9), Color(0.25, 0.17, 0.09), 1.0)
		ci.draw_colored_polygon(PackedVector2Array([top + Vector2(0.6, -9), top + Vector2(7, -8), top + Vector2(5.4, -6.6), top + Vector2(7.2, -5), top + Vector2(0.6, -4.6)]), Color(0.55, 0.45, 0.3, _settle_a))
	if sb.occ >= 0:
		ci.draw_line(Vector2(9, 3), Vector2(9, -9), Color(0.15, 0.1, 0.06), 1.0)
		Flags.draw(ci, world, sb.occ, Rect2(Vector2(9, -9), Vector2(7.5, 5)))
	return true


## Рисованное поселение (art/settle): столица-замок, крепость, город, порт, посёлок, деревня
## Город сверху, как на плане: у каждой из 9 культур свой рисунок (art/cities/<вид>_<культура>.png).
## Культура — того народа, что живёт в области: захваченный город выглядит по-старому, пока народ не сольётся.
## Небольшие, чтобы между городами были видны области и их границы
const CITY_SIZE := {"capital": 78.0, "city": 56.0, "fortress": 44.0, "port": 56.0, "town": 44.0, "village": 34.0}
const CULT_FALLBACK := {"republic": "west", "priest": "priest_south"}
var _cgroup := {}


func _city_group(p: Dictionary, owner: int) -> String:
	var t := int(world.get("turn", 0))
	var key := int(p.id)
	if _cgroup.has(key) and int(_cgroup[key][0]) == t:
		return _cgroup[key][1]
	var g := ""
	var fa = game.sim.faith if game and game.sim else null
	if fa:
		var top: String = fa.top_of(fa.region_cul(int(p.id)))
		if top != "":
			g = String(fa.cul(int(top)).get("group", ""))
	if g == "" and owner >= 0:
		var n: Dictionary = world["nations"][owner]
		g = String(n.get("culture", _default_culture(n)))
	g = CULT_FALLBACK.get(g, g)
	if g == "":
		g = "west"
	_cgroup[key] = [t, g]
	return g


## Квадратные города (art/cities2, рисует ui_src/make_cities.py): стены, башни, кварталы.
## Три слоя: основа, крыши в главный цвет страны и крыши во второй цвет флага. Вариант — по номеру поселения.
const CITY2_KINDS := ["capital", "city", "fortress", "town", "village", "port_s", "port_n", "port_e", "port_w"]
const CITY2_CELL := 192
const CITY2_FAMILY := {"west": "stone", "highland": "stone", "north": "stone", "tsar": "stone",
	"ashur": "south", "sultan": "south", "priest_south": "south", "steppe": "wood", "jungle": "wood"}
const FREE_ROOFS := [Color("#b4643c"), Color("#9a7a52"), Color("#8c5a3a"), Color("#a88a5c"), Color("#7a6248")]
var _city2 := {}


func _city2_tex(fam: String, layer: String) -> Texture2D:
	var key := fam + "_" + layer
	if not _city2.has(key):
		var path := "res://art/cities2/%s.png" % key
		_city2[key] = load(path) if ResourceLoader.exists(path) else null
	return _city2[key]


func _draw_city_plan(ci: CanvasItem, sb: Dictionary, p: Dictionary, owner: int, free := false) -> bool:
	var kind := _settle_kind(sb, p)
	if kind == "city":
		if int(p.fort) >= 2 and not free:
			kind = "fortress"
		elif sb.get("coast", false):
			if not sb.has("sea_dir"):
				sb.sea_dir = _sea_dir(sb)
			var sv: Vector2 = sb.sea_dir
			if sv != Vector2.ZERO:
				kind = ("port_e" if sv.x > 0 else "port_w") if absf(sv.x) > absf(sv.y) else ("port_s" if sv.y > 0 else "port_n")
	var fam: String = CITY2_FAMILY.get(_city_group(p, owner), "stone")
	var base := _city2_tex(fam, "base")
	if base == null:
		return false
	var col := CITY2_KINDS.find(kind)
	if col < 0:
		col = 1
	var row := (int(sb.id) * 7919 + 3) % 6
	var src := Rect2(col * CITY2_CELL, row * CITY2_CELL, CITY2_CELL, CITY2_CELL)
	var d: float = CITY_SIZE.get(kind if not kind.begins_with("port") else "port", 44.0)
	var dst := Rect2(Vector2(-d, -d) * 0.5, Vector2(d, d))
	var ruin: float = sb.get("ruin", 0.0)
	var mod := Color(1, 1, 1).lerp(Color(0.5, 0.45, 0.4), clampf(ruin, 0.0, 1.0) * 0.75)
	mod.a = _settle_a
	# цвета крыш: у страны — её цвет и второй цвет флага, у вольных — земляные, у каждого города свои
	var ca: Color
	var cb: Color
	if owner >= 0:
		ca = world["nations"][owner]["color"]
		var sh: Array = Flags.shapes(world, owner)
		cb = sh[1].c if sh.size() > 1 else ca.lightened(0.45)
		if cb.get_luminance() < 0.12 or absf(cb.get_luminance() - ca.get_luminance()) < 0.04:
			cb = ca.lightened(0.5)
		# у каждого города чуть свой оттенок
		var jit := float((int(sb.id) * 37) % 7 - 3) * 0.035
		ca = ca.lightened(jit) if jit > 0 else ca.darkened(-jit)
	else:
		ca = FREE_ROOFS[int(sb.id) % FREE_ROOFS.size()]
		cb = FREE_ROOFS[(int(sb.id) + 2) % FREE_ROOFS.size()].lightened(0.2)
	# крыши светлее цвета страны: маска умножает, поэтому поднимаем тёмные цвета
	ca = ca.lerp(Color.WHITE, 0.28)
	cb = cb.lerp(Color.WHITE, 0.15)
	ci.draw_texture_rect_region(base, dst, src, mod)
	var ra := _city2_tex(fam, "roofa")
	if ra:
		ci.draw_texture_rect_region(ra, dst, src, Color(ca.r * mod.r, ca.g * mod.g, ca.b * mod.b, mod.a))
	var rb := _city2_tex(fam, "roofb")
	if rb:
		ci.draw_texture_rect_region(rb, dst, src, Color(cb.r * mod.r, cb.g * mod.g, cb.b * mod.b, mod.a))
	_draw_damage(ci, sb, p, Vector2(d, d) * 0.8)
	if not free and owner >= 0 and _settle_a > 0.6 and kind != "village":
		_settlement_flag(ci, sb, p, owner, Vector2(d * 0.04, -d * 0.42), d * 0.16)
	if free and sb.kind == "city" and _settle_a > 0.6:
		# рваное знамя вольного города
		var top := Vector2(d * 0.06, -d * 0.4)
		ci.draw_line(top + Vector2(0, d * 0.2), top + Vector2(0.6, -9), Color(0.25, 0.17, 0.09), 1.0)
		ci.draw_colored_polygon(PackedVector2Array([top + Vector2(0.6, -9), top + Vector2(7, -8), top + Vector2(5.4, -6.6), top + Vector2(7.2, -5), top + Vector2(0.6, -4.6)]), Color(0.55, 0.45, 0.3, _settle_a))
	if sb.occ >= 0:
		ci.draw_line(Vector2(d * 0.3, 3), Vector2(d * 0.3, -9), Color(0.15, 0.1, 0.06), 1.0)
		Flags.draw(ci, world, sb.occ, Rect2(Vector2(d * 0.3, -9), Vector2(7.5, 5)))
	return true


func _draw_settle_art(ci: CanvasItem, sb: Dictionary, p: Dictionary, owner: int) -> bool:
	if _draw_city_plan(ci, sb, p, owner):
		return true
	var n: Dictionary = world["nations"][owner]
	var style: String = SETTLE_STYLE.get(String(n.get("culture", _default_culture(n))), "west")
	var kind := _settle_kind(sb, p)
	var mirror := (int(sb.id) * 7919) % 2 == 1
	if kind == "city":
		if int(p.fort) >= 2:
			kind = "fortress"
		elif sb.get("coast", false):
			if not sb.has("sea_dir"):
				sb.sea_dir = _sea_dir(sb)
			var sv: Vector2 = sb.sea_dir
			if sv != Vector2.ZERO and absf(sv.x) >= absf(sv.y) * 0.4:
				kind = "port"
				mirror = sv.x < 0
	var tex := _art("map2d/settle/%s_%s%s" % [kind, style, "_m" if mirror else ""])
	if not tex:
		return false
	# рисованные поселения: небольшие, чтобы между ними были видны провинции; столица чуть крупнее
	var sc: float = {"capital": 0.2, "city": 0.16, "fortress": 0.16, "port": 0.16, "town": 0.15, "village": 0.14}.get(kind, 0.15)
	var sz := Vector2(tex.get_width(), tex.get_height()) * sc
	var ruin: float = sb.get("ruin", 0.0)
	var mod := Color(1, 1, 1).lerp(Color(0.5, 0.45, 0.4), clampf(ruin, 0.0, 1.0) * 0.75)
	mod.a = _settle_a
	var r := Rect2(Vector2(-sz.x / 2, -sz.y * 0.82), sz)
	ci.draw_texture_rect(tex, r, false, mod)
	_draw_damage(ci, sb, p, sz)
	if _settle_a > 0.6:
		var fy: float = {"capital": 0.7, "fortress": 0.58, "city": 0.42, "port": 0.42, "town": 0.3, "village": 0.0}[kind]
		_settlement_flag(ci, sb, p, owner, Vector2(sz.x * 0.04, -sz.y * float(fy)), sz.y * 0.12)
	if sb.occ >= 0:
		ci.draw_line(Vector2(9, 3), Vector2(9, -9), Color(0.15, 0.1, 0.06), 1.0)
		Flags.draw(ci, world, sb.occ, Rect2(Vector2(9, -9), Vector2(7.5, 5)))
	return true


## Следы войны на поселении: копоть, развалины, дым и огонь; при восстановлении — леса и кран
func _draw_damage(ci: CanvasItem, sb: Dictionary, p: Dictionary, sz: Vector2) -> void:
	var ruin: float = float(sb.get("ruin", 0.0))
	if sb.kind == "city":
		ruin = maxf(ruin, game.sim.occup.damage(p))
	var rb := int(p.get("rebuild", 0)) > 0
	if ruin < 0.08 and not rb:
		return
	var a := _settle_a
	var seed := int(sb.id) * 13
	var n := 2 + int(ruin * 4.0)
	for i in n:
		var o := Vector2(((seed + i * 37) % 100) / 100.0 - 0.5, ((seed + i * 59) % 100) / 100.0 - 0.5) * Vector2(sz.x * 0.6, sz.y * 0.25) + Vector2(0, -sz.y * 0.22)
		ci.draw_colored_polygon(_ell(o, sz.x * 0.09, sz.x * 0.045, 12), Color(0.08, 0.06, 0.05, 0.45 * ruin * a))
		if ruin > 0.3 and i % 2 == 0:
			# обломки
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-2, 1), o + Vector2(0, -1.6), o + Vector2(2.2, 0.8)]), Color(0.45, 0.4, 0.36, 0.9 * a))
	if ruin > 0.45 and not rb:
		# дым над разорённым городом
		for j in 4:
			var c := Vector2(sz.x * 0.08 + j * 1.2, -sz.y * 0.35 - j * sz.y * 0.09)
			ci.draw_circle(c, sz.x * (0.05 + j * 0.02), Color(0.3, 0.29, 0.28, (0.45 - j * 0.08) * a))
	if (ruin > 0.6 or not game.sim.war.siege_of(p.id).is_empty()) and sb.kind == "city" and not rb:
		# огонь: красные языки
		for j in 3:
			var f := Vector2((j - 1) * sz.x * 0.12, -sz.y * 0.2 - (j % 2) * 2.0)
			ci.draw_colored_polygon(PackedVector2Array([f + Vector2(-1.6, 0), f + Vector2(0, -4.5), f + Vector2(1.6, 0)]), Color(0.95, 0.35, 0.1, 0.9 * a))
			ci.draw_colored_polygon(PackedVector2Array([f + Vector2(-0.8, 0), f + Vector2(0, -2.6), f + Vector2(0.8, 0)]), Color(1.0, 0.85, 0.3, 0.95 * a))
	if rb:
		# строительные леса и кран
		var b := Vector2(-sz.x * 0.18, -sz.y * 0.2)
		var wood := Color(0.55, 0.38, 0.2, 0.95 * a)
		for x in 3:
			ci.draw_line(b + Vector2(x * 3.0, 0), b + Vector2(x * 3.0, -8), wood, 0.7)
		for y in 3:
			ci.draw_line(b + Vector2(0, -y * 3.0), b + Vector2(6, -y * 3.0), wood, 0.6)
		ci.draw_line(b + Vector2(10, 0), b + Vector2(10, -12), wood, 0.8)
		ci.draw_line(b + Vector2(6, -12), b + Vector2(16, -12), wood, 0.8)
		ci.draw_line(b + Vector2(15, -12), b + Vector2(15, -7), Color(0.2, 0.15, 0.1, 0.8 * a), 0.5)


static var _militia := []


## Кадры ополчения вольных земель: четыре разных бедняка (troops/militia.png) и рваное знамя
static func _militia_tex() -> Array:
	if not _militia.is_empty():
		return _militia
	var path := "res://art/units/militia.png"
	if not ResourceLoader.exists(path):
		path = "res://troops/militia.png"
	if not ResourceLoader.exists(path):
		_militia = [null]
		return _militia
	var img: Image = (load(path) as Texture2D).get_image()
	img.decompress()
	var fw := img.get_width() / 4
	for i in 4:
		var part := img.get_region(Rect2i(i * fw, 0, fw, img.get_height()))
		part.generate_mipmaps()
		_militia.append(ImageTexture.create_from_image(part))
	var bp := "res://art/units/militia_banner.png"
	if not ResourceLoader.exists(bp):
		bp = "res://troops/militia_banner.png"
	if ResourceLoader.exists(bp):
		var bi: Image = (load(bp) as Texture2D).get_image()
		bi.decompress()
		bi.generate_mipmaps()
		_militia.append(ImageTexture.create_from_image(bi))
	return _militia


## Ополчение у вольного города: трое бедняков с дубинами, вилами, топорами и пращами под рваным знаменем
func _draw_militia(ci: CanvasItem, sb: Dictionary, p: Dictionary) -> void:
	if troop_style == "chips":
		_chip(ci, Color("#9c8a5e"), -1, "spear", false, false, false, 0.8, 0.0)
		return
	var tx := _militia_tex()
	if tx.size() < 4 or tx[0] == null:
		return
	var n := clampi(1 + int(p.army) / 2, 1, 3)
	if tx.size() > 4:
		var bt: Texture2D = tx[4]
		var bs := 26.0 / float(bt.get_height()) * 1.15
		ci.draw_texture_rect(bt, Rect2(Vector2(-14, -bt.get_height() * bs + 1), Vector2(bt.get_width(), bt.get_height()) * bs), false)
	for i in n:
		var tex: Texture2D = tx[(int(sb.id) + i * 3) % 4]
		var pxs := 26.0 / float(tex.get_height())
		var sz := Vector2(tex.get_width(), tex.get_height()) * pxs
		var o := Vector2(-4 + i * 9, (i % 2) * 2.5)
		ci.draw_colored_polygon(_ell(o + Vector2(1, 0.6), sz.x * 0.3, 1.6, 12), Color(0.05, 0.04, 0.02, 0.4))
		var r := Rect2(o - Vector2(sz.x / 2, sz.y - 1.0), sz)
		if (int(sb.id) + i) % 3 == 0:
			r = Rect2(r.position, Vector2(-sz.x, sz.y))
		ci.draw_texture_rect(tex, r, false)


## Флаг над поселением: у столицы страны — государственный, у главного города области и посёлков — флаг области
func _settlement_flag(ci: CanvasItem, sb: Dictionary, p: Dictionary, owner: int, top: Vector2, below := 0.0) -> void:
	if owner < 0 or sb.kind == "village":
		return
	var pole := Color(0.15, 0.1, 0.06)
	# древко уходит вниз, в дома, чтобы флаг не висел в воздухе
	if below > 0:
		ci.draw_line(top + Vector2(0, below), top, pole, 1.0)
	if sb.kind == "city" and world["nations"][owner]["capital"] == p.id:
		ci.draw_line(top, top + Vector2(0, -13), pole, 1.1)
		ci.draw_circle(top + Vector2(0, -13.4), 0.9, Color("#e5b83a"))
		Flags.draw(ci, world, owner, Rect2(top + Vector2(0.4, -13), Vector2(13.5, 9)))
		return
	var h := 11.0 if sb.kind == "city" else 8.0
	var fs := Vector2(10.5, 7) if sb.kind == "city" else Vector2(8.1, 5.4)
	ci.draw_line(top, top + Vector2(0, -h), pole, 0.9)
	Flags.draw_region(ci, world, p.id, owner, Rect2(top + Vector2(0.3, -h), fs))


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
	# Объёмные хребты: рисованные вершины (art/peaks) поверх рельефа, задние раньше передних
	if world.has("peaks") and _art("map2d/peaks/peak_0"):
		var pk0: PackedVector3Array = world["peaks"]
		var po0: PackedInt32Array = world["prov_of"]
		var W0: int = world["W"]
		var list: Array = []
		for v in pk0:
			var pos := Vector2(v.x, v.y) * CELL
			if view.grow(30).has_point(pos):
				list.append(v)
		list.sort_custom(func(a, b): return a.y < b.y)
		for v in list:
			var pos := Vector2(v.x, v.y) * CELL
			var idx := (int(v.x) * 7 + int(v.y) * 13) % 6
			var tex := _art("map2d/peaks/peak_%d" % idx)
			var wdt = (15.0 + v.z * 11.0)
			var sz := Vector2(wdt, wdt * 0.75)
			var pid := po0[int(v.y) * W0 + int(v.x)]
			var dim := 1.0 if pid < 0 or _vis(pid) else (0.62 if _explored(pid) else 0.5)
			var r := Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.9), sz)
			ci.draw_texture_rect(tex, r, false, Color(dim, dim, dim * 1.02, 1.0))
		return
	if not draw_peak_icons:
		return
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
				# издалека — крупные названия материков и островов; ближе они гаснут, появляются страны
				var r := z / _fit_z()
				var al := 1.0 - smoothstep(1.25, 1.7, r)
				if al <= 0.01:
					continue
				var big := 46 if g.kind == "continent" else 26
				_geo_title(ci, pos, text.to_upper(), big, k, al)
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
			"river":
				if z < 1.4 or z >= 5.0:
					continue
				_label(ci, pos, text, 9, k, Color(0.12, 0.3, 0.45, 0.9), false)


## Во сколько раз приближение, при котором видна вся карта
func _fit_z() -> float:
	var vs := get_viewport_rect().size
	var ms := map_size()
	return maxf(0.05, minf(vs.x / ms.x, vs.y / ms.y) * 0.95)


## Название материка: разрядка, светлые буквы с тёмной обводкой, размер на экране постоянный
func _geo_title(ci: CanvasItem, pos: Vector2, text: String, fs: int, k: float, al: float) -> void:
	var t := " ".join(text.split(""))
	var tw := _title.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_set_transform(pos, 0, Vector2(k, k))
	ci.draw_string_outline(_title, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.08, 0.06, 0.03, 0.55 * al))
	ci.draw_string(_title, Vector2(-tw / 2, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.9, 0.68, 0.95 * al))
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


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
	var n: int = world["provinces"].size()
	_roles.resize(n)
	for p in world["provinces"]:
		_roles[p.id] = _light_role(_owner_of(p.id)) if light_mode != "" else 0
	if _pal_img:
		for p in world["provinces"]:
			_write_region(p.id)
		_pal_tex.update(_pal_img)
		(material as ShaderMaterial).set_shader_parameter("light_on", light_mode != "")


func _glow(ci: CanvasItem, chains: Array, col: Color, k: float) -> void:
	for l in chains:
		ci.draw_polyline(l, Color(col.r, col.g, col.b, 0.16), 11 * k, true)
		ci.draw_polyline(l, Color(col.r, col.g, col.b, 0.32), 6 * k, true)
		ci.draw_polyline(l, col.lightened(0.35), 2.0 * k, true)


func _draw_light(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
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
		var fs := 20
		var tw := _hand.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_set_transform(pos, 0, Vector2(k, k))
		ci.draw_string_outline(_hand, Vector2(-tw / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.04, 0.03, 0.06, 0.85))
		ci.draw_string(_hand, Vector2(-tw / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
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


# ---------- Дым и игрушечные солдатики ----------

## Клубы дыма поднимаются и тают; над горящим (занятым) поселением ещё и огонь
func _smoke(ci: CanvasItem, t: float, seed: int, strength: float, burning: bool) -> void:
	if burning:
		for i in 3:
			var fl := 0.7 + 0.3 * sin(t * 13.0 + i * 2.1 + seed)
			var bx := (i - 1) * 3.2
			ci.draw_colored_polygon(PackedVector2Array([Vector2(bx - 1.6, -1), Vector2(bx, -1 - 5.5 * fl), Vector2(bx + 1.6, -1)]), Color(1, 0.55, 0.1, 0.85))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(bx - 0.8, -1), Vector2(bx, -1 - 3.2 * fl), Vector2(bx + 0.8, -1)]), Color(1, 0.9, 0.4, 0.9))
	for i in 7:
		var ph := fmod(t * 0.3 + i / 7.0 + seed * 0.137, 1.0)
		var pos := Vector2(sin(ph * 6.0 + seed) * 2.5 + ph * 6.0, -6.0 - ph * 26.0)
		var r := 2.6 + ph * 6.5
		var c := Color(0.16, 0.15, 0.14).lerp(Color(0.62, 0.6, 0.58), ph)
		c.a = (1.0 - ph * 0.85) * 0.75 * clampf(strength, 0.4, 1.0)
		ci.draw_circle(pos + Vector2(0.6, 0.6), r, Color(0, 0, 0, c.a * 0.25))
		ci.draw_circle(pos, r, c)
		ci.draw_circle(pos + Vector2(-r * 0.3, -r * 0.3), r * 0.55, Color(c.r + 0.12, c.g + 0.12, c.b + 0.12, c.a * 0.6))


## Отряд игрушечных солдатиков: трое пеших или двое конных, знамя страны у заднего
func _draw_squad(ci: CanvasItem, a: Dictionary, n: Dictionary, picked: bool, moving: bool, t: float) -> void:
	if troop_style == "chips":
		_draw_chip(ci, a, n, picked, moving, t)
		return
	var col: Color = n.color
	var kind := _troop_kind(a)
	var cult: String = n.get("culture", _default_culture(n))
	var sh: Array = Flags.shapes(world, a.owner)
	var c2: Color = sh[1].c if sh.size() > 1 else col.lightened(0.5)
	# Подставка-подсветка для выбранного отряда
	if picked:
		ci.draw_polyline(_ell(Vector2(0, 0), 14, 5.5, 26) + PackedVector2Array([Vector2(14, 0)]), Color("#fff3c4"), 2.0, true)
	# Осада: красное кольцо вокруг фигурки
	if int(a.get("siege", -1)) >= 0:
		ci.draw_arc(Vector2(0, -8), 19.0, 0.0, TAU, 28, Color(0.85, 0.2, 0.15, 0.85), 1.6, true)
	# Один крупный воин на отряд: так картинка не двоится и не наезжает сама на себя
	var spots: Array = [Vector2(0, 0)]
	# Пиксельные солдаты: свой вид у каждой страны, четыре кадра шага, смотрят туда, куда идут
	var left := false
	if not a.path.is_empty():
		left = world["subs"][a.path[0]].x < world["subs"][a.at].x
	for i in spots.size():
		var fr := (int(t * 7.0 + i * 1.7 + float(a.id)) % 4) if moving and troop_anim else 0
		var tex: Texture2D = PixelTroops.frame(world, a.owner, kind, fr)
		var sz := PixelTroops.draw_size(tex, kind, 32.0)
		var o: Vector2 = spots[i]
		ci.draw_colored_polygon(_ell(o + Vector2(1, 0.6), sz.x * 0.34, 1.8, 12), Color(0.05, 0.04, 0.02, 0.4))
		var r := Rect2(o - Vector2(sz.x / 2, sz.y - 1.0), sz)
		if left:
			r = Rect2(r.position, Vector2(-sz.x, sz.y))
		ci.draw_texture_rect(tex, r, false)
	# Знамя за отрядом (с флагом страны)
	var bp: Vector2 = spots[0] + Vector2(-11.0, 0)
	var sway := sin(t * 3.0 + a.id) * 0.8 if moving else 0.0
	ci.draw_line(bp, bp + Vector2(0, -27), Color("#4a3320"), 1.0)
	ci.draw_circle(bp + Vector2(0, -27.5), 0.9, Color("#e5b83a"))
	Flags.draw(ci, world, a.owner, Rect2(bp + Vector2(0.5 + sway, -26.5), Vector2(10, 6.6)))


var _chip_sb := {}


func _chip_box(fill: Color, border: Color, bw: float, rad: int) -> StyleBoxFlat:
	var key := "%s|%s|%s|%d" % [fill.to_html(), border.to_html(), bw, rad]
	if _chip_sb.has(key):
		return _chip_sb[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(int(ceil(bw)))
	sb.set_corner_radius_all(rad)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.8
	_chip_sb[key] = sb
	return sb


## Фишка, как на штабной карте: плашка цвета страны, флаг и знак рода войск
## (крест — пехота, косая черта — конница, дуга — стрелки). Подпись с числом рисуется ниже.
func _draw_chip(ci: CanvasItem, a: Dictionary, n: Dictionary, picked: bool, moving: bool, t: float) -> void:
	_chip(ci, n.color, int(a.owner), _troop_kind(a), moving, picked, int(a.get("siege", -1)) >= 0, clampf(float(a.get("morale", 80.0)) / 100.0, 0.0, 1.0), t)


func _chip(ci: CanvasItem, col: Color, owner: int, kind: String, moving: bool, picked: bool, siege: bool, mor: float, t: float) -> void:
	var lift := 1.5 if moving else 0.0
	var r := Rect2(-16, -32 - lift, 32, 28)
	# тень на карте: в походе фишка «приподнята»
	ci.draw_style_box(_chip_box(Color(0.04, 0.03, 0.02, 0.38), Color(0, 0, 0, 0), 0, 4), Rect2(r.position + Vector2(2.0, 2.5 + lift), r.size))
	if picked:
		var gl := 0.55 + 0.25 * sin(t * 5.0)
		ci.draw_style_box(_chip_box(Color(1, 0.86, 0.35, gl * 0.45), Color("#ffe27a"), 2.0, 6), r.grow(3.5))
	# осада: красная рамка
	if siege:
		ci.draw_style_box(_chip_box(Color(0, 0, 0, 0), Color(0.85, 0.18, 0.12, 0.95), 2.0, 6), r.grow(2.0))
	var edge := col.darkened(0.6)
	ci.draw_style_box(_chip_box(col, edge, 1.6, 4), r)
	# блик сверху и тень снизу — плашка «объёмная»
	ci.draw_line(r.position + Vector2(3, 2), r.position + Vector2(r.size.x - 3, 2), Color(1, 1, 1, 0.35), 1.2)
	ci.draw_line(r.position + Vector2(3, r.size.y - 2.2), r.end - Vector2(3, 2.2), Color(0, 0, 0, 0.25), 1.2)
	# флаг страны в верхнем левом углу
	if owner >= 0:
		Flags.draw(ci, world, owner, Rect2(r.position + Vector2(3.5, 3.5), Vector2(11, 7.3)))
	else:
		# вольные земли: без флага, знак — щит
		ci.draw_colored_polygon(PackedVector2Array([r.position + Vector2(4, 3.5), r.position + Vector2(13, 3.5), r.position + Vector2(13, 7.5), r.position + Vector2(8.5, 10.5), r.position + Vector2(4, 7.5)]), col.darkened(0.45))
	# знак рода войск в белой рамке
	var bx := Rect2(r.position + Vector2(6, 12.5), Vector2(20, 12))
	ci.draw_rect(bx, Color("#f4ecd6"))
	var ink := Color(0.1, 0.08, 0.06)
	match kind:
		"sword":
			ci.draw_line(bx.position, bx.end, ink, 1.4, true)
			ci.draw_line(Vector2(bx.position.x, bx.end.y), Vector2(bx.end.x, bx.position.y), ink, 1.4, true)
		"spear":
			ci.draw_line(Vector2(bx.position.x, bx.end.y), Vector2(bx.end.x, bx.position.y), ink, 1.4, true)
			ci.draw_line(bx.position, bx.end, ink, 1.4, true)
			ci.draw_line(Vector2(bx.position.x + 3, bx.position.y + 2.5), Vector2(bx.end.x - 3, bx.position.y + 2.5), ink, 1.2)
		"bow":
			ci.draw_arc(bx.get_center() + Vector2(3, 0), 5.0, PI * 0.55, PI * 1.45, 10, ink, 1.4, true)
			ci.draw_line(bx.get_center() + Vector2(-6, 0), bx.get_center() + Vector2(7, 0), ink, 1.2)
			ci.draw_line(bx.get_center() + Vector2(7, 0), bx.get_center() + Vector2(4.5, -2), ink, 1.1)
			ci.draw_line(bx.get_center() + Vector2(7, 0), bx.get_center() + Vector2(4.5, 2), ink, 1.1)
		"xbow":
			ci.draw_arc(bx.get_center() + Vector2(0, 3.5), 6.0, PI * 1.1, PI * 1.9, 10, ink, 1.4, true)
			ci.draw_line(bx.get_center() + Vector2(0, -4.5), bx.get_center() + Vector2(0, 5), ink, 1.3)
		"horse":
			ci.draw_line(Vector2(bx.position.x, bx.end.y), Vector2(bx.end.x, bx.position.y), ink, 1.5, true)
		"knight":
			ci.draw_line(Vector2(bx.position.x, bx.end.y), Vector2(bx.end.x, bx.position.y), ink, 1.5, true)
			ci.draw_polyline(_ell(bx.get_center(), 6.5, 3.6, 16) + PackedVector2Array([bx.get_center() + Vector2(6.5, 0)]), ink, 1.2, true)
		_:
			ci.draw_line(bx.position, bx.end, ink, 1.4, true)
			ci.draw_line(Vector2(bx.position.x, bx.end.y), Vector2(bx.end.x, bx.position.y), ink, 1.4, true)
	ci.draw_rect(bx, ink, false, 1.2)
	# полоска духа справа сверху: зелёная — бодры, красная — измотаны
	var mb := Rect2(r.position + Vector2(17, 4.5), Vector2(11.5, 4))
	ci.draw_rect(mb, Color(0, 0, 0, 0.45))
	ci.draw_rect(Rect2(mb.position, Vector2(mb.size.x * mor, mb.size.y)), Color(0.85, 0.25, 0.15).lerp(Color(0.35, 0.85, 0.35), mor))


## Игрушечный солдатик на подставке: ноги шагают, руки машут, оружие по роду войск
func _toy_soldier(ci: CanvasItem, o: Vector2, col: Color, c2: Color, cult: String, kind: String, ph: float, moving: bool) -> void:
	var sw := sin(ph) * 1.7 if moving else 0.0
	var bob := -absf(sin(ph)) * 0.7 if moving else 0.0
	var line := Color(0.1, 0.08, 0.05, 0.9)
	var skin := Color("#e8c49a") if cult in ["west", "tsar", "north", "highland", "republic", "priest"] else Color("#b07a4e")
	var trou := col.darkened(0.55)
	# подставка
	ci.draw_colored_polygon(_ell(o + Vector2(1, 1.2), 4.6, 1.8, 14), Color(0.05, 0.04, 0.02, 0.35))
	ci.draw_colored_polygon(_ell(o + Vector2(0, 0.6), 4.0, 1.5, 14), Color("#3d5a2a"))
	ci.draw_colored_polygon(_ell(o, 4.0, 1.5, 14), Color("#5a7a3a"))
	var hip := o + Vector2(0, -5.5 + bob)
	# ноги
	ci.draw_line(hip + Vector2(-0.9, 0), o + Vector2(-1.1 + sw, -0.3), trou, 1.6)
	ci.draw_line(hip + Vector2(0.9, 0), o + Vector2(1.1 - sw, -0.3), trou.darkened(0.2), 1.6)
	ci.draw_line(o + Vector2(-1.6 + sw, -0.2), o + Vector2(-0.3 + sw, -0.2), Color("#1e1a16"), 1.2)
	ci.draw_line(o + Vector2(0.4 - sw, -0.2), o + Vector2(1.7 - sw, -0.2), Color("#1e1a16"), 1.2)
	# тело: мундир со светом слева, пояс в цвете флага
	var body := PackedVector2Array([hip + Vector2(-2.3, 0.3), hip + Vector2(-2.0, -5.3), hip + Vector2(2.0, -5.3), hip + Vector2(2.3, 0.3)])
	ci.draw_polygon(body, PackedColorArray([col.lightened(0.25), col.lightened(0.25), col.darkened(0.3), col.darkened(0.3)]))
	ci.draw_polyline(body + PackedVector2Array([body[0]]), line, 0.6, true)
	ci.draw_line(hip + Vector2(-2.2, -1.2), hip + Vector2(2.2, -1.2), c2, 1.0)
	# руки
	var sh := hip + Vector2(0, -4.6)
	ci.draw_line(sh + Vector2(-2.0, 0), sh + Vector2(-2.6 - sw * 0.5, 3.2), col.darkened(0.1), 1.2)
	var hand := sh + Vector2(2.6, 2.4)
	ci.draw_line(sh + Vector2(2.0, 0), hand, col.darkened(0.25), 1.2)
	# голова
	var head := hip + Vector2(0, -7.2)
	ci.draw_circle(head, 1.8, skin)
	ci.draw_arc(head, 1.8, 0, TAU, 12, line, 0.5, true)
	_toy_hat(ci, head, cult, col)
	# оружие
	match kind:
		"spear":
			ci.draw_line(hand + Vector2(0, 3), hand + Vector2(0, -13), Color("#5a3d22"), 0.9)
			ci.draw_colored_polygon(PackedVector2Array([hand + Vector2(-0.8, -13), hand + Vector2(0, -16), hand + Vector2(0.8, -13)]), Color("#d3d8df"))
		"bow":
			ci.draw_arc(hand + Vector2(-0.5, -2), 3.6, -PI / 2.3, PI / 2.3, 10, Color("#5a3d22"), 0.9, true)
		"xbow":
			ci.draw_line(hand + Vector2(-1, 0), hand + Vector2(3.5, -0.8), Color("#5a3d22"), 1.0)
			ci.draw_arc(hand + Vector2(2.6, -0.6), 2.0, -PI / 2, PI / 2, 8, Color("#d3d8df"), 0.8, true)
		_:
			ci.draw_line(hand, hand + Vector2(2.6, -6), Color("#d3d8df"), 1.1)
			ci.draw_line(hand + Vector2(-0.8, -0.2), hand + Vector2(1.2, 0.6), Color("#7a5a2a"), 0.9)
			# щит у мечника
			var sp := sh + Vector2(-3.6, 1.0)
			var shield := PackedVector2Array([sp + Vector2(-1.8, -1.6), sp + Vector2(1.8, -1.6), sp + Vector2(1.8, 1.2), sp + Vector2(0, 3.2), sp + Vector2(-1.8, 1.2)])
			ci.draw_colored_polygon(shield, c2)
			ci.draw_polyline(shield + PackedVector2Array([shield[0]]), line, 0.6, true)


## Шапка игрушечного солдатика по народу
func _toy_hat(ci: CanvasItem, h: Vector2, cult: String, col: Color) -> void:
	var steel := Color("#c9ced6")
	match cult:
		"west", "republic":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-2, 0.4), h + Vector2(-2, -1.6), h + Vector2(-1.2, -2.6), h + Vector2(1.2, -2.6), h + Vector2(2, -1.6), h + Vector2(2, 0.4)]), steel)
			ci.draw_line(h + Vector2(-1.5, -0.4), h + Vector2(1.5, -0.4), Color(0.1, 0.08, 0.05), 0.6)
			ci.draw_line(h + Vector2(0, -2.6), h + Vector2(0, -4.0), col, 1.1)
		"tsar":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-2.1, -0.2), h + Vector2(0, -4.6), h + Vector2(2.1, -0.2)]), steel)
		"north", "highland":
			ci.draw_colored_polygon(_ell(h + Vector2(0, -0.6), 2.1, 1.8, 12).slice(6, 12) + PackedVector2Array([h + Vector2(2.1, -0.6)]), steel)
		"steppe":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-2.2, -0.3), h + Vector2(-0.8, -3.8), h + Vector2(0.8, -3.8), h + Vector2(2.2, -0.3)]), col.darkened(0.3))
			ci.draw_line(h + Vector2(-2.4, -0.4), h + Vector2(2.4, -0.4), Color("#8a6a42"), 1.0)
		"sultan":
			ci.draw_colored_polygon(_ell(h + Vector2(0, -1.4), 2.4, 1.7, 12), Color("#f2ece0"))
		"priest", "priest_south":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-1.8, -0.4), h + Vector2(-1.1, -4), h + Vector2(1.1, -4), h + Vector2(1.8, -0.4)]), Color("#f4eedc"))
		"ashur":
			ci.draw_colored_polygon(PackedVector2Array([h + Vector2(-1.9, -0.4), h + Vector2(-1.5, -4), h + Vector2(1.5, -4), h + Vector2(1.9, -0.4)]), Color("#d9a520"))
		"jungle":
			for i in 3:
				var an := -PI / 2 + (i - 1) * 0.5
				ci.draw_line(h + Vector2(0, -1.4), h + Vector2(0, -1.4) + Vector2(cos(an), sin(an)) * 4.5, [Color("#c0263a"), Color("#e5b83a"), Color("#2f8f4a")][i], 1.0)


## Игрушечный всадник: конь перебирает ногами, всадник с копьём
func _toy_rider(ci: CanvasItem, o: Vector2, col: Color, c2: Color, cult: String, ph: float, moving: bool) -> void:
	var line := Color(0.1, 0.08, 0.05, 0.9)
	var horse := Color("#7a5232") if int(ph) % 2 == 0 else Color("#5a3a22")
	horse = Color("#6e4a2c")
	var sw := sin(ph) * 1.8 if moving else 0.0
	var bob := -absf(sin(ph)) * 0.6 if moving else 0.0
	ci.draw_colored_polygon(_ell(o + Vector2(1, 1.2), 6.5, 2.0, 14), Color(0.05, 0.04, 0.02, 0.35))
	ci.draw_colored_polygon(_ell(o + Vector2(0, 0.6), 6, 1.6, 14), Color("#3d5a2a"))
	ci.draw_colored_polygon(_ell(o, 6, 1.6, 14), Color("#5a7a3a"))
	var bc := o + Vector2(0, -5.5 + bob)
	# ноги коня
	for lx in [-3.2, -1.8, 2.0, 3.3]:
		var s2: float = sw if lx < 0 else -sw
		ci.draw_line(bc + Vector2(lx, 1), o + Vector2(lx + s2, -0.3), horse.darkened(0.25), 1.1)
	# тело и голова коня
	ci.draw_colored_polygon(_ell(bc, 4.6, 2.2, 16), horse)
	ci.draw_colored_polygon(_ell(bc + Vector2(-0.8, -0.6), 3.0, 1.0, 12), horse.lightened(0.15))
	ci.draw_colored_polygon(PackedVector2Array([bc + Vector2(3.0, -1.2), bc + Vector2(5.4, -5.0), bc + Vector2(7.2, -4.2), bc + Vector2(4.8, -0.2)]), horse)
	ci.draw_line(bc + Vector2(3.4, -2.0), bc + Vector2(5.0, -5.0), Color("#2a1d12"), 0.9)
	# попона
	ci.draw_colored_polygon(PackedVector2Array([bc + Vector2(-2.2, -1.8), bc + Vector2(1.6, -1.8), bc + Vector2(1.8, 1.4), bc + Vector2(-2.4, 1.4)]), c2)
	# всадник
	var rp := bc + Vector2(-0.3, -2.0)
	var body := PackedVector2Array([rp + Vector2(-1.7, 0), rp + Vector2(-1.4, -4.2), rp + Vector2(1.4, -4.2), rp + Vector2(1.7, 0)])
	ci.draw_polygon(body, PackedColorArray([col.lightened(0.25), col.lightened(0.25), col.darkened(0.3), col.darkened(0.3)]))
	ci.draw_polyline(body + PackedVector2Array([body[0]]), line, 0.5, true)
	var head := rp + Vector2(0, -5.8)
	ci.draw_circle(head, 1.6, Color("#e8c49a") if cult in ["west", "tsar", "north", "highland", "republic", "priest"] else Color("#b07a4e"))
	_toy_hat(ci, head, cult, col)
	ci.draw_line(rp + Vector2(1.6, -1.5), rp + Vector2(5.5, -13.5), Color("#5a3d22"), 0.9)
	ci.draw_colored_polygon(PackedVector2Array([rp + Vector2(5.0, -13.2), rp + Vector2(6.1, -16.0), rp + Vector2(6.2, -12.8)]), Color("#d3d8df"))


# ---------- Торговые пути на карте ----------
## Свои пути видны всегда, чужие — только самые оживлённые. Море — синие линии и корабли,
## река — бирюзовые и барки, суша — бурые пунктиры и караваны (верблюды у южных народов, повозки у рыцарей).
## Проливы на путях отмечены цепью между башен и флагом хозяина.
## Скорость караванов, точек карты за игровой час (войска идут около 9)
const CONVOY_SPEED := {"land": 4.0, "river": 5.0, "sea": 7.0}


var menu_hours := 0.0
## В главном меню на фоне видны все пути и караваны, без учёта игрока
var menu_all := false


func _game_hours() -> float:
	if not game:
		return menu_hours
	return menu_hours + (((float(game.year) * 12.0 + game.month) * Game.MONTH_DAYS + game.day) * 24.0 + game.hour + game.hour_fraction())


func _dotted(ci: CanvasItem, pts: PackedVector2Array, acc: PackedFloat32Array, col: Color, r: float, step: float, i0 := 0, i1 := -1) -> void:
	if i1 < 0:
		i1 = pts.size() - 1
	# шаг точек привязан к началу пути, чтобы точки не прыгали при сдвиге карты
	var d := ceilf((acc[i0] - step * 0.5) / step) * step + step * 0.5
	var i := i0 + 1
	while i <= i1:
		while d <= acc[i]:
			var seg := maxf(0.0001, acc[i] - acc[i - 1])
			ci.draw_circle(pts[i - 1].lerp(pts[i], (d - acc[i - 1]) / seg), r * 0.5, col)
			d += step
		i += 1


const ROUTE_COL := {"sea": Color(0.85, 0.92, 1.0), "river": Color(0.35, 0.7, 0.82), "land": Color(0.9, 0.74, 0.46)}


func _route_line(rk: String, r: Dictionary) -> Array:
	if _rt_ver != game.sim.routes_ver:
		_rt_cache.clear()
		_rt_ver = game.sim.routes_ver
	if _rt_cache.has(rk):
		return _rt_cache[rk]
	var src: PackedVector2Array = r.pts
	var pts := PackedVector2Array()
	for v in src:
		pts.append((v + Vector2(0.5, 0.5)) * CELL)
	if pts.size() > 2:
		pts = _chaikin(_chaikin(pts))
	var acc := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		acc.append(acc[i - 1] + pts[i].distance_to(pts[i - 1]))
	var box := Rect2(pts[0], Vector2.ZERO)
	for v in pts:
		box = box.expand(v)
	# куски по 16 точек со своими рамками: рисуем только видимые куски
	var chunks: Array = []
	var i0 := 0
	while i0 < pts.size() - 1:
		var i1 := mini(i0 + 16, pts.size() - 1)
		var cb := Rect2(pts[i0], Vector2.ZERO)
		for q in range(i0, i1 + 1):
			cb = cb.expand(pts[q])
		chunks.append([i0, i1, cb])
		i0 = i1
	var res := [pts, acc, box, chunks]
	_rt_cache[rk] = res
	return res


## Видимые отрезки пути: пары [начало, конец] по номерам точек
func _vis_runs(L: Array, vr: Rect2) -> Array:
	var runs: Array = []
	for c in L[3]:
		if not vr.intersects(c[2]):
			continue
		if not runs.is_empty() and runs[-1][1] == c[0]:
			runs[-1][1] = c[1]
		else:
			runs.append([c[0], c[1]])
	return runs


func _along(pts: PackedVector2Array, acc: PackedFloat32Array, d: float) -> Array:
	var lo := 0
	var hi := acc.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if acc[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := maxf(0.0001, acc[hi] - acc[lo])
	var f := clampf((d - acc[lo]) / seg, 0.0, 1.0)
	return [pts[lo].lerp(pts[hi], f), pts[hi] - pts[lo]]


## Пираты: чёрный флаг над логовом, тёмные корабли на путях
func _draw_pirates(ci: CanvasItem, k: float, view: Rect2) -> void:
	var pr = game.sim.pirates
	if pr == null or not pr.alive():
		return
	var z := _zoom()
	var bp: Vector2 = (pr.base_pos() + Vector2(0.5, 0.5)) * CELL
	if view.grow(60 * k).has_point(bp):
		ci.draw_set_transform(bp, 0, Vector2(k, k) * 1.375)
		ci.draw_line(Vector2(0, 6), Vector2(0, -26), Color(0.25, 0.17, 0.1), 2.2)
		var fl := PackedVector2Array([Vector2(1, -26), Vector2(20, -22), Vector2(18, -15), Vector2(20, -10), Vector2(1, -12)])
		ci.draw_colored_polygon(fl, Color(0.06, 0.06, 0.07))
		ci.draw_circle(Vector2(10, -19), 3.2, Color(0.92, 0.9, 0.85))
		ci.draw_line(Vector2(6, -14), Vector2(14, -14), Color(0.92, 0.9, 0.85), 1.4)
		if z >= 0.9:
			var txt := "Логово пиратов"
			var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			ci.draw_string_outline(_font, Vector2(-tw / 2, 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			ci.draw_string(_font, Vector2(-tw / 2, 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.85, 0.8))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var tex := _art("convoy/cog")
	var hsz := 40.0 * k * 1.1
	for f in pr.fleets():
		if String(f.state) == "rest":
			continue
		var pos: Vector2 = (pr.fleet_pos(f) + Vector2(0.5, 0.5)) * CELL
		if not view.grow(30 * k).has_point(pos):
			continue
		var goal := (Vector2(float(f.goal[0]), float(f.goal[1])) + Vector2(0.5, 0.5)) * CELL
		var left := goal.x < pos.x
		var bob := sin(Time.get_ticks_msec() / 500.0 + float(f.id)) * 1.5 * k
		if tex:
			var t2 := _art("convoy/cog_m") if left else tex
			var sz := Vector2(t2.get_width(), t2.get_height()) * (hsz / float(t2.get_height()))
			ci.draw_texture_rect(t2, Rect2(pos - Vector2(sz.x / 2, sz.y * 0.85 + bob), sz), false, Color(0.62, 0.55, 0.52))
		# чёрный флаг и число кораблей
		ci.draw_set_transform(pos + Vector2(0, -hsz * 0.55 + bob), 0, Vector2(k, k))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -8), Vector2(12, -6), Vector2(0, -2)]), Color(0.05, 0.05, 0.06))
		ci.draw_circle(Vector2(4, -5), 1.4, Color(0.92, 0.9, 0.85))
		var txt2 := "пираты · %d" % int(f.ships)
		var tw2 := _font.get_string_size(txt2, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var rect := Rect2(Vector2(-tw2 / 2 - 4, hsz / k + 2), Vector2(tw2 + 8, 15))
		ci.draw_rect(rect, Color(0.08, 0.06, 0.06, 0.9))
		ci.draw_rect(rect, Color(0.75, 0.2, 0.18), false, 1.2)
		ci.draw_string(_font, Vector2(-tw2 / 2, hsz / k + 13.5), txt2, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.88, 0.85))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _route_lines(ci: CanvasItem, k: float, view: Rect2) -> void:
	var sim: Sim = game.sim
	if sim.routes.is_empty():
		return
	var me := game.player
	var flow: Dictionary = sim.route_flow
	var top := 1.0
	for f in flow.values():
		top = maxf(top, float(f))
	var used_st := {}
	var later: Array = []
	for rk in sim.routes:
		var r: Dictionary = sim.routes[rk]
		var mine: bool = r.a == me or r.b == me
		var fl := float(flow.get(rk, 0.0))
		if not mine and fl < top * 0.2 and not menu_all:
			continue
		var L := _route_line(rk, r)
		var pts: PackedVector2Array = L[0]
		if pts.size() < 2 or not view.grow(60 * k).intersects(L[2]):
			continue
		if _sea_only and r.mode != "sea":
			continue
		var runs := _vis_runs(L, view.grow(20 * k))
		if r.mode == "sea" and not layers.sea:
			continue
		var col: Color = ROUTE_COL.get(r.mode, Color.WHITE)
		var share := sqrt(fl / top)
		var wdt := (0.9 + 1.7 * share) * k
		var a := 0.9 if mine else 0.45
		for rn in runs:
			var sub := pts.slice(rn[0], rn[1] + 1)
			if r.mode == "land":
				# дорога: тёмная обочина и светлая колея пунктиром
				ci.draw_polyline(sub, Color(0.2, 0.13, 0.06, 0.55 * a), wdt + 1.8 * k, true)
				_dashed(ci, sub, Color(col, a), wdt, 6.0 * k)
			elif r.mode == "river":
				ci.draw_polyline(sub, Color(0.06, 0.1, 0.12, 0.35 * a), wdt + 1.4 * k, true)
				ci.draw_polyline(sub, Color(col, a * 0.9), wdt, true)
			else:
				# морской путь: светлые точки, как на лоции
				_dotted(ci, pts, L[1], Color(0.92, 0.96, 1.0, 0.75 * a), (1.0 + 1.1 * share) * k, 7.0 * k, rn[0], rn[1])
		for st in r.get("straits", []):
			used_st[st] = true
	# проливы с хозяевами
	for sid in used_st:
		var st: Dictionary = sim.straits[sid]
		var pos := Vector2(st.x, st.y) * CELL
		if not view.grow(30 * k).has_point(pos):
			continue
		var sz := 18.0 * k
		ci.draw_texture_rect(PixelIcons.tex("strait"), Rect2(pos - Vector2(sz / 2, sz / 2), Vector2(sz, sz)), false)
		var ow := sim.strait_owner(st)
		if ow >= 0:
			Flags.draw(ci, world, ow, Rect2(pos + Vector2(sz * 0.45, -sz * 0.75), Vector2(10.5, 7) * k * 1.2))


var _rl_key := ""
var _rl_rect := Rect2()


## Слой путей перерисовать, если поменялись приближение (шагами), пути, поток товаров
## или карту увели за край уже нарисованного куска (рисуется с запасом в полэкрана вокруг)
# ---------- Дороги ----------
## Большаки соединяют главные города соседних областей и идут через посёлки и деревни по пути;
## от каждого поселения, что осталось в стороне, — просёлок к ближайшей дороге своей области.
## Строится один раз по соседству поселений (по нему же ходят войска), поэтому через море не идёт.
var _roads: Array = []      # [PackedVector2Array точек, большак ли]
var _roads_built := false


func _sub_path(a: int, b: int, allowed: Dictionary) -> Array:
	var S: Array = world["subs"]
	var prev := {a: -1}
	var q: Array = [a]
	var qi := 0
	while qi < q.size():
		var u: int = q[qi]
		qi += 1
		if u == b:
			break
		for v in S[u].get("nb", []):
			var vi := int(v)
			if prev.has(vi) or not allowed.has(int(S[vi].region)):
				continue
			prev[vi] = u
			q.append(vi)
	if not prev.has(b):
		return []
	var path: Array = []
	var c := b
	while c != -1:
		path.push_front(c)
		c = int(prev[c])
	return path


func _road_curve(ids: Array, seed: int) -> PackedVector2Array:
	# точки поселений → плавная кривая с небольшими изгибами (детерминированно)
	var pts := PackedVector2Array()
	for i in ids.size():
		var p := _sub_pos(int(ids[i]))
		pts.append(p)
		if i + 1 < ids.size():
			var q := _sub_pos(int(ids[i + 1]))
			var mid := (p + q) * 0.5
			var nrm := (q - p).orthogonal().normalized()
			var h := float(((seed + i * 131) * 2654435761) % 1000) / 1000.0 - 0.5
			pts.append(mid + nrm * h * p.distance_to(q) * 0.1)
	# сглаживание Чайкина
	for _it in 2:
		if pts.size() < 3:
			break
		var o := PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			o.append(pts[i].lerp(pts[i + 1], 0.25))
			o.append(pts[i].lerp(pts[i + 1], 0.75))
		o.append(pts[pts.size() - 1])
		pts = o
	return pts


func _build_roads() -> void:
	_roads.clear()
	_roads_built = true
	var P: Array = world["provinces"]
	var S: Array = world["subs"]
	var on_road := {}
	var done := {}
	for p in P:
		for nq in p.nb:
			var q := int(nq)
			if q < 0 or q >= P.size():
				continue
			var key := "%d|%d" % [mini(p.id, q), maxi(p.id, q)]
			if done.has(key):
				continue
			done[key] = true
			var path := _sub_path(int(p.city), int(P[q].city), {int(p.id): true, q: true})
			if path.size() < 2 or path.size() > 10:
				continue
			for sid in path:
				on_road[int(sid)] = true
			_roads.append([_road_curve(path, int(p.id) * 977 + q), true, [int(p.id), q]])
	# просёлки: от каждого поселения в стороне — к ближайшему поселению на дороге в своей области
	for sb in S:
		var sid := int(sb.id)
		if on_road.has(sid):
			continue
		var allowed := {int(sb.region): true}
		# поиск в ширину до первого поселения на дороге
		var prev := {sid: -1}
		var q2: Array = [sid]
		var qi := 0
		var hit := -1
		while qi < q2.size():
			var u: int = q2[qi]
			qi += 1
			if u != sid and on_road.has(u):
				hit = u
				break
			for v in S[u].get("nb", []):
				var vi := int(v)
				if prev.has(vi) or not allowed.has(int(S[vi].region)):
					continue
				prev[vi] = u
				q2.append(vi)
		if hit < 0:
			continue
		var path2: Array = []
		var c := hit
		while c != -1:
			path2.push_front(c)
			c = int(prev[c])
		for x in path2:
			on_road[int(x)] = true
		_roads.append([_road_curve(path2, sid * 31), false, [int(sb.region)]])


## Вид дороги по уровню (Sim.ROADS): просёлок — земля, тракт — песок, мощёная — серый камень,
## царский тракт — светлые плиты с бордюром. Толщина на экране одна при любом приближении: дороги тонкие.
const ROAD_LOOK := [
	{"w": 1.0, "edge": Color(0.24, 0.16, 0.08, 0.3), "fill": Color(0.76, 0.64, 0.45, 0.75), "dash": Color(0, 0, 0, 0)},
	{"w": 1.5, "edge": Color(0.3, 0.2, 0.08, 0.55), "fill": Color(0.86, 0.74, 0.46, 0.95), "dash": Color(0, 0, 0, 0)},
	{"w": 1.9, "edge": Color(0.16, 0.15, 0.14, 0.7), "fill": Color(0.6, 0.58, 0.55, 1.0), "dash": Color(0.82, 0.8, 0.76, 0.9)},
	{"w": 2.4, "edge": Color(0.45, 0.32, 0.08, 0.85), "fill": Color(0.9, 0.87, 0.8, 1.0), "dash": Color(0.62, 0.5, 0.3, 0.9)},
]


func _draw_roads(ci: CanvasItem, view: Rect2, z: float, k: float) -> void:
	if not _roads_built:
		_build_roads()
	var a := clampf((z - 1.05) / 0.5, 0.0, 1.0)
	var sim: Sim = game.sim if game else null
	# сначала простые, потом лучшие — хорошие дороги поверх
	for pass_lvl in 4:
		for r in _roads:
			var pts: PackedVector2Array = r[0]
			if pts.size() < 2:
				continue
			var regs: Array = r[2] if r.size() > 2 else []
			var lvl := 0
			if sim and not regs.is_empty():
				lvl = 99
				for rg in regs:
					lvl = mini(lvl, sim.road_of(int(rg)))
			if lvl != pass_lvl:
				continue
			var bb := Rect2(pts[0], Vector2.ZERO)
			bb = bb.expand(pts[pts.size() - 1]).expand(pts[pts.size() / 2])
			if not view.intersects(bb.grow(12)):
				continue
			var big: bool = r[1]
			if not big and lvl == 0 and z < 1.6:
				continue
			var lk: Dictionary = ROAD_LOOK[lvl]
			var aa := a if (big or lvl > 0) else a * clampf((z - 1.6) / 0.6, 0.0, 1.0)
			var w: float = float(lk.w) * (1.0 if big else 0.75) * k
			var ec: Color = lk.edge
			var fc: Color = lk.fill
			ci.draw_polyline(pts, Color(ec, ec.a * aa), w + 1.1 * k, true)
			ci.draw_polyline(pts, Color(fc, fc.a * aa), w, true)
			var dc: Color = lk.dash
			if dc.a > 0 and z >= 1.8:
				# камни мостовой / вёрсты царского тракта
				_dashed(ci, pts, Color(dc, dc.a * aa), maxf(0.5 * k, w * 0.32), (2.0 if lvl == 2 else 5.0) * k)


func _check_route_layer() -> void:
	if not game:
		return
	var rl := get_node_or_null("Routes")
	if not rl:
		return
	var zb := int(round(log(_zoom()) / log(1.15)))
	var key := "%s|%d|%d|%d|%d|%s|%s" % [show_routes, zb, game.sim.routes_ver, int(world.get("turn", 0)), game.player, layers.get("sea", true), menu_all]
	var view := _view_rect()
	if key != _rl_key or not _rl_rect.encloses(view):
		_rl_key = key
		_rl_rect = view.grow(maxf(view.size.x, view.size.y) * 0.6)
		rl.queue_redraw()


func _draw_route_layer(ci: CanvasItem) -> void:
	if not game or game.sim.routes.is_empty():
		return
	# без слоя «Торговые пути» видны только морские: суда ходят между торговыми портами
	_sea_only = not show_routes
	_route_lines(ci, 1.0 / _zoom(), _rl_rect)
	_sea_only = false


func _draw_routes(ci: CanvasItem, k: float, t: float, view: Rect2) -> void:
	## Здесь только грузы в пути: линии рисует слой Routes
	var sim: Sim = game.sim
	if sim.routes.is_empty():
		return
	var me := game.player
	var flow: Dictionary = sim.route_flow
	var top := 1.0
	for f in flow.values():
		top = maxf(top, float(f))
	var later: Array = []
	for rk in sim.routes:
		var r: Dictionary = sim.routes[rk]
		var mine: bool = r.a == me or r.b == me
		var fl := float(flow.get(rk, 0.0))
		if not mine and fl < top * 0.2 and not menu_all:
			continue
		var L := _route_line(rk, r)
		var pts: PackedVector2Array = L[0]
		if pts.size() < 2 or not view.grow(60 * k).intersects(L[2]):
			continue
		if r.mode == "sea" and not layers.sea:
			continue
		if _sea_only and r.mode != "sea":
			continue
		if fl > 0.0 or mine or menu_all:
			later.append([r, L, maxf(fl, top * 0.3) if menu_all else fl])
	# грузы в пути поверх линий
	for it in later:
		var r: Dictionary = it[0]
		var pts: PackedVector2Array = it[1][0]
		var acc: PackedFloat32Array = it[1][1]
		var total := acc[acc.size() - 1]
		if total < 1.0:
			continue
		var n := 1 + int(round(2.0 * float(it[2]) / top))
		var ic := "cog"
		if r.mode == "river":
			ic = "barge"
		elif r.mode == "land":
			var st_a := PixelTroops.style_of(world["nations"][r.a])
			ic = "camel" if st_a == "arabs" or st_a == "nomads" else "cart"
		# караваны идут по игровому времени, как войска: на паузе стоят, на скорости ×5 идут быстрее
		var spd: float = CONVOY_SPEED.get(r.mode, 5.0)
		var gh := _game_hours()
		var hsz := 22.0 * k * 1.1
		var seed := float(hash(r.a * 977 + r.b)) * 0.001
		for i in n:
			var back := i % 2 == 1
			var d0 := fmod(gh * spd + seed + total * float(i) / n, total)
			var d := total - d0 if back else d0
			var pa := _along(pts, acc, d)
			var pos: Vector2 = pa[0]
			if not view.grow(20 * k).has_point(pos):
				continue
			var dir: Vector2 = pa[1] * (-1.0 if back else 1.0)
			var tex := _art("convoy/%s%s" % [ic, "_m" if dir.x < 0 else ""])
			if not tex:
				continue
			var sz := Vector2(tex.get_width(), tex.get_height()) * (hsz / float(tex.get_height()))
			ci.draw_texture_rect(tex, Rect2(pos - Vector2(sz.x / 2, sz.y * 0.85), sz), false)




## Мятежные области: вилы с факелом над городом и число мятежников, факел мерцает
func _draw_revolts(ci: CanvasItem, k: float, t: float, view: Rect2) -> void:
	for p in world["provinces"]:
		var rv = p.get("revolt")
		if not rv or not _vis(p.id):
			continue
		var pos := _sub_pos(p.city) + Vector2(10, -14) * k
		if not view.grow(30 * k).has_point(pos):
			continue
		var sz := (20.0 + sin(t * 5.0 + p.id) * 1.5) * k
		ci.draw_circle(pos, sz * 0.62, Color(0.6, 0.1, 0.05, 0.55))
		ci.draw_texture_rect(PixelIcons.tex("revolt"), Rect2(pos - Vector2(sz / 2, sz / 2), Vector2(sz, sz)), false)
		var txt := "%dк" % int(rv.units)
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		ci.draw_set_transform(pos + Vector2(0, sz * 0.55), 0, Vector2(k, k))
		var r := Rect2(Vector2(-tw / 2 - 4, 0), Vector2(tw + 8, 14))
		ci.draw_rect(r, Color(0.45, 0.06, 0.04, 0.92))
		ci.draw_string(_font, Vector2(-tw / 2, 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.92, 0.8))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)



# ---------- Режимы карты ----------
## Страны (обычный), богатство, люди, торговля, верность, отношения, замыслы ИИ, цены, ресурсы.
## Каждая область окрашивается по своему числу: от красного (мало, плохо) через жёлтый к зелёному.
const MODES := [
	["", "Страны", "mode_political"], ["wealth", "Богатство областей", "coins"], ["pop", "Люди", "people"],
	["trade", "Торговля стран", "trade"], ["loyalty", "Верность и мятежи", "revolt"], ["relations", "Отношения с вами", "relation"],
	["strategy", "Замыслы стран", "strategy"], ["prices", "Рост цен", "prices"], ["resources", "Ресурсы", "ore"],
	["feudal", "Феодальные владения", "est_nobles"], ["religion", "Религии мира", "monastery"], ["culture", "Народы мира", "people"],
	["military", "Военная карта", "war"], ["infra", "Инфраструктура", "build"],
	["mobil", "Мобилизация и резервы", "army_tab"], ["occup", "Оккупация и контроль", "war"], ["ruin", "Разрушения и восстановление", "build"],
]
const FEUD_CROWN := Color(0.98, 0.9, 0.55, 0.85)
const FEUD_FACTION := Color(0.95, 0.5, 0.12, 0.85)
const FEUD_REBEL := Color(0.8, 0.08, 0.05, 0.88)
const STRAT_COL := {"merchant": Color("#3f8fd8"), "conqueror": Color("#c8342b"), "industrial": Color("#d88a2a"),
	"banker": Color("#e6c33a"), "isolation": Color("#7a5aa8")}
const RES_COL := {"strategic": Color("#8c8c94"), "luxury": Color("#a05ad0"), "food": Color("#4aa84a")}


func set_mode(m: String) -> void:
	map_mode = m
	_mode_turn = -1
	if m == "trade":
		show_routes = true
	_repaint_mode()


func _repaint_mode() -> void:
	_mode_cache.clear()
	m_prep()
	if _pal_img:
		for p in world["provinces"]:
			_write_region(p.id)
		_pal_tex.update(_pal_img)
	_redraw()


func m_prep() -> bool:
	if map_mode == "":
		return false
	var top := 0.0001
	match map_mode:
		"wealth":
			for p in world["provinces"]:
				var v := _wealth(p)
				_mode_cache[p.id] = v
				top = maxf(top, v)
		"pop":
			for p in world["provinces"]:
				var v2 := float(p.pop) / maxf(1.0, float(p.cells))
				_mode_cache[p.id] = v2
				top = maxf(top, v2)
		"trade":
			for n in world["nations"]:
				if n.alive:
					var tm: Dictionary = n.get("trade_m", {})
					var v3 := float(tm.get("export", 0)) + float(tm.get("import", 0))
					_mode_cache["n%d" % n.id] = v3
					top = maxf(top, v3)
	_mode_cache["top"] = top
	return true


func _wealth(p: Dictionary) -> float:
	var v := float(p.dev) * 14.0 + float(p.pop) / 1000.0 * 1.2
	for sid in p.subs:
		for b in world["subs"][sid].get("bld", []):
			v += float(Buildings.DEFS[b].get("income", 0)) + float(Buildings.DEFS[b].get("workers", 0)) * 0.3
	return v


## Красный → жёлтый → зелёный по доле 0..1
static func ramp(t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	var c: Color
	if t < 0.5:
		c = Color("#b8342a").lerp(Color("#e8c64a"), t * 2.0)
	else:
		c = Color("#e8c64a").lerp(Color("#3fa84a"), (t - 0.5) * 2.0)
	c.a = 0.72
	return c


func mode_color(pid: int, o: int) -> Color:
	var p: Dictionary = world["provinces"][pid]
	var top := float(_mode_cache.get("top", 1.0))
	var none := Color(0.2, 0.18, 0.15, 0.55)
	match map_mode:
		"mobil":
			if o < 0:
				return none
			var mo = game.sim.mobil
			var res: float = mo.reserve(p)
			if res <= 0.01:
				return none
			if int(world["subs"][p.city].occ) >= 0:
				return Color(0.35, 0.32, 0.3, 0.7)
			# зелёный — резерв нетронут, жёлтый — половина призвана, красный — пусто
			return ramp(clampf(1.0 - mo.drawn(p) / res, 0.0, 1.0))
		"occup":
			var oc = game.sim.occup
			var st: String = oc.status(p)
			if o < 0:
				return none
			match st:
				"оккупирована":
					var by: Color = world["nations"][oc.occupied_by(p)]["color"]
					return Color(by, 0.8)
				"осаждается":
					return Color(0.95, 0.5, 0.1, 0.8)
				"в зоне боёв":
					return Color(0.95, 0.85, 0.25, 0.75)
				"передана по миру":
					return Color(0.6, 0.35, 0.85, 0.75)
				"мятеж":
					return Color(0.6, 0.05, 0.4, 0.8)
			var nc: Color = world["nations"][o]["color"]
			return Color(nc.lerp(Color(0.6, 0.6, 0.6), 0.5), 0.55)
		"ruin":
			if o < 0:
				return none
			var d: float = maxf(game.sim.occup.damage(p), game.sim.region_ruin(p))
			if int(p.get("rebuild", 0)) > 0:
				return Color(0.3, 0.75, 0.9, 0.8)
			if d < 0.02:
				return Color(0.45, 0.6, 0.4, 0.5)
			return Color(0.95, 0.85, 0.35).lerp(Color(0.75, 0.08, 0.05), clampf(d * 1.6, 0.0, 1.0)) * Color(1, 1, 1, 0.82)
		"wealth":
			if o < 0:
				return none
			return ramp(sqrt(float(_mode_cache.get(pid, 0.0)) / top))
		"pop":
			if o < 0:
				return none
			return ramp(sqrt(float(_mode_cache.get(pid, 0.0)) / top))
		"trade":
			if o < 0:
				return none
			return ramp(sqrt(float(_mode_cache.get("n%d" % o, 0.0)) / top))
		"loyalty":
			if o < 0:
				return none
			if p.get("revolt"):
				return Color(0.85, 0.1, 0.05, 0.85)
			var n: Dictionary = world["nations"][o]
			var lo := 100.0
			for k in n.get("estates", {}):
				lo = minf(lo, float(n.estates[k].loy))
			if lo >= 100.0:
				lo = 0.0
			return ramp((lo + 60.0) / 120.0)
		"relations":
			if o < 0:
				return none
			if o == game.player:
				return Color(0.45, 0.7, 1.0, 0.75)
			if game.sim.at_war(o, game.player):
				return Color(0.75, 0.08, 0.05, 0.85)
			return ramp((game.sim.rel(game.player, o) + 100.0) / 200.0)
		"strategy":
			if o < 0:
				return none
			if o == game.player:
				return Color(0.95, 0.95, 0.9, 0.7)
			var c: Color = STRAT_COL[game.sim.strategy_of(o)]
			c.a = 0.72
			return c
		"prices":
			if o < 0:
				return none
			var pl := float(world["nations"][o].get("price_lvl", 1.0))
			return ramp(1.0 - (pl - 1.0) / 1.0)
		"military":
			if o < 0:
				return Color(0.3, 0.27, 0.22, 0.55)
			var me := game.player
			var wc: Color
			if o == me:
				wc = Color(0.25, 0.6, 0.3).lerp(Color(0.6, 0.9, 0.5), clampf(float(p.fort) / 3.0, 0.0, 1.0))
			elif game.sim.at_war(o, me):
				wc = Color(0.8, 0.12, 0.08)
			elif game.sim.allied(o, me):
				wc = Color(0.3, 0.5, 0.95)
			elif not game.sim.enemies_of(o).is_empty():
				wc = Color(0.9, 0.55, 0.15)
			else:
				wc = Color(0.55, 0.52, 0.48)
			if p.get("revolt"):
				wc = Color(0.6, 0.05, 0.4)
			wc.a = 0.8
			return wc
		"infra":
			if o < 0:
				return none
			var bcount := 0
			for sid in p.subs:
				bcount += world["subs"][sid].get("bld", []).size()
			var inf_v := clampf(float(bcount) / maxf(1.0, float(p.subs.size()) * 2.0), 0.0, 1.0) * (1.0 - game.sim.region_ruin(p))
			return ramp(inf_v)
		"religion":
			var fsr = game.sim.faith
			var rk: String = fsr.top_of(fsr.region_rel(pid))
			if rk == "":
				return none
			var rcol: Color = fsr.rel_color(rk)
			var share := float(fsr.region_rel(pid).get(rk, 1.0))
			rcol = rcol.lerp(Color(0.25, 0.22, 0.2), clampf((1.0 - share) * 0.8, 0.0, 0.5))
			rcol.a = 0.85
			return rcol
		"culture":
			var fsc = game.sim.faith
			var ck: String = fsc.top_of(fsc.region_cul(pid))
			if ck == "":
				return none
			var ccol: Color = fsc.cul_color(int(ck))
			var cshare := float(fsc.region_cul(pid).get(ck, 1.0))
			ccol = ccol.lerp(Color(0.25, 0.22, 0.2), clampf((1.0 - cshare) * 0.8, 0.0, 0.5))
			ccol.a = 0.85
			return ccol
		"feudal":
			if o < 0:
				return none
			var fn: Dictionary = world["nations"][o]
			if fn.has("rebel_of"):
				return FEUD_REBEL
			var cr = game.sim.court
			var v: Dictionary = cr.region_vassal(pid)
			var base: Color = fn["color"]
			if v.is_empty():
				var cc := base.lerp(FEUD_CROWN, 0.55)
				cc.a = 0.85
				return cc
			for f in cr.C.factions:
				if f.members.has(int(v.id)):
					return FEUD_FACTION
			var tv: Dictionary = cr.top_of(v)
			var hh := fposmod(base.h + (float((int(tv.id) * 37) % 9) - 4.0) * 0.03, 1.0)
			var vc := Color.from_hsv(hh, clampf(base.s * 0.9 + 0.1, 0.2, 0.9), clampf(base.v * (0.62 if int(v.rank) == 0 else 0.5), 0.2, 0.8))
			vc.a = 0.8
			return vc
		"resources":
			var r := String(p.get("res", ""))
			if r == "":
				return Color(0.22, 0.2, 0.17, 0.5)
			var rc: Color = RES_COL.get(Sim.RESOURCES[r]["kind"], Color.WHITE)
			rc.a = 0.8 if p.get("mine", 0) > 0 else 0.5
			return rc
	return Color(0, 0, 0, 0)


## Подпись к режиму: [[цвет, текст], ...]
func mode_legend() -> Array:
	match map_mode:
		"mobil":
			return [[ramp(1.0), "резерв нетронут"], [ramp(0.5), "половина призвана"], [ramp(0.0), "некого призывать"], [Color(0.35, 0.32, 0.3), "город занят врагом"]]
		"occup":
			return [[Color(0.6, 0.6, 0.6), "под контролем владельца"], [Color(0.95, 0.85, 0.25), "в зоне боёв (заняты деревни)"], [Color(0.95, 0.5, 0.1), "осаждается"], [Color(0.85, 0.2, 0.2), "оккупирована (цвет оккупанта)"], [Color(0.6, 0.35, 0.85), "передана по миру"], [Color(0.6, 0.05, 0.4), "мятеж"]]
		"ruin":
			return [[Color(0.45, 0.6, 0.4), "цела"], [Color(0.95, 0.85, 0.35), "лёгкие разрушения"], [Color(0.75, 0.08, 0.05), "разорена"], [Color(0.3, 0.75, 0.9), "идёт восстановление"]]
		"wealth", "pop", "trade":
			return [[ramp(0.0), "мало"], [ramp(0.5), "средне"], [ramp(1.0), "больше всех"]]
		"loyalty":
			return [[Color(0.85, 0.1, 0.05), "мятеж"], [ramp(0.0), "сословие в ярости"], [ramp(0.5), "спокойно"], [ramp(1.0), "все довольны"]]
		"relations":
			return [[Color(0.75, 0.08, 0.05), "война"], [ramp(0.0), "вражда"], [ramp(0.5), "ровно"], [ramp(1.0), "дружба"], [Color(0.45, 0.7, 1.0), "вы"]]
		"strategy":
			var out: Array = []
			for k in STRAT_COL:
				out.append([STRAT_COL[k], Sim.STRATEGIES[k].name])
			return out
		"prices":
			return [[ramp(1.0), "цены как прежде"], [ramp(0.5), "в полтора раза"], [ramp(0.0), "вдвое и выше"]]
		"military":
			return [[Color(0.4, 0.75, 0.4), "ваши земли (светлее — крепче стены)"], [Color(0.8, 0.12, 0.08), "враги"], [Color(0.3, 0.5, 0.95), "союзники"], [Color(0.9, 0.55, 0.15), "воюют с другими"], [Color(0.6, 0.05, 0.4), "восстание"], [Color(0.55, 0.52, 0.48), "в мире"]]
		"infra":
			return [[ramp(0.0), "пусто или разорено"], [ramp(0.5), "постройки есть"], [ramp(1.0), "всё застроено и цело"]]
		"religion":
			var out_r: Array = []
			var seen := {}
			for pr in world["provinces"]:
				var rk2: String = game.sim.faith.top_of(game.sim.faith.region_rel(pr.id))
				if rk2 != "" and not seen.has(rk2):
					seen[rk2] = true
					out_r.append([game.sim.faith.rel_color(rk2), rk2])
			return out_r.slice(0, 12)
		"culture":
			var out_c: Array = []
			for g in Faith.GROUPS:
				var gi: int = Faith.GROUPS.keys().find(g)
				out_c.append([Color.from_hsv(fmod(gi * 0.111, 1.0), 0.5, 0.7), Faith.GROUPS[g].name])
			out_c.append([Color(0.3, 0.27, 0.24), "темнее — пёстрый состав"])
			return out_c
		"feudal":
			return [[FEUD_CROWN, "домен короны"], [Color(0.35, 0.3, 0.45), "земли вассалов: у каждого герцога свой оттенок"], [FEUD_FACTION, "клика недовольных"], [FEUD_REBEL, "мятежники, гражданская война"]]
		"resources":
			return [[RES_COL.strategic, "военные (железо, кони, лес, камень)"], [RES_COL.luxury, "ценные"], [RES_COL.food, "еда"]]
	return []
