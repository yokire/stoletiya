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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return self


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.86, 0.79, 0.62, 0.95))
	draw_rect(r, Color(0.36, 0.25, 0.07), false, 2.0)
	# плоский рисунок постройки из нового оформления
	var t := BldArt.icon_of(id)
	if t:
		var q := minf(size.x, size.y) * 0.78
		draw_texture_rect(t, Rect2((size - Vector2(q, q)) / 2.0, Vector2(q, q)), false)
	if dim:
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.55))
