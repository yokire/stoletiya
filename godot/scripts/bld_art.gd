class_name BldArt
extends RefCounted
## Рисунки построек. Одна и та же картинка: на карте — объёмная модель у поселения,
## в окне построек — крупная картинка. Основание модели в (0, 0), высота около 14.

const LINE := Color(0.13, 0.09, 0.05, 0.9)
const WALL := Color("#efe4cc")
const STONE := Color("#b9b2a4")
const WOOD := Color("#8a5a32")
const DARK_WOOD := Color("#5a3a1e")
const GOLD := Color("#f5c518")


## Плоский 2D-значок постройки: рисунок из нового оформления (icons/*.png) в круглом медальоне
const ICON := {"market": "trade", "tavern": "mood", "treasury": "coins", "townhall": "realm", "guild": "guild",
	"bank": "loan", "warehouse": "warehouse", "caravanserai": "route_camel", "monastery": "monastery",
	"university": "university", "farm": "grain", "extract": "ore", "sawmill": "planks", "quarry": "stone",
	"stud": "horses", "pasture": "wool", "hunt": "furs", "vineyard": "grapes", "mine": "ore", "mill": "flour",
	"bakery": "bread", "carpenter": "build", "smelter": "iron", "weaver": "cloth", "tannery": "leather",
	"tailor": "clothes", "toolsmith": "tools", "winery": "wine", "smithy": "swords", "armory": "weapons",
	"barracks": "army", "outpost": "spy", "wall_wood": "order", "wall_stone": "order", "castle": "war",
	"fortress": "war", "bridge": "route_cart", "fishery": "fish", "shipyard": "ships", "trade_port": "route_ship",
	"war_port": "ships", "lighthouse": "strait"}


## Рисованная 2D-постройка в стиле карты-картины (art/map2d/bld): какой рисунок у какой постройки
const PAINT := {"market": "stalls", "tavern": "timber", "treasury": "houses2", "townhall": "houses", "guild": "houses3",
	"bank": "houses2", "warehouse": "barn", "caravanserai": "stalls", "monastery": "church", "university": "church",
	"farm": "wheat", "extract": "plow", "sawmill": "forest", "quarry": "rocks", "stud": "farmstead", "pasture": "farmstead",
	"hunt": "forest", "vineyard": "orchard", "mine": "rocks", "mill": "mill", "bakery": "house", "carpenter": "barn",
	"smelter": "hut", "weaver": "house", "tannery": "hut", "tailor": "houses3", "toolsmith": "hut", "winery": "timber",
	"smithy": "hut", "armory": "houses", "barracks": "gate", "outpost": "tower", "castle": "keep", "fortress": "keep",
	"bridge": "bridge", "fishery": "boat", "shipyard": "docks", "trade_port": "boat", "war_port": "boat", "lighthouse": "tower"}
## во сколько раз крупнее обычного рисуется постройка
const PAINT_K := {"keep": 1.5, "church": 1.25, "houses": 1.15, "houses2": 1.15, "houses3": 1.15, "wheat": 1.2,
	"plow": 1.15, "orchard": 1.15, "forest": 1.2, "stalls": 1.3, "tower": 1.1, "rocks": 1.1}
static var _paint_cache := {}


static func paint_tex(id: String) -> Texture2D:
	var nm: String = PAINT.get(id, "house")
	if _paint_cache.has(nm):
		return _paint_cache[nm]
	var path := "res://art/map2d/bld/%s.png" % nm
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_paint_cache[nm] = t
	return t


static func preload_paint() -> void:
	for id in PAINT:
		paint_tex(id)


## Постройка на карте рисунком; низ рисунка в o, ширина около w. Нет рисунка — круглый значок
static func draw_painted(ci: CanvasItem, id: String, o: Vector2, w: float, roof := Color("#b8432f"), res := "", a := 1.0) -> void:
	var t := paint_tex(id)
	if not t:
		draw_flat(ci, id, o + Vector2(0, -5), 5.5, roof, res)
		return
	var sz := Vector2(t.get_width(), t.get_height()) * (w * float(PAINT_K.get(PAINT.get(id, ""), 1.0)) / float(t.get_width()))
	ci.draw_texture_rect(t, Rect2(o - Vector2(sz.x / 2.0, sz.y * 0.92), sz), false, Color(1, 1, 1, a))


static func icon_of(id: String, res := "") -> Texture2D:
	var nm: String = ICON.get(id, "build")
	if id == "extract" and res != "" and PixelIcons.has(res):
		nm = res
	return PixelIcons.tex(nm)


## Медальон постройки на карте: центр в o, радиус r
static func draw_flat(ci: CanvasItem, id: String, o: Vector2, r: float, roof := Color("#b8432f"), res := "") -> void:
	ci.draw_circle(o, r + 1.0, Color(0.16, 0.11, 0.06, 0.95))
	ci.draw_circle(o, r, Color(0.94, 0.88, 0.72))
	ci.draw_arc(o, r - 0.6, 0, TAU, 20, roof, 1.1, true)
	var t := icon_of(id, res)
	if t:
		var q := r * 1.45
		ci.draw_texture_rect(t, Rect2(o - Vector2(q, q) / 2.0, Vector2(q, q)), false)


static func draw(ci: CanvasItem, id: String, o: Vector2, s: float, roof := Color("#b8432f")) -> void:
	match id:
		"market":
			_shadow(ci, o, s, 8)
			_stall(ci, o + Vector2(-4, 0) * s, s, Color("#c0392b"))
			_stall(ci, o + Vector2(4, 2) * s, s, Color("#2e6fb5"))
		"tavern":
			_box(ci, o, s, 10, 7, 6, WALL, Color("#7a4b2a"))
			ci.draw_line(o + Vector2(-6, -6) * s, o + Vector2(-9, -6) * s, DARK_WOOD, 1.0 * s)
			ci.draw_rect(Rect2(o + Vector2(-10.5, -5.5) * s, Vector2(3, 2.6) * s), Color("#d9a441"))
			_window(ci, o + Vector2(2, -4) * s, s, Color("#ffd27a"))
		"treasury":
			_box(ci, o, s, 11, 8, 6, STONE, Color("#6d6a64"), true)
			ci.draw_circle(o + Vector2(0, -4.5) * s, 2.2 * s, GOLD)
			ci.draw_arc(o + Vector2(0, -4.5) * s, 2.2 * s, 0, TAU, 12, LINE, 0.6 * s)
		"townhall":
			_box(ci, o, s, 12, 7, 6, WALL, roof)
			_tower(ci, o + Vector2(0, -7) * s, s, 3.4, 8, WALL, roof)
			ci.draw_circle(o + Vector2(0, -11.5) * s, 1.2 * s, Color("#fff8e0"))
			ci.draw_line(o + Vector2(0, -11.5) * s, o + Vector2(0, -12.4) * s, LINE, 0.5 * s)
		"guild":
			_box(ci, o, s, 11, 10, 6, Color("#e8d6b4"), Color("#3b5d9a"))
			_window(ci, o + Vector2(-2.5, -7) * s, s, Color("#ffd27a"))
			_window(ci, o + Vector2(2.5, -7) * s, s, Color("#ffd27a"))
			ci.draw_line(o + Vector2(-2.5, -3) * s, o + Vector2(2.5, -3) * s, GOLD, 0.8 * s)
		"bank":
			_shadow(ci, o, s, 8)
			var base := o + Vector2(-7, 0) * s
			ci.draw_rect(Rect2(base + Vector2(0, -1.6) * s, Vector2(14, 1.6) * s), STONE.darkened(0.1))
			for i in 4:
				ci.draw_rect(Rect2(base + Vector2(1 + i * 3.6, -8.5) * s, Vector2(1.6, 7) * s), Color("#f3efe6"))
			ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-0.6, -8.5) * s, base + Vector2(7, -12.5) * s, base + Vector2(14.6, -8.5) * s]), Color("#d8d2c4"))
			ci.draw_polyline(PackedVector2Array([base + Vector2(-0.6, -8.5) * s, base + Vector2(7, -12.5) * s, base + Vector2(14.6, -8.5) * s, base + Vector2(-0.6, -8.5) * s]), LINE, 0.6 * s)
			ci.draw_circle(base + Vector2(7, -10) * s, 0.9 * s, GOLD)
		"farm":
			for i in 4:
				var a := o + Vector2(-9 + i * 2.6, 1.5 - i * 0.6) * s
				ci.draw_colored_polygon(PackedVector2Array([a, a + Vector2(2.2, -0.5) * s, a + Vector2(5.2, -4) * s, a + Vector2(3, -3.5) * s]),
					Color("#e1c75a") if i % 2 == 0 else Color("#9fbf4a"))
			_box(ci, o + Vector2(5, 1) * s, s, 6, 4, 4, Color("#b5452e"), Color("#7a2e1e"))
		"extract":
			_shadow(ci, o, s, 8)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-9, 0) * s, o + Vector2(-3, -9) * s, o + Vector2(3, -7) * s, o + Vector2(9, 0) * s]), Color("#8d8577"))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-3, -9) * s, o + Vector2(3, -7) * s, o + Vector2(9, 0) * s, o + Vector2(2, 0) * s]), Color("#6b655b"))
			ci.draw_colored_polygon(_arch(o + Vector2(-1, 0) * s, 2.6 * s, 4.2 * s), Color("#1c140d"))
			ci.draw_line(o + Vector2(-3.8, -4.2) * s, o + Vector2(1.8, -4.2) * s, WOOD, 0.9 * s)
			_cart(ci, o + Vector2(5, 0) * s, s)
		"sawmill":
			_box(ci, o + Vector2(-3, 0) * s, s, 8, 5, 5, Color("#c79a62"), DARK_WOOD)
			for i in 3:
				ci.draw_circle(o + Vector2(5 + i * 0.3, -1 - i * 2.1) * s, 1.2 * s, Color("#b07a44"))
				ci.draw_circle(o + Vector2(5 + i * 0.3, -1 - i * 2.1) * s, 0.5 * s, Color("#e8c48c"))
			ci.draw_arc(o + Vector2(-3, -9) * s, 2.2 * s, 0, TAU, 12, Color("#9aa3ad"), 0.8 * s)
		"quarry":
			_shadow(ci, o, s, 8)
			for b in [[-6, 0, 5, 3], [-1, 0, 5, 3], [4, 0, 4, 3], [-4, -3, 5, 3], [1, -3, 4, 3], [-2, -6, 4, 3]]:
				var r := Rect2(o + Vector2(b[0], b[1] - b[3]) * s, Vector2(b[2], b[3]) * s)
				ci.draw_rect(r, STONE)
				ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 0.8 * s)), STONE.lightened(0.25))
				ci.draw_rect(r, LINE, false, 0.5 * s)
		"stud":
			_shadow(ci, o, s, 9)
			for i in 5:
				var x := -8 + i * 4.0
				ci.draw_line(o + Vector2(x, 0) * s, o + Vector2(x, -4) * s, WOOD, 0.9 * s)
			ci.draw_line(o + Vector2(-8, -3) * s, o + Vector2(8, -3) * s, WOOD, 0.7 * s)
			ci.draw_line(o + Vector2(-8, -1.5) * s, o + Vector2(8, -1.5) * s, WOOD, 0.7 * s)
			_horse(ci, o + Vector2(0, -2) * s, s)
		"smithy":
			_box(ci, o, s, 10, 6, 6, Color("#9c8c78"), Color("#4a3a2e"))
			ci.draw_rect(Rect2(o + Vector2(2.5, -11) * s, Vector2(2.2, 5) * s), Color("#6d5f52"))
			for k in 3:
				ci.draw_circle(o + Vector2(3.6 + k * 0.8, -12.5 - k * 2.0) * s, (1.1 + k * 0.5) * s, Color(0.35, 0.33, 0.32, 0.55 - k * 0.12))
			ci.draw_rect(Rect2(o + Vector2(-2.5, -3.5) * s, Vector2(3, 3.5) * s), Color("#ff8a2a"))
			ci.draw_rect(Rect2(o + Vector2(-2, -3) * s, Vector2(2, 1.4) * s), Color("#ffe07a"))
		"armory":
			_box(ci, o, s, 11, 7, 6, Color("#cdbfa4"), Color("#5d4a3a"))
			ci.draw_line(o + Vector2(-3.5, -1) * s, o + Vector2(2.5, -8) * s, DARK_WOOD, 0.9 * s)
			ci.draw_line(o + Vector2(3.5, -1) * s, o + Vector2(-2.5, -8) * s, DARK_WOOD, 0.9 * s)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(2.5, -8) * s, o + Vector2(3.6, -10) * s, o + Vector2(1.8, -9) * s]), Color("#d8dde3"))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-2.5, -8) * s, o + Vector2(-3.6, -10) * s, o + Vector2(-1.8, -9) * s]), Color("#d8dde3"))
		"barracks":
			_box(ci, o, s, 14, 5, 6, Color("#d9c9a8"), Color("#6b3a2a"))
			ci.draw_line(o + Vector2(-6, -9) * s, o + Vector2(-6, -15) * s, DARK_WOOD, 0.8 * s)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-6, -15) * s, o + Vector2(-1.5, -13.8) * s, o + Vector2(-6, -12.6) * s]), roof)
		"outpost":
			_shadow(ci, o, s, 5)
			for x in [-3, 3]:
				ci.draw_line(o + Vector2(x, 0) * s, o + Vector2(x * 0.6, -10) * s, WOOD, 1.0 * s)
			ci.draw_line(o + Vector2(-2.6, -4) * s, o + Vector2(2.6, -7) * s, WOOD, 0.6 * s)
			ci.draw_rect(Rect2(o + Vector2(-3.4, -12.5) * s, Vector2(6.8, 2.6) * s), Color("#a8743f"))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-4, -12.5) * s, o + Vector2(0, -16) * s, o + Vector2(4, -12.5) * s]), roof.darkened(0.1))
		"wall_wood":
			_shadow(ci, o, s, 10)
			for i in 7:
				var x := -9 + i * 3.0
				var top := o + Vector2(x + 1.3, -8 + (i % 2) * 0.8) * s
				ci.draw_rect(Rect2(o + Vector2(x, -7) * s, Vector2(2.6, 7) * s), WOOD.lightened(0.05 * (i % 2)))
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(x, -7) * s, top, o + Vector2(x + 2.6, -7) * s]), WOOD.lightened(0.15))
				ci.draw_line(o + Vector2(x, 0) * s, o + Vector2(x, -7) * s, DARK_WOOD, 0.4 * s)
		"wall_stone":
			_shadow(ci, o, s, 10)
			ci.draw_rect(Rect2(o + Vector2(-10, -7) * s, Vector2(20, 7) * s), STONE)
			for i in 5:
				ci.draw_rect(Rect2(o + Vector2(-10 + i * 4.4, -9) * s, Vector2(2.4, 2) * s), STONE)
			for y in [-2.3, -4.6]:
				ci.draw_line(o + Vector2(-10, y) * s, o + Vector2(10, y) * s, LINE, 0.35 * s)
			ci.draw_rect(Rect2(o + Vector2(-10, -7) * s, Vector2(20, 7) * s), LINE, false, 0.6 * s)
		"castle":
			_shadow(ci, o, s, 10)
			ci.draw_rect(Rect2(o + Vector2(-8, -7) * s, Vector2(16, 7) * s), STONE)
			_tower(ci, o + Vector2(-8, 0) * s, s, 3.0, 11, STONE, roof)
			_tower(ci, o + Vector2(8, 0) * s, s, 3.0, 11, STONE, roof)
			_tower(ci, o + Vector2(0, -3) * s, s, 4.0, 12, STONE.lightened(0.08), roof)
			ci.draw_colored_polygon(_arch(o + Vector2(0, 0) * s, 1.8 * s, 3.6 * s), Color("#3a2a1a"))
		"fortress":
			_shadow(ci, o, s, 12)
			ci.draw_rect(Rect2(o + Vector2(-11, -8) * s, Vector2(22, 8) * s), STONE.darkened(0.05))
			for i in 6:
				ci.draw_rect(Rect2(o + Vector2(-11 + i * 4.0, -10) * s, Vector2(2.2, 2) * s), STONE.darkened(0.05))
			for x in [-11, -3.5, 3.5, 11]:
				_tower(ci, o + Vector2(x, 0) * s, s, 3.0, 13, STONE, roof)
			ci.draw_line(o + Vector2(0, -10) * s, o + Vector2(0, -18) * s, DARK_WOOD, 0.7 * s)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -18) * s, o + Vector2(4.5, -16.8) * s, o + Vector2(0, -15.6) * s]), roof)
		"bridge":
			ci.draw_rect(Rect2(o + Vector2(-11, -1) * s, Vector2(22, 3) * s), Color("#3f7fa8"))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-11, -1) * s, o + Vector2(-11, -5) * s, o + Vector2(11, -5) * s, o + Vector2(11, -1) * s,
				o + Vector2(6, -1) * s, o + Vector2(4.5, -3) * s, o + Vector2(1.5, -3.8) * s, o + Vector2(-1.5, -3.8) * s, o + Vector2(-4.5, -3) * s, o + Vector2(-6, -1) * s]), STONE)
			ci.draw_line(o + Vector2(-11, -5) * s, o + Vector2(11, -5) * s, STONE.lightened(0.25), 0.8 * s)
		"fishery":
			_water(ci, o, s)
			ci.draw_rect(Rect2(o + Vector2(-9, -2.5) * s, Vector2(10, 1.6) * s), WOOD)
			for x in [-8, -4, 0]:
				ci.draw_line(o + Vector2(x, -1) * s, o + Vector2(x, 1.2) * s, DARK_WOOD, 0.6 * s)
			_boat(ci, o + Vector2(5, 0) * s, s, Color("#efe4cc"), false)
		"trade_port":
			_water(ci, o, s)
			ci.draw_rect(Rect2(o + Vector2(-10, -2.5) * s, Vector2(9, 1.6) * s), WOOD)
			_box(ci, o + Vector2(-6, -2.5) * s, s, 5, 3, 3, Color("#c79a62"), DARK_WOOD)
			_boat(ci, o + Vector2(5, 0) * s, s, Color("#f3efe6"), true)
		"war_port":
			_water(ci, o, s)
			ci.draw_rect(Rect2(o + Vector2(-10, -3) * s, Vector2(8, 2.2) * s), STONE)
			_boat(ci, o + Vector2(4, 0) * s, s, roof, true)
		"lighthouse":
			_shadow(ci, o, s, 4)
			var pts := PackedVector2Array([o + Vector2(-3, 0) * s, o + Vector2(-2, -13) * s, o + Vector2(2, -13) * s, o + Vector2(3, 0) * s])
			ci.draw_colored_polygon(pts, Color("#f3efe6"))
			for k in 3:
				var y := -3.0 - k * 3.6
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-2.9 + k * 0.25, y) * s, o + Vector2(-2.6 + k * 0.25, y - 1.6) * s, o + Vector2(2.6 - k * 0.25, y - 1.6) * s, o + Vector2(2.9 - k * 0.25, y) * s]), Color("#c0392b"))
			ci.draw_circle(o + Vector2(0, -14.5) * s, 2.2 * s, Color(1.0, 0.85, 0.35, 0.95))
			ci.draw_circle(o + Vector2(0, -14.5) * s, 4.0 * s, Color(1.0, 0.85, 0.35, 0.25))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-2.4, -16.5) * s, o + Vector2(0, -18.5) * s, o + Vector2(2.4, -16.5) * s]), roof)
		"warehouse":
			_box(ci, o, s, 13, 6, 6, Color("#c79a62"), DARK_WOOD)
			ci.draw_rect(Rect2(o + Vector2(-2, -5) * s, Vector2(4, 5) * s), DARK_WOOD)
			ci.draw_line(o + Vector2(-2, -5) * s, o + Vector2(2, 0) * s, Color("#c79a62"), 0.5 * s)
			ci.draw_line(o + Vector2(2, -5) * s, o + Vector2(-2, 0) * s, Color("#c79a62"), 0.5 * s)
			for x in [9.0, 11.5]:
				ci.draw_rect(Rect2(o + Vector2(x - 1.2, -2.4) * s, Vector2(2.4, 2.4) * s), Color("#a87a44"))
				ci.draw_rect(Rect2(o + Vector2(x - 1.2, -2.4) * s, Vector2(2.4, 2.4) * s), LINE, false, 0.4 * s)
		"monastery":
			_box(ci, o, s, 12, 7, 6, STONE.lightened(0.1), Color("#8a3a2a"))
			_tower(ci, o + Vector2(6, -2) * s, s, 2.4, 10, STONE.lightened(0.1), Color("#8a3a2a"))
			ci.draw_circle(o + Vector2(6, -11) * s, 0.9 * s, GOLD)
			ci.draw_colored_polygon(_arch(o + Vector2(-2, 0) * s, 1.6 * s, 3.4 * s), Color("#3a2a1a"))
		"university":
			_shadow(ci, o, s, 11)
			ci.draw_rect(Rect2(o + Vector2(-10, -7) * s, Vector2(20, 7) * s), Color("#efe4cc"))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-11, -7) * s, o + Vector2(0, -12) * s, o + Vector2(11, -7) * s]), Color("#3b5d9a"))
			for x in [-8, -4, 0, 4, 8]:
				ci.draw_rect(Rect2(o + Vector2(x - 0.6, -6.4) * s, Vector2(1.2, 6.4) * s), STONE)
			ci.draw_circle(o + Vector2(0, -9) * s, 1.0 * s, GOLD)
		"caravanserai":
			_shadow(ci, o, s, 11)
			ci.draw_rect(Rect2(o + Vector2(-10, -6) * s, Vector2(20, 6) * s), Color("#e3c99a"))
			for i in 5:
				ci.draw_rect(Rect2(o + Vector2(-10 + i * 4.4, -7.4) * s, Vector2(2.2, 1.4) * s), Color("#e3c99a"))
			ci.draw_colored_polygon(_arch(o, 2.6 * s, 4.6 * s), Color("#3a2a1a"))
			ci.draw_rect(Rect2(o + Vector2(-10, -6) * s, Vector2(20, 6) * s), LINE, false, 0.5 * s)
			_horse(ci, o + Vector2(7, 0) * s, s)
		_:
			_box(ci, o, s, 9, 6, 5, WALL, roof)


# ---------- Детали ----------

static func _shadow(ci: CanvasItem, o: Vector2, s: float, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(o + Vector2(cos(a) * w + 1.5, sin(a) * w * 0.28 + 0.8) * s)
	ci.draw_colored_polygon(pts, Color(0.05, 0.04, 0.02, 0.28))


## Объёмный дом: передняя стена, бок в тени, двускатная или плоская крыша
static func _box(ci: CanvasItem, o: Vector2, s: float, w: float, h: float, d: float, wall: Color, roof: Color, flat := false) -> void:
	var dv := Vector2(d * 0.7, -d * 0.45) * s
	var W := w * s
	var Hh := h * s
	_shadow(ci, o, s, w * 0.6)
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(W / 2, 0), o + Vector2(W / 2, 0) + dv, o + Vector2(W / 2, -Hh) + dv, o + Vector2(W / 2, -Hh)]), wall.darkened(0.3))
	ci.draw_rect(Rect2(o + Vector2(-W / 2, -Hh), Vector2(W, Hh)), wall)
	ci.draw_rect(Rect2(o + Vector2(-W * 0.1, -Hh * 0.5), Vector2(W * 0.2, Hh * 0.5)), Color("#6a4a2a"))
	if flat:
		ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-W / 2, -Hh), o + Vector2(-W / 2, -Hh) + dv, o + Vector2(W / 2, -Hh) + dv, o + Vector2(W / 2, -Hh)]), roof)
	else:
		var top := o + Vector2(0, -Hh - W * 0.4)
		ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-W / 2 - 0.5 * s, -Hh), top, o + Vector2(W / 2 + 0.5 * s, -Hh)]), roof.lightened(0.12))
		ci.draw_colored_polygon(PackedVector2Array([top, top + dv, o + Vector2(W / 2 + 0.5 * s, -Hh) + dv, o + Vector2(W / 2 + 0.5 * s, -Hh)]), roof.darkened(0.22))
		ci.draw_polyline(PackedVector2Array([o + Vector2(-W / 2 - 0.5 * s, -Hh), top, top + dv, o + Vector2(W / 2 + 0.5 * s, -Hh) + dv]), LINE, 0.6 * s, true)
	ci.draw_polyline(PackedVector2Array([o + Vector2(-W / 2, 0), o + Vector2(W / 2, 0), o + Vector2(W / 2, 0) + dv]), LINE, 0.5 * s, true)


static func _tower(ci: CanvasItem, o: Vector2, s: float, r: float, h: float, wall: Color, roof: Color) -> void:
	var R := r * s
	var H := h * s
	ci.draw_rect(Rect2(o + Vector2(-R, -H), Vector2(R, H)), wall)
	ci.draw_rect(Rect2(o + Vector2(0, -H), Vector2(R, H)), wall.darkened(0.25))
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-R - 0.6 * s, -H), o + Vector2(0, -H - R * 1.8), o + Vector2(0, -H)]), roof.lightened(0.1))
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -H), o + Vector2(0, -H - R * 1.8), o + Vector2(R + 0.6 * s, -H)]), roof.darkened(0.2))
	ci.draw_rect(Rect2(o + Vector2(-R * 0.4, -H * 0.65), Vector2(R * 0.5, R * 0.8)), Color("#2a1e14"))


static func _window(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_rect(Rect2(c - Vector2(0.9, 0.9) * s, Vector2(1.8, 1.8) * s), col)


static func _stall(ci: CanvasItem, o: Vector2, s: float, col: Color) -> void:
	ci.draw_rect(Rect2(o + Vector2(-3, -3) * s, Vector2(6, 3) * s), Color("#c79a62"))
	for i in 4:
		ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-3.6 + i * 1.8, -3.4) * s, o + Vector2(-3 + i * 1.8, -6) * s,
			o + Vector2(-1.2 + i * 1.8, -6) * s, o + Vector2(-1.8 + i * 1.8, -3.4) * s]), col if i % 2 == 0 else Color("#f3efe6"))
	ci.draw_line(o + Vector2(-3, -3) * s, o + Vector2(-3, 0) * s, DARK_WOOD, 0.5 * s)
	ci.draw_line(o + Vector2(3, -3) * s, o + Vector2(3, 0) * s, DARK_WOOD, 0.5 * s)


static func _arch(base: Vector2, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array([base + Vector2(-w, 0)])
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(base + Vector2(cos(a) * w, -h + w + sin(a) * w))
	pts.append(base + Vector2(w, 0))
	return pts


static func _cart(ci: CanvasItem, o: Vector2, s: float) -> void:
	ci.draw_rect(Rect2(o + Vector2(-2.5, -3) * s, Vector2(5, 2) * s), WOOD)
	ci.draw_circle(o + Vector2(-1.5, -0.6) * s, 0.8 * s, DARK_WOOD)
	ci.draw_circle(o + Vector2(1.5, -0.6) * s, 0.8 * s, DARK_WOOD)
	ci.draw_circle(o + Vector2(-0.6, -3.4) * s, 0.8 * s, Color("#5c5a58"))
	ci.draw_circle(o + Vector2(0.9, -3.3) * s, 0.7 * s, Color("#7a6f60"))


static func _horse(ci: CanvasItem, o: Vector2, s: float) -> void:
	var c := Color("#6e4325")
	ci.draw_rect(Rect2(o + Vector2(-2.8, -2.4) * s, Vector2(5, 2.2) * s), c)
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(2, -2.4) * s, o + Vector2(3.8, -4.6) * s, o + Vector2(4.6, -3.6) * s, o + Vector2(2.8, -1.6) * s]), c)
	for x in [-2.4, -1.2, 1.0, 2.0]:
		ci.draw_line(o + Vector2(x, -0.3) * s, o + Vector2(x, 1.6) * s, c.darkened(0.2), 0.6 * s)
	ci.draw_line(o + Vector2(-2.8, -2) * s, o + Vector2(-3.8, 0) * s, Color("#2a1a10"), 0.6 * s)


static func _water(ci: CanvasItem, o: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(o + Vector2(cos(a) * 11, sin(a) * 3 + 0.5) * s)
	ci.draw_colored_polygon(pts, Color(0.24, 0.5, 0.68, 0.85))
	ci.draw_line(o + Vector2(-6, 1.2) * s, o + Vector2(-3, 1.2) * s, Color(1, 1, 1, 0.5), 0.5 * s)
	ci.draw_line(o + Vector2(4, 2) * s, o + Vector2(7, 2) * s, Color(1, 1, 1, 0.5), 0.5 * s)


static func _boat(ci: CanvasItem, o: Vector2, s: float, sail: Color, big: bool) -> void:
	var k := 1.35 if big else 1.0
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-4, -1.5) * s * k, o + Vector2(4, -1.5) * s * k, o + Vector2(2.6, 0.3) * s * k, o + Vector2(-2.6, 0.3) * s * k]), Color("#6b4426"))
	ci.draw_line(o + Vector2(0, -1.5) * s * k, o + Vector2(0, -9) * s * k, DARK_WOOD, 0.6 * s)
	ci.draw_colored_polygon(PackedVector2Array([o + Vector2(0.3, -8.6) * s * k, o + Vector2(3.6, -2.6) * s * k, o + Vector2(0.3, -2.6) * s * k]), sail)
	if big:
		ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-0.3, -7.6) * s * k, o + Vector2(-3, -2.6) * s * k, o + Vector2(-0.3, -2.6) * s * k]), sail.darkened(0.1))
