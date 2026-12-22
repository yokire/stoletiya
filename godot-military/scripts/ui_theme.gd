class_name UiTheme
extends RefCounted
## Чёрно-золотой линейный стиль: тёмное стекло, тонкие золотые линии, прозрачные кнопки

const GOLD := Color("#f5c518")
const GOLD_SOFT := Color(1.0, 0.82, 0.24, 0.32)
const LINE := Color(1.0, 0.82, 0.24, 0.16)
const TEXT := Color("#f7f1df")
const MUTED := Color("#b8ad8e")
const BG := Color(0.047, 0.043, 0.031, 0.94)


static func box(bg: Color, border: Color, width := 1, radius := 3, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 2
	s.content_margin_right = pad + 2
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color("#ffe27a"))
	t.set_color("font_pressed_color", "Button", Color("#ffd84a"))
	t.set_color("font_disabled_color", "Button", Color(0.72, 0.68, 0.56, 0.5))
	t.set_stylebox("normal", "Button", box(Color(0, 0, 0, 0), GOLD_SOFT, 1, 3, 6))
	t.set_stylebox("hover", "Button", box(Color(1, 0.82, 0.24, 0.07), Color(1, 0.82, 0.24, 0.7), 1, 3, 6))
	t.set_stylebox("pressed", "Button", box(Color(1, 0.82, 0.24, 0.14), GOLD, 1, 3, 6))
	t.set_stylebox("disabled", "Button", box(Color(0, 0, 0, 0), LINE, 1, 3, 6))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", box(BG, GOLD_SOFT, 1, 4, 12))
	t.set_stylebox("panel", "Panel", box(BG, GOLD_SOFT, 1, 4, 12))
	t.set_color("font_color", "RichTextLabel", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	return t


## Главная кнопка: золотая линия и золотой текст
static func primary(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", box(Color(0.96, 0.77, 0.09, 0.08), GOLD, 1, 3, 6))
	b.add_theme_stylebox_override("hover", box(Color(0.96, 0.77, 0.09, 0.16), GOLD, 1, 3, 6))
	b.add_theme_color_override("font_color", Color("#ffd84a"))
	return b


static func label(text: String, size := 15, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Заголовок группы: золотые прописные буквы
static func group(text: String) -> Label:
	var l := label(text.to_upper(), 12, Color("#d9b84a"))
	return l


## Строка «название — значение»
static func row(name: String, value: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var a := label(name, 14, MUTED)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := label(value, 14, TEXT)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(a)
	h.add_child(b)
	return h


## Плитки с главными числами
static func tiles(list: Array, columns := 3) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	for t in list:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", box(Color(1, 0.82, 0.24, 0.025), LINE, 1, 3, 6))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.add_child(label(str(t[0]).to_upper(), 10, MUTED))
		var val := label(str(t[1]), 16, t[2] if t.size() > 2 else TEXT)
		v.add_child(val)
		p.add_child(v)
		g.add_child(p)
	return g
