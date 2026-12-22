class_name PortraitRect
extends Control
## Портрет правителя в интерфейсе

var ruler: Dictionary
var nation: Dictionary
var age := 40


func setup(r: Dictionary, n: Dictionary, a: int, size_px: Vector2) -> PortraitRect:
	ruler = r
	nation = n
	age = a
	custom_minimum_size = size_px
	# своя картинка правителя рисуется гладко, нарисованный кодом портрет — чёткими пикселями
	if Portrait.custom(String(r.get("name", ""))):
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()
	return self


func _draw() -> void:
	if ruler.is_empty():
		return
	Portrait.draw(self, Rect2(Vector2.ZERO, size), ruler, nation, age)
