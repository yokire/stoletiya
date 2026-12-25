class_name UiTheme
extends RefCounted
## Фэнтези-стиль: пиксельные рамки из золота с листьями и шипами (картинки в res://ui,
## нарисованы кодом ui_src/make_ui.py), тёмный камень внутри, объёмные кнопки

const GOLD := Color("#f5c518")
const GOLD_SOFT := Color(1.0, 0.82, 0.24, 0.32)
const LINE := Color(1.0, 0.82, 0.24, 0.16)
const TEXT := Color("#f7f1df")
const MUTED := Color("#b8ad8e")
const BG := Color(0.047, 0.043, 0.031, 0.94)


## Шрифт игры — Times New Roman. Его берут из системы (он есть в каждой Windows), а если его нет,
## то похожий на него свободный Liberation Serif из папки fonts (лицензия OFL, fonts/LiberationSerif-LICENSE.txt).
## hand — обычный текст, bold и title — жирный для заголовков и названий стран.
static var _fonts := {}


static func font(kind := "hand") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var bold := kind != "hand"
	var path := "res://fonts/LiberationSerif-Bold.ttf" if bold else "res://fonts/LiberationSerif-Regular.ttf"
	# файл шрифта лежит в игре как есть (без импорта): читаем байты и собираем шрифт сами
	var local: Font = ThemeDB.fallback_font
	if FileAccess.file_exists(path):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes(path)
		local = ff
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Times New Roman", "Liberation Serif", "Tinos"])
	sf.font_weight = 700 if bold else 400
	sf.allow_system_fallback = true
	sf.fallbacks = [local]
	var f: Font = sf if sf.get_font_name() != "" else local
	_fonts[kind] = f
	return f


## Размер шрифта: Times New Roman крупнее прежних рукописных букв, поэтому без увеличения
static func fs(size: int) -> int:
	return int(round(size * 1.08))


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


## Рамка из картинки: tm — сколько пикселей с краю не тянуть (углы), cm — отступ до текста,
## ex — насколько рисунок выходит за край (шипы торчат наружу, раскладка не меняется)
static func skin(name: String, tm: Array, cm: Array, ex := [0, 0, 0, 0], tint := Color.WHITE) -> StyleBox:
	var path := "res://ui/%s.png" % name
	if not ResourceLoader.exists(path):
		return box(BG, GOLD_SOFT, 1, 3, 6)
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.texture_margin_left = tm[0]
	s.texture_margin_top = tm[1]
	s.texture_margin_right = tm[2]
	s.texture_margin_bottom = tm[3]
	s.content_margin_left = cm[0]
	s.content_margin_top = cm[1]
	s.content_margin_right = cm[2]
	s.content_margin_bottom = cm[3]
	s.expand_margin_left = ex[0]
	s.expand_margin_top = ex[1]
	s.expand_margin_right = ex[2]
	s.expand_margin_bottom = ex[3]
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.modulate_color = tint
	return s


## Оформление второй версии (ui/v2_*.png, рисует ui_src/make_ui2.py): тёмно-синее с золотом
static func btn_skin(state: String, tint := Color.WHITE) -> StyleBox:
	return skin("v2_btn_" + state, [12, 12, 12, 12], [16, 8, 16, 8], [1, 1, 1, 1], tint)


static func panel_skin() -> StyleBox:
	return skin("v2_panel", [24, 24, 24, 24], [18, 18, 18, 18], [4, 4, 4, 4])


static func card_skin() -> StyleBox:
	return skin("v2_card", [14, 14, 14, 14], [14, 11, 14, 11])


static func tile_skin() -> StyleBox:
	return skin("v2_tile", [8, 8, 8, 8], [9, 6, 9, 6])


static func topbar_skin() -> StyleBox:
	return skin("v2_topbar", [13, 13, 13, 13], [16, 8, 16, 8], [0, 0, 0, 2])


static func bottombar_skin() -> StyleBox:
	return skin("v2_bottombar", [12, 12, 12, 12], [16, 8, 16, 8], [0, 2, 0, 0])


## Картинка из ui/ (для значков и украшений)
static func tex(name: String) -> Texture2D:
	var path := "res://ui/%s.png" % name
	return load(path) if ResourceLoader.exists(path) else null


## Разделитель: золотая пиксельная линия с ромбиками и листками
static func divider(strong := true) -> Control:
	var path := "res://ui/v2_divider.png"
	if not ResourceLoader.exists(path):
		var l := ColorRect.new()
		l.custom_minimum_size = Vector2(0, 1)
		l.color = Color(1.0, 0.82, 0.24, 0.34 if strong else 0.18)
		return l
	var t := TextureRect.new()
	t.texture = load(path)
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.custom_minimum_size = Vector2(0, 10)
	t.modulate = Color(1, 1, 1, 0.95 if strong else 0.55)
	return t


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = font("hand")
	t.default_font_size = fs(15)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color("#ffe27a"))
	t.set_color("font_pressed_color", "Button", Color("#ffd84a"))
	t.set_color("font_disabled_color", "Button", Color(0.72, 0.68, 0.56, 0.5))
	for st in ["normal", "hover", "pressed", "disabled"]:
		t.set_stylebox(st, "Button", btn_skin(st))
	t.set_stylebox("hover_pressed", "Button", btn_skin("pressed"))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", panel_skin())
	t.set_stylebox("panel", "Panel", panel_skin())
	# Полосы прокрутки и ползунки — в тех же золотых тонах
	var track := box(Color(0, 0, 0, 0.35), Color(0.36, 0.25, 0.07), 1, 0, 0)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grab := box(Color(0.66, 0.47, 0.12), Color(0.07, 0.05, 0.03), 1, 0, 0)
	var grab_hi := box(Color(0.93, 0.75, 0.28), Color(0.07, 0.05, 0.03), 1, 0, 0)
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_hi)
	var sl := box(Color(0.1, 0.08, 0.05), Color(0.42, 0.3, 0.08), 1, 0, 0)
	sl.content_margin_top = 3
	sl.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", box(Color(0.66, 0.47, 0.12), Color(0, 0, 0, 0), 0, 0, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(Color(0.93, 0.75, 0.28), Color(0, 0, 0, 0), 0, 0, 0))
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.45), Color(0.36, 0.25, 0.07), 1, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color(0.86, 0.66, 0.2), Color(0.36, 0.25, 0.07), 1, 0, 0))
	t.set_color("font_color", "RichTextLabel", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	# Всплывающие подсказки: тёмно-синее окошко с тонкой золотой рамкой
	var tip := box(Color(0.03, 0.06, 0.15, 0.97), Color(0.95, 0.76, 0.3, 0.75), 1, 6, 8)
	tip.shadow_color = Color(0, 0, 0, 0.45)
	tip.shadow_size = 6
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", fs(14))
	t.set_font("font", "TooltipLabel", font("hand"))
	# Выпадающие списки (кнопка «Карта» и другие): то же окошко, строка под мышью — золотая
	var pm := box(Color(0.03, 0.06, 0.15, 0.98), Color(0.95, 0.76, 0.3, 0.7), 1, 6, 6)
	pm.shadow_color = Color(0, 0, 0, 0.45)
	pm.shadow_size = 8
	t.set_stylebox("panel", "PopupMenu", pm)
	var ph := box(Color(1.0, 0.8, 0.3, 0.16), Color(1.0, 0.8, 0.3, 0.35), 1, 4, 4)
	t.set_stylebox("hover", "PopupMenu", ph)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("#ffe27a"))
	t.set_color("font_separator_color", "PopupMenu", Color("#d9b84a"))
	t.set_font_size("font_size", "PopupMenu", fs(14))
	t.set_constant("v_separation", "PopupMenu", 8)
	# Поле поиска
	var le := box(Color(0.02, 0.04, 0.11, 0.85), Color(0.95, 0.76, 0.3, 0.45), 1, 6, 6)
	var lef := box(Color(0.03, 0.06, 0.16, 0.95), Color(1.0, 0.85, 0.35, 0.95), 1, 6, 6)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.72, 0.68, 0.56, 0.7))
	t.set_color("caret_color", "LineEdit", Color("#ffd84a"))
	t.set_color("selection_color", "LineEdit", Color(1.0, 0.8, 0.3, 0.35))
	# Галочки — золотые переключатели
	for pair in [["checked", "v2_check_on"], ["unchecked", "v2_check_off"], ["checked_disabled", "v2_check_on_dis"], ["unchecked_disabled", "v2_check_off_dis"]]:
		var ic := tex(pair[1])
		if ic:
			t.set_icon(pair[0], "CheckButton", ic)
			t.set_icon(pair[0], "CheckBox", ic)
	var cbn := StyleBoxEmpty.new()
	cbn.content_margin_left = 4
	cbn.content_margin_right = 4
	cbn.content_margin_top = 4
	cbn.content_margin_bottom = 4
	var cbh := box(Color(1.0, 0.85, 0.4, 0.07), Color(0, 0, 0, 0), 0, 6, 4)
	for cls in ["CheckButton", "CheckBox"]:
		t.set_stylebox("normal", cls, cbn)
		t.set_stylebox("pressed", cls, cbn)
		t.set_stylebox("hover", cls, cbh)
		t.set_stylebox("hover_pressed", cls, cbh)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color("#ffe27a"))
		t.set_color("font_pressed_color", cls, TEXT)
		t.set_color("font_hover_pressed_color", cls, Color("#ffe27a"))
	t.set_constant("h_separation", "CheckButton", 10)
	# Ползунок: круглая золотая пуговица
	var knob := knob_tex()
	if knob:
		t.set_icon("grabber", "HSlider", knob)
		t.set_icon("grabber_highlight", "HSlider", knob)
	return t


static var _knob: Texture2D


## Пуговица ползунка — уменьшенная круглая кнопка
static func knob_tex() -> Texture2D:
	if _knob:
		return _knob
	var t := tex("v2_round")
	if t == null:
		return null
	var img := t.get_image()
	if img == null:
		return null
	img.decompress()
	img.resize(24, 24, Image.INTERPOLATE_LANCZOS)
	_knob = ImageTexture.create_from_image(img)
	return _knob


## Тонкая золотая черта под заголовком: яркая слева, гаснет вправо
static func header_line(alpha := 0.75) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.82, 0.3, alpha), Color(1.0, 0.82, 0.3, alpha * 0.35), Color(1.0, 0.82, 0.3, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 1
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_meta("hline", true)
	return r


## Главная кнопка: светлая рамка с листьями и золотой текст
static func primary(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", btn_skin("primary"))
	b.add_theme_stylebox_override("hover", btn_skin("primary_hover"))
	b.add_theme_stylebox_override("pressed", btn_skin("primary"))
	b.add_theme_color_override("font_color", Color("#2a1806"))
	b.add_theme_color_override("font_hover_color", Color("#1a0e02"))
	b.add_theme_color_override("font_pressed_color", Color("#1a0e02"))
	b.add_theme_color_override("icon_normal_color", Color("#2a1806"))
	b.add_theme_color_override("icon_hover_color", Color("#1a0e02"))
	return b


static func label(text: String, size := 15, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if size >= 22:
		l.add_theme_font_override("font", font("title"))
	elif size >= 17:
		l.add_theme_font_override("font", font("bold"))
	l.add_theme_font_size_override("font_size", fs(size))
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
	h.set_meta("row", true)
	# числа со знаком: минус — красным со стрелкой вниз, плюс — зелёным со стрелкой вверх
	var v := value.strip_edges()
	if v.length() >= 2 and (v[0] == "−" or v[0] == "-") and v[1].is_valid_int() and v.substr(1).replace(" ", "").replace(",", "").replace(".", "").to_int() != 0:
		var ar := label("▼", 11, Color("#e0574a"))
		h.add_child(ar)
	elif v.length() >= 2 and v[0] == "+" and v[1].is_valid_int() and v.substr(1).replace(" ", "").replace(",", "").replace(".", "").to_int() != 0:
		b.add_theme_color_override("font_color", Color("#8fd77a"))
		h.add_child(label("▲", 11, Color("#6cc35a")))
	return h


## Плитки с главными числами
static func tiles(list: Array, columns := 3) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	for t in list:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", tile_skin())
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 7)
		var ic: String = t[3] if t.size() > 3 else PixelIcons.BY_LABEL.get(str(t[0]), "")
		if ic != "":
			hb.add_child(PixelIcons.rect(ic, 24))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(label(str(t[0]).to_upper(), 10, MUTED))
		var val := label(str(t[1]), 16, t[2] if t.size() > 2 else TEXT)
		v.add_child(val)
		hb.add_child(v)
		p.add_child(hb)
		g.add_child(p)
	return g


## Заголовок группы с пиксельным рисунком слева
static func group_icon(text: String, icon: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(PixelIcons.rect(icon, 24))
	var l := group(text)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h
