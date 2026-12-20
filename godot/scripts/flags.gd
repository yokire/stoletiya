class_name Flags
extends RefCounted
## Флаги стран: узор и цвета выводятся из номера страны и сида мира.
## Вольные земли (-1): некрашеная шкура с бурым зигзагом и красным пером.

const INKS := [Color("#f2e6c4"), Color("#1e1a16"), Color("#c8a032"), Color("#8e1f1f"),
	Color("#1f3f7a"), Color("#2f6b3a"), Color("#ffffff"), Color("#5a2a6e")]

static var _cache := {}


static func _hash(seed_value: int, id: int, k: int) -> int:
	var h: int = (seed_value * 31 + id * 977 + k * 7919) & 0x7fffffff
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0x7fffffff
	return ((h >> 16) ^ h) & 0x7fffffff


static func _luma(c: Color) -> float:
	return c.r * 0.3 + c.g * 0.59 + c.b * 0.11


## Фигуры флага в единицах 30×20
static func shapes(world: Dictionary, id: int) -> Array:
	var key := "%d:%d" % [world.get("seed", 0), id]
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	if id < 0:
		out = [
			{"t": "rect", "r": Rect2(0, 0, 30, 20), "c": Color("#cdb88a")},
			{"t": "poly", "p": PackedVector2Array([Vector2(0, 9), Vector2(5, 6), Vector2(10, 9), Vector2(15, 6), Vector2(20, 9), Vector2(25, 6), Vector2(30, 9), Vector2(30, 12), Vector2(25, 9), Vector2(20, 12), Vector2(15, 9), Vector2(10, 12), Vector2(5, 9), Vector2(0, 12)]), "c": Color("#6b4a2b")},
			{"t": "poly", "p": PackedVector2Array([Vector2(22, 3), Vector2(25, 2), Vector2(23, 6)]), "c": Color("#8e3b22")},
		]
		_cache[key] = out
		return out
	var seed_value: int = world.get("seed", 0)
	var base: Color = world["nations"][id]["color"]
	var inks: Array = []
	for c in INKS:
		if abs(_luma(c) - _luma(base)) > 0.24:
			inks.append(c)
	if inks.is_empty():
		inks = [Color("#f2e6c4")]
	var c2: Color = inks[_hash(seed_value, id, 1) % inks.size()]
	var inks3: Array = inks.filter(func(c): return c != c2)
	if inks3.is_empty():
		inks3 = [Color("#1e1a16")]
	var c3: Color = inks3[_hash(seed_value, id, 2) % inks3.size()]
	var pat := _hash(seed_value, id, 3) % 10
	out.append({"t": "rect", "r": Rect2(0, 0, 30, 20), "c": base})
	match pat:
		0:
			out.append({"t": "rect", "r": Rect2(0, 10, 30, 10), "c": c2})
		1:
			out.append({"t": "rect", "r": Rect2(0, 0, 10, 20), "c": c2})
			out.append({"t": "rect", "r": Rect2(20, 0, 10, 20), "c": c2})
		2:
			out.append({"t": "rect", "r": Rect2(0, 6.5, 30, 7), "c": c2})
		3:
			out.append({"t": "rect", "r": Rect2(8, 0, 4, 20), "c": c2})
			out.append({"t": "rect", "r": Rect2(0, 8, 30, 4), "c": c2})
		4:
			out.append({"t": "poly", "p": PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(30, 17), Vector2(30, 20), Vector2(27, 20), Vector2(0, 3)]), "c": c2})
			out.append({"t": "poly", "p": PackedVector2Array([Vector2(30, 0), Vector2(30, 3), Vector2(3, 20), Vector2(0, 20), Vector2(0, 17), Vector2(27, 0)]), "c": c2})
		5:
			out.append({"t": "poly", "p": PackedVector2Array([Vector2(0, 0), Vector2(13, 10), Vector2(0, 20)]), "c": c2})
		6:
			out.append({"t": "rect", "r": Rect2(0, 0, 13, 10), "c": c2})
		7:
			out.append({"t": "poly", "p": PackedVector2Array([Vector2(0, 20), Vector2(30, 0), Vector2(30, 20)]), "c": c2})
		8:
			out.append({"t": "rect", "r": Rect2(0, 0, 30, 20), "c": c2})
			out.append({"t": "rect", "r": Rect2(2.5, 2.5, 25, 15), "c": base})
		_:
			out.append({"t": "rect", "r": Rect2(0, 0, 15, 10), "c": c2})
			out.append({"t": "rect", "r": Rect2(15, 10, 15, 10), "c": c2})
	var em := _hash(seed_value, id, 4) % 6
	var ex := 5.0 if pat == 5 else (6.5 if pat == 6 else 15.0)
	var ey := 5.0 if pat == 6 else 10.0
	var er := 3.0 if pat == 6 else 4.0
	if em == 1:
		out.append({"t": "circle", "o": Vector2(ex, ey), "rad": er, "c": c3})
	elif em == 2:
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2 + i * PI / 5
			var rr := er * 0.45 if i % 2 == 1 else er * 1.05
			pts.append(Vector2(ex + cos(a) * rr, ey + sin(a) * rr))
		out.append({"t": "poly", "p": pts, "c": c3})
	elif em == 3:
		out.append({"t": "poly", "p": PackedVector2Array([Vector2(ex, ey - er), Vector2(ex + er * 0.8, ey), Vector2(ex, ey + er), Vector2(ex - er * 0.8, ey)]), "c": c3})
	elif em == 4:
		out.append({"t": "circle", "o": Vector2(ex, ey), "rad": er, "c": c3})
		out.append({"t": "circle", "o": Vector2(ex + er * 0.45, ey - er * 0.15), "rad": er * 0.8, "c": c2 if pat == 2 or pat == 3 else base})
	_cache[key] = out
	return out


## Нарисовать флаг на любом CanvasItem в прямоугольнике rect
static func draw(ci: CanvasItem, world: Dictionary, id: int, rect: Rect2) -> void:
	var sx := rect.size.x / 30.0
	var sy := rect.size.y / 20.0
	for sh in shapes(world, id):
		match sh["t"]:
			"rect":
				var r: Rect2 = sh["r"]
				ci.draw_rect(Rect2(rect.position + Vector2(r.position.x * sx, r.position.y * sy), Vector2(r.size.x * sx, r.size.y * sy)), sh["c"])
			"circle":
				var o: Vector2 = sh["o"]
				ci.draw_circle(rect.position + Vector2(o.x * sx, o.y * sy), sh["rad"] * min(sx, sy), sh["c"])
			"poly":
				var pts := PackedVector2Array()
				for v in sh["p"]:
					pts.append(rect.position + Vector2(v.x * sx, v.y * sy))
				ci.draw_colored_polygon(pts, sh["c"])
	ci.draw_rect(rect, Color(0.1, 0.07, 0.04, 0.9), false, 1.0)
