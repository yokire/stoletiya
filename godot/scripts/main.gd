extends Node
## Столетия: главное меню, выбор страны, игра. Всё собирается из кода.

var world: Dictionary
var game: Game
var map: MapView
var camera: Camera2D

var ui: Control
var top_bar: PanelContainer
var lbl_nation: Label
var lbl_date: Label
var lbl_gold: Label
var top_flag: FlagRect
var speed_btns := {}
var pause_btn: Button
var side: PanelContainer
var side_title: Label
var side_body: VBoxContainer
var menu: Control
var menu_box: VBoxContainer
var toast_lbl: Label
var hint_lbl: Label

var mode := "menu"
var size_key := "medium"
var pick_nation := -1
var _toast_t := 0.0


func _ready() -> void:
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	_build_ui()
	# Фон главного меню: живой мир
	_new_world(randi(), "medium", false)
	_show_menu()
	if OS.has_environment("STOLETIYA_TEST"):
		_self_test.call_deferred()


## Самопроверка для разработки: создать мир, выбрать страну, открыть провинцию
func _self_test() -> void:
	await get_tree().create_timer(0.5).timeout
	size_key = OS.get_environment("STOLETIYA_TEST")
	await _create_world()
	pick_nation = 0
	_begin_play()
	_set_speed(5)
	var cap: int = world["nations"][0]["capital"]
	map.zoom_at(3.0, get_viewport().get_visible_rect().size / 2)
	camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
	_on_province_clicked(cap)


func _process(delta: float) -> void:
	if game and mode == "play":
		game.tick(delta)
	if _toast_t > 0:
		_toast_t -= delta
		toast_lbl.modulate.a = clampf(_toast_t, 0, 1)
		if _toast_t <= 0:
			toast_lbl.visible = false


# ---------- Мир ----------

func _new_world(seed_value: int, key: String, reset_cam := true) -> void:
	var gen := WorldGen.new()
	world = gen.generate(seed_value, key)
	game = Game.new(world, 1000 + (seed_value % 6) * 100)
	game.hour_passed.connect(_update_hud)
	game.month_passed.connect(_on_month)
	if map:
		map.queue_free()
	map = MapView.new()
	add_child(map)
	move_child(map, 0)
	map.setup(world, game, camera)
	map.province_clicked.connect(_on_province_clicked)
	if not reset_cam:
		map.fit_view()


# ---------- Интерфейс ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UiTheme.make()
	layer.add_child(ui)

	# Верхняя панель
	top_bar = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.add_theme_stylebox_override("panel", UiTheme.box(Color(0.04, 0.035, 0.027, 0.92), UiTheme.GOLD_SOFT, 0, 0, 8))
	ui.add_child(top_bar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	top_bar.add_child(hb)
	top_flag = FlagRect.new()
	top_flag.custom_minimum_size = Vector2(30, 20)
	top_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(top_flag)
	lbl_nation = UiTheme.label("", 16)
	hb.add_child(lbl_nation)
	lbl_date = UiTheme.label("", 14, UiTheme.MUTED)
	hb.add_child(lbl_date)
	lbl_gold = UiTheme.label("", 14)
	hb.add_child(lbl_gold)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)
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
		b.custom_minimum_size = Vector2(44, 0)
		b.pressed.connect(_set_speed.bind(s))
		sp.add_child(b)
		speed_btns[s] = b
	var menu_btn := Button.new()
	menu_btn.text = "Меню"
	menu_btn.pressed.connect(_show_game_menu)
	hb.add_child(menu_btn)

	# Боковая панель
	side = PanelContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_top = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = -360
	side.offset_top = 56
	side.offset_right = -8
	side.offset_bottom = -8
	side.visible = false
	ui.add_child(side)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	side.add_child(sv)
	var head := HBoxContainer.new()
	sv.add_child(head)
	side_title = UiTheme.label("", 18)
	side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(side_title)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(36, 32)
	close.pressed.connect(_close_side)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(scroll)
	side_body = VBoxContainer.new()
	side_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_body.add_theme_constant_override("separation", 6)
	scroll.add_child(side_body)

	# Подсказка и всплывающее сообщение
	hint_lbl = UiTheme.label("", 15, Color("#ffd84a"))
	hint_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_lbl.offset_top = 14
	hint_lbl.offset_left = -300
	hint_lbl.offset_right = 300
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.add_theme_constant_override("outline_size", 6)
	hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	ui.add_child(hint_lbl)
	toast_lbl = UiTheme.label("", 15)
	toast_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_lbl.offset_top = -70
	toast_lbl.offset_bottom = -40
	toast_lbl.offset_left = -320
	toast_lbl.offset_right = 320
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.add_theme_constant_override("outline_size", 6)
	toast_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	toast_lbl.visible = false
	ui.add_child(toast_lbl)

	# Меню поверх карты
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.015, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var mp := PanelContainer.new()
	mp.custom_minimum_size = Vector2(420, 0)
	center.add_child(mp)
	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 10)
	mp.add_child(menu_box)


func toast(text: String) -> void:
	toast_lbl.text = text
	toast_lbl.visible = true
	toast_lbl.modulate.a = 1
	_toast_t = 3.5


func _clear(box: Container) -> void:
	for c in box.get_children():
		c.queue_free()


func _btn(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	if primary:
		UiTheme.primary(b)
	return b


# ---------- Главное меню ----------

func _show_menu() -> void:
	mode = "menu"
	top_bar.visible = false
	side.visible = false
	hint_lbl.text = ""
	menu.visible = true
	_clear(menu_box)
	var title := UiTheme.label("Столетия", 44, Color("#f5c518"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(title)
	var sub := UiTheme.label("Геополитическая стратегия: державы, торговля, войны и союзы.", 14, UiTheme.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD
	menu_box.add_child(sub)
	menu_box.add_child(UiTheme.group("Размер мира"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	menu_box.add_child(grid)
	for k in WorldGen.SIZE_ORDER:
		var S: Dictionary = WorldGen.SIZES[k]
		var b := Button.new()
		b.text = "%s\n%d держав · ~%d провинций" % [S.name, S.nations, S.provinces]
		b.custom_minimum_size = Vector2(190, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_pressed = k == size_key
		b.pressed.connect(func():
			size_key = k
			_show_menu())
		if k == size_key:
			UiTheme.primary(b)
		grid.add_child(b)
	menu_box.add_child(_btn("Создать новый мир", _create_world, true))
	menu_box.add_child(_btn("Выйти", func(): get_tree().quit()))


func _create_world() -> void:
	_clear(menu_box)
	var l := UiTheme.label("Создаём мир…", 20, Color("#ffd84a"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	_new_world(randi(), size_key)
	_start_pick()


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
	_clear(side_body)
	if pick_nation < 0:
		side_title.text = "Выбор страны"
		var l := UiTheme.label("Нажмите на цветную страну на карте. Светлые земли — вольные племена.", 14, UiTheme.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		side_body.add_child(l)
	else:
		side_title.text = "Выбор страны"
		_nation_head(pick_nation)
		_nation_tiles(pick_nation)
		side_body.add_child(_btn("Играть за эту страну", _begin_play, true))
	side_body.add_child(_btn("Случайная страна", func():
		pick_nation = randi() % world["nations"].size()
		map.select(world["nations"][pick_nation]["capital"])
		_show_pick_panel()))
	side_body.add_child(_btn("Другой мир", _create_world))


func _begin_play() -> void:
	game.player = pick_nation
	mode = "play"
	hint_lbl.text = ""
	top_bar.visible = true
	map.select(-1)
	_close_side()
	top_flag.setup(world, game.player, Vector2(30, 20))
	_set_speed(1)
	game.paused = true
	_update_hud()
	toast("Время на паузе. Нажмите 1×, чтобы оно пошло.")


# ---------- Панели ----------

func _nation_head(id: int) -> void:
	var n: Dictionary = world["nations"][id]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(FlagRect.new().setup(world, id, Vector2(54, 36)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(UiTheme.label(n.name, 17))
	v.add_child(UiTheme.label(WorldGen.GOVS[n.gov]["name"] + " · " + WorldGen.GOVS[n.gov]["note"], 12, UiTheme.MUTED))
	h.add_child(v)
	side_body.add_child(h)
	side_body.add_child(HSeparator.new())


func _nation_tiles(id: int) -> void:
	var eco := game.economy(id)
	var n: Dictionary = world["nations"][id]
	side_body.add_child(UiTheme.tiles([
		["Провинции", eco.provinces],
		["Войско", "%d тыс." % eco.army],
		["Казна", "%d" % int(n.gold)],
		["Народ", "%.1f млн" % (eco.pop * 100 / 1000000.0)],
		["Доход", "%+d" % int(eco.net), Color("#7fd38a") if eco.net >= 0 else Color("#ff8a7a")],
		["Порядок", int(n.stability)],
	]))


func _show_province(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	side.visible = true
	side_title.text = p.name
	_clear(side_body)
	var owner: int = p.owner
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
	side_body.add_child(UiTheme.group("Край"))
	side_body.add_child(UiTheme.row("Местность", WorldGen.TERRAIN[p.terrain]["name"]))
	side_body.add_child(UiTheme.row("Берег", "есть, можно строить порт" if p.coastal else "нет"))
	side_body.add_child(UiTheme.row("Стены", str(p.fort) if p.fort > 0 else "нет"))
	side_body.add_child(UiTheme.row("Соседних провинций", str(p.nb.size())))
	if owner >= 0 and owner != game.player and mode == "play":
		side_body.add_child(_btn("О стране: " + world["nations"][owner]["base"], _show_nation.bind(owner)))
	if owner >= 0 and owner == game.player:
		var l := UiTheme.label("Это ваша провинция. Стройки, наём и походы появятся на следующем этапе переноса.", 13, UiTheme.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		side_body.add_child(l)


func _show_nation(id: int) -> void:
	side.visible = true
	side_title.text = world["nations"][id]["name"]
	_clear(side_body)
	_nation_head(id)
	_nation_tiles(id)


func _close_side() -> void:
	side.visible = false
	if map:
		map.select(-1)


func _on_province_clicked(pid: int) -> void:
	if pid < 0:
		_close_side()
		return
	map.select(pid)
	if mode == "pick":
		var o: int = world["provinces"][pid]["owner"]
		pick_nation = o
		if o >= 0:
			map.select(world["nations"][o]["capital"])
		_show_pick_panel()
	elif mode == "play":
		_show_province(pid)


# ---------- Время и верхняя панель ----------

func _toggle_pause() -> void:
	game.paused = not game.paused
	_update_hud()


func _set_speed(s: int) -> void:
	game.speed = s
	game.paused = false
	_update_hud()


func _update_hud() -> void:
	if not game or game.player < 0:
		return
	var n: Dictionary = world["nations"][game.player]
	var eco := game.economy(game.player)
	lbl_nation.text = n.name
	lbl_date.text = game.date_text() + (" · пауза" if game.paused else "")
	lbl_gold.text = "Монеты %d  (%+d в год)" % [int(n.gold), int(eco.net)]
	pause_btn.text = "Пуск" if game.paused else "Пауза"
	for s in speed_btns:
		var b: Button = speed_btns[s]
		if s == game.speed and not game.paused:
			UiTheme.primary(b)
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
			b.remove_theme_color_override("font_color")


func _on_month() -> void:
	_update_hud()


func _show_game_menu() -> void:
	game.paused = true
	_update_hud()
	menu.visible = true
	_clear(menu_box)
	var t := UiTheme.label("Меню игры", 24, Color("#f5c518"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(t)
	menu_box.add_child(_btn("Вернуться в игру", func(): menu.visible = false, true))
	menu_box.add_child(_btn("Новая игра", _show_menu))
	menu_box.add_child(_btn("Выйти", func(): get_tree().quit()))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed:
		return
	if event.keycode == KEY_SPACE and mode == "play":
		_toggle_pause()
	elif event.keycode == KEY_ESCAPE:
		if menu.visible and mode == "play":
			menu.visible = false
		elif side.visible and mode == "play":
			_close_side()
		elif mode == "play":
			_show_game_menu()
