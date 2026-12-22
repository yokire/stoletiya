class_name Portrait
extends RefCounted
## Портреты правителей, нарисованные кодом. Лицо, причёска, борода и убор зависят от имени,
## строя и народа страны, одежда — в её цветах. Свою картинку можно положить в папку
## portraits рядом с игрой (или в godot/portraits) с именем правителя: «Альберт Второй.png».

const SKIN := [Color("#f1d3b8"), Color("#ddb08a"), Color("#a8724c"), Color("#6e472b")]
const HAIR := [Color("#2a1d14"), Color("#4a3020"), Color("#7a5230"), Color("#b08a4a"), Color("#d9c07a"), Color("#8a3a1e"), Color("#151210")]
const GOLD := Color("#e5b83a")
const GOLD_D := Color("#8a6414")

static var _tex_cache := {}


static func _h(s: String, k: int) -> int:
	var h := 2166136261
	for c in s.to_utf8_buffer():
		h = ((h ^ c) * 16777619) & 0x7fffffff
	h = ((h ^ (k * 7919)) * 16777619) & 0x7fffffff
	return h


## Своя картинка правителя, если игрок её положил
static func custom(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var tex: Texture2D = null
	var dirs := ["res://portraits", OS.get_executable_path().get_base_dir().path_join("portraits"), "user://portraits"]
	for d in dirs:
		for ext in ["png", "jpg", "jpeg", "webp"]:
			var path: String = d.path_join(name + "." + ext)
			if d.begins_with("res://") and ResourceLoader.exists(path):
				tex = load(path)
			elif FileAccess.file_exists(path):
				var img := Image.load_from_file(path)
				if img:
					tex = ImageTexture.create_from_image(img)
			if tex:
				break
		if tex:
			break
	# мелкий портрет из большой картинки: с уменьшенными копиями, чтобы не рябило
	if tex:
		var im := tex.get_image()
		if im:
			if im.is_compressed():
				im.decompress()
			im.generate_mipmaps()
			tex = ImageTexture.create_from_image(im)
	_tex_cache[name] = tex
	return tex


static func _oval(c: Vector2, rx: float, ry: float, n := 28, a0 := 0.0, a1 := TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := a0 + (a1 - a0) * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Нарисовать портрет в прямоугольнике. r — правитель, n — страна, age — возраст
## Картины правителей, присланные игроком: имя, народ, женщина ли.
## У кого своей картины нет (наследники, советники, новые правители), берётся одна из них:
## того же народа и пола, всегда одна и та же для одного имени
const PICS := [["Альберт Второй", "west", false], ["Дунхал Рыжий", "highland", false], ["Паоло Дандо", "west", false],
	["Клемент Третий", "west", false], ["Сигрид", "north", true], ["Ярополк Второй", "tsar", false],
	["Рагнвальд", "north", false], ["Добрыня Сытин", "west", false], ["Бату-Ирген", "steppe", false],
	["Мстислав", "tsar", false], ["Афанасий", "tsar", false], ["Ибрагим Третий", "sultan", false],
	["Анхор", "priest_south", false], ["Карим аль-Бахр", "sultan", false], ["Ойо", "jungle", false],
	["Нефрет", "ashur", true], ["Кваме Счастливый", "jungle", false]]
## Близкие народы, если своего нет
const NEAR := {"highland": "west", "north": "west", "republic": "west", "priest": "west", "steppe": "tsar",
	"priest_south": "sultan", "ashur": "sultan", "jungle": "sultan"}


static func picture(r: Dictionary, n: Dictionary) -> Texture2D:
	var name: String = String(r.get("name", "?"))
	var tex := custom(name)
	if tex:
		return tex
	var female: bool = bool(r.get("female", false))
	var cul: String = String(n.get("culture", "west"))
	var cand: Array = PICS.filter(func(x): return x[1] == cul and x[2] == female)
	if cand.is_empty() and NEAR.has(cul):
		cand = PICS.filter(func(x): return x[1] == NEAR[cul] and x[2] == female)
	if cand.is_empty():
		cand = PICS.filter(func(x): return x[2] == female)
	if cand.is_empty():
		return null
	return custom(String(cand[_h(name, 5) % cand.size()][0]))


static func draw(ci: CanvasItem, rect: Rect2, r: Dictionary, n: Dictionary, age: int) -> void:
	var name: String = r.get("name", "?")
	var tex := picture(r, n)
	var nc: Color = n.get("color", Color.GRAY)
	if tex:
		ci.draw_rect(rect, nc.darkened(0.6))
		ci.draw_texture_rect(tex, rect.grow(-2), false)
		ci.draw_rect(rect, GOLD, false, 1.5)
		return
	var sc := rect.size / Vector2(100, 120)
	ci.draw_set_transform(rect.position, 0, sc)
	var female: bool = r.get("female", false)
	var culture: String = n.get("culture", "west")
	var gov: String = n.get("gov", "monarchy")
	var skin_i: int = clampi(int(n.get("skin", _h(String(n.get("base", "")), 1) % 2)), 0, 3)
	var skin: Color = SKIN[skin_i].lerp(SKIN[mini(3, skin_i + 1)], (_h(name, 2) % 30) / 100.0)
	var hair: Color = HAIR[_h(name, 3) % HAIR.size()]
	if skin_i >= 2:
		hair = HAIR[[0, 6, 1][_h(name, 3) % 3]]
	if age >= 58:
		hair = hair.lerp(Color("#d8d6d0"), 0.75)
	elif age >= 46:
		hair = hair.lerp(Color("#b8b4aa"), 0.35)
	# Фон: овальная рама
	ci.draw_rect(Rect2(0, 0, 100, 120), nc.darkened(0.72))
	ci.draw_colored_polygon(_oval(Vector2(50, 60), 47, 57), nc.darkened(0.45).lerp(Color("#2a2418"), 0.4))
	ci.draw_colored_polygon(_oval(Vector2(50, 50), 34, 34), Color(1, 0.95, 0.8, 0.07))
	# Волосы сзади (у женщин длинные)
	if female:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(27, 42), Vector2(73, 42), Vector2(80, 98), Vector2(20, 98)]), hair.darkened(0.15))
	elif culture == "highland" or culture == "north":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(29, 44), Vector2(71, 44), Vector2(74, 82), Vector2(26, 82)]), hair.darkened(0.15))
	# Одежда
	var robe := nc
	var trim := GOLD
	if gov == "theocracy":
		robe = Color("#efe9da") if culture != "priest_south" else Color("#f4eedc")
		trim = nc
	elif gov == "tribes":
		robe = nc.darkened(0.2)
		trim = Color("#a8875a")
	ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 120), Vector2(14, 96), Vector2(32, 84), Vector2(68, 84), Vector2(86, 96), Vector2(92, 120)]), robe)
	ci.draw_polyline(PackedVector2Array([Vector2(8, 120), Vector2(14, 96), Vector2(32, 84), Vector2(68, 84), Vector2(86, 96), Vector2(92, 120)]), robe.darkened(0.45), 1.5, true)
	if gov == "monarchy" and culture in ["west", "tsar", "north"]:
		# Мантия с мехом
		ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 84), Vector2(70, 84), Vector2(66, 94), Vector2(34, 94)]), Color("#f3efe6"))
		for i in 5:
			ci.draw_circle(Vector2(37 + i * 6.5, 89), 1.0, Color("#1e1a16"))
	else:
		ci.draw_polyline(PackedVector2Array([Vector2(38, 84), Vector2(50, 102), Vector2(62, 84)]), trim, 3.0, true)
	if gov == "theocracy":
		ci.draw_line(Vector2(50, 96), Vector2(50, 116), trim, 3.0)
		ci.draw_line(Vector2(43, 103), Vector2(57, 103), trim, 3.0)
	# Шея и лицо
	ci.draw_rect(Rect2(43, 70, 14, 16), skin.darkened(0.08))
	var face := _oval(Vector2(50, 54), 17.5, 22)
	ci.draw_colored_polygon(face, skin)
	ci.draw_polyline(face, skin.darkened(0.35), 1.2, true)
	# Уши
	ci.draw_colored_polygon(_oval(Vector2(32.5, 56), 3, 5, 12), skin.darkened(0.05))
	ci.draw_colored_polygon(_oval(Vector2(67.5, 56), 3, 5, 12), skin.darkened(0.05))
	# Тень щёк
	ci.draw_colored_polygon(_oval(Vector2(60, 62), 7, 9, 16), Color(0, 0, 0, 0.06))
	# Брови и глаза
	var brow := hair.darkened(0.3)
	var eh := (_h(name, 5) % 3) - 1
	ci.draw_line(Vector2(38, 46 + eh), Vector2(46, 45), brow, 2.2, true)
	ci.draw_line(Vector2(54, 45), Vector2(62, 46 + eh), brow, 2.2, true)
	for ex in [42.0, 58.0]:
		ci.draw_colored_polygon(_oval(Vector2(ex, 51), 3.6, 2.0, 14), Color("#f8f4ec"))
		ci.draw_circle(Vector2(ex + 0.4, 51), 1.5, [Color("#3a2a1a"), Color("#3a5a7a"), Color("#4a6a3a"), Color("#1a1410")][_h(name, 6) % 4])
	# Нос и рот
	ci.draw_polyline(PackedVector2Array([Vector2(50, 51), Vector2(48, 61), Vector2(51.5, 62.5)]), skin.darkened(0.35), 1.4, true)
	var smile := (_h(name, 7) % 3) * 0.6
	ci.draw_polyline(PackedVector2Array([Vector2(44, 68), Vector2(50, 69 + smile), Vector2(56, 68)]), Color("#8a4a3a") if female else skin.darkened(0.45), 1.8 if female else 1.5, true)
	if female:
		ci.draw_colored_polygon(_oval(Vector2(41, 62), 3.5, 2, 12), Color(0.9, 0.4, 0.4, 0.18))
		ci.draw_colored_polygon(_oval(Vector2(59, 62), 3.5, 2, 12), Color(0.9, 0.4, 0.4, 0.18))
	if age >= 50:
		ci.draw_line(Vector2(39, 56), Vector2(41, 58), skin.darkened(0.25), 0.8)
		ci.draw_line(Vector2(61, 56), Vector2(59, 58), skin.darkened(0.25), 0.8)
	# Волосы сверху
	var cap := _oval(Vector2(50, 46), 19, 15, 20, PI, TAU)
	cap.append(Vector2(69, 50))
	cap.append(Vector2(31, 50))
	ci.draw_colored_polygon(cap, hair)
	# Борода
	var beard_chance := {"west": 55, "tsar": 85, "north": 80, "highland": 75, "steppe": 60, "sultan": 85, "ashur": 90, "priest_south": 30, "jungle": 35}
	if not female and (_h(name, 8) % 100) < int(beard_chance.get(culture, 50)) and age >= 22:
		var long_b: bool = culture in ["tsar", "ashur", "north"] or age >= 55
		var bot := 86.0 if long_b else 78.0
		var beard := PackedVector2Array([Vector2(33, 58), Vector2(36, 70), Vector2(42, bot - 4), Vector2(50, bot), Vector2(58, bot - 4), Vector2(64, 70), Vector2(67, 58), Vector2(62, 66), Vector2(56, 72), Vector2(44, 72), Vector2(38, 66)])
		ci.draw_colored_polygon(beard, hair.darkened(0.05))
		ci.draw_polyline(PackedVector2Array([Vector2(42, 66), Vector2(50, 64.5), Vector2(58, 66)]), hair.darkened(0.25), 2.6, true)
		if culture == "ashur":
			for i in 4:
				ci.draw_line(Vector2(42 + i * 5.3, 74), Vector2(42 + i * 5.3, bot - 3), hair.darkened(0.35), 0.9)
	elif not female and (_h(name, 9) % 3) == 0 and age >= 20:
		ci.draw_polyline(PackedVector2Array([Vector2(43, 66), Vector2(50, 64.5), Vector2(57, 66)]), hair.darkened(0.2), 2.2, true)
	# Головной убор
	_headwear(ci, gov, culture, female, nc, name)
	# Рамка
	ci.draw_polyline(_oval(Vector2(50, 60), 47, 57, 40), GOLD, 2.2, true)
	ci.draw_rect(Rect2(0, 0, 100, 120), GOLD_D, false, 2.0)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


static func _crown(ci: CanvasItem, y: float, h: float, pts: int, gem: Color) -> void:
	var poly := PackedVector2Array([Vector2(31, y)])
	for i in pts * 2 + 1:
		var x := 31.0 + 38.0 * i / (pts * 2)
		poly.append(Vector2(x, y - h if i % 2 == 0 else y - h * 0.45))
	poly.append(Vector2(69, y))
	poly.append(Vector2(69, y + 6))
	poly.append(Vector2(31, y + 6))
	ci.draw_colored_polygon(poly, GOLD)
	ci.draw_polyline(poly, GOLD_D, 1.2, true)
	for i in pts + 1:
		ci.draw_circle(Vector2(31.0 + 38.0 * i / pts, y - h), 1.8, Color("#fff3c4"))
	ci.draw_circle(Vector2(50, y + 3), 2.4, gem)
	ci.draw_circle(Vector2(39, y + 3), 1.6, Color("#2f6fb5"))
	ci.draw_circle(Vector2(61, y + 3), 1.6, Color("#2f8f4a"))


static func _headwear(ci: CanvasItem, gov: String, culture: String, female: bool, nc: Color, name: String) -> void:
	match gov:
		"monarchy":
			match culture:
				"tsar":
					# Шапка с меховой опушкой и крестом
					ci.draw_colored_polygon(_oval(Vector2(50, 34), 17, 15, 20, PI, TAU), nc.darkened(0.1))
					for i in 5:
						ci.draw_circle(Vector2(38 + i * 6, 27 + absi(i - 2) * 2.5), 1.6, GOLD)
					ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 32), Vector2(70, 32), Vector2(70, 40), Vector2(30, 40)]), Color("#6a4a2a"))
					for i in 8:
						ci.draw_circle(Vector2(32 + i * 5.2, 36 + (i % 2)), 2.6, Color("#7a5a36"))
					ci.draw_line(Vector2(50, 19), Vector2(50, 11), GOLD, 2.2)
					ci.draw_line(Vector2(46, 14), Vector2(54, 14), GOLD, 2.2)
				"sultan":
					# Чалма с пером и камнем
					var tw := Color("#f2ece0") if _h(name, 11) % 2 == 0 else nc.lightened(0.35)
					ci.draw_colored_polygon(_oval(Vector2(50, 32), 22, 13), tw)
					ci.draw_colored_polygon(_oval(Vector2(50, 25), 17, 9), tw.darkened(0.06))
					for i in 3:
						ci.draw_arc(Vector2(50, 30 + i * 3), 20 - i, PI * 1.1, PI * 1.9, 12, tw.darkened(0.2), 1.0, true)
					ci.draw_circle(Vector2(50, 33), 3.4, Color("#c0263a"))
					ci.draw_arc(Vector2(50, 33), 3.4, 0, TAU, 12, GOLD, 1.2, true)
					ci.draw_colored_polygon(PackedVector2Array([Vector2(51, 30), Vector2(58, 8), Vector2(55, 30)]), Color("#f8f8f2"))
				"ashur":
					# Высокая корона-тиара
					ci.draw_colored_polygon(PackedVector2Array([Vector2(34, 38), Vector2(36, 14), Vector2(64, 14), Vector2(66, 38)]), GOLD)
					ci.draw_polyline(PackedVector2Array([Vector2(34, 38), Vector2(36, 14), Vector2(64, 14), Vector2(66, 38), Vector2(34, 38)]), GOLD_D, 1.2, true)
					for i in 4:
						ci.draw_line(Vector2(36, 20 + i * 5), Vector2(64, 20 + i * 5), GOLD_D, 0.9)
					ci.draw_circle(Vector2(50, 25), 3, Color("#2f6fb5"))
				"north":
					_crown(ci, 34, 9, 3, Color("#c0263a"))
				_:
					_crown(ci, 33, 13 if not female else 9, 4 if not female else 3, Color("#c0263a"))
		"theocracy":
			if culture == "priest_south":
				ci.draw_colored_polygon(PackedVector2Array([Vector2(34, 38), Vector2(40, 8), Vector2(60, 8), Vector2(66, 38)]), Color("#f4eedc"))
				ci.draw_colored_polygon(PackedVector2Array([Vector2(34, 38), Vector2(66, 38), Vector2(65, 32), Vector2(35, 32)]), GOLD)
				ci.draw_circle(Vector2(50, 20), 4, GOLD)
				ci.draw_circle(Vector2(50, 20), 2, Color("#c0263a"))
			else:
				# Митра
				ci.draw_colored_polygon(PackedVector2Array([Vector2(33, 38), Vector2(36, 18), Vector2(50, 6), Vector2(64, 18), Vector2(67, 38)]), Color("#f6f1e4"))
				ci.draw_polyline(PackedVector2Array([Vector2(33, 38), Vector2(36, 18), Vector2(50, 6), Vector2(64, 18), Vector2(67, 38)]), GOLD_D, 1.2, true)
				ci.draw_line(Vector2(50, 9), Vector2(50, 38), GOLD, 3.0)
				ci.draw_line(Vector2(44, 22), Vector2(56, 22), GOLD, 2.4)
				ci.draw_rect(Rect2(33, 33, 34, 5), GOLD)
		"republic":
			if _h(name, 12) % 2 == 0:
				# Лавровый венок
				for side in [-1, 1]:
					for i in 6:
						var c := Vector2(50 + side * (5 + i * 2.8), 31 + i * i * 0.35)
						ci.draw_colored_polygon(_oval(c, 3.4, 1.6, 10), Color("#4f8a3a"))
				ci.draw_line(Vector2(36, 32), Vector2(64, 32), Color("#3a6a2a"), 1.0)
			else:
				# Берет купца с пером
				ci.draw_colored_polygon(_oval(Vector2(47, 33), 22, 8), nc.darkened(0.35))
				ci.draw_colored_polygon(PackedVector2Array([Vector2(58, 30), Vector2(76, 16), Vector2(62, 32)]), Color("#f3ecd8"))
				ci.draw_circle(Vector2(58, 31), 2.2, GOLD)
		"tribes":
			match culture:
				"steppe":
					# Меховая шапка с острым верхом
					ci.draw_colored_polygon(PackedVector2Array([Vector2(32, 36), Vector2(40, 16), Vector2(50, 10), Vector2(60, 16), Vector2(68, 36)]), nc.darkened(0.15))
					ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 34), Vector2(72, 34), Vector2(72, 42), Vector2(28, 42)]), Color("#8a6a42"))
					for i in 9:
						ci.draw_circle(Vector2(30 + i * 5, 38 + (i % 2)), 2.4, Color("#9a7a4e"))
					ci.draw_circle(Vector2(50, 10), 2.4, GOLD)
				"jungle":
					# Убор из перьев
					var cols := [Color("#c0263a"), Color("#e5b83a"), Color("#2f8f4a"), Color("#2f6fb5")]
					for i in 7:
						var a := PI * (1.15 + i * 0.117)
						var base := Vector2(50, 38) + Vector2(cos(a), sin(a)) * 16
						var tip := Vector2(50, 38) + Vector2(cos(a), sin(a)) * 34
						ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-2.5, 0), tip, base + Vector2(2.5, 0)]), cols[i % 4])
					ci.draw_rect(Rect2(31, 33, 38, 5), Color("#e5d2a0"))
					for i in 6:
						ci.draw_circle(Vector2(34 + i * 6.5, 35.5), 1.4, Color("#8a3a1e"))
				_:
					# Обруч с перьями и косички
					ci.draw_rect(Rect2(31, 35, 38, 4), Color("#8a6a42"))
					ci.draw_colored_polygon(PackedVector2Array([Vector2(62, 36), Vector2(70, 14), Vector2(66, 36)]), Color("#e8e2d0"))
					ci.draw_colored_polygon(PackedVector2Array([Vector2(66, 36), Vector2(76, 18), Vector2(69, 37)]), Color("#8a3a1e"))
