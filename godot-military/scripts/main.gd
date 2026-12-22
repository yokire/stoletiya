extends Node
## Столетия: главное меню, выбор страны, игра. Интерфейс собирается из кода.

const SAVE_PATH := "user://autosave2.json"

var world: Dictionary
var game: Game
var map: MapView
var camera: Camera2D

var ui: Control
var top_bar: PanelContainer
var lbl_nation: Label
var lbl_date: Label
var lbl_stats: Label
var top_flag: FlagRect
var speed_btns := {}
var pause_btn: Button
var nav_btns := {}
var side: PanelContainer
var side_title: Label
var side_back: Button
var side_body: VBoxContainer
var side_scroll: ScrollContainer
var menu: Control
var menu_box: VBoxContainer
var dialog: Control
var dialog_box: VBoxContainer
var toast_lbl: Label
var hint_lbl: Label

var mode := "menu"
var size_key := "medium"
var pick_nation := -1
var panel := ""
var panel_arg := -1
var nation_tab := {}
var news_tab := "all"
var recruit_size := 5
var retreat_pick := false
var army_tab := "field"
var _toast_t := 0.0
var _history: Array = []


func _ready() -> void:
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	_build_ui()
	_new_world(randi(), "medium")
	_show_menu()
	if OS.has_environment("STOLETIYA_TEST"):
		_self_test.call_deferred()


## Самопроверка для разработки
func _self_test() -> void:
	await get_tree().create_timer(0.5).timeout
	size_key = OS.get_environment("STOLETIYA_TEST")
	await _create_world()
	pick_nation = 0
	_begin_play()
	for i in 24 * 40:
		game._advance_hour()
	var cap: int = world["nations"][0]["capital"]
	var cs: Dictionary = world["subs"][world["provinces"][cap].city]
	camera.position = Vector2(cs.x, cs.y) * WorldGen.CELL
	map.zoom_at(3.2, get_viewport().get_visible_rect().size / 2)
	var r: Dictionary = game.sim.muster(0, cap)
	if r.ok:
		_select_armies([r.army.id])
	var what := OS.get_environment("STOLETIYA_PANEL")
	if what == "mil" or what == "report":
		_select_armies([])
		var nb := -1
		for p in world["provinces"]:
			if p.owner == 0:
				for q in p.nb:
					var o: int = world["provinces"][q].owner
					if o > 0:
						nb = o
		if nb >= 0:
			game.sim.w["truces"].clear()
			game.sim.declare_war(0, nb)
			var tgt: Dictionary = {}
			for p in world["provinces"]:
				if p.owner == nb:
					for q in p.nb:
						if world["provinces"][q].owner == 0:
							tgt = p
			tgt.fort = maxi(1, int(tgt.fort))
			var regs := {"spearmen": 8, "swordsmen": 6, "archers": 6, "knights": 4, "engineers": 3}
			var a := Military.new_army(game.sim, 0, regs, world["provinces"][cap].city)
			game.sim.assign_general(a, int(game.sim.generals_of(0)[0].id))
			game.sim.order_move(a, tgt.city)
			for i in 24 * 12:
				game._advance_hour()
				if int(a.get("siege", -1)) >= 0:
					break
			for i in 24 * 5:
				game._advance_hour()
			if int(a.get("siege", -1)) >= 0:
				game.sim.siege_build(int(a.siege), "ram")
				for i in 24 * 8:
					game._advance_hour()
			camera.position = map.army_pos(a)
			map.mil_mode = what == "mil"
			map._build_borders()
			if what == "report":
				game.sim.siege_assault(int(a.siege)) if int(a.get("siege", -1)) >= 0 else null
			else:
				_select_armies([a.id])
			game.paused = true
		return
	if what == "fog":
		_select_armies([])
		var far := -1
		var far_d := -1.0
		for n in world["nations"]:
			if n.id != 0 and n.alive:
				var d := Vector2(world["provinces"][n.capital].x - world["provinces"][cap].x, world["provinces"][n.capital].y - world["provinces"][cap].y).length()
				if d > far_d:
					far_d = d
					far = n.id
		game.sim.send_spy(0, far)
		map.fit_view()
		map._redraw()
		_open_panel("diplomacy")
		return
	if what == "province":
		_select_armies([])
		_on_province_clicked(cap, world["provinces"][cap].subs[1], false)
	elif what != "":
		_open_panel(what)


func _process(delta: float) -> void:
	if game and mode == "play" and not dialog.visible:
		game.tick(delta)
	if _toast_t > 0:
		_toast_t -= delta
		toast_lbl.modulate.a = clampf(_toast_t, 0, 1)
		if _toast_t <= 0:
			toast_lbl.visible = false


# ---------- Мир ----------

func _new_world(seed_value: int, key: String, save: Dictionary = {}) -> void:
	var gen := WorldGen.new()
	world = gen.generate(seed_value, key)
	game = Game.new(world, 1000 + (seed_value % 6) * 100)
	game.sim.init_state()
	if not save.is_empty():
		game.sim.apply_save(save)
		game.player = int(save.player)
		game.year = int(save.date[0])
		game.month = int(save.date[1])
		game.day = int(save.date[2])
		game.hour = int(save.date[3])
		game.sim.update_vis()
	game.hour_passed.connect(_on_hour)
	game.month_passed.connect(_on_month)
	game.sim.changed_owner.connect(func(pid): map.update_province(pid, true))
	game.sim.changed_sub.connect(func(sid): map.update_province(world["subs"][sid].region))
	game.sim.event.connect(_on_sim_event)
	game.sim.vis_changed.connect(func(list): map.update_fog(list))
	if map:
		map.queue_free()
	map = MapView.new()
	add_child(map)
	move_child(map, 0)
	map.setup(world, game, camera)
	map.province_clicked.connect(_on_province_clicked)
	map.army_clicked.connect(_on_army_clicked)
	map.army_dragged.connect(_on_army_dragged)
	map.garrison_clicked.connect(_on_garrison_clicked)
	map.garrison_dragged.connect(_on_garrison_dragged)
	map.armies_boxed.connect(_on_armies_boxed)


# ---------- Интерфейс: каркас ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UiTheme.make()
	layer.add_child(ui)

	top_bar = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.add_theme_stylebox_override("panel", UiTheme.box(Color(0.04, 0.035, 0.027, 0.94), UiTheme.GOLD_SOFT, 0, 0, 6))
	ui.add_child(top_bar)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	top_bar.add_child(tv)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	tv.add_child(hb)
	top_flag = FlagRect.new()
	top_flag.custom_minimum_size = Vector2(30, 20)
	top_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(top_flag)
	lbl_nation = UiTheme.label("", 15)
	hb.add_child(lbl_nation)
	lbl_date = UiTheme.label("", 14, UiTheme.MUTED)
	hb.add_child(lbl_date)
	lbl_stats = UiTheme.label("", 12)
	lbl_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_stats.clip_text = true
	hb.add_child(lbl_stats)
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 0)
	hb.add_child(sp)
	pause_btn = Button.new()
	pause_btn.text = "Пауза"
	pause_btn.pressed.connect(_toggle_pause)
	sp.add_child(pause_btn)
	for s in [1, 2, 3, 5]:
		var b := Button.new()
		b.text = "%d×" % s
		b.custom_minimum_size = Vector2(40, 0)
		b.pressed.connect(_set_speed.bind(s))
		sp.add_child(b)
		speed_btns[s] = b
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_END
	nav.add_theme_constant_override("separation", 4)
	tv.add_child(nav)
	for it in [["build", "Стройки"], ["economy", "Экономика"], ["army", "Армия"], ["warmap", "Военная карта"], ["news", "Новости"], ["diplomacy", "Дипломатия"], ["realm", "Страна"], ["menu", "Меню"]]:
		var b := Button.new()
		b.text = it[1]
		b.icon = Icons.tex(it[0], 44, 1.6)
		b.expand_icon = false
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 22)
		b.add_theme_font_size_override("font_size", 12)
		b.custom_minimum_size = Vector2(80, 50)
		_nav_style(b, false)
		if it[0] == "menu":
			b.pressed.connect(_show_game_menu)
		elif it[0] == "warmap":
			b.icon = Icons.tex("fort", 44, 1.6)
			b.pressed.connect(func():
				map.mil_mode = not map.mil_mode
				_nav_style(nav_btns["warmap"], map.mil_mode)
				toast("Военная карта: армии, пути, фронты, осады и крепости." if map.mil_mode else "Обычная карта.")
				map._borders_dirty = true
				map._redraw())
		else:
			b.pressed.connect(_open_panel.bind(it[0]))
		nav.add_child(b)
		nav_btns[it[0]] = b

	side = PanelContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -372
	side.offset_top = 122
	side.offset_right = -8
	side.offset_bottom = -8
	side.visible = false
	ui.add_child(side)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	side.add_child(sv)
	var head := HBoxContainer.new()
	sv.add_child(head)
	side_back = Button.new()
	side_back.text = "←"
	side_back.custom_minimum_size = Vector2(36, 32)
	side_back.pressed.connect(_side_back)
	head.add_child(side_back)
	side_title = UiTheme.label("", 18)
	side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_title.clip_text = true
	head.add_child(side_title)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(36, 32)
	close.pressed.connect(_close_side)
	head.add_child(close)
	side_scroll = ScrollContainer.new()
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(side_scroll)
	side_body = VBoxContainer.new()
	side_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_body.add_theme_constant_override("separation", 6)
	side_scroll.add_child(side_body)

	hint_lbl = UiTheme.label("", 15, Color("#ffd84a"))
	hint_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_lbl.offset_top = 128
	hint_lbl.offset_left = -330
	hint_lbl.offset_right = 330
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint_lbl.add_theme_constant_override("outline_size", 6)
	hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hint_lbl)
	toast_lbl = UiTheme.label("", 15)
	toast_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_lbl.offset_top = -80
	toast_lbl.offset_bottom = -40
	toast_lbl.offset_left = -360
	toast_lbl.offset_right = 360
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	toast_lbl.add_theme_constant_override("outline_size", 6)
	toast_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_lbl.visible = false
	ui.add_child(toast_lbl)

	menu = _overlay()
	menu_box = menu.get_meta("box")
	dialog = _overlay()
	dialog_box = dialog.get_meta("box")
	dialog.visible = false


func _overlay() -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(o)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.015, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(center)
	var mp := PanelContainer.new()
	mp.custom_minimum_size = Vector2(440, 0)
	center.add_child(mp)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	mp.add_child(box)
	o.set_meta("box", box)
	return o


func toast(text: String) -> void:
	toast_lbl.text = text
	toast_lbl.visible = true
	toast_lbl.modulate.a = 1
	_toast_t = 4.0


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _btn(text: String, cb: Callable, primary := false, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.disabled = disabled
	b.autowrap_mode = TextServer.AUTOWRAP_WORD
	b.pressed.connect(cb)
	if primary:
		UiTheme.primary(b)
	return b


func _danger(b: Button) -> Button:
	b.add_theme_color_override("font_color", Color("#ff8a7a"))
	b.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0), Color(1, 0.43, 0.35, 0.55), 1, 3, 6))
	return b


func _note(text: String, color := UiTheme.MUTED) -> Label:
	var l := UiTheme.label(text, 13, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	return l


func _card(title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := UiTheme.box(Color(1, 1, 1, 0.015), UiTheme.LINE, 1, 3, 8)
	sb.border_width_left = 2
	p.add_theme_stylebox_override("panel", sb)
	side_body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	if title != "":
		v.add_child(UiTheme.group(title))
	return v


func _grid2() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	return g


func _fit(b: Button) -> Button:
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Кнопка раздела: без рамки, выбранная подчёркнута золотой линией
func _nav_style(b: Button, active: bool) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.content_margin_top = 4
	n.content_margin_bottom = 4
	n.content_margin_left = 6
	n.content_margin_right = 6
	if active:
		n.border_color = UiTheme.GOLD
		n.border_width_bottom = 2
	var h := n.duplicate()
	h.border_color = UiTheme.GOLD if active else UiTheme.GOLD_SOFT
	h.border_width_bottom = 2 if active else 1
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", n)
	b.add_theme_color_override("font_color", Color("#ffd84a") if active else UiTheme.MUTED)
	b.add_theme_color_override("icon_normal_color", Color("#ffe27a") if active else Color.WHITE)


func _plain(b: Button) -> void:
	b.remove_theme_stylebox_override("normal")
	b.remove_theme_stylebox_override("hover")
	b.remove_theme_color_override("font_color")


# ---------- Главное меню ----------

func _show_menu() -> void:
	mode = "menu"
	top_bar.visible = false
	side.visible = false
	hint_lbl.text = ""
	dialog.visible = false
	menu.visible = true
	_clear(menu_box)
	var title := UiTheme.label("Столетия", 44, Color("#f5c518"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(title)
	var sub := _note("Геополитическая стратегия: державы, торговля, войны и союзы.")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(sub)
	var has_save := FileAccess.file_exists(SAVE_PATH)
	if has_save:
		menu_box.add_child(_btn("Продолжить игру", _load_game, true))
	menu_box.add_child(UiTheme.group("Новая игра: размер мира"))
	var grid := _grid2()
	menu_box.add_child(grid)
	for k in WorldGen.SIZE_ORDER:
		var S: Dictionary = WorldGen.SIZES[k]
		var b := Button.new()
		b.text = "%s\n%d держав · ~%d провинций" % [S.name, S.nations, S.provinces]
		b.custom_minimum_size = Vector2(200, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			size_key = k
			_show_menu())
		if k == size_key:
			UiTheme.primary(b)
		grid.add_child(b)
	menu_box.add_child(_btn("Создать новый мир", _create_world, not has_save))
	menu_box.add_child(_btn("Выйти", func(): get_tree().quit()))


func _create_world() -> void:
	menu.visible = true
	_clear(menu_box)
	var l := UiTheme.label("Создаём мир…", 20, Color("#ffd84a"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	_new_world(randi(), size_key)
	_start_pick()


# ---------- Сохранение ----------

func _save_game() -> void:
	if not game or game.player < 0 or mode != "play":
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(game.sim.to_save()))
		f.close()


func _load_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		toast("Сохранение не найдено.")
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		toast("Сохранение повреждено.")
		return
	_clear(menu_box)
	var l := UiTheme.label("Загружаем мир…", 20, Color("#ffd84a"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	_new_world(int(data.seed), String(data.size), data)
	pick_nation = game.player
	_enter_play()
	toast("Игра загружена.")


# ---------- Выбор страны ----------

func _start_pick() -> void:
	mode = "pick"
	menu.visible = false
	top_bar.visible = false
	hint_lbl.text = "Нажмите на страну на карте, за которую будете играть"
	pick_nation = -1
	_show_pick_panel()


func _show_pick_panel() -> void:
	side.visible = true
	side_back.visible = false
	side_title.text = "Выбор страны"
	_clear(side_body)
	if pick_nation < 0:
		side_body.add_child(_note("Нажмите на цветную страну на карте. Светлые земли — вольные племена."))
	else:
		_nation_head(pick_nation)
		_nation_tiles(pick_nation, true)
		side_body.add_child(_btn("Играть за эту страну", _begin_play, true))
	side_body.add_child(_btn("Случайная страна", func():
		pick_nation = randi() % world["nations"].size()
		map.select(world["nations"][pick_nation]["capital"])
		_show_pick_panel()))
	side_body.add_child(_btn("Другой мир", _create_world))


func _begin_play() -> void:
	game.player = pick_nation
	_enter_play()
	toast("Время на паузе. Нажмите 1×, чтобы оно пошло.")


func _enter_play() -> void:
	mode = "play"
	menu.visible = false
	hint_lbl.text = ""
	top_bar.visible = true
	map.select(-1)
	_close_side()
	top_flag.setup(world, game.player, Vector2(30, 20))
	# Включаем туман войны для выбранной страны
	game.sim.update_vis()
	map._build_texture()
	map._build_fog()
	map._build_borders()
	map._build_labels()
	map._redraw()
	var cap: int = world["nations"][game.player]["capital"]
	if cap >= 0:
		camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
	game.speed = 1
	game.paused = true
	_update_hud()
	_save_game()


# ---------- Боковая панель ----------

func _open_panel(kind: String, arg := -1, push := false) -> void:
	if mode != "play":
		return
	if push and side.visible and panel != "":
		_history.append([panel, panel_arg])
	elif not push:
		_history.clear()
	panel = kind
	panel_arg = arg
	_render_panel()


func _side_back() -> void:
	if _history.is_empty():
		_close_side()
		return
	var h: Array = _history.pop_back()
	panel = h[0]
	panel_arg = h[1]
	_render_panel()


func _render_panel(keep_scroll := false) -> void:
	var sc := side_scroll.scroll_vertical
	side.visible = true
	side_back.visible = _history.size() > 0
	_clear(side_body)
	for k in nav_btns:
		_nav_style(nav_btns[k], k == panel or (k == "warmap" and map.mil_mode))
	match panel:
		"province":
			_panel_province(panel_arg)
		"army_one":
			_panel_army_one(panel_arg)
		"army_group":
			_panel_army_group()
		"nation":
			_panel_nation(panel_arg)
		"realm":
			_panel_realm()
		"army":
			_panel_army()
		"diplomacy":
			_panel_diplomacy()
		"economy":
			_panel_economy()
		"news":
			_panel_news()
		"build":
			_panel_build()
	if keep_scroll:
		await get_tree().process_frame
		side_scroll.scroll_vertical = sc


func _close_side() -> void:
	side.visible = false
	panel = ""
	_history.clear()
	if map:
		map.select(-1)
	for k in nav_btns:
		_nav_style(nav_btns[k], k == "warmap" and map != null and map.mil_mode)


func _refresh_panel() -> void:
	if side.visible and mode == "play" and panel != "":
		_render_panel(true)


# ---------- Общие блоки ----------

func _fmt(v: float) -> String:
	var n := int(round(v))
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _men(units: int) -> String:
	return _fmt(units * 1000) + " воинов"


func _nation_head(id: int, right := "") -> void:
	var n: Dictionary = world["nations"][id]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(FlagRect.new().setup(world, id, Vector2(54, 36)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	var nm := UiTheme.label(n.name, 17)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	var gov: Dictionary = WorldGen.GOVS[n.gov]
	v.add_child(_note(gov.name + " · " + gov.note))
	h.add_child(v)
	if right != "":
		h.add_child(UiTheme.label(right, 16, _rel_color(game.sim.rel(game.player, id))))
	side_body.add_child(h)
	side_body.add_child(HSeparator.new())


func _rel_color(r: int) -> Color:
	if r >= 50:
		return Color("#7fd38a")
	if r >= 10:
		return Color("#e8d27a")
	if r > -30:
		return Color("#f0c050")
	return Color("#ff8a7a")


func _ruler_block(id: int) -> void:
	var n: Dictionary = world["nations"][id]
	if not n.has("ruler"):
		return
	var r: Dictionary = n.ruler
	var age: int = game.year - int(r.born)
	var c := _card("")
	c.add_child(UiTheme.label("%s %s" % [Sim.RULER_TITLE[n.gov], r.name], 15))
	c.add_child(_note("%d %s, правит с %d года" % [age, Sim.plural(age, "год", "года", "лет"), int(r.since)]))


func _nation_tiles(id: int, simple := false) -> void:
	var eco := game.economy(id)
	var n: Dictionary = world["nations"][id]
	if mode == "play" and not game.sim.knows_nation(id):
		var r0 := game.sim.rel(game.player, id)
		side_body.add_child(UiTheme.tiles([["Области", "?"], ["Войско", "?"], ["Казна", "?"], ["Порядок", "?"], ["За год", "?"], ["Отношения", "%+d" % r0, _rel_color(r0)]]))
		side_body.add_child(_note("Страна в тумане: её войско, казну и земли видно, если она рядом, если это ваш союзник или если там ваши шпионы."))
		return
	var list: Array = [
		["Области", eco.provinces],
		["Войско", "%d тыс." % game.sim.strength(id)],
		["Казна", _fmt(n.gold)],
		["Порядок", int(n.stability)],
		["За год", ("+" if eco.net >= 0 else "") + _fmt(eco.net), Color("#7fd38a") if eco.net >= 0 else Color("#ff8a7a")],
	]
	if not simple and id != game.player:
		var r := game.sim.rel(game.player, id)
		list.append(["Отношения", "%+d" % r, _rel_color(r)])
	else:
		list.append(["Народ", "%.1f млн" % (eco.pop * 100 / 1000000.0)])
	side_body.add_child(UiTheme.tiles(list))


# ---------- Провинция ----------

func _res_row(c: VBoxContainer, r: String, value: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.texture = Icons.tex(r, 36, 2.0)
	ic.custom_minimum_size = Vector2(18, 18)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var kind: String = Sim.RESOURCES[r]["kind"]
	ic.modulate = Color("#e8c34a") if kind == "luxury" else (Color("#7cc6e8") if kind == "food" else Color("#d8d2c4"))
	h.add_child(ic)
	var a := UiTheme.label(Sim.RESOURCES[r]["name"], 14)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(UiTheme.label(value, 13, UiTheme.MUTED))
	c.add_child(h)


func _panel_province(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	side_title.text = "Область " + p.name
	if not game.sim.region_visible(pid):
		var so := game.sim.shown_owner(pid)
		var hh := HBoxContainer.new()
		hh.add_theme_constant_override("separation", 10)
		if so != Sim.UNKNOWN:
			hh.add_child(FlagRect.new().setup(world, so, Vector2(36, 24)))
		hh.add_child(UiTheme.label("Неизвестно" if so == Sim.UNKNOWN else (world["nations"][so]["name"] if so >= 0 else "Вольные племена"), 15))
		side_body.add_child(hh)
		side_body.add_child(HSeparator.new())
		if game.sim.spied_city(pid):
			side_body.add_child(UiTheme.tiles([["Город", p.dev], ["Войско", "%d тыс." % p.army], ["Стены", p.fort]]))
			side_body.add_child(_note("Сведения от нашего шпиона: виден только город.", Color("#7fd38a")))
		else:
			side_body.add_child(_note("Эта земля в тумане войны. Видно то, что рядом с вашими землями и войсками, а также земли союзников. Города дальних стран откроет шпион." + ("" if so == Sim.UNKNOWN else " Здесь показано, что видели в последний раз.")))
		if p.owner >= 0 and p.owner != game.player and so != Sim.UNKNOWN:
			var ow: int = p.owner
			side_body.add_child(_btn("Дипломатия: " + world["nations"][ow]["name"], func(): _open_panel("nation", ow, true)))
		return
	var owner: int = p.owner
	var me := game.player
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(FlagRect.new().setup(world, owner, Vector2(36, 24)))
	h.add_child(UiTheme.label(world["nations"][owner]["name"] if owner >= 0 else "Вольные племена", 15))
	side_body.add_child(h)
	side_body.add_child(HSeparator.new())
	side_body.add_child(UiTheme.tiles([
		["Город", p.dev],
		["Войско", "%d тыс." % p.army],
		["Народ", "%d тыс." % int(p.pop * 100 / 1000.0)],
	]))
	var c := _card("Край")
	c.add_child(UiTheme.row("Местность", WorldGen.TERRAIN[p.terrain]["name"]))
	c.add_child(UiTheme.row("Стены", str(p.fort) if p.fort > 0 else "нет"))
	c.add_child(UiTheme.row("Фермы", str(p.get("farm", 0)) if p.get("farm", 0) > 0 else "нет"))
	c.add_child(UiTheme.row("Берег", "есть" if p.coastal else "нет"))
	var occ := 0
	for sid in p.subs:
		if world["subs"][sid].occ >= 0:
			occ += 1
	c.add_child(UiTheme.row("Провинций", ("%d, занято врагом %d" % [p.subs.size(), occ]) if occ > 0 else str(p.subs.size())))
	# Провинции области
	var pc := _card("Провинции области")
	var kinds := {"city": "главный город", "town": "посёлок", "village": "деревня"}
	for sid in p.subs:
		var sb: Dictionary = world["subs"][sid]
		var state: String = kinds[sb.kind]
		if sb.occ >= 0:
			state += ", занята: " + world["nations"][sb.occ]["base"]
		var rowb := Button.new()
		rowb.text = "%s — %s" % [sb.name, state]
		rowb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rowb.clip_text = true
		if sid == map.sel_sub:
			UiTheme.primary(rowb)
		var s2: int = sid
		rowb.pressed.connect(func():
			map.select_sub(s2)
			_refresh_panel())
		pc.add_child(rowb)
	# Ресурс области
	if p.get("res", "") != "":
		var R: Dictionary = Sim.RESOURCES[p.res]
		var resc := _card("Ресурс")
		_res_row(resc, p.res, "добывается" if p.get("mine", 0) > 0 else "не добывается")
		resc.add_child(_note(R.note))
		if owner == me and p.get("mine", 0) == 0 and not p.get("build"):
			var cbm := game.sim.can_build(me, p, "mine")
			resc.add_child(_btn("%s · %d мон. · %d мес." % [R.mine, int(game.sim.build_cost(p, "mine")), game.sim.build_months(p, "mine")], func():
				var r := game.sim.start_build(me, pid, "mine")
				toast("Стройка началась." if r.ok else r.why)
				_after_action(), true, not cbm.ok))
	if owner == me:
		var n: Dictionary = world["nations"][me]
		_siege_card(pid)
		var vas := game.sim.vassal_of_region(pid)
		if not vas.is_empty():
			var vc := _card("Вассал")
			vc.add_child(UiTheme.row(vas.name, "верность %d" % int(vas.loyalty)))
			vc.add_child(_note("Областью правит вассал: он оставляет себе треть дохода, но по договору даёт вам войско на войну."))
		var rc := _card("Нанять войско · людей для найма %d тыс." % int(n.manpower))
		var amt := HBoxContainer.new()
		amt.add_theme_constant_override("separation", 4)
		rc.add_child(amt)
		amt.add_child(UiTheme.label("Сколько:", 13, UiTheme.MUTED))
		for k in [1, 5, 10]:
			var b := Button.new()
			b.text = "%d тыс." % k
			if k == recruit_size:
				UiTheme.primary(b)
			var kk: int = k
			b.pressed.connect(func():
				recruit_size = kk
				_refresh_panel())
			amt.add_child(b)
		for kind in Military.RECRUIT_ORDER:
			var u: Dictionary = Military.UNITS[kind]
			var uc := game.sim.unit_cost(me, kind)
			var ok := game.sim.can_recruit(me, kind)
			var label := "%s · %d мон. · сила %.1f/%.1f" % [u.name, int(uc * recruit_size), u.atk, u.def]
			if not ok.ok:
				var reqs: Array = u.req.map(func(r): return Sim.RESOURCES[r]["name"].to_lower())
				label = "%s · нужно: %s" % [u.name, ", ".join(reqs)]
			var kind2: String = kind
			rc.add_child(_btn(label, func():
				var r := game.sim.recruit(me, pid, recruit_size, kind2)
				toast(("Нанято: %s, %s." % [u.name.to_lower(), _men(r.count)]) if r.ok else r.why)
				_after_action(), false, not ok.ok or n.gold < uc))
		rc.add_child(_note("Копейщики сильны против конницы, конница — против лучников, лучники — против пехоты. Инженеры строят осадные машины."))
		if p.army > 0:
			var mc := _card("Гарнизон: " + _men(p.army))
			mc.add_child(_note(Military.describe(p.regs), UiTheme.TEXT))
			mc.add_child(UiTheme.row("Запасы на осаду", "%d из %d дн." % [int(p.get("food", 0)), game.sim.food_max(p)]))
			var g2 := _grid2()
			mc.add_child(g2)
			g2.add_child(_fit(_btn("Вывести всех в поле", func(): _muster(pid, false), true)))
			g2.add_child(_fit(_btn("Вывести половину", func(): _muster(pid, true), false, p.army < 2)))
		var bc := _card("Стройки и укрепления")
		if p.get("build"):
			var b: Dictionary = p.build
			bc.add_child(_note("Строится: %s. Осталось %d мес." % [Sim.BUILDS[b.t]["name"], int(b.left)], UiTheme.TEXT))
		else:
			for kind in ["dev", "farm", "fort", "castle", "tower", "border", "smithy", "barracks"]:
				var have: int = p.get(kind, 0) if kind != "fort" else p.fort
				if kind in ["castle", "tower", "border", "smithy", "barracks"] and have > 0:
					continue
				var cb := game.sim.can_build(me, p, kind)
				var label := "%s · %d мон. · %d мес." % [Sim.BUILDS[kind]["name"], int(game.sim.build_cost(p, kind)), game.sim.build_months(p, kind)]
				if Sim.BUILDS[kind].has("upkeep"):
					label += " · %d в год" % int(Sim.BUILDS[kind]["upkeep"])
				var kind3: String = kind
				var bb := _btn(label, func():
					var r := game.sim.start_build(me, pid, kind3)
					toast("Стройка началась." if r.ok else r.why)
					_after_action(), false, not cb.ok)
				bb.tooltip_text = Sim.BUILDS[kind].get("note", "")
				bc.add_child(bb)
		var built: Array = []
		for kind in ["castle", "tower", "border", "smithy", "barracks"]:
			if p.get(kind, 0) > 0:
				built.append(Sim.BUILDS[kind]["name"] + " (" + Sim.BUILDS[kind]["note"] + ")")
		if built.size() > 0:
			bc.add_child(_note("Построено: " + "; ".join(built) + "."))
	elif owner >= 0:
		_siege_card(pid)
		side_body.add_child(_btn("Дипломатия: " + world["nations"][owner]["name"], func(): _open_panel("nation", owner, true)))
	else:
		_siege_card(pid)
		side_body.add_child(_note("Вольные земли можно занять без войны: выведите войско и пошлите его на их стойбище. Его защищают %s." % _men(p.army)))


## Осада: ход, запасы, машины и приказы
func _siege_card(pid: int) -> void:
	var s := game.sim.siege_of(pid)
	if s.is_empty():
		return
	var p: Dictionary = world["provinces"][pid]
	var me := game.player
	var ours: bool = int(s.owner) == me
	var c := _card("Осада: %d-й день" % int(s.days))
	var besiegers := 0
	for a in game.sim.siege_armies(s):
		besiegers += a.units
	c.add_child(UiTheme.row("Осаждает", world["nations"][int(s.owner)]["name"]))
	c.add_child(UiTheme.row("У стен", _men(besiegers)))
	c.add_child(UiTheme.row("Гарнизон", _men(p.army)))
	c.add_child(UiTheme.row("Стены", "%d%s" % [int(p.fort), ", замок" if p.get("castle", 0) > 0 else ""]))
	var bar := ProgressBar.new()
	bar.max_value = float(s.food_max)
	bar.value = float(s.food)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	c.add_child(UiTheme.row("Запасы крепости", "%d дн." % int(s.food)))
	c.add_child(bar)
	for e in Military.SIEGE_EQUIP:
		var E: Dictionary = Military.SIEGE_EQUIP[e]
		var prog := float(s.equip[e])
		var st := "готово" if prog >= float(E.days) else ("строится, %d%%" % int(prog / float(E.days) * 100) if String(s.build) == e else ("%d%%" % int(prog / float(E.days) * 100) if prog > 0 else "нет"))
		c.add_child(UiTheme.row(E.name, st))
	if ours:
		var g := _grid2()
		c.add_child(g)
		for e in Military.SIEGE_EQUIP:
			if float(s.equip[e]) >= float(Military.SIEGE_EQUIP[e]["days"]):
				continue
			var ee: String = e
			g.add_child(_fit(_btn("Строить: " + Military.SIEGE_EQUIP[e]["name"], func():
				game.sim.siege_build(pid, ee)
				_refresh_panel(), String(s.build) == e)))
		g.add_child(_fit(_danger(_btn("Штурм стен", func():
			game.sim.siege_assault(pid)
			_after_action()))))
		g.add_child(_fit(_btn("Предложить сдаться", func():
			var r := game.sim.siege_offer(pid)
			toast(r.why)
			_after_action())))
		g.add_child(_fit(_btn("Снять осаду", func():
			game.sim.end_siege(pid, "Осада снята.")
			_after_action())))
		c.add_child(_note("Блокада: гарнизон ест запасы, когда они кончатся — сдастся. Машины строят инженеры (без них вчетверо медленнее). Штурм с машинами легче."))
	else:
		c.add_child(_note("Пока есть запасы, город держится. Снять осаду можно, разбив войско у стен."))


func _after_action() -> void:
	map._borders_dirty = true
	_update_hud()
	_refresh_panel()
	map._redraw()
	_save_game()


func _muster(pid: int, half: bool) -> void:
	var r := game.sim.muster(game.player, pid, half)
	if not r.ok:
		toast(r.why)
		return
	_select_armies([r.army.id])
	_update_hud()


# ---------- Войска ----------

func _select_armies(ids: Array) -> void:
	map.sel_armies = ids
	map.preview = []
	if ids.is_empty():
		hint_lbl.text = ""
	else:
		hint_lbl.text = "Нажмите, куда идти (или правой кнопкой). Войско можно и перетащить. Shift — добавить к выбору."
		if ids.size() == 1:
			_open_panel("army_one", ids[0])
		else:
			_open_panel("army_group")
	map._redraw()


func _on_armies_boxed(ids: Array, add: bool) -> void:
	var cur: Array = map.sel_armies.duplicate() if add else []
	for i in ids:
		if cur.has(i):
			if add and ids.size() == 1:
				cur.erase(i)
		else:
			cur.append(i)
	_select_armies(cur)


func _panel_army_group() -> void:
	var ids: Array = map.sel_armies.filter(func(i): return not game.sim.army_by_id(i).is_empty())
	side_title.text = "Выбрано армий: %d" % ids.size()
	var total := 0
	for i in ids:
		total += game.sim.army_by_id(i).units
	side_body.add_child(UiTheme.tiles([["Армий", ids.size()], ["Воинов", "%d тыс." % total]], 2))
	side_body.add_child(_note("Нажмите на карту, и все выбранные войска пойдут туда. Или соберите их в одну армию: остальные придут к самой большой."))
	var g := _grid2()
	side_body.add_child(g)
	g.add_child(_fit(_btn("Объединить в одну армию", func():
		var r := game.sim.gather(ids)
		if r.ok:
			toast("Армии объединяются." if r.moving > 0 else "Армии объединены: %s." % _men(r.leader.units))
			_select_armies([r.leader.id])
		else:
			toast(r.why), true, ids.size() < 2)))
	g.add_child(_fit(_btn("Снять выбор", func():
		_select_armies([])
		_close_side())))
	var c := _card("Выбранные")
	for i in ids:
		var a: Dictionary = game.sim.army_by_id(i)
		c.add_child(UiTheme.row(_men(a.units), "у " + world["subs"][a.at].name))


func _on_army_clicked(aid: int) -> void:
	var a: Dictionary = game.sim.army_by_id(aid)
	if a.is_empty():
		return
	if a.owner == game.player:
		if map.sel_armies == [aid]:
			_select_armies([])
		else:
			_select_armies([aid])
	else:
		_open_panel("army_one", aid)


func _on_army_dragged(aid: int, sub: int) -> void:
	var a: Dictionary = game.sim.army_by_id(aid)
	if a.is_empty() or sub < 0:
		return
	var r := game.sim.order_move(a, sub)
	toast(("Войско идёт: %s." % _hours(r.hours)) if r.ok else r.why)
	_select_armies([])


func _on_garrison_clicked(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	if p.owner == game.player and p.army > 0:
		_muster(pid, false)
	else:
		_on_province_clicked(pid, p.city, false)


func _on_garrison_dragged(pid: int, sub: int) -> void:
	var r := game.sim.muster(game.player, pid)
	if not r.ok:
		toast(r.why)
		return
	_on_army_dragged(r.army.id, sub)


func _hours(h: float) -> String:
	var hh := int(round(h))
	if hh < 24:
		return "%d ч." % hh
	return "%d дн. %d ч." % [hh / 24, hh % 24]


func _bar_row(c: VBoxContainer, name: String, v: float, col: Color) -> void:
	var h := HBoxContainer.new()
	var l := UiTheme.label(name, 13, UiTheme.MUTED)
	l.custom_minimum_size = Vector2(110, 0)
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.value = v
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	bar.add_theme_stylebox_override("fill", fill)
	h.add_child(bar)
	h.add_child(UiTheme.label(" %d" % int(v), 13))
	c.add_child(h)


func _army_upkeep(a: Dictionary) -> float:
	var u := 0.0
	for k in a.regs:
		u += float(a.regs[k]) * float(Military.UNITS[k]["upkeep"])
	return u


func _panel_army_one(aid: int) -> void:
	var a: Dictionary = game.sim.army_by_id(aid)
	if a.is_empty():
		_close_side()
		return
	var own: bool = a.owner == game.player
	var sim := game.sim
	side_title.text = ("Ваше войско" if own else "Чужое войско")
	_nation_head(a.owner)
	var sb: Dictionary = world["subs"][a.at]
	var gen := sim.general_by_id(int(a.gen))
	side_body.add_child(UiTheme.tiles([
		["Воинов", "%d тыс." % a.units], ["Стоит у", sb.name],
		["В пути", _hours(sim.path_hours(a.path, a.at, a.regs)) if not a.path.is_empty() else "нет"],
		["Опыт", int(a.exp)], ["Полководец", ("ур. %d" % int(gen.level)) if not gen.is_empty() else "нет"],
		["Содержание", ("%d/год" % int(_army_upkeep(a))) if int(a.merc) < 0 and int(a.levy) < 0 else "договор"],
	]))
	var st := _card("Состояние")
	_bar_row(st, "Мораль", a.morale, Color("#e8c34a") if a.morale >= 40 else Color("#e05a4a"))
	_bar_row(st, "Снабжение", a.supply, Color("#7fd38a") if a.supply >= 50 else (Color("#e8c34a") if a.supply >= 25 else Color("#e05a4a")))
	var p0: Dictionary = world["provinces"][sb.region]
	var home: bool = p0.owner == a.owner or sim.allied(a.owner, p0.owner)
	st.add_child(_note("На своей земле войско пополняет запасы%s. На чужой — тратит их и кормится грабежом, разоряя край. Без снабжения люди гибнут и падает мораль." % (" (у замка быстрее)" if p0.get("castle", 0) > 0 else "") if home else "Чужая земля: запасы тают, войско грабит окрестности. Зимой снабжение тает быстрее."))
	var comp := _card("Состав армии")
	for k in Military.RECRUIT_ORDER + ["mercs"]:
		if not a.regs.has(k):
			continue
		var u: Dictionary = Military.UNITS[k]
		var h := HBoxContainer.new()
		var l := UiTheme.label("%s — %d тыс." % [u.name, int(a.regs[k])], 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if own and a.regs.size() > 1:
			var kk: String = k
			var sbtn := Button.new()
			sbtn.text = "Отделить"
			sbtn.pressed.connect(func():
				var b := sim.split(a, kk)
				if not b.is_empty():
					toast("Отделён отряд: %s." % Military.UNITS[kk]["name"].to_lower())
				_after_action())
			h.add_child(sbtn)
		comp.add_child(h)
	if int(a.merc) >= 0:
		var m := sim.merc_of(a)
		if not m.is_empty():
			var mc := _card("Наёмники «%s»" % m.name)
			mc.add_child(UiTheme.row("Договор", "ещё %d мес." % (int(m.until) - int(world["turn"]))))
			mc.add_child(UiTheme.row("Плата", "%.1f в месяц" % float(m.monthly)))
			mc.add_child(UiTheme.row("Верность", str(int(m.loyalty))))
			if own:
				mc.add_child(_btn("Продлить на год · %d мон." % int(float(m.hire) * 0.4), func():
					var r := sim.renew_mercs(int(m.id))
					toast("Договор продлён." if r.ok else r.why)
					_after_action()))
	if int(a.levy) >= 0:
		var v := sim.vassal_by_id(int(a.levy))
		if not v.is_empty():
			var vc := _card("Войско вассала")
			vc.add_child(UiTheme.row(v.name, "служит ещё %d мес." % (int(v.until) - int(world["turn"]))))
			if own:
				vc.add_child(_btn("Отпустить домой", func():
					sim.release_levy(int(v.id))
					_select_armies([])
					_after_action()))
	if int(a.siege) >= 0:
		_siege_card(int(a.siege))
	if not own:
		return
	# Полководец
	var gc := _card("Полководец")
	if not gen.is_empty():
		_gen_info(gc, gen)
		gc.add_child(_btn("Снять с армии", func():
			gen.army = -1
			a.gen = -1
			_after_action()))
	else:
		gc.add_child(_note("Без полководца армия бьётся слабее и медленнее набирает опыт."))
	var free: Array = sim.generals_of(game.player).filter(func(g): return int(g.army) < 0)
	for g in free:
		var gid: int = g.id
		gc.add_child(_btn("Назначить: %s %s (ур. %d)" % [Military.rank_of(g), g.name, int(g.level)], func():
			sim.assign_general(a, gid)
			_after_action()))
	# Тактика
	var tc := _card("Тактика: " + Military.STANCES[a.stance]["name"])
	tc.add_child(_note(Military.STANCES[a.stance]["note"]))
	var tg := _grid2()
	tc.add_child(tg)
	for stn in Military.STANCES:
		var s2: String = stn
		var tb := _fit(_btn(Military.STANCES[stn]["name"], func():
			sim.set_stance(a, s2)
			_after_action(), stn == a.stance))
		tb.tooltip_text = Military.STANCES[stn]["note"]
		tg.add_child(tb)
	# Приказы
	var oc := _card("Приказы")
	var g := _grid2()
	oc.add_child(g)
	g.add_child(_fit(_btn("Разделить 50 / 50", func():
		sim.split(a)
		_after_action(), false, a.units < 2)))
	g.add_child(_fit(_btn("Стоять", func():
		a.path = []
		_after_action())))
	g.add_child(_fit(_btn("В резерв" if not a.reserve else "Из резерва", func():
		a.reserve = not a.reserve
		toast("Армия в резерве: не сливается с другими и не идёт сама." if a.reserve else "Армия снова в строю.")
		_after_action())))
	g.add_child(_fit(_btn("Отступить на…", func():
		retreat_pick = true
		hint_lbl.text = "Нажмите на свою землю, куда отступить. Войско будет уходить от боёв."
		map.sel_armies = [aid]
		map._redraw())))
	if p0.owner == game.player and sb.kind == "city" and a.path.is_empty() and int(a.merc) < 0 and int(a.levy) < 0:
		g.add_child(_fit(_btn("Оставить в городе", func():
			sim.disband_into_city(a)
			_select_armies([])
			_close_side()
			map._redraw())))
	oc.add_child(_note("Нажмите на карту — войско пойдёт туда. Ctrl + щелчок добавляет точку маршрута. Фигурку можно перетащить."))
	# Передать отряды соседней армии
	var near: Array = sim.armies_of(game.player).filter(func(b): return b.id != a.id and b.at == a.at)
	if near.size() > 0:
		var xc := _card("Передать отряды армии рядом")
		for b in near:
			xc.add_child(UiTheme.label("Армия: %s" % _men(b.units), 13, UiTheme.MUTED))
			var fl := HFlowContainer.new()
			fl.add_theme_constant_override("h_separation", 4)
			fl.add_theme_constant_override("v_separation", 4)
			xc.add_child(fl)
			for k in a.regs:
				var kk: String = k
				var bb: Dictionary = b
				var tb2 := Button.new()
				tb2.text = "%s +1" % Military.UNITS[k]["short"]
				tb2.pressed.connect(func():
					var r := sim.transfer(a, bb, kk, 1)
					if not r.ok:
						toast(r.why)
					_after_action())
				fl.add_child(tb2)
			var bb2: Dictionary = b
			xc.add_child(_btn("Объединить с этой армией", func():
				sim.gather([a.id, bb2.id])
				_select_armies([])
				_after_action()))


func _gen_info(c: VBoxContainer, g: Dictionary) -> void:
	c.add_child(UiTheme.label("%s %s%s" % [Military.rank_of(g), g.name, " · знаменит" if g.get("famous", false) else ""], 14))
	c.add_child(_note("Родом из %s. %s. Уровень %d, опыт %d, побед %d, поражений %d, верность %d." % [g.origin, Military.TRAITS[g.trait]["name"], int(g.level), int(g.exp), int(g.wins), int(g.losses), int(g.loyalty)]))
	var parts: Array = []
	for k in Military.SKILLS:
		if int(g.skills[k]) > 0:
			parts.append("%s %d" % [Military.SKILLS[k].to_lower(), int(g.skills[k])])
	c.add_child(_note("Навыки: " + (", ".join(parts) if parts.size() > 0 else "пока нет"), UiTheme.TEXT))


func _panel_army() -> void:
	side_title.text = "Армия"
	var me := game.player
	var sim := game.sim
	var field: Array = sim.armies_of(me)
	var towns: Array = sim.provinces_of(me).filter(func(p): return p.army > 0)
	var in_field := 0
	for a in field:
		in_field += a.units
	var in_towns := 0
	for p in towns:
		in_towns += p.army
	var eco := game.economy(me)
	side_body.add_child(UiTheme.tiles([["В поле · %d арм." % field.size(), "%d тыс." % in_field], ["В городах", "%d тыс." % in_towns], ["Для найма", "%d тыс." % int(world["nations"][me].manpower)],
		["Войско в год", "−" + _fmt(eco.upkeep)], ["Укрепления", "−" + _fmt(eco.forts)], ["Наёмники", "−" + _fmt(eco.mercs)]]))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	side_body.add_child(tabs)
	for t in [["field", "Войска"], ["gens", "Полководцы"], ["mercs", "Наёмники"], ["vassals", "Вассалы"], ["reports", "Отчёты"]]:
		var b := Button.new()
		b.text = t[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if t[0] == army_tab:
			UiTheme.primary(b)
		var key: String = t[0]
		b.pressed.connect(func():
			army_tab = key
			_refresh_panel())
		tabs.add_child(b)
	match army_tab:
		"field":
			var ids: Array = field.map(func(a): return a.id)
			var g := _grid2()
			side_body.add_child(g)
			g.add_child(_fit(_btn("Выбрать все армии", func(): _select_armies(ids), false, ids.is_empty())))
			g.add_child(_fit(_btn("Объединить все в одну", func():
				var r := sim.gather(ids)
				if r.ok:
					toast("Армии собираются в одну.")
				_after_action(), true, ids.size() < 2)))
			var c := _card("В поле")
			if field.is_empty():
				c.add_child(_note("Войск в поле нет. Выведите их из города ниже."))
			for a in field:
				var tag := ""
				if int(a.merc) >= 0:
					tag = " · наёмники"
				elif int(a.levy) >= 0:
					tag = " · вассал"
				if a.reserve:
					tag += " · резерв"
				if int(a.siege) >= 0:
					tag += " · осада"
				var where: String = ("идёт, ещё " + _hours(sim.path_hours(a.path, a.at, a.regs))) if not a.path.is_empty() else ("у " + world["subs"][a.at].name)
				c.add_child(UiTheme.row(_men(a.units) + tag, where))
				c.add_child(_note("Мораль %d · снабжение %d · %s" % [int(a.morale), int(a.supply), Military.STANCES[a.stance]["name"].to_lower()]))
				var aid: int = a.id
				c.add_child(_btn("Выбрать и показать", func():
					camera.position = map.army_pos(sim.army_by_id(aid))
					_select_armies([aid])))
			var c2 := _card("В городах")
			if towns.is_empty():
				c2.add_child(_note("В городах войск нет. Наймите их в панели области."))
			for p in towns:
				c2.add_child(UiTheme.row(p.name, _men(p.army)))
				var pid: int = p.id
				var gg2 := _grid2()
				c2.add_child(gg2)
				gg2.add_child(_fit(_btn("Вывести всех", func(): _muster(pid, false), true)))
				gg2.add_child(_fit(_btn("Половину", func(): _muster(pid, true), false, p.army < 2)))
			var sieges: Array = []
			for k in world["sieges"]:
				var s: Dictionary = world["sieges"][k]
				if int(s.owner) == me or world["provinces"][int(s.pid)].owner == me:
					sieges.append(s)
			if sieges.size() > 0:
				var sc := _card("Осады")
				for s in sieges:
					var pid2: int = s.pid
					sc.add_child(_btn("%s · %d-й день · запасов %d дн." % [world["provinces"][pid2].name, int(s.days), int(s.food)], func(): _goto_province(pid2)))
		"gens":
			var gens: Array = sim.generals_of(me)
			side_body.add_child(_btn("Нанять полководца · %d мон." % int(sim.gen_cost(me)), func():
				var r := sim.hire_general(me)
				toast(("Нанят: %s." % r.gen.name) if r.ok else r.why)
				_after_action(), true, gens.size() >= Military.GEN_MAX))
			for g in gens:
				var c3 := _card("")
				_gen_info(c3, g)
				var a0: Dictionary = sim.army_by_id(int(g.army))
				c3.add_child(_note(("Ведёт армию: " + _men(a0.units)) if not a0.is_empty() else "Свободен: назначьте его в панели армии.", UiTheme.TEXT))
			side_body.add_child(_note("Полководцы набирают опыт в битвах и осадах, получают новые чины и навыки. Одни лучше в наступлении, другие в обороне, осадах, конных битвах или снабжении."))
		"mercs":
			side_body.add_child(_note("Профессиональные роты служат за золото по договору. После договора уходят и могут наняться к другим."))
			for m in world["mercs"]:
				var c4 := _card("«%s»%s" % [m.name, "" if int(m.employer) < 0 else (" · служит: " + world["nations"][int(m.employer)]["base"])])
				c4.add_child(_note("%s. Опыт %d, слава %s." % [Military.describe(m.regs), int(m.exp), "★".repeat(int(m.rep))], UiTheme.TEXT))
				c4.add_child(UiTheme.row("Наём", "%d мон." % int(m.hire)))
				c4.add_child(UiTheme.row("Плата", "%.1f мон. в месяц" % float(m.monthly)))
				c4.add_child(UiTheme.row("Договор", "%d мес." % int(m.months)))
				if int(m.employer) < 0:
					var mid: int = m.id
					c4.add_child(_btn("Нанять", func():
						var r := sim.hire_mercs(me, mid)
						if r.ok:
							toast("Наёмники прибыли в столицу.")
							_select_armies([r.army.id])
						else:
							toast(r.why)
						_after_action(), true, world["nations"][me].gold < float(m.hire)))
		"vassals":
			var vs: Array = sim.vassals_of(me)
			side_body.add_child(_note("Вассалы правят частью ваших земель и по договору дают войско на войну. Король не управляет их людьми без их согласия: при низкой верности вассал может отказать."))
			if vs.is_empty():
				side_body.add_child(_note("Вассалов нет."))
			for v in vs:
				var c5 := _card(v.name)
				c5.add_child(UiTheme.row("Верность", str(int(v.loyalty))))
				c5.add_child(UiTheme.row("Земли", ", ".join(v.regions.map(func(x): return world["provinces"][x].name))))
				c5.add_child(UiTheme.row("Даёт по договору", "%d тыс. на %d мес." % [int(v.levy), int(v.service)]))
				var vid: int = v.id
				if int(v.army) >= 0:
					c5.add_child(_note("Его войско у вас на службе ещё %d мес." % (int(v.until) - int(world["turn"])), Color("#7fd38a")))
					c5.add_child(_btn("Отпустить войско", func():
						sim.release_levy(vid)
						_after_action()))
				else:
					var wait: int = int(v.ready) - int(world["turn"])
					c5.add_child(_btn("Созвать войска" + (" (через %d мес.)" % wait if wait > 0 else ""), func():
						var r := sim.call_vassal(me, vid)
						toast(r.why)
						if r.ok:
							_select_armies([r.army.id])
						_after_action(), true, wait > 0))
				c5.add_child(_btn("Подарок вассалу · 40 мон. · верность +12", func():
					var r := sim.vassal_gift(me, vid)
					toast("Вассал доволен." if r.ok else r.why)
					_after_action()))
		"reports":
			var reps: Array = world["reports"].filter(func(r): return int(r.sides[0].owner) == me or int(r.sides[1].owner) == me)
			if reps.is_empty():
				side_body.add_child(_note("Сражений пока не было."))
			reps.reverse()
			for r in reps.slice(0, 25):
				var won: bool = int(r.winner) == me
				var rr: Dictionary = r
				side_body.add_child(_btn("%s · %s · %s" % [r.date.split(",")[0], ("Битва у " if r.type == "field" else "Штурм ") + r.place, "победа" if won else "поражение"], func(): _show_report(rr)))


## Подробный военный отчёт
func _show_report(r: Dictionary) -> void:
	var me := game.player
	var won: bool = int(r.winner) == me
	_open_dialog(("Победа" if won else "Поражение") + (": битва у " if r.type == "field" else ": штурм ") + r.place)
	dialog_box.add_child(_note("%s · %s · погода: %s · местность: %s" % [r.date, r.region, r.weather, r.terrain]))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	dialog_box.add_child(grid)
	grid.add_child(UiTheme.label("", 12))
	for sd in r.sides:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.add_child(FlagRect.new().setup(world, int(sd.owner), Vector2(24, 16)))
		h.add_child(UiTheme.label(world["nations"][int(sd.owner)]["base"] if int(sd.owner) >= 0 else "Племена", 13))
		grid.add_child(h)
	for row in [["Роль", "role"], ["Тактика", "stance"], ["Полководец", "gen"], ["Было", "start"], ["Погибло", "lost"], ["Мораль после", "morale"], ["Сила в бою", "power"]]:
		grid.add_child(UiTheme.label(row[0], 12, UiTheme.MUTED))
		for sd in r.sides:
			var v = sd.get(row[1], "")
			var txt := str(v)
			if row[1] in ["start", "lost"]:
				txt = "%d тыс." % int(v)
			if row[1] == "gen" and txt == "":
				txt = "нет"
			grid.add_child(UiTheme.label(txt, 13))
	if r.has("walls"):
		dialog_box.add_child(_note("Стены и замок давали защитникам +%s." % r.walls))
	for nt in r.notes:
		dialog_box.add_child(_note(nt, UiTheme.TEXT))
	dialog_box.add_child(_btn("Понятно", func(): dialog.visible = false, true))


# ---------- Страна, экономика, стройки ----------

func _panel_realm() -> void:
	var me := game.player
	var n: Dictionary = world["nations"][me]
	side_title.text = "Ваша страна"
	_nation_head(me)
	_ruler_block(me)
	_nation_tiles(me)
	var c := _card("Порядок: %d из 100" % int(n.stability))
	var bar := ProgressBar.new()
	bar.value = n.stability
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	c.add_child(bar)
	c.add_child(_note("Войны и слишком большая держава снижают порядок, мирные годы повышают. От порядка зависит доход."))
	var sc := _card("Шпионы")
	sc.add_child(UiTheme.row("Свободны", str(int(n.get("agents", 0)))))
	sc.add_child(UiTheme.row("На заданиях", str(game.sim.agents_busy(me))))
	for t in game.sim.spied_targets(me):
		sc.add_child(UiTheme.row("Шпион в стране", world["nations"][t]["base"]))
	sc.add_child(_btn("Нанять шпиона · %d мон." % int(Sim.AGENT_COST), func():
		var r := game.sim.hire_agent(me)
		toast("Шпион нанят." if r.ok else r.why)
		_after_action(), false, n.gold < Sim.AGENT_COST))
	sc.add_child(_note("Отправить шпиона можно в «Дипломатии», во вкладке «Шпионы» нужной страны."))
	_mood_card(me)


func _mood_card(id: int) -> void:
	var n: Dictionary = world["nations"][id]
	var mt := game.sim.mood_target(id)
	var c := _card("Довольство народа: %+d → %+d" % [int(n.mood), int(mt.target)])
	for pt in mt.parts:
		c.add_child(UiTheme.row(pt[0], "%+d" % int(pt[1])))
	c.add_child(_note("Выше +50 доход больше, ниже −50 доход падает и порядок слабеет."))
	var wv := int(n.weary)
	var c2 := _card("Усталость от войны: %d%%" % wv)
	var bar := ProgressBar.new()
	bar.value = wv
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	c2.add_child(bar)
	c2.add_child(_note("Растёт каждый месяц войны, после проигранных битв и когда враг на вашей земле. Доход до −40%, новобранцев до −50%. От 85% воины бегут. В мире проходит."))


func _panel_economy() -> void:
	var me := game.player
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	side_title.text = "Экономика"
	side_body.add_child(UiTheme.tiles([["Казна", _fmt(n.gold)], ["Доход", "+" + _fmt(eco.income)], ["Войско", "−" + _fmt(eco.upkeep)]]))
	var c := _card("Хозяйство")
	c.add_child(UiTheme.row("Итого за год", ("+" if eco.net >= 0 else "") + _fmt(eco.net)))
	c.add_child(UiTheme.row("Торговля", "+" + _fmt(eco.trade)))
	c.add_child(UiTheme.row("Размер городов", str(eco.dev)))
	c.add_child(UiTheme.row("Народ", "%.1f млн" % (eco.pop * 100 / 1000000.0)))
	c.add_child(UiTheme.row("Новобранцы", "%d из %d тыс." % [int(n.manpower), int(eco.mp_cap)]))
	var partners: Array = game.sim.partners_of(me).map(func(m): return m.base)
	c.add_child(UiTheme.row("Договоры", ", ".join(partners) if partners.size() > 0 else "нет"))
	c.add_child(UiTheme.row("Добыча", "+" + _fmt(eco.mines)))
	var rc := _card("Ресурсы")
	var mines := game.sim.mines_of(me)
	var any := false
	for r in Sim.RESOURCES:
		if mines.has(r):
			_res_row(rc, r, "свой" + (" ×%d" % mines[r] if mines[r] > 1 else ""))
			any = true
		elif game.sim.has_res(me, r):
			_res_row(rc, r, "по договору")
			any = true
	if not any:
		rc.add_child(_note("Ресурсов пока нет. Постройте добычу в области с ресурсом или заключите торговый договор."))
	var miss: Array = []
	for r in ["iron", "horses", "wood", "stone"]:
		if not game.sim.has_res(me, r):
			miss.append(Sim.RESOURCES[r]["name"].to_lower() + " (" + Sim.RESOURCES[r]["note"] + ")")
	if miss.size() > 0:
		rc.add_child(_note("Не хватает: " + "; ".join(miss) + ".", Color("#f0a090")))
	_mood_card(me)


func _panel_build() -> void:
	var me := game.player
	side_title.text = "Стройки"
	var own: Array = game.sim.provinces_of(me)
	var busy: Array = own.filter(func(p): return p.get("build"))
	side_body.add_child(_note("Нажмите на область, чтобы строить: расширить город, стены или фермы."))
	if busy.size() > 0:
		var c := _card("Сейчас строится")
		for p in busy:
			var pid: int = p.id
			c.add_child(_btn("%s · %s · ещё %d мес." % [p.name, Sim.BUILDS[p.build.t]["name"], int(p.build.left)], func(): _goto_province(pid)))
	var c2 := _card("Можно строить")
	own.sort_custom(func(a, b): return a.dev > b.dev)
	for p in own:
		if p.get("build"):
			continue
		var pid: int = p.id
		c2.add_child(_btn("%s · город %d · стены %d · фермы %d" % [p.name, p.dev, p.fort, p.get("farm", 0)], func(): _goto_province(pid)))


func _goto_province(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	camera.position = Vector2(p.x, p.y) * WorldGen.CELL
	map.select(pid)
	_open_panel("province", pid, true)


# ---------- Новости ----------

func _panel_news() -> void:
	side_title.text = "Новости мира"
	var tabs := [["all", "Все"], ["mine", "Моя страна"], ["war", "Войны"], ["ruler", "Правители"], ["culture", "Культура"], ["disaster", "Беды"], ["economy", "Богатство"]]
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 4)
	fl.add_theme_constant_override("v_separation", 4)
	side_body.add_child(fl)
	for t in tabs:
		var b := Button.new()
		b.text = t[1]
		if t[0] == news_tab:
			UiTheme.primary(b)
		var key: String = t[0]
		b.pressed.connect(func():
			news_tab = key
			_refresh_panel())
		fl.add_child(b)
	var group := {"war": "war", "expand": "war", "bad": "disaster", "disaster": "disaster", "ruler": "ruler", "culture": "culture", "economy": "economy", "peace": "dip", "dip": "dip"}
	var colors := {"war": Color("#ff8a7a"), "disaster": Color("#ff9a55"), "ruler": Color("#c3a2ff"), "culture": Color("#6fd0ea"), "economy": Color("#ffd84a"), "dip": Color("#9fd3a0")}
	var list: Array = world["log"].duplicate()
	list.reverse()
	var shown := 0
	for l in list:
		var g: String = group.get(l.kind, "dip")
		if news_tab == "mine" and not l.about.has(game.player):
			continue
		if news_tab != "all" and news_tab != "mine" and g != news_tab:
			continue
		var row := HBoxContainer.new()
		var mark := ColorRect.new()
		mark.color = colors.get(g, UiTheme.MUTED)
		mark.custom_minimum_size = Vector2(3, 0)
		row.add_child(mark)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		v.add_child(UiTheme.label("%s %d" % [Game.MONTHS[int(l.month)], int(l.year)], 11, UiTheme.MUTED))
		v.add_child(_note(l.text, UiTheme.TEXT))
		row.add_child(v)
		side_body.add_child(row)
		shown += 1
		if shown >= 120:
			break
	if shown == 0:
		side_body.add_child(_note("Пока ничего не произошло."))


# ---------- Дипломатия ----------

func _panel_diplomacy() -> void:
	var me := game.player
	side_title.text = "Дипломатия"
	side_body.add_child(UiTheme.tiles([["Войны", game.sim.enemies_of(me).size()], ["Союзники", game.sim.allies_of(me).size()], ["Договоры", game.sim.partners_of(me).size()]]))
	side_body.add_child(_note("Нажмите на страну в списке или прямо на карте."))
	var groups := [["Война", []], ["Союзники", []], ["Соседи", []], ["Остальные", []]]
	var seen := {}
	for p in world["provinces"]:
		var so := game.sim.shown_owner(p.id)
		if so >= 0:
			seen[so] = true
	for n in world["nations"]:
		if not n.alive or n.id == me:
			continue
		# В списке только страны, которые мы видели, союзники, враги и те, где наши шпионы
		if not seen.has(n.id) and not game.sim.at_war(me, n.id) and not game.sim.allied(me, n.id) and not game.sim.spied_targets(me).has(n.id):
			continue
		var gi := 3
		if game.sim.at_war(me, n.id):
			gi = 0
		elif game.sim.allied(me, n.id):
			gi = 1
		elif game.sim.are_neighbors(me, n.id):
			gi = 2
		groups[gi][1].append(n)
	for g in groups:
		if g[1].is_empty():
			continue
		side_body.add_child(UiTheme.group(g[0]))
		g[1].sort_custom(func(a, b): return game.sim.rel(me, a.id) > game.sim.rel(me, b.id))
		for n in g[1]:
			var row := Button.new()
			row.custom_minimum_size = Vector2(0, 48)
			var h := HBoxContainer.new()
			h.set_anchors_preset(Control.PRESET_FULL_RECT)
			h.offset_left = 8
			h.offset_right = -8
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 10)
			var fr := FlagRect.new().setup(world, n.id, Vector2(27, 18))
			fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(fr)
			var info := "%d обл. · войско %d тыс." % [game.sim.provinces_of(n.id).size(), game.sim.strength(n.id)] if game.sim.knows_nation(n.id) else "в тумане"
			var nm := UiTheme.label("%s\n%s" % [n.name, info], 13)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nm.clip_text = true
			h.add_child(nm)
			var r := game.sim.rel(me, n.id)
			var rl := UiTheme.label("%+d" % r, 15, _rel_color(r))
			rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(rl)
			row.add_child(h)
			var nid: int = n.id
			row.pressed.connect(func(): _open_panel("nation", nid, true))
			side_body.add_child(row)


func _panel_nation(id: int) -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][id]
	if not n.alive:
		_open_panel("diplomacy")
		return
	side_title.text = n.name
	var r := sim.rel(me, id)
	_nation_head(id, "%+d" % r)
	var chips: Array = []
	if sim.at_war(me, id):
		chips.append("Война")
	if sim.allied(me, id):
		chips.append("Союз")
	if sim.trading(me, id):
		chips.append("Торговля")
	if sim.nap_left(me, id) > 0:
		chips.append("Пакт: ещё %d мес." % sim.nap_left(me, id))
	if sim.truce_left(me, id) > 0:
		chips.append("Перемирие: ещё %d мес." % sim.truce_left(me, id))
	if chips.size() > 0:
		side_body.add_child(_note(" · ".join(chips), Color("#ffd84a")))
	_ruler_block(id)
	_nation_tiles(id)
	var c := _card("Связи")
	var al: Array = sim.allies_of(id).map(func(m): return m.base)
	var en: Array = sim.enemies_of(id).map(func(m): return m.base)
	c.add_child(UiTheme.row("Союзники", ", ".join(al) if al.size() > 0 else "нет"))
	c.add_child(UiTheme.row("Воюет с", ", ".join(en) if en.size() > 0 else "ни с кем"))
	c.add_child(UiTheme.row("Ваше войско", "%d тыс." % sim.strength(me)))
	if sim.at_war(me, id):
		var s := sim.war_score(me, id)
		var how := "равная"
		if s >= 8:
			how = "вы побеждаете"
		elif s >= 3:
			how = "перевес у вас"
		elif s <= -8:
			how = "вы проигрываете"
		elif s <= -3:
			how = "перевес у врага"
		c.add_child(UiTheme.row("Ход войны", how))
		var pc := _card("Мирные переговоры")
		pc.add_child(_note("Идёт война. Пока она не кончится, возможен только мир."))
		pc.add_child(_btn("Предложить мир", func(): _propose("peace", id), true))
		var sc := _card("Шпионы на войне")
		_spy_box(sc, id)
		var price := sim.peace_price(me, id)
		pc.add_child(_btn("Мир за выкуп · %s мон." % _fmt(price), func():
			var res := sim.peace_with_payment(me, id)
			toast("Мир заключён." if res.ok else res.why)
			_after_action(), false, world["nations"][me].gold < price))
		return
	var tab: String = nation_tab.get(id, "rel")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	side_body.add_child(tabs)
	for t in [["rel", "Отношения"], ["trade", "Торговля"], ["union", "Союз"], ["spy", "Шпионы"], ["war", "Война"]]:
		var b := Button.new()
		b.text = t[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if t[0] == tab:
			UiTheme.primary(b)
		var key: String = t[0]
		b.pressed.connect(func():
			nation_tab[id] = key
			_refresh_panel())
		tabs.add_child(b)
	var box := _card("")
	match tab:
		"rel":
			box.add_child(_note("Подарок улучшает отношения. Тёплые отношения нужны для союза (от +45) и пакта."))
			box.add_child(_btn("Подарок · %d мон. · отношения +12" % int(Sim.GIFT), func():
				var res := sim.gift(me, id)
				toast("Подарок принят." if res.ok else res.why)
				_after_action(), false, world["nations"][me].gold < Sim.GIFT))
			box.add_child(_btn("Показать на карте", func(): _goto_province(world["nations"][id]["capital"])))
		"trade":
			if sim.trading(me, id):
				box.add_child(_note("Торговый договор действует: обе страны получают монеты каждый год. Война его разрывает."))
				box.add_child(_danger(_btn("Разорвать договор", func():
					sim.end_trade(me, id)
					_after_action())))
			else:
				box.add_child(_note("Купцы ходят между странами, обе получают монеты каждый год. Без договоров доход ниже."))
				box.add_child(_btn("Предложить торговый договор", func(): _propose("trade", id), true))
		"union":
			if sim.allied(me, id):
				box.add_child(_note("Вы союзники: защищаете друг друга."))
				box.add_child(_danger(_btn("Разорвать союз", func():
					sim.break_alliance(me, id)
					_after_action())))
			else:
				box.add_child(_note("Союзники вступают в войны друг за друга. Пакт о ненападении запрещает нападать 10 лет."))
				box.add_child(_btn("Предложить союз", func(): _propose("alliance", id), true))
				if sim.nap_left(me, id) <= 0:
					box.add_child(_btn("Пакт о ненападении", func(): _propose("nap", id)))
		"spy":
			_spy_box(box, id)
		"war":
			box.add_child(UiTheme.row("Их войско", ("%d тыс." % sim.strength(id)) if sim.knows_nation(id) else "неизвестно"))
			box.add_child(UiTheme.row("Ваше войско", "%d тыс." % sim.strength(me)))
			box.add_child(_note("Война разорвёт торговлю с ними, их союзники вступят в войну. Войско на войне на 30% дороже, народ устаёт, а земли, куда придёт враг, разоряются."))
			var cd := sim.can_declare(me, id)
			if not cd.ok:
				box.add_child(_note(cd.why, Color("#f0c050")))
			box.add_child(_danger(_btn("Объявить войну", func(): _confirm_war(id), false, not cd.ok)))


func _spy_box(box: VBoxContainer, id: int) -> void:
	var me := game.player
	var sim := game.sim
	var free := int(world["nations"][me].get("agents", 0))
	if sim.spied_targets(me).has(id):
		var left := 0
		for op in world["spy_ops"]:
			if int(op.owner) == me and int(op.target) == id:
				left = int(op.until) - int(world["turn"])
		box.add_child(_note("Наш шпион там ещё %d мес. Видны их города и войско в городах, казна и сила страны." % left, Color("#7fd38a")))
	else:
		box.add_child(_note("Шпион на год открывает города этой страны и войско в них, а также её казну и силу. Сами земли остаются в тумане."))
		box.add_child(_btn("Отправить шпиона (свободных: %d)" % free, func():
			var r := sim.send_spy(me, id)
			toast("Шпион отправлен." if r.ok else r.why)
			_after_action(), true, free <= 0))
	box.add_child(_btn("Нанять шпиона · %d мон." % int(Sim.AGENT_COST), func():
		var r := sim.hire_agent(me)
		toast("Шпион нанят." if r.ok else r.why)
		_after_action(), false, world["nations"][me].gold < Sim.AGENT_COST))


func _propose(kind: String, id: int) -> void:
	var res := game.sim.propose(kind, game.player, id)
	var names := {"peace": "Мир", "alliance": "Союз", "nap": "Пакт", "trade": "Торговый договор"}
	if res.ok:
		toast("%s: согласны. %s" % [names[kind], res.get("why", "")])
	else:
		toast("%s: отказ. %s" % [names[kind], res.why])
	_after_action()


func _confirm_war(id: int) -> void:
	var n: Dictionary = world["nations"][id]
	var allies: Array = game.sim.allies_of(id).map(func(m): return m.base)
	_open_dialog("Объявить войну?")
	dialog_box.add_child(_note("Против: %s. Их союзники тоже вступят в войну: %s." % [n.name, ", ".join(allies) if allies.size() > 0 else "союзников нет"], UiTheme.TEXT))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	dialog_box.add_child(h)
	h.add_child(_fit(_btn("Отмена", func(): dialog.visible = false)))
	h.add_child(_fit(_danger(_btn("Объявить войну", func():
		var r := game.sim.declare_war(game.player, id)
		dialog.visible = false
		toast("Война объявлена." if r.ok else r.why)
		_after_action()))))


func _open_dialog(title: String) -> void:
	_clear(dialog_box)
	dialog.visible = true
	var t := UiTheme.label(title, 22, Color("#f5c518"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog_box.add_child(t)


## Послы ждут ответа: время стоит
func _show_pending() -> void:
	var pend: Array = world["pending"]
	if pend.is_empty() or dialog.visible:
		return
	_open_dialog("Послы ждут ответа")
	var texts := {"peace": "предлагает мир. Будет перемирие на 10 лет.", "alliance": "предлагает союз: вы будете защищать друг друга.",
		"nap": "предлагает пакт о ненападении на 10 лет.", "trade": "предлагает торговый договор: обе страны получат монеты."}
	var r: Dictionary = pend[0]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(FlagRect.new().setup(world, int(r.from), Vector2(30, 20)))
	var l := _note("%s %s" % [world["nations"][int(r.from)]["name"], texts.get(r.type, "")], UiTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	dialog_box.add_child(h)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	dialog_box.add_child(hb)
	hb.add_child(_fit(_btn("Отказать", func(): _answer(false))))
	hb.add_child(_fit(_btn("Согласиться", func(): _answer(true), true)))
	dialog_box.add_child(_note("Пока вы не ответите, время стоит."))


func _answer(yes: bool) -> void:
	game.sim.answer_pending(0, yes)
	dialog.visible = false
	_after_action()
	_show_pending()


# ---------- Нажатия на карту ----------

func _on_province_clicked(pid: int, sub: int, right: bool) -> void:
	if mode == "pick":
		if pid < 0:
			return
		var o: int = world["provinces"][pid]["owner"]
		pick_nation = o
		map.select(world["nations"][o]["capital"] if o >= 0 else pid)
		_show_pick_panel()
		return
	if mode != "play":
		return
	if retreat_pick and map.sel_armies.size() > 0 and sub >= 0:
		retreat_pick = false
		var ra: Dictionary = game.sim.army_by_id(map.sel_armies[0])
		if not ra.is_empty():
			var rr := game.sim.order_move(ra, sub)
			if rr.ok:
				ra.stance = "retreat"
			toast("Войско отступает." if rr.ok else rr.why)
		_select_armies([])
		return
	if map.sel_armies.size() > 0 and sub >= 0 and Input.is_key_pressed(KEY_CTRL):
		for aid in map.sel_armies:
			var a2: Dictionary = game.sim.army_by_id(aid)
			if not a2.is_empty():
				var r2 := game.sim.order_move(a2, sub, true)
				if not r2.ok:
					toast(r2.why)
		toast("Точка маршрута добавлена. Ctrl + щелчок — ещё одна.")
		map._redraw()
		return
	if map.sel_armies.size() > 0 and sub >= 0:
		var ok_any := false
		var why := ""
		var hours := 0.0
		for aid in map.sel_armies:
			var a: Dictionary = game.sim.army_by_id(aid)
			if a.is_empty():
				continue
			var r := game.sim.order_move(a, sub)
			if r.ok:
				ok_any = true
				hours = maxf(hours, r.hours)
			else:
				why = r.why
		toast(("Войско идёт: %s." % _hours(hours)) if ok_any else why)
		_select_armies([])
		if panel == "army_one":
			_close_side()
		return
	if right:
		return
	if pid < 0:
		_close_side()
		map.select_sub(-1)
		return
	map.select(pid)
	map.select_sub(sub)
	var o2: int = game.sim.shown_owner(pid)
	if panel in ["diplomacy", "nation"] and o2 >= 0 and o2 != game.player:
		_open_panel("nation", o2, true)
	else:
		_open_panel("province", pid)


# ---------- Время и верхняя панель ----------

func _toggle_pause() -> void:
	game.paused = not game.paused
	_update_hud()


func _set_speed(s: int) -> void:
	game.speed = s
	game.paused = false
	_update_hud()


func _on_hour() -> void:
	if game.hour == 0:
		_update_hud()


func _on_month() -> void:
	map._borders_dirty = true
	_update_hud()
	_refresh_panel()
	_save_game()
	_show_pending()


func _on_sim_event(kind: String, data: Dictionary) -> void:
	var me := game.player
	match kind:
		"toast":
			toast(data.text)
		"captured":
			if data.by == me:
				toast("Взята провинция %s." % world["provinces"][data.pid].name)
			elif data.from == me:
				toast("Враг взял вашу провинцию %s!" % world["provinces"][data.pid].name)
		"repelled":
			if data.att == me:
				toast("Штурм %s отбит." % world["provinces"][data.pid].name)
			elif data.def == me:
				toast("Вы отбили штурм %s." % world["provinces"][data.pid].name)
		"battle":
			if data.mine:
				toast("Битва у %s: %s." % [world["subs"][data.sub].name, "победа" if data.won_by == me else "поражение"])
		"built":
			toast("Стройка в %s закончена." % world["provinces"][data.pid].name)
		"report":
			if not dialog.visible and world["pending"].is_empty():
				game.paused = true
				_update_hud()
				_show_report(data)
		"fallen":
			if data.id == me:
				game.paused = true
				_open_dialog("Держава пала")
				dialog_box.add_child(_note("Ваша страна исчезла с карты.", UiTheme.TEXT))
				dialog_box.add_child(_btn("Новая игра", func():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
					_show_menu(), true))


func _update_hud() -> void:
	if not game or game.player < 0:
		return
	var me := game.player
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	lbl_nation.text = n.name
	lbl_date.text = game.date_text() + (" · пауза" if game.paused else "")
	lbl_stats.text = "Монеты %s %s%s  ·  Народ %.1f млн  ·  Войско %d тыс.  ·  Порядок %d  ·  Настроение %+d" % [_fmt(n.gold), "+" if eco.net >= 0 else "", _fmt(eco.net), eco.pop * 100 / 1000000.0, game.sim.strength(me), int(n.stability), int(n.mood)]
	pause_btn.text = "Пуск" if game.paused else "Пауза"
	for s in speed_btns:
		if s == game.speed and not game.paused:
			UiTheme.primary(speed_btns[s])
		else:
			_plain(speed_btns[s])


func _show_game_menu() -> void:
	if mode != "play":
		return
	game.paused = true
	_update_hud()
	menu.visible = true
	_clear(menu_box)
	var t := UiTheme.label("Меню игры", 24, Color("#f5c518"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(t)
	menu_box.add_child(_btn("Вернуться в игру", func(): menu.visible = false, true))
	menu_box.add_child(_btn("Сохранить игру", func():
		_save_game()
		toast("Игра сохранена.")))
	menu_box.add_child(_btn("Выйти в главное меню", func():
		_save_game()
		_show_menu()))
	menu_box.add_child(_btn("Выйти из игры", func():
		_save_game()
		get_tree().quit()))
	menu_box.add_child(_note("Игра сохраняется сама каждый месяц."))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed:
		return
	if event.keycode == KEY_SPACE and mode == "play" and not menu.visible:
		_toggle_pause()
	elif event.keycode == KEY_ESCAPE:
		if dialog.visible and world["pending"].is_empty():
			dialog.visible = false
		elif menu.visible and mode == "play":
			menu.visible = false
		elif map.sel_armies.size() > 0:
			_select_armies([])
		elif side.visible and mode == "play":
			_side_back()
		elif mode == "play":
			_show_game_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_game()
