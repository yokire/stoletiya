class_name BarChart
extends Control
## Столбики по строкам: рисунок, подпись, полоса и число. строка: [иконка, подпись, значение, цвет]

const TEXT := Color(0.9, 0.84, 0.7)
var rows: Array = []
var _font: Font


func setup(r: Array) -> BarChart:
	rows = r
	custom_minimum_size = Vector2(0, 22.0 * r.size() + 4)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self


func _draw() -> void:
	if not _font:
		_font = get_theme_default_font()
	var top := 0.0
	for r in rows:
		top = maxf(top, absf(float(r[2])))
	if top <= 0:
		top = 1.0
	var lw := 96.0
	for i in rows.size():
		var r: Array = rows[i]
		var y := 2.0 + i * 22.0
		if String(r[0]) != "":
			draw_texture_rect(PixelIcons.tex(String(r[0])), Rect2(Vector2(0, y), Vector2(18, 18)), false)
		draw_string(_font, Vector2(22, y + 14), String(r[1]), HORIZONTAL_ALIGNMENT_LEFT, lw - 24, 12, TEXT)
		var bw := (size.x - lw - 54) * absf(float(r[2])) / top
		var col: Color = r[3]
		draw_rect(Rect2(Vector2(lw, y + 3), Vector2(bw, 13)), col)
		draw_rect(Rect2(Vector2(lw, y + 3), Vector2(bw, 13)), Color(0, 0, 0, 0.4), false, 1.0)
		var v := float(r[2])
		var txt := ("%.1f" % v) if absf(v) < 10 else str(int(round(v)))
		draw_string(_font, Vector2(lw + bw + 4, y + 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
