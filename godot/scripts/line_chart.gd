class_name LineChart
extends Control
## График линиями: несколько рядов, сетка, подписи наибольшего и наименьшего значения, легенда.
## ряд: {"data": Array чисел, "color": Color, "name": String}

const GRID := Color(0.85, 0.72, 0.42, 0.14)
const TEXT := Color(0.9, 0.84, 0.7)
var series: Array = []
var zero_line := false
var x_label := ""
var _font: Font


func setup(s: Array, h := 150.0, zero := false, xl := "") -> LineChart:
	series = s
	zero_line = zero
	x_label = xl
	custom_minimum_size = Vector2(0, h)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self


func _ready() -> void:
	_font = get_theme_default_font()


func _fmt(v: float) -> String:
	var a := absf(v)
	if a >= 10000:
		return "%.0fк" % (v / 1000.0)
	if a >= 1000:
		return "%.1fк" % (v / 1000.0)
	if a >= 10:
		return "%d" % int(round(v))
	return "%.2f" % v


func _draw() -> void:
	if not _font:
		_font = get_theme_default_font()
	var legend_h := 16.0 if series.size() > 1 else 0.0
	var r := Rect2(Vector2(38, 4), Vector2(size.x - 44, size.y - 22 - legend_h))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.18))
	var lo := INF
	var hi := -INF
	var n := 0
	for s in series:
		for v in s.data:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		n = maxi(n, s.data.size())
	if n < 2:
		draw_string(_font, Vector2(8, size.y / 2), "мало данных: подождите несколько месяцев", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
		return
	if zero_line:
		lo = minf(lo, 0.0)
		hi = maxf(hi, 0.0)
	if hi - lo < 0.0001:
		hi = lo + 1.0
	var pad := (hi - lo) * 0.08
	lo -= pad
	hi += pad
	for i in 5:
		var y := r.position.y + r.size.y * i / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), GRID, 1.0)
		var val := hi - (hi - lo) * i / 4.0
		draw_string(_font, Vector2(2, y + 4), _fmt(val), HORIZONTAL_ALIGNMENT_LEFT, 36, 10, TEXT)
	if zero_line and lo < 0 and hi > 0:
		var y0 := r.position.y + r.size.y * (hi - 0.0) / (hi - lo)
		draw_dashed_line(Vector2(r.position.x, y0), Vector2(r.end.x, y0), Color(1, 1, 1, 0.35), 1.0, 4.0)
	for s in series:
		var d: Array = s.data
		if d.size() < 2:
			continue
		var pts := PackedVector2Array()
		var off := n - d.size()
		for i in d.size():
			var x := r.position.x + r.size.x * float(i + off) / float(n - 1)
			var y := r.position.y + r.size.y * (hi - float(d[i])) / (hi - lo)
			pts.append(Vector2(x, y))
		draw_polyline(pts, Color(0, 0, 0, 0.45), 3.6, true)
		draw_polyline(pts, s.color, 2.0, true)
		draw_circle(pts[pts.size() - 1], 3.0, s.color)
	if x_label != "":
		draw_string(_font, Vector2(r.position.x, size.y - legend_h - 4), x_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 0.7))
		draw_string(_font, Vector2(r.end.x - 40, size.y - legend_h - 4), "сейчас", HORIZONTAL_ALIGNMENT_RIGHT, 40, 10, Color(TEXT, 0.7))
	if legend_h > 0:
		var x0 := 6.0
		for s in series:
			draw_rect(Rect2(Vector2(x0, size.y - 11), Vector2(10, 4)), s.color)
			draw_string(_font, Vector2(x0 + 14, size.y - 4), String(s.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
			x0 += 22.0 + _font.get_string_size(String(s.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
