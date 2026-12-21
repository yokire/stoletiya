class_name Spark
extends Control
## Маленький график цены: золотая линия за последние месяцы, пунктир — обычная цена

var data: Array = []
var base := 0.0


func setup(d: Array, b: float, sz := Vector2(64, 24)) -> Spark:
	data = d
	base = b
	custom_minimum_size = sz
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return self


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.3))
	if data.size() < 2:
		return
	var lo := base
	var hi := base
	for v in data:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	var span := maxf(0.001, hi - lo)
	var pts := PackedVector2Array()
	for i in data.size():
		var x := 2.0 + (size.x - 4.0) * i / float(data.size() - 1)
		var y := size.y - 3.0 - (size.y - 6.0) * (float(data[i]) - lo) / span
		pts.append(Vector2(x, y))
	var by := size.y - 3.0 - (size.y - 6.0) * (base - lo) / span
	var x0 := 2.0
	while x0 < size.x - 2:
		draw_line(Vector2(x0, by), Vector2(minf(x0 + 3, size.x - 2), by), Color(1, 1, 1, 0.25), 1.0)
		x0 += 6
	var up := float(data[data.size() - 1]) >= base
	draw_polyline(pts, Color("#ffd84a") if up else Color("#9cc3ff"), 1.5, true)
	draw_circle(pts[pts.size() - 1], 2.0, Color("#ffd84a") if up else Color("#9cc3ff"))
