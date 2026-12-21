class_name BldIcon
extends Control
## Картинка постройки в окне: та же модель, что на карте, крупно и на светлой плашке

var id := ""
var roof := Color("#b8432f")
var dim := false


func setup(bid: String, r: Color, size_px := 52.0, faded := false) -> BldIcon:
	id = bid
	roof = r
	dim = faded
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return self


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.86, 0.79, 0.62, 0.95))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.62), Vector2(r.size.x, r.size.y * 0.38)), Color(0.66, 0.6, 0.42, 0.9))
	draw_rect(r, Color(0.36, 0.25, 0.07), false, 2.0)
	var s := size.x / 24.0
	BldArt.draw(self, id, Vector2(size.x / 2, size.y * 0.82), s, roof)
	# Что выпускает мастерская: пиксельный рисунок товара в углу
	var D: Dictionary = Buildings.DEFS.get(id, {})
	if D.has("make") and size.x >= 30:
		var g: String = D.make.keys()[0]
		var isz := minf(24.0, size.x * 0.45)
		draw_texture_rect(PixelIcons.tex(g), Rect2(Vector2(size.x - isz - 1, 1), Vector2(isz, isz)), false)
	if dim:
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.55))
