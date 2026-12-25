class_name PixelTroops
extends RefCounted
## Пиксельные солдаты. Основа — картинки из Canva (res://troops: пехота, конница, лучники,
## по 4 кадра шага). Одежда и попона перекрашиваются в цвет страны, знамя — в цвет флага.
## Если картинок нет, солдаты рисуются кодом по пикселям (шапка по народу).
## Каждая страна и род войск собираются один раз, потом только рисуются — это быстро.

const SKIN := [Color("#f0c8a0"), Color("#d9a878"), Color("#b07a4e"), Color("#7a4e2e")]
const OUT := Color("#1a120a")
const STEEL := Color("#c9ced6")
const STEEL_D := Color("#7d838c")
const WOOD := Color("#6b4426")
const BOOT := Color("#2a1e14")

static var _cache := {}


## Кадр отряда: kind — spear, bow, xbow, horse, knight (рыцари) или sword; frame 0–3
static func frame(world: Dictionary, owner: int, kind: String, f: int) -> Texture2D:
	var key := "%d|%s" % [owner, kind]
	if not _cache.has(key):
		var own := _own_art(world, owner, kind)
		_cache[key] = own if not own.is_empty() else _build(world, owner, "horse" if kind == "knight" else kind)
	var list: Array = _cache[key]
	return list[f % list.size()]


## Рисунки войск игрока: у каждой страны свой лист на род войск (art/troops/<страна>/<лист>.png,
## полоса из 4 кадров шага). У стран без своих листов — войска похожей страны в их цветах.
const ART_SLUG := {
	"Валдория": "valdoria", "Кэрн": "kern", "Лиорна": "liorna", "Обер": "ober", "Корвен": "korven",
	"Тарсия": "tarsia", "Хладия": "hladia", "Велесград": "velesgrad", "Ургай": "urgai", "Остмарк": "ostmark",
	"Белогорье": "belogorie", "Шаар": "shaar", "Кемет": "kemet", "Зейн": "zein", "Мбари": "mbari",
	"Ашур": "ashur", "Тамир": "tamir",
}
const ART_SHEET := {"spear": "infantry", "sword": "infantry", "bow": "archer", "xbow": "archer",
	"horse": "cavalry_lance", "knight": "cavalry_sword"}
## Северяне Хладии бьются пешими: вместо конницы у них хускарлы и гвардия ярла
const ART_SHEET_BY := {"hladia": {"sword": "infantry_heavy", "horse": "infantry_heavy", "knight": "infantry_elite"}}


static func has_art(world: Dictionary, owner: int) -> bool:
	return ART_SLUG.has(world["nations"][owner].get("base", ""))


static func _own_art(world: Dictionary, owner: int, kind: String) -> Array:
	var slug: String = ART_SLUG.get(world["nations"][owner].get("base", ""), "")
	if slug == "":
		return []
	var sheet: String = ART_SHEET_BY.get(slug, {}).get(kind, ART_SHEET.get(kind, "infantry"))
	var path := "res://art/troops/%s/%s.png" % [slug, sheet]
	if not ResourceLoader.exists(path):
		return []
	var img: Image = (load(path) as Texture2D).get_image()
	if img == null:
		return []
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var fw := img.get_width() / 4
	var out: Array = []
	for k in 4:
		var c := img.get_region(Rect2i(k * fw, 0, fw, img.get_height()))
		c.generate_mipmaps()
		var t := ImageTexture.create_from_image(c)
		t.set_meta("own", true)
		out.append(t)
	return out


## Размер фигурки на карте: h — высота пешего воина. Всадники чуть выше, по ширине не растягиваются
static func draw_size(tex: Texture2D, kind: String, h: float) -> Vector2:
	var sz := Vector2(tex.get_width(), tex.get_height())
	if tex.has_meta("own"):
		var rider := sz.x > sz.y * 0.85
		return sz * (h * (1.25 if rider else 1.08) / sz.y)
	if kind == "horse" or kind == "knight":
		return sz * (h * 1.3 / sz.x)
	return sz * (h / sz.y)


static func clear() -> void:
	_cache.clear()


static var _sheets := {}


## Лист кадров из Canva и его маска перекраски
static func _sheet(name: String) -> Array:
	if _sheets.has(name):
		return _sheets[name]
	var res: Array = []
	# рисунки игрока (art/units) важнее прежних из Canva (troops)
	var a := "res://art/units/%s.png" % name
	var m := "res://art/units/%s_mask.png" % name
	if not (ResourceLoader.exists(a) and ResourceLoader.exists(m)):
		a = "res://troops/%s.png" % name
		m = "res://troops/%s_mask.png" % name
	if ResourceLoader.exists(a) and ResourceLoader.exists(m):
		var ia: Image = (load(a) as Texture2D).get_image()
		var im: Image = (load(m) as Texture2D).get_image()
		if ia and im:
			ia.decompress()
			im.decompress()
			ia.convert(Image.FORMAT_RGBA8)
			im.convert(Image.FORMAT_RGBA8)
			res = [ia, im]
	_sheets[name] = res
	return res


static func _recolor(px: Color, target: Color) -> Color:
	var v := clampf(px.v / 0.55 * maxf(0.35, target.v), 0.0, 1.0)
	return Color.from_hsv(target.h, clampf(target.s * 0.95, 0.25, 1.0), v, px.a)


## Культура войск и флота: рыцари, арабы или кочевники. У стран «Мира Столетий» она идёт от флага
## (дракон, орёл, лев — рыцари; полумесяц, феникс — арабы; конь, волк — кочевники)
const STYLE_BY_BASE := {
	"Валдория": "knights", "Лиорна": "knights", "Обер": "knights", "Корвен": "knights", "Тарсия": "knights",
	"Хладия": "knights", "Велесград": "knights", "Остмарк": "knights", "Белогорье": "knights",
	"Шаар": "arabs", "Кемет": "arabs", "Зейн": "arabs", "Ашур": "arabs", "Тамир": "arabs",
	"Кэрн": "nomads", "Ургай": "nomads", "Мбари": "nomads",
}
const STYLE_NAMES := {"knights": "Рыцари", "arabs": "Арабы", "nomads": "Кочевники"}


static func style_of(n: Dictionary) -> String:
	if STYLE_BY_BASE.has(n.get("base", "")):
		return STYLE_BY_BASE[n.base]
	var cult: String = n.get("culture", "west")
	if cult in ["sultan", "priest_south", "ashur"]:
		return "arabs"
	if n.get("gov", "") == "tribes" or cult in ["steppe", "jungle"]:
		return "nomads"
	return "knights"


## Окончание имени картинки по культуре: у рыцарей — прежние картинки без окончания
static func suffix(style: String) -> String:
	return {"arabs": "_arab", "nomads": "_nomad"}.get(style, "")


static func _from_canva(name: String, col: Color, c2: Color) -> Array:
	var sh := _sheet(name)
	if sh.is_empty():
		return []
	var ia: Image = sh[0]
	var im: Image = sh[1]
	var fw := ia.get_width() / 4
	var fh := ia.get_height()
	var out: Array = []
	# В листе пехоты третий кадр развёрнут щитом в другую сторону — шаг собираем из похожих
	var order: Array = [0, 1, 3, 1] if name == "infantry" and not ResourceLoader.exists("res://art/units/infantry.png") else [0, 1, 2, 3]
	for k in 4:
		var f: int = order[k]
		var img := Image.create(fw, fh, false, Image.FORMAT_RGBA8)
		for y in fh:
			for x in fw:
				var c := ia.get_pixel(f * fw + x, y)
				if c.a < 0.5:
					continue
				var mk := im.get_pixel(f * fw + x, y)
				if mk.r > 0.5:
					c = _recolor(c, col)
				elif mk.g > 0.5:
					c = _recolor(c, c2)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		out.append(ImageTexture.create_from_image(img))
	return out


static func _build(world: Dictionary, owner: int, kind: String) -> Array:
	var n: Dictionary = world["nations"][owner]
	var col: Color = n.color
	var sh: Array = Flags.shapes(world, owner)
	var c2: Color = sh[1].c if sh.size() > 1 else col.lightened(0.5)
	if c2.is_equal_approx(col):
		c2 = col.lightened(0.45)
	var base_name := "cavalry" if kind == "horse" else ("archer" if kind in ["bow", "xbow"] else "infantry")
	var canva := _from_canva(base_name + suffix(style_of(n)), col, c2)
	if canva.is_empty():
		canva = _from_canva(base_name, col, c2)
	if not canva.is_empty():
		return canva
	var skin: Color = SKIN[clampi(int(n.get("skin", 0)), 0, 3)]
	var cult: String = n.get("culture", "west")
	var out: Array = []
	for f in 4:
		var img: Image
		if kind == "horse":
			img = _rider(col, c2, skin, cult, f)
		else:
			img = _foot(col, c2, skin, cult, kind, f)
		_outline(img)
		out.append(ImageTexture.create_from_image(img))
	return out


static func _p(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_p(img, xx, yy, c)


## Тёмный контур вокруг фигуры — главный признак пиксельного рисунка
static func _outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var add: Array = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixel(q.x, q.y).a > 0.5 and img.get_pixel(q.x, q.y) != OUT:
					add.append(Vector2i(x, y))
					break
	for v in add:
		img.set_pixel(v.x, v.y, OUT)


## Пеший воин 16×22: шапка 0–4, голова 4–8, мундир 9–15, ноги 16–20
static func _foot(col: Color, c2: Color, skin: Color, cult: String, kind: String, f: int) -> Image:
	var img := Image.create(16, 23, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := 7
	var light := col.lightened(0.28)
	var dark := col.darkened(0.32)
	var trou := col.darkened(0.6)
	# ноги: шаг по кадрам
	var legs: Array = [[0, 0], [-1, 1], [0, 0], [1, -1]][f]
	_rect(img, cx - 2 + legs[0], 16, 2, 4, trou)
	_rect(img, cx + 1 + legs[1], 16, 2, 4, trou.darkened(0.2))
	_rect(img, cx - 2 + legs[0], 20, 2, 1, BOOT)
	_rect(img, cx + 1 + legs[1], 20, 2, 1, BOOT)
	if f == 1 or f == 3:
		_p(img, cx - 3 + legs[0], 20, BOOT)
		_p(img, cx + 3 + legs[1], 20, BOOT)
	# мундир: свет слева, тень справа, пояс цвета флага
	_rect(img, cx - 3, 9, 7, 7, col)
	_rect(img, cx - 3, 9, 2, 7, light)
	_rect(img, cx + 3, 9, 1, 7, dark)
	_rect(img, cx - 3, 14, 7, 1, c2)
	_p(img, cx, 10, c2)
	_p(img, cx, 11, c2)
	# голова
	_rect(img, cx - 2, 5, 5, 4, skin)
	_p(img, cx + 1, 6, OUT)
	_p(img, cx - 1, 6, OUT)
	_rect(img, cx + 2, 5, 1, 4, skin.darkened(0.18))
	_hat(img, cx, cult, col, c2)
	# руки: левая машет при ходьбе
	var sw: int = [0, 1, 0, -1][f]
	_rect(img, cx - 4, 10 + maxi(0, sw), 1, 4, dark)
	_p(img, cx - 4, 14 + maxi(0, sw), skin)
	_rect(img, cx + 4, 10, 1, 3, dark)
	_p(img, cx + 4, 13, skin)
	# оружие
	match kind:
		"spear":
			for y in range(1, 20):
				_p(img, cx + 5, y, WOOD)
			_p(img, cx + 5, 0, STEEL)
			_p(img, cx + 5, 1, STEEL)
			_p(img, cx + 4, 2, STEEL_D)
			_p(img, cx + 6, 2, STEEL_D)
		"bow":
			for y in range(7, 19):
				var dx := 0 if y in [7, 18] else (1 if y in [8, 9, 16, 17] else 2)
				_p(img, cx + 5 + dx, y, WOOD)
			for y in range(8, 18):
				_p(img, cx + 5, y, Color("#e8dcc0"))
		"xbow":
			_rect(img, cx + 3, 12, 5, 1, WOOD)
			_p(img, cx + 7, 11, STEEL)
			_p(img, cx + 7, 13, STEEL)
			_p(img, cx + 8, 10, STEEL_D)
			_p(img, cx + 8, 14, STEEL_D)
		_:
			# меч вверх и щит цвета флага
			for y in range(6, 13):
				_p(img, cx + 5, y, STEEL)
			_p(img, cx + 5, 5, Color.WHITE)
			_rect(img, cx + 4, 13, 3, 1, Color("#8a6a2a"))
			_rect(img, cx - 7, 9, 4, 5, c2)
			_rect(img, cx - 6, 14, 2, 1, c2)
			_p(img, cx - 5, 15, c2)
			_rect(img, cx - 7, 9, 1, 5, c2.lightened(0.3))
			_p(img, cx - 5, 11, col)
			_p(img, cx - 5, 12, col)
	return img


static func _hat(img: Image, cx: int, cult: String, col: Color, c2: Color) -> void:
	match cult:
		"west", "republic":
			_rect(img, cx - 3, 3, 7, 2, STEEL)
			_rect(img, cx - 2, 2, 5, 1, STEEL)
			_rect(img, cx + 2, 3, 2, 2, STEEL_D)
			_rect(img, cx - 2, 5, 5, 1, STEEL_D)
			_p(img, cx, 1, col)
			_p(img, cx, 0, col.lightened(0.3))
			_p(img, cx + 1, 0, col)
		"tsar":
			_rect(img, cx - 3, 4, 7, 1, STEEL_D)
			_rect(img, cx - 2, 3, 5, 1, STEEL)
			_rect(img, cx - 1, 2, 3, 1, STEEL)
			_p(img, cx, 1, STEEL)
			_p(img, cx, 0, Color("#e5b83a"))
			_rect(img, cx - 2, 5, 1, 3, Color("#8a8f98"))
			_rect(img, cx + 2, 5, 1, 3, Color("#8a8f98"))
		"north", "highland":
			_rect(img, cx - 2, 2, 5, 3, STEEL)
			_rect(img, cx + 1, 2, 2, 3, STEEL_D)
			_rect(img, cx, 5, 1, 2, STEEL_D)
			if cult == "north":
				_p(img, cx - 3, 2, Color("#efe4cc"))
				_p(img, cx - 4, 1, Color("#efe4cc"))
				_p(img, cx + 3, 2, Color("#efe4cc"))
				_p(img, cx + 4, 1, Color("#efe4cc"))
			else:
				_rect(img, cx - 3, 4, 7, 1, c2)
		"steppe":
			_rect(img, cx - 3, 3, 7, 2, Color("#8a6a42"))
			_rect(img, cx - 2, 1, 5, 2, col.darkened(0.25))
			_p(img, cx, 0, c2)
		"sultan":
			_rect(img, cx - 3, 2, 7, 3, Color("#f2ece0"))
			_rect(img, cx - 2, 1, 5, 1, Color("#f2ece0"))
			_rect(img, cx + 1, 2, 2, 3, Color("#d8d0c0"))
			_p(img, cx, 3, Color("#c0263a"))
			_p(img, cx, 0, Color("#f2ece0"))
		"priest", "priest_south":
			_rect(img, cx - 2, 0, 5, 5, Color("#f4eedc"))
			_rect(img, cx + 1, 0, 2, 5, Color("#d6ccb4"))
			_p(img, cx, 2, Color("#e5b83a"))
			_rect(img, cx - 3, 4, 1, 4, Color("#f4eedc"))
			_rect(img, cx + 3, 4, 1, 4, Color("#d6ccb4"))
		"ashur":
			_rect(img, cx - 2, 1, 5, 4, Color("#d9a520"))
			_rect(img, cx + 1, 1, 2, 4, Color("#a87a10"))
			_rect(img, cx - 2, 3, 5, 1, Color("#2a6fb0"))
			_rect(img, cx - 2, 8, 5, 2, Color("#2a1a10"))
		"jungle":
			_p(img, cx - 2, 2, Color("#c0263a"))
			_p(img, cx - 2, 1, Color("#c0263a"))
			_p(img, cx, 1, Color("#e5b83a"))
			_p(img, cx, 0, Color("#e5b83a"))
			_p(img, cx + 2, 2, Color("#2f8f4a"))
			_p(img, cx + 2, 1, Color("#2f8f4a"))
			_rect(img, cx - 2, 4, 5, 1, c2)
		_:
			_rect(img, cx - 2, 3, 5, 2, col.darkened(0.3))


## Всадник 22×24: конь с ногами в шаге, на нём воин с копьём
static func _rider(col: Color, c2: Color, skin: Color, cult: String, f: int) -> Image:
	var img := Image.create(23, 25, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var horse := Color("#7a4a28")
	var horse_l := Color("#9a6238")
	var horse_d := Color("#4e2e18")
	# ноги коня: рысь
	var lg: Array = [[0, 0, 0, 0], [1, -1, -1, 1], [0, 0, 0, 0], [-1, 1, 1, -1]][f]
	var xs := [4, 7, 13, 16]
	for i in 4:
		_rect(img, xs[i] + lg[i], 18, 2, 5, horse_d if i % 2 else horse)
		_rect(img, xs[i] + lg[i], 23, 2, 1, BOOT)
	# туловище, шея, голова, хвост
	_rect(img, 3, 12, 16, 6, horse)
	_rect(img, 3, 12, 16, 2, horse_l)
	_rect(img, 3, 17, 16, 1, horse_d)
	_rect(img, 17, 8, 3, 6, horse)
	_rect(img, 18, 6, 4, 3, horse)
	_p(img, 21, 7, OUT)
	_p(img, 19, 5, horse_d)
	_rect(img, 1, 12, 2, 5, Color("#2a1a10"))
	_rect(img, 17, 7, 1, 5, Color("#2a1a10"))
	# попона цвета страны
	_rect(img, 7, 13, 8, 5, col)
	_rect(img, 7, 17, 8, 1, c2)
	# всадник
	var cx := 10
	_rect(img, cx - 2, 6, 5, 6, col)
	_rect(img, cx - 2, 6, 2, 6, col.lightened(0.28))
	_rect(img, cx - 2, 10, 5, 1, c2)
	_rect(img, cx - 1, 12, 2, 3, col.darkened(0.6))
	_rect(img, cx - 2, 2, 5, 4, skin)
	_p(img, cx + 1, 3, OUT)
	var tmp := Image.create(16, 23, false, Image.FORMAT_RGBA8)
	tmp.fill(Color(0, 0, 0, 0))
	_hat(tmp, 7, cult, col, c2)
	for y in 6:
		for x in 16:
			var c := tmp.get_pixel(x, y)
			if c.a > 0.5:
				_p(img, x - 7 + cx, y - 3, c)
	# копьё наклонено вперёд
	for k in 11:
		_p(img, cx + 3 + k / 2, 12 - k, WOOD)
	_p(img, cx + 8, 1, STEEL)
	_p(img, cx + 9, 0, STEEL)
	_p(img, cx + 8, 0, STEEL_D)
	return img
