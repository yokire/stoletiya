class_name FlagRect
extends Control
## Флаг страны в интерфейсе

var world: Dictionary
var nation_id := -1


func setup(w: Dictionary, id: int, size_px: Vector2) -> FlagRect:
	world = w
	nation_id = id
	custom_minimum_size = size_px
	queue_redraw()
	return self


func _draw() -> void:
	if world.is_empty():
		return
	Flags.draw(self, world, nation_id, Rect2(Vector2.ZERO, size))
