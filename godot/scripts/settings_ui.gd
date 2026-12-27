class_name SettingsUI
extends Control
## Окно настроек: слева разделы (Экран, Карта, Звук, Интерфейс, Игра, Управление), справа
## строки «название и пояснение — переключатель». Всё меняется сразу и сохраняется само.
## m — главный узел игры (main.gd): у него хранятся и применяются настройки.

const TABS := [
	["screen", "Экран", "screen", "Окно, кадры и размер интерфейса"],
	["map", "Карта", "map", "Как выглядит карта и как ею двигать"],
	["sound", "Звук", "speaker", "Громкость музыки и звуков"],
	["ui", "Интерфейс", "sliders", "Анимации, подсказки и меню"],
	["game", "Игра", "hourglass", "Сохранения, скорость и автопауза"],
	["keys", "Управление", "keys", "Клавиши и мышь"],
]

var m: Node
var tab := "screen"
var _win: PanelContainer
var _dim: ColorRect
var _scroll: ScrollContainer
var _body: VBoxContainer
var _tab_btns := {}
var _tab_note: Label
var _rows: Array = []
var _row_hover: Control
var _wait_key := ""
var _key_btns := {}
var _row_st: StyleBoxFlat
var _row_st_hi: StyleBoxFlat


func setup(main: Node) -> SettingsUI:
	m = main
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.015, 0.03, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_win = PanelContainer.new()
	_win.custom_minimum_size = Vector2(1080, 700)
	center.add_child(_win)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_win.add_child(v)
	# шапка: шестерёнка, название, крестик
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var gi := _glyph("gear", 34)
	head.add_child(gi)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tv)
	var title := UiTheme.label("Настройки", 28, Color("#f5c518"))
	title.add_theme_font_override("font", UiTheme.font("title"))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 2)
	tv.add_child(title)
	_tab_note = UiTheme.label("", 13, UiTheme.MUTED)
	tv.add_child(_tab_note)
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "Закрыть (Esc)"
	close.custom_minimum_size = Vector2(40, 38)
	close.add_theme_font_size_override("font_size", UiTheme.fs(20))
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(hide_settings)
	head.add_child(close)
	v.add_child(_gold_line())
	# разделы слева, строки справа
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(hb)
	var tabs := VBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	tabs.custom_minimum_size = Vector2(212, 0)
	hb.add_child(tabs)
	for t in TABS:
		var b := Button.new()
		b.text = "  " + String(t[1])
		b.icon = UiTheme.tex("v2_ic_" + String(t[2]))
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 24)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 48)
		b.add_theme_font_size_override("font_size", UiTheme.fs(17))
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var key: String = t[0]
		b.pressed.connect(func(): show_tab(key))
		tabs.add_child(b)
		_tab_btns[key] = b
	var vs := VSeparator.new()
	vs.add_theme_stylebox_override("separator", _line_style(true))
	hb.add_child(vs)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hb.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	v.add_child(_gold_line())
	# низ: пояснение, сброс раздела, готово
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var fn := UiTheme.label("Всё меняется сразу и сохраняется само.", 13, UiTheme.MUTED)
	fn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(fn)
	var rs := Button.new()
	rs.text = "Сбросить раздел"
	rs.tooltip_text = "Вернуть настройки этого раздела как было в начале"
	rs.custom_minimum_size = Vector2(190, 40)
	rs.pressed.connect(func():
		m.prefs_reset(tab)
		show_tab(tab, false))
	foot.add_child(rs)
	var ok := Button.new()
	ok.text = "Готово"
	ok.custom_minimum_size = Vector2(170, 40)
	UiTheme.primary(ok)
	ok.pressed.connect(hide_settings)
	foot.add_child(ok)
	_row_st = StyleBoxFlat.new()
	_row_st.bg_color = Color(0.02, 0.05, 0.13, 0.55)
	_row_st.border_color = Color(1.0, 0.82, 0.3, 0.14)
	_row_st.set_border_width_all(1)
	_row_st.set_corner_radius_all(8)
	_row_st.content_margin_left = 16
	_row_st.content_margin_right = 14
	_row_st.content_margin_top = 10
	_row_st.content_margin_bottom = 10
	_row_st_hi = _row_st.duplicate()
	_row_st_hi.bg_color = Color(0.06, 0.11, 0.25, 0.75)
	_row_st_hi.border_color = Color(1.0, 0.82, 0.3, 0.45)
	return self


func show_settings(which := "") -> void:
	if which != "":
		tab = which
	UiAnim.stop(self, "tw_f")
	modulate.a = 1.0
	visible = true
	_wait_key = ""
	show_tab(tab, false)
	UiAnim.fade_in(_dim, 0.2)
	UiAnim.pop(_win, 0.28)


func hide_settings() -> void:
	_wait_key = ""
	UiAnim.fade_out(self, 0.16, func():
		if m.has_method("_on_settings_closed"):
			m._on_settings_closed())


func show_tab(key: String, animate := true) -> void:
	tab = key
	for k in _tab_btns:
		_tab_style(_tab_btns[k], k == key)
	for t in TABS:
		if t[0] == key:
			_tab_note.text = String(t[1]) + " · " + String(t[3])
	var sc := _scroll.scroll_vertical
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_rows.clear()
	_key_btns.clear()
	_row_hover = null
	match key:
		"screen":
			_tab_screen()
		"map":
			_tab_map()
		"sound":
			_tab_sound()
		"ui":
			_tab_ui()
		"game":
			_tab_game()
		"keys":
			_tab_keys()
	if animate:
		_scroll.scroll_vertical = 0
		UiAnim.stagger(_body.get_children(), 0.025, 0.2, 14)
	else:
		await get_tree().process_frame
		_scroll.scroll_vertical = sc


func _process(_d: float) -> void:
	if not visible:
		return
	# строка под курсором подсвечивается
	var mp := get_viewport().get_mouse_position()
	var hit: Control = null
	for r in _rows:
		if is_instance_valid(r) and r.is_visible_in_tree() and r.get_global_rect().has_point(mp):
			hit = r
			break
	if hit != _row_hover:
		if _row_hover and is_instance_valid(_row_hover):
			_row_hover.add_theme_stylebox_override("panel", _row_st)
		if hit:
			hit.add_theme_stylebox_override("panel", _row_st_hi)
		_row_hover = hit


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _wait_key != "":
			if event.keycode != KEY_ESCAPE:
				m.keys[_wait_key] = event.keycode
				m._settings_save()
			_wait_key = ""
			show_tab("keys", false)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			hide_settings()
			get_viewport().set_input_as_handled()


# ---------- Разделы ----------

func _tab_screen() -> void:
	_section("Окно")
	_add(_row("Полный экран", "F11 или Alt+Enter — в любой момент игры.", _switch(m.fullscreen, func(on):
		if bool(m.fullscreen) != on:
			m._toggle_fullscreen()
		show_tab("screen", false))))
	var sizes := [["1280 × 720", Vector2i(1280, 720)], ["1600 × 900", Vector2i(1600, 900)], ["1920 × 1080", Vector2i(1920, 1080)]]
	var ws: Control = _choice(sizes, m.win_size, func(v):
		m.win_size = v
		m._apply_window()
		m._settings_save())
	var wr := _row("Размер окна", "Для оконного режима. В полном экране игра занимает весь экран." if not m.fullscreen else "Сейчас полный экран: размер окна меняется, когда выключите его.", ws)
	_add(wr)
	_add(_row("Вертикальная синхронизация", "Убирает разрывы картинки при движении карты.", _switch(m.vsync, func(on):
		m.vsync = on
		m._apply_video()
		m._settings_save())))
	_add(_row("Предел кадров", "Меньше кадров — тише вентилятор и прохладнее ноутбук.", _choice([["30", 30], ["60", 60], ["120", 120], ["Без предела", 0]], m.fps_cap, func(v):
		m.fps_cap = v
		m._apply_video()
		m._settings_save())))
	_add(_row("Счётчик кадров", "Число кадров в секунду в правом верхнем углу.", _switch(m.show_fps, func(on):
		m.show_fps = on
		m._apply_video()
		m._settings_save())))
	_section("Интерфейс")
	_add(_row("Размер интерфейса", "Крупнее — легче читать, меньше места на карте.", _slider(80, 150, 5, m.ui_scale * 100.0, func(v): return "%d%%" % int(v), func(v):
		m.ui_scale = v / 100.0
		m._apply_scale()
		m._settings_save(), true)))


func _tab_map() -> void:
	var mp = m.map
	_section("Вид")
	_add(_row("Текстуры местности", "Лес, горы, волны и пашни. Если карта тормозит — выключите.", _switch(MapView.detail_setting(), func(on):
		if mp:
			mp.set_detail(on)
		else:
			var cf := ConfigFile.new()
			cf.load("user://settings.cfg")
			cf.set_value("graphics", "detail", on)
			cf.save("user://settings.cfg"))))
	_add(_row("Яркость карты", "Темнее — спокойнее для глаз вечером.", _slider(70, 130, 5, MapView.bright * 100.0, func(v): return "%d%%" % int(v), func(v):
		MapView.bright = v / 100.0
		if mp:
			mp.apply_prefs()
		m._settings_save())))
	_add(_row("Вид войск", "Фишки, как на штабной карте, или фигурки воинов.", _choice([["Фишки", "chips"], ["Воины", "soldiers"]], MapView.troop_style, func(v):
		MapView.troop_style = String(v)
		if mp:
			mp._redraw_dyn()
		m._settings_save())))
	_add(_row("Шаг войск", "Воины на карте шагают, когда армия идёт.", _switch(MapView.troop_anim, func(on):
		MapView.troop_anim = on
		m._settings_save())))
	_section("Камера")
	_add(_row("Плавное приближение", "Колёсико приближает карту мягко, а не рывком.", _switch(MapView.smooth_zoom, func(on):
		MapView.smooth_zoom = on
		m._settings_save())))
	_add(_row("Шаг приближения", "На сколько приближает один щелчок колёсика.", _choice([["Мелкий", 1.08], ["Обычный", 1.15], ["Крупный", 1.3]], MapView.zoom_step, func(v):
		MapView.zoom_step = v
		m._settings_save())))
	_add(_row("Скорость прокрутки", "Как быстро карта едет от стрелок и WASD.", _slider(50, 250, 10, MapView.pan_k * 100.0, func(v): return "%d%%" % int(v), func(v):
		MapView.pan_k = v / 100.0
		m._settings_save())))
	_add(_row("Карта едет у края экрана", "Подведите мышь к краю — карта поедет туда.", _switch(MapView.edge_pan, func(on):
		MapView.edge_pan = on
		m._settings_save())))
	_add(_row("Плавный перелёт камеры", "«Показать на карте» не прыгает, а летит к месту.", _switch(m.cam_glide, func(on):
		m.cam_glide = on
		m._settings_save())))
	if mp:
		_section("Что показывать")
		for k in MapView.LAYERS:
			var lk: String = k
			_add(_row(String(MapView.LAYERS[k]), "", _switch(bool(mp.layers.get(k, true)), func(on):
				mp.set_layer(lk, on)
				m._settings_save()), true))


func _tab_sound() -> void:
	var mu = m.music
	_section("Громкость")
	_add(_row("Общая громкость", "Всё сразу: музыка, звуки, голоса.", _slider(0, 100, 5, m.master_volume * 100.0, func(v): return "%d%%" % int(v), func(v):
		m.master_volume = v / 100.0
		m._apply_sound()
		m._settings_save())))
	_add(_row("Музыка", "Мирные и военные пьесы, тема главного меню.", _slider(0, 100, 5, (mu.volume if mu else 0.6) * 100.0, func(v): return "%d%%" % int(v), func(v):
		if mu:
			mu.set_volume(v / 100.0))))
	_add(_row("Звуки событий", "Рог войны, зов мира, взятый город, голоса правителей.", _slider(0, 100, 5, m.sfx_volume * 100.0, func(v): return "%d%%" % int(v), func(v):
		m.sfx_volume = v / 100.0
		m._apply_sound()
		m._settings_save())))
	_section("Когда звучит")
	_add(_row("Без звука", "Выключить музыку и звуки, не трогая громкость.", _switch(mu.muted if mu else false, func(on):
		if mu:
			mu.set_muted(on))))
	_add(_row("Тишина в свёрнутом окне", "Звук пропадает, когда вы переключились на другую программу.", _switch(m.mute_unfocused, func(on):
		m.mute_unfocused = on
		m._settings_save())))
	if mu and mu.now_playing() != "":
		_add(_info("Сейчас играет: " + mu.now_playing()))


func _tab_ui() -> void:
	_section("Анимации")
	_add(_row("Анимации интерфейса", "Окна выезжают, карточки проявляются, кнопки откликаются.", _choice([["Выкл", 0.0], ["Быстрые", 0.6], ["Обычные", 1.0], ["Плавные", 1.5]], UiAnim.speed, func(v):
		UiAnim.speed = v
		m._settings_save()
		show_tab("ui", false))))
	_section("Подсказки")
	_add(_row("Окошко «?» появляется", "Через сколько после наведения на значок «?» или на «ⓘ».", _choice([["Сразу", 120], ["Обычно", 330], ["Не спеша", 700]], m.help_delay, func(v):
		m.help_delay = v
		m._settings_save())))
	_add(_row("Сообщения внизу экрана", "Сколько секунд держится короткое сообщение.", _choice([["3 с", 3.0], ["5 с", 5.0], ["8 с", 8.0]], m.toast_time, func(v):
		m.toast_time = v
		m._settings_save())))
	_add(_row("Подсказки над картой", "Например: «Нажмите, куда идти», когда выбрана армия.", _switch(m.show_hint, func(on):
		m.show_hint = on
		m._settings_save())))
	_section("Меню")
	_add(_row("Простой режим", "Сложные разделы открываются по ходу игры. Выключите, чтобы сразу видеть всё.", _switch(m.simple_nav, func(on):
		m.simple_nav = on
		m._apply_tiers(false)
		m._settings_save())))
	_add(_row("Левое меню свёрнуто", "Только значки, без подписей: больше места для карты.", _switch(m.nav_collapsed, func(on):
		m.nav_collapsed = on
		m._layout_nav()
		m._settings_save())))
	var tb := Button.new()
	tb.text = "Пройти заново"
	tb.custom_minimum_size = Vector2(200, 36)
	tb.disabled = not (m.game and m.mode == "play")
	tb.pressed.connect(func():
		hide_settings()
		m._restart_tutorial())
	_add(_row("Обучение", "Подсказки шаг за шагом, как в самом начале." if not tb.disabled else "Доступно во время игры.", tb))


func _tab_game() -> void:
	_section("Сохранения")
	_add(_row("Автосохранение", "Игра сама сохраняется в начале месяца. Реже — меньше заминок на больших картах.", _choice([["Каждый месяц", 1], ["Раз в 3 месяца", 3], ["Раз в полгода", 6], ["Раз в год", 12]], m.autosave_months, func(v):
		m.autosave_months = v
		m._settings_save())))
	_section("Время")
	_add(_row("Скорость в начале игры", "С какой скоростью пойдёт время, когда вы впервые снимете паузу.", _choice([["1×", 1], ["2×", 2], ["3×", 3], ["5×", 5]], m.start_speed, func(v):
		m.start_speed = v
		m._settings_save())))
	_section("Автопауза: время встанет само, когда придёт уведомление")
	for k in m.NOTIF_CATS:
		var kk: String = k
		_add(_row(String(m.NOTIF_CATS[k]), "", _switch(bool(m.autopause.get(k, false)), func(on):
			m.autopause[kk] = on
			m._settings_save()), true))


func _tab_keys() -> void:
	_section("Карта")
	_add(_row("Двигать карту клавишами WASD", "Иначе только стрелками. С WASD клавиши A и D не открывают армию и дипломатию.", _switch(m.map.wasd if m.map else false, func(on):
		if m.map:
			m.map.wasd = on
		var cf := ConfigFile.new()
		cf.load("user://settings.cfg")
		cf.set_value("ui", "wasd", on)
		cf.save("user://settings.cfg"))))
	_section("Клавиши (нажмите, чтобы поменять)")
	for k in m.KEY_ACTIONS:
		var kb := Button.new()
		var kk: String = k
		kb.text = "Нажмите клавишу…" if _wait_key == k else OS.get_keycode_string(int(m.keys.get(k, m.KEY_DEFAULTS[k])))
		kb.custom_minimum_size = Vector2(190, 36)
		if _wait_key == k:
			UiTheme.primary(kb)
		kb.pressed.connect(func():
			_wait_key = kk
			show_tab("keys", false))
		_key_btns[k] = kb
		_add(_row(String(m.KEY_ACTIONS[k]), "", kb, true))
	var rb := Button.new()
	rb.text = "Вернуть как было"
	rb.custom_minimum_size = Vector2(200, 36)
	rb.pressed.connect(func():
		m.keys = m.KEY_DEFAULTS.duplicate()
		m._settings_save()
		show_tab("keys", false))
	_add(_row("Все клавиши", "Вернуть клавиши, как они стояли в начале.", rb))
	_section("Всегда работают")
	for it in [["Tab / Shift+Tab", "Следующая или прошлая армия"], ["Ctrl+A", "Выбрать все армии"], ["G", "Собрать выбранные армии в одну"], ["X", "Стой: войска останавливаются там, где идут"],
			["H", "Разделить армию пополам"], ["F10", "Настройки"], ["F11, Alt+Enter", "Полный экран"], ["Колёсико", "Приблизить или отдалить карту"],
			["Правая кнопка", "Двигать карту, приказ армии идти"], ["Двойной щелчок по армии", "Выбрать все отряды рядом"], ["Esc", "Назад, закрыть окно"]]:
		var kl := UiTheme.label(String(it[0]), 15, Color("#ffe08a"))
		kl.custom_minimum_size = Vector2(190, 0)
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_add(_row(String(it[1]), "", kl, true))


# ---------- Строки и переключатели ----------

func _add(c: Control) -> void:
	_body.add_child(c)


func _section(text: String) -> void:
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4 if _body.get_child_count() == 0 else 10)
	h.add_child(sp)
	h.add_child(UiTheme.label(text.to_upper(), 13, Color("#e2bf55")))
	h.add_child(_gold_line(0.5))
	_body.add_child(h)


func _row(title: String, desc: String, ctrl: Control, compact := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _row_st)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(UiTheme.label(title, 16 if not compact else 15, UiTheme.TEXT))
	if desc != "":
		var d := UiTheme.label(desc, 12, UiTheme.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(d)
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ctrl)
	_rows.append(p)
	return p


func _info(text: String) -> Control:
	var l := UiTheme.label(text, 13, Color("#cdbf96"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	return l


func _switch(on: bool, cb: Callable) -> UiSwitch:
	var s = UiSwitch.new(on)
	s.toggled.connect(cb)
	return s


## Выбор из нескольких: «таблетки», выбранная — золотая
func _choice(opts: Array, cur, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var btns: Array = []
	for o in opts:
		var b := Button.new()
		b.text = String(o[0])
		b.custom_minimum_size = Vector2(maxf(64.0, 12.0 + String(o[0]).length() * 9.0), 34)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var val = o[1]
		btns.append([b, val])
		h.add_child(b)
	var paint := func(sel):
		for pr in btns:
			_pill(pr[0], _same(pr[1], sel))
	paint.call(cur)
	for pr in btns:
		var val = pr[1]
		(pr[0] as Button).pressed.connect(func():
			paint.call(val)
			UiAnim.bump(pr[0], 1.08)
			cb.call(val))
	return h


static func _same(a, b) -> bool:
	if a is float or b is float:
		return absf(float(a) - float(b)) < 0.001
	return a == b


func _pill(b: Button, on: bool) -> void:
	var st := UiTheme.skin("v2_pill_on" if on else "v2_pill", [14, 14, 14, 14], [12, 4, 12, 4])
	var sth := st.duplicate()
	(sth as StyleBoxTexture).modulate_color = Color(1.18, 1.14, 1.05)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", sth)
	b.add_theme_stylebox_override("pressed", st)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color("#2a1806") if on else Color("#f3e6c2"))
	b.add_theme_color_override("font_hover_color", Color("#1a0e02") if on else Color("#ffe27a"))
	b.add_theme_color_override("font_pressed_color", Color("#1a0e02") if on else Color("#ffe27a"))


## Ползунок с числом справа; live = false — применять, когда отпустили (размер интерфейса)
func _slider(lo: float, hi: float, step: float, val: float, fmt: Callable, cb: Callable, on_release := false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = clampf(val, lo, hi)
	s.custom_minimum_size = Vector2(250, 26)
	s.focus_mode = Control.FOCUS_NONE
	s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	h.add_child(s)
	var l := UiTheme.label(fmt.call(s.value), 16, Color("#ffe08a"))
	l.custom_minimum_size = Vector2(62, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)
	s.value_changed.connect(func(v):
		l.text = fmt.call(v)
		if not on_release:
			cb.call(v))
	if on_release:
		s.drag_ended.connect(func(changed):
			if changed:
				cb.call(s.value))
	return h


func _tab_style(b: Button, on: bool) -> void:
	if on:
		var a := UiTheme.skin("v2_nav_active", [11, 11, 11, 11], [14, 4, 14, 4])
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, a)
		b.add_theme_color_override("font_color", Color("#1f1204"))
		b.add_theme_color_override("font_hover_color", Color("#1f1204"))
		b.add_theme_color_override("icon_normal_color", Color("#3a2408"))
		b.add_theme_color_override("icon_hover_color", Color("#3a2408"))
	else:
		var n := StyleBoxFlat.new()
		n.bg_color = Color(0, 0, 0, 0)
		n.content_margin_left = 14
		n.content_margin_right = 10
		var hv := n.duplicate()
		hv.bg_color = Color(1, 0.85, 0.4, 0.10)
		hv.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("pressed", hv)
		b.add_theme_color_override("font_color", Color("#f3e6c2"))
		b.add_theme_color_override("font_hover_color", Color("#ffe27a"))
		b.add_theme_color_override("icon_normal_color", Color("#e7c260"))
		b.add_theme_color_override("icon_hover_color", Color("#fff0b8"))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _glyph(name: String, sz: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiTheme.tex("v2_ic_" + name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(sz, sz)
	t.modulate = Color("#f2c66a")
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


## Тонкая золотая линия, гаснущая к краям
func _gold_line(alpha := 0.8) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.82, 0.3, 0.0), Color(1.0, 0.82, 0.3, alpha), Color(1.0, 0.82, 0.3, alpha), Color(1.0, 0.82, 0.3, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 2
	var t := TextureRect.new()
	t.texture = gt
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.custom_minimum_size = Vector2(0, 2)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _line_style(vertical: bool) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = Color(1.0, 0.82, 0.3, 0.35)
	s.vertical = vertical
	s.thickness = 1
	return s
