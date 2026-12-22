class_name Flags
extends RefCounted
## Пиксельные флаги. Государственный флаг страны (поле: триколоры, кресты, кайма и другие узоры,
## на нём зверь, дракон, змей, мифическое существо или символ) висит над столицей и в окнах.
## Флаг области — косица с простым знаком в цветах хозяина: над главным городом и посёлками области.
## Знаки нарисованы в scripts/flag_art.gd (создаётся ui_src/make_flags.py).
## У стран «Мира Столетий» флаги заданы вручную, у новых стран узор и знак выводятся из номера.

const W := 36
const H := 24
const UP := 4  # картинка увеличена в 4 раза, чтобы пиксели оставались чёткими при приближении
const INKS := [Color("#f2e6c4"), Color("#1e1a16"), Color("#c8a032"), Color("#8e1f1f"),
	Color("#1f3f7a"), Color("#2f6b3a"), Color("#ffffff"), Color("#5a2a6e")]
const FIELDS := ["plain", "tri_v", "tri_h", "bi_h", "cross", "nordic", "saltire", "bordure", "hoist", "bend", "quarter"]

static var _cache := {}
static var _tex := {}


static func _hash(seed_value: int, id: int, k: int) -> int:
	var h: int = (seed_value * 31 + id * 977 + k * 7919) & 0x7fffffff
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff
	return ((h >> 16) ^ h) & 0x7fffffff


static func _luma(c: Color) -> float:
	return c.r * 0.3 + c.g * 0.59 + c.b * 0.11


## Цвет, который лучше всего виден на base (кроме цветов из avoid)
static func _contrast(base: Color, avoid: Array = []) -> Color:
	var best: Color = INKS[0]
	var bd := -1.0
	for c in INKS:
		if avoid.any(func(a): return a.is_equal_approx(c)):
			continue
		var dd: float = abs(_luma(c) - _luma(base))
		if dd > bd:
			bd = dd
			best = c
	return best


## Описание флага страны: поле, цвета, знак
static func design(world: Dictionary, id: int) -> Dictionary:
	var key := "%d:%d:%s" % [world.get("seed", 0), id, str(world["nations"][id]["color"]) if id >= 0 else ""]
	if _cache.has(key):
		return _cache[key]
	var d := {}
	if id < 0:
		d = {"field": "hide", "cols": [Color("#cdb88a"), Color("#6b4a2b")], "emblem": "", "ink": Color("#6b4a2b"), "acc": Color("#8e3b22")}
		_cache[key] = d
		return d
	var n: Dictionary = world["nations"][id]
	var base: Color = n.color
	var preset: Dictionary = FlagArt.DESIGNS.get(n.get("base", ""), {})
	# Флаг из списка только у исконной страны: отколовшаяся страна с тем же именем получает свой
	if not preset.is_empty() and id < FlagArt.DESIGNS.size():
		var cols: Array = []
		for c in preset.cols:
			cols.append(base if c == "base" else Color(c))
		d = {"field": preset.field, "cols": cols, "emblem": preset.emblem, "ink": Color(preset.ink), "acc": Color(preset.acc), "at": preset.get("at", "center")}
	else:
		var s: int = world.get("seed", 0)
		var c2 := _contrast(base)
		var others := INKS.filter(func(c): return not c.is_equal_approx(c2) and abs(_luma(c) - _luma(base)) > 0.2)
		var c3: Color = others[_hash(s, id, 2) % others.size()] if others.size() > 0 else c2
		var field: String = FIELDS[_hash(s, id, 3) % FIELDS.size()]
		var names: Array = FlagArt.EMBLEMS.keys()
		var em: String = names[_hash(s, id, 4) % names.size()]
		var cols: Array = [base, c2]
		if field in ["tri_v", "tri_h"]:
			cols = [base, c2, c3]
		var at := "center"
		if field in ["hoist", "nordic"]:
			at = "fly"
		elif field == "cross":
			at = "canton"
		var under: Color = c2 if field in ["tri_v", "tri_h"] else base
		var ink := _contrast(under, [])
		d = {"field": field, "cols": cols, "emblem": em, "ink": ink, "acc": Color("#e8c040") if _luma(under) < 0.55 else Color("#8e1f1f"), "at": at}
	_cache[key] = d
	return d


## Цвета флага списком (войска красят щиты и попоны во второй цвет)
static func shapes(world: Dictionary, id: int) -> Array:
	var d := design(world, id)
	var out: Array = []
	for c in d.cols:
		out.append({"c": c})
	if out.size() == 1 or (out[1].c as Color).is_equal_approx(out[0].c):
		out.insert(1, {"c": d.ink})
	return out


static func _fill(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), c)


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a > 0:
		img.set_pixel(x, y, c)


## Маска знака: # — краска, o — золото; ободок outline вокруг, чтобы знак читался на любом поле
static func _mask(img: Image, rows: Array, cx: int, cy: int, ink: Color, acc: Color, outline := Color(0, 0, 0, 0)) -> void:
	var h := rows.size()
	var w: int = String(rows[0]).length()
	var ox: int = cx - w / 2
	var oy := cy - h / 2
	if outline.a > 0:
		for y in h:
			for x in w:
				if String(rows[y])[x] == ".":
					continue
				for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + dd.x
					var ny: int = y + dd.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h or String(rows[ny])[nx] == ".":
						var p := Vector2i(ox + nx, oy + ny)
						if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
							var under := img.get_pixel(p.x, p.y)
							if under.a > 0:
								img.set_pixel(p.x, p.y, under.lerp(outline, 0.55))
	for y in h:
		for x in w:
			var ch: String = String(rows[y])[x]
			if ch != ".":
				_put(img, ox + x, oy + y, acc if ch == "o" else ink)


## Ткань: складки, свет сверху, тёмная кромка
static func _cloth(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate() as Image
	for y in h:
		for x in w:
			var c := src.get_pixel(x, y)
			if c.a == 0:
				continue
			var f := 1.0 + 0.07 * sin(x * TAU / 12.0 + 0.6)
			if y == 0:
				f += 0.12
			elif y == h - 1:
				f -= 0.18
			var edge := x == 0 or y == 0 or x == w - 1 or y == h - 1 \
				or src.get_pixel(mini(x + 1, w - 1), y).a == 0 or src.get_pixel(maxi(x - 1, 0), y).a == 0
			c = Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1), 1.0)
			img.set_pixel(x, y, c.darkened(0.55) if edge else c)


static func _field(img: Image, d: Dictionary) -> void:
	var cols: Array = d.cols
	var a: Color = cols[0]
	var b: Color = cols[1] if cols.size() > 1 else a
	var c: Color = cols[2] if cols.size() > 2 else a
	match d.field:
		"tri_v":
			_fill(img, 0, 0, 12, H, a)
			_fill(img, 12, 0, 24, H, b)
			_fill(img, 24, 0, W, H, c)
		"tri_h":
			_fill(img, 0, 0, W, 8, a)
			_fill(img, 0, 8, W, 16, b)
			_fill(img, 0, 16, W, H, c)
		"bi_h":
			_fill(img, 0, 0, W, 12, a)
			_fill(img, 0, 12, W, H, b)
		"cross":
			_fill(img, 0, 0, W, H, a)
			_fill(img, 15, 0, 21, H, b)
			_fill(img, 0, 9, W, 15, b)
		"nordic":
			_fill(img, 0, 0, W, H, a)
			_fill(img, 9, 0, 13, H, b)
			_fill(img, 0, 10, W, 14, b)
		"saltire":
			_fill(img, 0, 0, W, H, a)
			for x in W:
				var y1 := int(round(x * (H - 1) / float(W - 1)))
				for t in range(-2, 3):
					for yy in [y1 + t, H - 1 - y1 + t]:
						if yy >= 0 and yy < H:
							img.set_pixel(x, yy, b)
		"bordure":
			_fill(img, 0, 0, W, H, b)
			_fill(img, 2, 2, W - 2, H - 2, a)
		"hoist":
			_fill(img, 0, 0, W, H, a)
			_fill(img, 0, 0, 11, H, b)
		"bend":
			for y in H:
				for x in W:
					img.set_pixel(x, y, a if x * H + y * W < W * H else b)
		"quarter":
			_fill(img, 0, 0, W, H, a)
			_fill(img, 18, 0, W, 12, b)
			_fill(img, 0, 12, 18, H, b)
		"hide":
			_fill(img, 0, 0, W, H, a)
			for x in W:
				var y0 := 10 + (2 if (x / 4) % 2 == 0 else -1)
				_fill(img, x, y0, x + 1, y0 + 3, b)
			_fill(img, 26, 3, 29, 9, d.acc)
		_:
			_fill(img, 0, 0, W, H, a)


static func _scaled(img: Image) -> ImageTexture:
	var big := img.duplicate() as Image
	big.resize(img.get_width() * UP, img.get_height() * UP, Image.INTERPOLATE_NEAREST)
	big.generate_mipmaps()
	return ImageTexture.create_from_image(big)


## Нарисованное знамя страны (res://flags/<основа>.png), если есть
static func banner(world: Dictionary, id: int) -> Texture2D:
	var base := ""
	if id >= 0 and id < world["nations"].size():
		base = String(world["nations"][id].get("base", ""))
	if base == "":
		return null
	var key := "b:" + base
	if _tex.has(key):
		return _tex[key]
	var path := "res://flags/%s.png" % base
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex[key] = t
	return t


## Знамя, переложенное в флаг 3:2: середина полотна, чуть сжатая по высоте
static func _from_banner(b: Texture2D) -> Texture2D:
	var img := b.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var ch := mini(h, int(w / 1.2))
	var y0 := int((h - ch) * 0.45)
	var part := img.get_region(Rect2i(0, y0, w, ch))
	part.resize(w, int(w / 1.5), Image.INTERPOLATE_LANCZOS)
	part.generate_mipmaps()
	return ImageTexture.create_from_image(part)


## Государственный флаг страны картинкой
static func texture(world: Dictionary, id: int) -> Texture2D:
	var bn := banner(world, id)
	if bn:
		var bkey := "bf:%d" % id + String(world["nations"][id].get("base", ""))
		if not _tex.has(bkey):
			_tex[bkey] = _from_banner(bn)
		return _tex[bkey]
	var d := design(world, id)
	var key := "n:%d:%d:%s" % [world.get("seed", 0), id, str(d.cols)]
	if _tex.has(key):
		return _tex[key]
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	_field(img, d)
	if d.emblem != "" and FlagArt.EMBLEMS.has(d.emblem):
		var cx := W / 2
		var cy := H / 2
		var rows: Array = FlagArt.EMBLEMS[d.emblem]
		match d.get("at", "center"):
			"fly":
				cx = 24
			"canton":
				# крест делит поле: знак в верхнем углу у древка, маленький
				cx = 8
				cy = 5
				rows = FlagArt.SIGNS.get("star5", rows)
		var ol: Color = Color(0, 0, 0) if _luma(d.ink) > 0.5 else Color(1, 1, 1)
		_mask(img, rows, cx, cy, d.ink, d.acc, ol)
	_cloth(img)
	var t := _scaled(img)
	_tex[key] = t
	return t


## Знак области (имя из FlagArt.SIGNS), один и тот же при любом хозяине
static func region_sign(world: Dictionary, pid: int) -> String:
	var names: Array = FlagArt.SIGNS.keys()
	return names[_hash(world.get("seed", 0), pid, 9) % names.size()]


## Флаг области: косица в цветах хозяина и простой знак области
static func region_texture(world: Dictionary, pid: int, owner: int) -> Texture2D:
	var d := design(world, owner)
	var key := "r:%d:%d:%d:%s" % [world.get("seed", 0), pid, owner, str(d.cols)]
	if _tex.has(key):
		return _tex[key]
	var s: int = world.get("seed", 0)
	var cols: Array = d.cols
	var a: Color = cols[0]
	var b: Color = cols[1] if cols.size() > 1 and not (cols[1] as Color).is_equal_approx(a) else d.ink
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var style := _hash(s, pid, 10) % 3
	_fill(img, 0, 0, W, H, a)
	match style:
		0:
			_fill(img, 0, 0, 7, H, b)
		1:
			_fill(img, 0, 0, W, 3, b)
			_fill(img, 0, H - 3, W, H, b)
		_:
			_fill(img, 0, 0, 5, H, b)
			_fill(img, 5, 0, 7, H, a.darkened(0.3))
	# вырез косицы
	for y in H:
		var depth := int(round(11.0 - abs(y - (H - 1) / 2.0) * 11.0 / (H / 2.0)))
		for x in range(W - maxi(depth, 0), W):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
	var ink: Color = b if abs(_luma(b) - _luma(a)) > 0.28 else _contrast(a)
	_mask(img, FlagArt.SIGNS[region_sign(world, pid)], 16 if style == 1 else 17, H / 2, ink, ink)
	_cloth(img)
	var t := _scaled(img)
	_tex[key] = t
	return t


## Нарисовать государственный флаг на любом CanvasItem в прямоугольнике rect
static func draw(ci: CanvasItem, world: Dictionary, id: int, rect: Rect2) -> void:
	ci.draw_texture_rect(texture(world, id), rect, false)


## Нарисовать флаг области
static func draw_region(ci: CanvasItem, world: Dictionary, pid: int, owner: int, rect: Rect2) -> void:
	ci.draw_texture_rect(region_texture(world, pid, owner), rect, false)
