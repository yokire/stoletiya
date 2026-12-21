class_name FlagRect
extends Control
## Флаг в интерфейсе: государственный флаг страны или флаг области (region >= 0)

var world: Dictionary
var nation_id := -1
var region := -1


func setup(w: Dictionary, id: int, size_px: Vector2, region_id := -1) -> FlagRect:
	world = w
	nation_id = id
	region = region_id
	custom_minimum_size = size_px
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()
	return self


func _draw() -> void:
	if world.is_empty():
		return
	if region >= 0:
		Flags.draw_region(self, world, region, nation_id, Rect2(Vector2.ZERO, size))
	else:
		Flags.draw(self, world, nation_id, Rect2(Vector2.ZERO, size))
