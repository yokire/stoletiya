extends Node
## Столетия: главное меню, выбор страны, игра. Интерфейс собирается из кода.

const SAVE_PATH := "user://autosave2.json"

var world: Dictionary
var game: Game
var map: MapView
var music: Music
var sfx: Sfx
var _music_t := 0.0
var camera: Camera2D

var ui: Control
var top_bar: PanelContainer
var lbl_nation: Label
var lbl_date: Label
var lbl_stats: Label
var stat_lbls := {}
var side_emblem: TextureRect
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
var tut: Tutorial
var simple_nav := true      # сложные разделы меню открываются постепенно
var atmo: ColorRect

var mode := "menu"
var size_key := WorldPreset.KEY
var pick_nation := -1
var panel := ""
var panel_arg := -1
var nation_tab := {}
var mode_btns := {}
var mode_legend: PanelContainer
var mode_legend_box: VBoxContainer
var news_tab := "all"
var _toast_t := 0.0
var _history: Array = []


func _ready() -> void:
	# Анимации интерфейса: раньше всех, чтобы каждая новая кнопка получила отклик на мышь
	add_child(UiAnim.new())
	_setup_buses()
	# Кнопки не держат фокус: пробел всегда ставит паузу, а не нажимает последнюю кнопку
	get_tree().node_added.connect(func(n):
		if n is BaseButton:
			n.focus_mode = Control.FOCUS_NONE)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	music = Music.new()
	add_child(music)
	sfx = Sfx.new()
	sfx.music = music
	add_child(sfx)
	_build_ui()
	_new_world(randi(), WorldPreset.KEY)
	_show_menu()
	if OS.has_environment("STOLETIYA_TEST"):
		_run_test.call_deferred()


## Для разработки: самопроверка и снимок экрана (STOLETIYA_SHOT=путь.png)
func _run_test() -> void:
	await _self_test()
	if OS.has_environment("STOLETIYA_BENCH"):
		await _bench()
	var shot := OS.get_environment("STOLETIYA_SHOT")
	if shot != "":
		for _i in 8:
			await get_tree().process_frame
		# дождаться, пока доиграют анимации окон
		if UiAnim.on():
			await get_tree().create_timer(0.9).timeout
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


## Показ анимаций для видео (запуск с --write-movie): окна, кнопки, числа, карта, настройки
func _anim_demo() -> void:
	var wait := func(sec: float) -> void:
		await get_tree().create_timer(sec).timeout
	world["pending"].clear()
	dialog.visible = false
	if tut:
		tut.visible = false
	_select_armies([])
	_close_side()
	game.paused = true
	var cap: int = world["nations"][game.player]["capital"]
	camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
	camera.zoom = Vector2(2.2, 2.2)
	map._redraw()
	await wait.call(0.8)
	# раздел «Армия»: окно выезжает, карточки проявляются
	_open_panel("army")
	await wait.call(1.3)
	# наведение и нажатие на карточку
	var cards: Array = []
	_collect_buttons(side_body, cards)
	var pick: Button = null
	for b in cards:
		if b.has_meta("title_lbl") and not b.disabled:
			pick = b
			break
	if pick:
		pick.mouse_entered.emit()
		UiAnim.inst._hover(pick, true)
		await wait.call(0.7)
		UiAnim.inst._press(pick, true)
		await wait.call(0.12)
		UiAnim.inst._press(pick, false)
		await wait.call(0.5)
		UiAnim.inst._hover(pick, false)
		pick.mouse_exited.emit()
	toast("Наёмники «Белая рота» идут в столицу.")
	await wait.call(1.4)
	# другой раздел: «Экономика»
	_open_panel("economy")
	await wait.call(1.1)
	# окошко «?»: пояснение проявляется рядом со значком
	var qs: Array = []
	_collect_buttons(side_body, qs)
	for b in qs:
		if b is Button and (b as Button).text == "?":
			_help_hold = true
			_help_show(b)
			break
	await wait.call(1.8)
	_help_hold = false
	_help_hide()
	await wait.call(0.3)
	# казна растёт — число бежит и вспыхивает
	world["nations"][game.player].gold = float(world["nations"][game.player].gold) + 640.0
	_update_hud()
	await wait.call(1.0)
	# новые уведомления — колокольчик мерцает
	notif_unread = 3
	_update_notif_btn()
	toast("Королевство Корвен предлагает торговый договор.")
	await wait.call(1.6)
	_close_side()
	await wait.call(0.6)
	# плавное приближение колёсиком
	var mid := get_viewport().get_visible_rect().size / 2.0
	for i in 3:
		map._wheel(MapView.zoom_step, mid + Vector2(60, -20))
		await wait.call(0.16)
	await wait.call(0.9)
	for i in 4:
		map._wheel(1.0 / MapView.zoom_step, mid)
		await wait.call(0.12)
	await wait.call(0.9)
	# перелёт камеры к дальней области
	var far := -1
	var best := 0.0
	for p in game.sim.provinces_of(game.player):
		var d := Vector2(p.x, p.y).distance_to(Vector2(world["provinces"][cap].x, world["provinces"][cap].y))
		if d > best:
			best = d
			far = p.id
	if far >= 0:
		_goto_province(far)
	await wait.call(1.6)
	_close_side()
	await wait.call(0.5)
	# настройки: окно выпрыгивает, разделы, переключатель, выбор
	_show_settings()
	await wait.call(1.0)
	settings_ui.show_tab("ui")
	await wait.call(0.9)
	var sws: Array = []
	_collect_buttons(settings_ui, sws)
	for b in sws:
		if b is UiSwitch and b.is_visible_in_tree():
			b.button_pressed = not b.button_pressed
			await wait.call(0.6)
			b.button_pressed = not b.button_pressed
			break
	await wait.call(0.4)
	for want in ["Сразу", "Обычно"]:
		for b in sws:
			if b is Button and (b as Button).text == want and b.is_visible_in_tree():
				(b as Button).pressed.emit()
				break
		await wait.call(0.5)
	settings_ui.show_tab("map")
	await wait.call(0.9)
	settings_ui.show_tab("sound")
	await wait.call(0.9)
	settings_ui.hide_settings()
	await wait.call(0.6)
	_show_game_menu()
	await wait.call(1.2)
	menu.visible = false
	await wait.call(0.4)
	# выход в главное меню: шторка, окно выпрыгивает, кнопки появляются по очереди
	_show_menu()
	await wait.call(2.4)
	get_tree().quit()


## Бот-игрок для проверки: открывает разделы, жмёт случайные кнопки, отвечает на события,
## двигает армии, воюет, мирится, сохраняет и загружает. Ошибки ловит сам движок (SCRIPT ERROR).
## BOT_MONTHS — сколько месяцев играть, BOT_SEED — случайность.
func _play_bot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 1
	seed(rng.seed)
	var months := int(OS.get_environment("BOT_MONTHS")) if OS.has_environment("BOT_MONTHS") else 60
	var t_start := Time.get_ticks_msec()
	if tut:
		tut.visible = false
		world["tut"] = {"step": 999, "skip": true, "tier": 3}
	var panels := ["realm", "army", "mobil", "diplomacy", "economy", "overview", "provinces", "fleet", "population", "intel",
		"notifs", "market", "finance", "estates", "guilds", "stats", "news", "build", "journal", "court", "faith"]
	var skip := ["Выйти", "В главное меню", "Выйти в главное меню", "Выйти из игры", "Пропустить обучение", "?"]
	var pressed := {}
	var n_press := 0
	var n_dialog := 0
	var n_load := 0
	var n_orders := 0
	var stuck := 0
	var last_dialog := ""
	var month0: int = int(world["turn"])
	var it := 0
	var had := {}
	for p0 in game.sim.provinces_of(game.player):
		had[int(p0.id)] = true
	var log_seen: int = int(world.get("log_total", 0))
	while int(world["turn"]) - month0 < months:
		it += 1
		if not world["nations"][game.player].alive:
			printerr("БОТ: страна игрока пала на ходу %d" % int(world["turn"]))
			break
		# куда делись области игрока: печатаем новости о нём за это время
		var now_has := {}
		for p1 in game.sim.provinces_of(game.player):
			now_has[int(p1.id)] = true
		var lost: Array = had.keys().filter(func(k): return not now_has.has(k))
		if not lost.is_empty():
			var nl: int = int(world.get("log_total", 0)) - log_seen
			var lg: Array = world["log"].slice(maxi(0, world["log"].size() - nl))
			var mine := lg.filter(func(e): return e.about.has(game.player)).map(func(e): return String(e.text).substr(0, 140))
			printerr("БОТ потеря %s: %s | новости: %s" % [game.date_text(), ", ".join(lost.map(func(k): return "%s → %s" % [world["provinces"][k].name, world["nations"][int(world["provinces"][k].owner)].base if int(world["provinces"][k].owner) >= 0 else "никто"])), " // ".join(mine.slice(maxi(0, mine.size() - 4)))])
		had = now_has
		log_seen = int(world.get("log_total", 0))
		# время: от часа до трёх суток
		var hrs := rng.randi_range(1, 72)
		for i in hrs:
			game._advance_hour()
		# окна событий и предложений: нажать любую кнопку ответа
		for k in 5:
			if not dialog.visible:
				break
			var txt := _bot_text(dialog_box)
			if txt == last_dialog:
				stuck += 1
				if stuck > 6:
					printerr("БОТ: окно не закрывается: ", txt.substr(0, 120))
					dialog.visible = false
					stuck = 0
					break
			else:
				stuck = 0
			last_dialog = txt
			if _bot_press(dialog_box, rng, skip, pressed):
				n_dialog += 1
			await get_tree().process_frame
		# раздел: открыть случайный и понажимать в нём
		var r := rng.randf()
		if r < 0.6:
			var pk: String = panels[rng.randi() % panels.size()]
			if pk == "court":
				court_tab = ["dyn", "succ", "vass", "council", "laws", "unrest"][rng.randi() % 6]
			elif pk == "faith":
				faith_tab = ["rel", "church", "cul", "edu", "ev"][rng.randi() % 5]
			elif pk == "economy":
				econ_tab = ["sum", "goods", "charts"][rng.randi() % 3]
			_open_panel(pk)
		elif r < 0.8:
			var alive: Array = world["nations"].filter(func(x): return x.alive and x.id != game.player)
			if not alive.is_empty():
				var nid: int = alive[rng.randi() % alive.size()].id
				nation_tab[nid] = ["rel", "trade", "union", "court", "faith", "spy", "war"][rng.randi() % 7]
				_open_panel("nation", nid)
		elif r < 0.88:
			_open_panel("province", rng.randi() % world["provinces"].size())
		else:
			# редкие окна: павшая страна, история, правитель, вассал
			var nid2: int = rng.randi() % world["nations"].size()
			match rng.randi() % 4:
				0:
					_open_panel("nation", nid2)
				1:
					_open_panel("history", nid2)
				2:
					var ru: Dictionary = game.sim.court.ruler_of(nid2)
					if not ru.is_empty():
						_open_panel("char", int(ru.id))
				3:
					var vs: Array = game.sim.court.vassals_of(game.player)
					if not vs.is_empty():
						_open_panel("vassal", int(vs[rng.randi() % vs.size()].id))
		await get_tree().process_frame
		# щелчки по карте — как мышью: область, армия, гарнизон, перетаскивание, рамка
		if rng.randf() < 0.45:
			var pid: int = rng.randi() % world["provinces"].size()
			var pr: Dictionary = world["provinces"][pid]
			var subs: Array = pr.subs
			var sid: int = int(subs[rng.randi() % subs.size()]) if not subs.is_empty() else int(pr.city)
			var my_arms: Array = game.sim.armies_of(game.player)
			match rng.randi() % 6:
				0, 1:
					map.province_clicked.emit(pid, sid, rng.randf() < 0.4)
				2:
					if not world["armies"].is_empty():
						map.army_clicked.emit(int(world["armies"][rng.randi() % world["armies"].size()].id))
				3:
					if not my_arms.is_empty():
						map.army_dragged.emit(int(my_arms[rng.randi() % my_arms.size()].id), sid)
				4:
					var mine: Array = game.sim.provinces_of(game.player)
					if not mine.is_empty():
						var mp: Dictionary = mine[rng.randi() % mine.size()]
						if rng.randf() < 0.5:
							map.garrison_clicked.emit(int(mp.id))
						else:
							map.garrison_dragged.emit(int(mp.id), sid)
				5:
					map.armies_boxed.emit(my_arms.map(func(x): return x.id), rng.randf() < 0.5)
			await get_tree().process_frame
		for k in rng.randi_range(0, 3):
			if dialog.visible or not side.visible:
				break
			if _bot_press(side_body, rng, skip, pressed):
				n_press += 1
			await get_tree().process_frame
		# армии: приказ идти к соседнему городу или к врагу; клавиши войск
		if rng.randf() < 0.35:
			var arms: Array = game.sim.armies_of(game.player)
			if not arms.is_empty():
				var a: Dictionary = arms[rng.randi() % arms.size()]
				var dest := -1
				var en: Array = game.sim.enemies_of(game.player)
				if not en.is_empty() and rng.randf() < 0.7:
					var e: Dictionary = en[rng.randi() % en.size()]
					var eps: Array = game.sim.provinces_of(e.id)
					if not eps.is_empty():
						dest = int(eps[rng.randi() % eps.size()].city)
				if dest < 0:
					var nb: Array = world["subs"][a.at].nb
					if not nb.is_empty():
						dest = int(nb[rng.randi() % nb.size()])
				if dest >= 0:
					game.sim.order_move(a, dest)
					n_orders += 1
				_select_armies([a.id])
				for kc in [[KEY_H, false], [KEY_TAB, false], [KEY_A, true], [KEY_G, false]]:
					if rng.randf() < 0.3:
						var ev := InputEventKey.new()
						ev.keycode = kc[0]
						ev.ctrl_pressed = kc[1]
						ev.pressed = true
						_hotkey(ev)
				_select_armies([])
		# крупные решения: война, мобилизация, наёмники, мир
		var rr := rng.randf()
		if rr < 0.04:
			for n in world["nations"]:
				if n.alive and n.id != game.player and game.sim.are_neighbors(game.player, n.id) and game.sim.can_declare(game.player, n.id).ok:
					game.sim.declare_war(game.player, n.id)
					break
		elif rr < 0.08:
			game.sim.mobil.set_level(game.player, rng.randi_range(0, 2))
		elif rr < 0.10:
			for e in game.sim.enemies_of(game.player):
				game.sim.propose("peace", game.player, e.id)
				break
		# настройки: открыть, понажимать, закрыть
		if rng.randf() < 0.03:
			_show_settings()
			settings_ui.show_tab(String(SettingsUI.TABS[rng.randi() % SettingsUI.TABS.size()][0]), false)
			await get_tree().process_frame
			var sb: Array = []
			_collect_buttons(settings_ui, sb)
			sb = sb.filter(func(b): return b.is_visible_in_tree() and not b.disabled and not String(b.get("text") if b.get("text") != null else "").begins_with("Пройти") and String(b.tooltip_text) != "Закрыть (Esc)")
			if not sb.is_empty():
				var b: BaseButton = sb[rng.randi() % sb.size()]
				if b.toggle_mode:
					b.button_pressed = not b.button_pressed
				else:
					b.pressed.emit()
			settings_ui.visible = false
		# сохранить и загрузить
		if rng.randf() < 0.015:
			_save_game()
			await _load_game()
			n_load += 1
			if tut:
				tut.visible = false
		if it % 40 == 0:
			printerr("БОТ: %d %s, нажато %d, ответов %d, приказов %d, загрузок %d, %.0f с" % [game.year, Game.MONTHS[game.month], n_press, n_dialog, n_orders, n_load, (Time.get_ticks_msec() - t_start) / 1000.0])
	var top: Array = pressed.keys()
	top.sort_custom(func(x, y): return pressed[x] > pressed[y])
	printerr("БОТ ИТОГ: месяцев %d, нажато %d, ответов %d, приказов %d, загрузок %d, областей %d, войн %d" % [int(world["turn"]) - month0, n_press, n_dialog, n_orders, n_load, game.sim.provinces_of(game.player).size(), game.sim.enemies_of(game.player).size()])
	printerr("БОТ кнопки: ", ", ".join(top.slice(0, 40).map(func(k): return "%s×%d" % [k, pressed[k]])))


## Пройти обучение «Первая война» нажатиями, как новичок: каждый шаг должен засчитываться
func _tut_walk() -> void:
	seed(int(OS.get_environment("BOT_SEED")) if OS.has_environment("BOT_SEED") else 3)
	if OS.get_environment("TUT") == "normal":
		# обычное обучение в начале новой игры
		world["tut"] = Tutorial.fresh()
		dialog.visible = false
		world["pending"].clear()
		tut.show_step()
	else:
		await _start_tutorial()
	var me := game.player
	var sim := game.sim
	var st: Dictionary = tut._state()
	var tg := int(st.get("target", -1))
	printerr("ОБУЧЕНИЕ: страна ", world["nations"][me].name, ", цель ", world["nations"][tg].name if tg >= 0 else "нет")
	var press := func(root: Node, prefix: String) -> bool:
		var bs: Array = []
		_collect_buttons(root, bs)
		for b in bs:
			if b.is_visible_in_tree() and not b.disabled and _bot_btn_text(b).begins_with(prefix):
				b.pressed.emit()
				return true
		return false
	var close_dialogs := func() -> void:
		# как человек: прочитать отчёт и закрыть окно; послам — отказать
		for _t in 4:
			if not dialog.visible:
				return
			var bs: Array = []
			_collect_buttons(dialog_box, bs)
			bs = bs.filter(func(b): return b.is_visible_in_tree() and not b.disabled)
			var pick: BaseButton = null
			for b in bs:
				if _bot_btn_text(b) in ["Закрыть", "Понятно", "Хорошо", "Ясно", "Отказать", "Нет"]:
					pick = b
					break
			if pick == null and not bs.is_empty():
				pick = bs[bs.size() - 1]
			if pick == null:
				dialog.visible = false
				return
			pick.pressed.emit()
			await get_tree().process_frame
	var hours := func(n: int) -> void:
		for i in n:
			game._advance_hour()
			if i % 24 == 23:
				await close_dialogs.call()
				await get_tree().process_frame
	var total: int = tut.steps().size()
	var guard := 0
	while tut.active() and guard < 40:
		guard += 1
		var k := int(st.step)
		var step: Dictionary = tut.steps()[k]
		var wt: String = step.wait
		match wt:
			"":
				tut.next_b.pressed.emit()
			"own_province":
				var cap: int = world["nations"][me].capital
				map.province_clicked.emit(cap, int(world["provinces"][cap].city), false)
			"build":
				var ok: bool = press.call(side_body, "Строить")
				if not ok:
					for b0 in ["Здания", "Постройки"]:
						if press.call(side_body, b0):
							break
					await get_tree().process_frame
					var bs2: Array = []
					_collect_buttons(side_body, bs2)
					for b in bs2:
						if b.is_visible_in_tree() and _bot_btn_text(b).contains("построек"):
							b.pressed.emit()
							break
					await get_tree().process_frame
					ok = press.call(side_body, "Строить")
				printerr("  стройка: кнопка ", ok)
			"panel:army", "panel:economy", "panel:overview", "panel:diplomacy":
				nav_btns[wt.substr(6)].pressed.emit()
			"panel:mobil":
				press.call(side_body, "Мобилизация")
			"mobilize":
				if not press.call(side_body, "10 тыс."):
					printerr("  нет кнопки «10 тыс.»: ", _bot_text(side_body).substr(0, 300))
			"ready", "unpause":
				game.paused = false
				await hours.call(24 * 3)
			"target":
				# как новичок: щёлкнуть по земле цели на карте
				var tps: Array = sim.provinces_of(tg)
				if not tps.is_empty():
					map.province_clicked.emit(int(tps[0].id), int(tps[0].city), false)
			"war":
				if not press.call(side_body, "Объявить войну"):
					printerr("  нет кнопки «Объявить войну» в окне: ", side_title.text)
				await get_tree().process_frame
				if dialog.visible:
					press.call(dialog_box, "Объявить войну")
			"march":
				game.paused = true
				var arms: Array = sim.armies_of(me)
				if arms.is_empty():
					printerr("  нет армии для похода")
				else:
					map.army_clicked.emit(int(arms[0].id))
					var tcap: int = world["nations"][tg].capital
					var dest := -1
					var best := INF
					for p in sim.provinces_of(tg):
						var d0: float = Vector2(p.x, p.y).distance_to(Vector2(world["subs"][arms[0].at].x, world["subs"][arms[0].at].y))
						if d0 < best:
							best = d0
							dest = int(p.id)
					if dest < 0:
						dest = tcap
					map.province_clicked.emit(dest, int(world["provinces"][dest].city), false)
			"fight", "occupy":
				game.paused = false
				# армии игрока идут к ближайшему городу цели, если стоят без дела
				for a in sim.armies_of(me):
					if not a.path.is_empty() or int(a.get("battle", -1)) >= 0:
						continue
					var here: Dictionary = world["subs"][a.at]
					var reg: Dictionary = world["provinces"][int(here.region)]
					# у вражеского города — стоим (осада); в деревне врага — идём к городу области; иначе — к ближайшей области врага
					if int(reg.owner) == tg and int(a.at) == int(reg.city):
						continue
					var goal := -1
					if int(reg.owner) == tg and int(world["subs"][int(reg.city)].occ) != me:
						goal = int(reg.city)
					else:
						var eps: Array = sim.provinces_of(tg).filter(func(q): return int(world["subs"][int(q.city)].occ) != me)
						if not eps.is_empty():
							goal = int(eps[0].city)
					if goal >= 0:
						sim.order_move(a, goal)
				await hours.call(24 * 5)
				var ainfo: Array = []
				for a in sim.armies_of(me):
					var sb: Dictionary = world["subs"][a.at]
					ainfo.append("%d тыс. у %s (%s) путь %d осада %s бой %d" % [a.units, sb.name, world["nations"][int(world["provinces"][sb.region].owner)].base if int(world["provinces"][sb.region].owner) >= 0 else "-", a.path.size(), str(a.get("siege", null)), int(a.get("battle", -1))])
				printerr("  ", game.date_text(), " очки ", sim.war_score(me, tg), " | ", "; ".join(ainfo), " | у врага армий ", sim.armies_of(tg).size(), " | обучение видно ", tut.visible, " ступень ", tut._info_tier, " режим ", mode, " шаг ", st.step, " готово ", tut._done("fight"), " окно ", dialog.visible, " «", _bot_text(dialog_box).substr(0, 80), "» спрятано окном ", _tut_by_dialog)
			"peace_land":
				_open_panel("nation", tg)
				await get_tree().process_frame
				press.call(side_body, "Переговоры")
				await get_tree().process_frame
				# отметить занятую нами область и предложить мир
				var sw: Array = []
				_collect_buttons(dialog_box, sw)
				var marked := false
				for b in sw:
					if b is CheckBox and String(b.text).contains("занята вами") and not String(b.text).begins_with(" "):
						if not b.button_pressed:
							b.button_pressed = true
						marked = true
						break
				await get_tree().process_frame
				printerr("  переговоры: отмечено ", marked, " | ", _bot_text(dialog_box).substr(_bot_text(dialog_box).find("Требования"), 90))
				press.call(dialog_box, "Предложить мир")
				await get_tree().process_frame
				dialog.visible = false
				await hours.call(24 * 10)
		await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		var k2 := int(st.step)
		printerr("ОБУЧЕНИЕ шаг %d/%d «%s» (%s): %s · окошко обучения %s" % [k + 1, total, step.title, wt, "пройден" if k2 > k else "ещё нет", "видно" if tut.visible else "скрыто"])
		if k2 == k and guard > 1 and wt in ["", "own_province", "panel:army", "panel:mobil", "target", "war", "march", "build", "mobilize"]:
			# простой шаг не засчитался с первого раза — это ошибка обучения
			printerr("  ОШИБКА: шаг не засчитался после действия; окно: ", side_title.text, " | ", _bot_text(side_body).substr(0, 200))
	printerr("ОБУЧЕНИЕ ИТОГ: ", "пройдено до конца" if not tut.active() else "застряли на шаге %d" % (int(st.step) + 1), ", областей ", sim.provinces_of(me).size(), " (было ", st.get("start_provs", "?"), "), ", game.date_text())


## Снимки всех главных окон посреди войны: /tmp/gal/<окно>.png (для проверки глазами)
func _gallery() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/gal")
	var me := game.player
	var sim := game.sim
	world["tut"] = {"step": 999, "skip": true, "tier": 3}
	if tut:
		tut.visible = false
	world["pending"].clear()
	dialog.visible = false
	var foe := -1
	for n in world["nations"]:
		if n.alive and n.id != me and sim.are_neighbors(me, n.id) and not sim.allied(me, n.id):
			foe = n.id
			break
	world["truces"].erase(sim.key(me, foe))
	world["naps"].erase(sim.key(me, foe))
	if foe >= 0 and not sim.at_war(me, foe):
		sim.declare_war(me, foe)
	sim.mobil.mobilize_all(me, 20)
	# войска идут на врага: месяц похода и боёв
	for i in 24 * 15:
		game._advance_hour()
	for a in sim.armies_of(me):
		var eps: Array = sim.provinces_of(foe)
		if not eps.is_empty():
			sim.order_move(a, int(eps[0].city))
	for i in 24 * 45:
		game._advance_hour()
		if i % 24 == 0:
			world["pending"].clear()
	world["pending"].clear()
	dialog.visible = false
	game.paused = true
	printerr("ГАЛЕРЕЯ: ", game.date_text(), " ", world["nations"][me].name, " против ", world["nations"][foe].name if foe >= 0 else "-", ", армий ", sim.armies_of(me).size(), ", занято у врага ", world["subs"].filter(func(sb): return int(sb.occ) == me).size())
	var snap := func(name: String) -> void:
		for _i in 6:
			await get_tree().process_frame
		await get_tree().create_timer(0.9).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/gal/%s.png" % name)
		printerr("СНИМОК ", name)
	var cap: int = world["nations"][me]["capital"]
	camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
	map.zoom_at(2.2, get_viewport().get_visible_rect().size / 2)
	await snap.call("00_map")
	for k in ["realm", "army", "mobil", "diplomacy", "economy", "provinces", "market", "finance", "estates", "news", "journal", "fleet", "intel"]:
		_open_panel(k)
		await snap.call(k)
	for t in ["dyn", "vass", "unrest"]:
		court_tab = t
		_open_panel("court")
		await snap.call("court_" + t)
	faith_tab = "rel"
	_open_panel("faith")
	await snap.call("faith")
	# дипломатия с врагом и окно переговоров
	if foe >= 0:
		_open_panel("nation", foe)
		await snap.call("nation_foe")
		var bs: Array = []
		_collect_buttons(side_body, bs)
		for b in bs:
			if String(b.get("text") if b.get("text") != null else "").begins_with("Переговоры") or _bot_btn_text(b).begins_with("Переговоры"):
				b.pressed.emit()
				break
		await snap.call("peace_talks")
		dialog.visible = false
	# занятая врагом или нами область
	var occ_p := -1
	for sb in world["subs"]:
		if int(sb.occ) >= 0:
			occ_p = int(sb.region)
			break
	if occ_p >= 0:
		map.province_clicked.emit(occ_p, int(world["provinces"][occ_p].city), false)
		await snap.call("province_occupied")
	var arms: Array = sim.armies_of(me)
	if not arms.is_empty():
		map.army_clicked.emit(int(arms[0].id))
		var ap: Dictionary = world["subs"][int(arms[0].at)]
		camera.position = Vector2(ap.x, ap.y) * WorldGen.CELL
		await snap.call("army_selected")
	_close_side()
	_show_settings()
	await snap.call("settings")
	settings_ui.visible = false


## Нажать случайную видимую кнопку внутри узла (без опасных: выход, главное меню)
func _bot_press(root: Node, rng: RandomNumberGenerator, skip: Array, pressed: Dictionary) -> bool:
	var all: Array = []
	_collect_buttons(root, all)
	var ok: Array = []
	for b in all:
		if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:
			continue
		if b is OptionButton or b is MenuButton:
			continue
		var t := _bot_btn_text(b)
		if skip.has(t):
			continue
		ok.append(b)
	if ok.is_empty():
		return false
	var b: BaseButton = ok[rng.randi() % ok.size()]
	var t := _bot_btn_text(b)
	pressed[t] = int(pressed.get(t, 0)) + 1
	if b.toggle_mode:
		b.button_pressed = not b.button_pressed
	else:
		b.pressed.emit()
	return true


func _bot_btn_text(b: BaseButton) -> String:
	var t: String = String(b.get("text")) if b.get("text") != null else ""
	if t == "" and b.has_meta("title_lbl"):
		t = String((b.get_meta("title_lbl") as Label).text)
	if t == "":
		t = b.tooltip_text.substr(0, 30)
	return t.substr(0, 40)


func _bot_text(root: Node) -> String:
	var s := ""
	for c in root.get_children():
		if c is Label:
			s += (c as Label).text + " "
		elif c is RichTextLabel:
			s += (c as RichTextLabel).get_parsed_text() + " "
		s += _bot_text(c)
	return s.substr(0, 300)


func _collect_buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is BaseButton:
			out.append(c)
		_collect_buttons(c, out)


## Замер скорости: время идёт на 5×, считаем кадры и время рисования карты
func _bench() -> void:
	world["pending"].clear()
	dialog.visible = false
	_select_armies([])
	_close_side()
	game.speed = 5
	game.paused = false
	var zooms := [0.8, 2.6, 5.0]
	for zz in zooms:
		camera.zoom = Vector2(zz, zz)
		map._redraw()
		await get_tree().create_timer(1.0).timeout
		map.bench = {}
		var f0 := Engine.get_process_frames()
		var t0 := Time.get_ticks_msec()
		await get_tree().create_timer(6.0).timeout
		var frames := Engine.get_process_frames() - f0
		var secs := (Time.get_ticks_msec() - t0) / 1000.0
		print("BENCH zoom %.1f: %.1f кадров/с, %s, sim %d часов %d мкс" % [zz, frames / secs, str(map.bench), game.sim_n, game.sim_us])
		game.sim_n = 0
		game.sim_us = 0
	game.paused = true


## Самопроверка для разработки
func _self_test() -> void:
	await get_tree().create_timer(0.5).timeout
	size_key = OS.get_environment("STOLETIYA_TEST")
	if OS.get_environment("STOLETIYA_PANEL") == "menu":
		_show_menu()
		return
	await _create_world()
	if OS.get_environment("STOLETIYA_PANEL") == "pick":
		pick_nation = int(OS.get_environment("STOLETIYA_ID")) if OS.has_environment("STOLETIYA_ID") else 0
		map.select(world["nations"][pick_nation]["capital"])
		_show_pick_panel()
		map.fit_view()
		return
	pick_nation = int(OS.get_environment("STOLETIYA_PLAYER")) if OS.has_environment("STOLETIYA_PLAYER") else 0
	if OS.has_environment("STOLETIYA_LOADSAVE"):
		# открыть готовое сохранение (например, сделанное прошлой версией игры) тем же путём, что «Продолжить»
		var src := FileAccess.get_file_as_string(OS.get_environment("STOLETIYA_LOADSAVE"))
		var fw := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		fw.store_string(src)
		fw.close()
		await _load_game()
		printerr("ЗАГРУЖЕНО: ", game.date_text(), " игрок ", game.player, " ", world["nations"][game.player].name)
	else:
		_begin_play()
	var years := int(OS.get_environment("STOLETIYA_YEARS")) if OS.has_environment("STOLETIYA_YEARS") else 0
	game.sim.update_vis()
	for i in 24 * (40 + years * 360):
		game._advance_hour()
	if years > 0:
		world["pending"].clear()
		dialog.visible = false
		game.player = int(OS.get_environment("STOLETIYA_PLAYER")) if OS.has_environment("STOLETIYA_PLAYER") else 0
		print("лет прошло: ", years, ", союзы: ", world.get("blocs", []).map(func(b): return b.name + " " + str(b.members)))
		for n in world["nations"]:
			print(n.name, " живa=", n.alive, " правитель ", n.ruler.name, " прошлых ", n.lore.past.size())
			var em0: Dictionary = n.get("eco_m", {})
			if not em0.is_empty():
				var cv: Dictionary = em0.cover
				print("   хозяйство: работников ", em0.workers, " продажи ", snappedf(em0.sales, 0.1), " вывоз ", snappedf(float(n.get("trade_m", {}).get("export", 0)), 0.1), " ввоз ", snappedf(float(n.get("trade_m", {}).get("import", 0)), 0.1), " зарплаты ", snappedf(em0.wages, 0.1), " еда ", snappedf(cv.food, 0.01), " одежда ", snappedf(cv.clothes, 0.01), " вино ", snappedf(cv.wine, 0.01), " стоят ", em0.idle, " казна ", int(n.gold), " настроение ", int(n.mood))
				if n.has("estates"):
					var el: Array = []
					for ek in Sim.EST_ORDER:
						el.append("%s %d/%d%%" % [ek.substr(0, 4), int(n.estates[ek].loy), int(round(float(n.estates[ek].share) * 100))])
					print("   сословия: ", " ".join(el), " мятежей ", game.sim.provinces_of(n.id).filter(func(q): return q.get("revolt")).size(), " привилегий ", n.get("privileges", {}).size())
				print("   война: флот ", int(game.sim.navy(n.id)), " блокада ", n.get("blockade", []), " воен.хоз ", n.get("war_economy", false), " наёмников ", n.get("mercs", 0), " контрибуций ", n.get("reparations", []).size(), " голод ", n.get("hungry_army", false), " врагов ", game.sim.enemies_of(n.id).size())
				print("   замысел: ", n.get("strategy", "-"), " торговых войн ", n.get("tariff_vs", {}).size(), " субсидий ", n.get("subsidies", []).size(), " зависимость ", n.get("dep", {}))
				print("   гильдии: ", Sim.GUILDS.keys().filter(func(gk): return game.sim.guild_status(n, gk) != "").map(func(gk): return gk + ":" + game.sim.guild_status(n, gk)), " компаний ", n.get("companies", []).size(), " вложений наших ", game.sim.investments_of(n.id, false).size(), " чужих ", game.sim.investments_of(n.id, true).size())
				print("   казна: цены ", snappedf(float(n.get("price_lvl", 1.0)), 0.01), " монета ", n.get("coin", 1.0), " займов ", n.get("loans", []).size(), " долг ", int(game.sim.debt_of(n.id)), " доверие ", game.sim.credit_grade(n.id), " банкротств ", n.get("defaults", 0), " налоги ", n.get("tax_k", 1.0), " за год ", int(game.economy(n.id).net))
	if years > 0 or OS.has_environment("STOLETIYA_ROUTES"):
		var t0 := Time.get_ticks_msec()
		game.sim.refresh_routes()
		var md := {}
		var cs_sum := 0.0
		var far := 0
		for rk in game.sim.routes:
			var rr: Dictionary = game.sim.routes[rk]
			md[rr.mode] = int(md.get(rr.mode, 0)) + 1
			cs_sum += float(rr.cost)
			if float(rr.cost) + float(rr.get("toll", 0)) > Sim.ROUTE_MAX:
				far += 1
		var used_st := {}
		for rk in game.sim.routes:
			for st in game.sim.routes[rk].get("straits", []):
				used_st[st] = true
		print("пути: ", game.sim.routes.size(), " ", md, " средняя доставка ", snappedf(cs_sum / maxf(1, game.sim.routes.size()), 0.01), " слишком далеко ", far,
			" проливов ", game.sim.straits.size(), " на путях ", used_st.size(), " за ", Time.get_ticks_msec() - t0, " мс, сетка ", game.sim._sea_W, "x", game.sim._sea_H)
		if OS.has_environment("STOLETIYA_ROUTES"):
			map.show_routes = true
		for rk in game.sim.routes:
			var rr2: Dictionary = game.sim.routes[rk]
			if rr2.a == game.player or rr2.b == game.player:
				print("   ", world["nations"][rr2.a].base, " — ", world["nations"][rr2.b].base, ": ", rr2.mode, " часов ", int(rr2.hours), " доставка ", snappedf(rr2.cost, 0.01), " проливы ", rr2.get("tolls", []))
	var cap: int = world["nations"][game.player]["capital"]
	var cs: Dictionary = world["subs"][world["provinces"][cap].city]
	camera.position = Vector2(cs.x, cs.y) * WorldGen.CELL
	map.zoom_at(float(OS.get_environment("STOLETIYA_ZOOM")) if OS.has_environment("STOLETIYA_ZOOM") else 3.2, get_viewport().get_visible_rect().size / 2)
	if OS.has_environment("STOLETIYA_DX"):
		camera.position += Vector2(float(OS.get_environment("STOLETIYA_DX")), float(OS.get_environment("STOLETIYA_DY")))
	var extra := 0
	for pp in game.sim.provinces_of(game.player):
		if pp.id != cap and pp.army > 1 and extra < 4:
			var rr: Dictionary = game.sim.muster(game.player, pp.id, true)
			if rr.ok:
				rr.army.at = world["provinces"][cap].subs[mini(extra + 1, world["provinces"][cap].subs.size() - 1)]
				extra += 1
	world["pending"].clear()
	dialog.visible = false
	if OS.has_environment("STOLETIYA_WAR"):
		var foe := int(OS.get_environment("STOLETIYA_WAR"))
		game.sim.declare_war(game.player, foe)
		world["nations"][foe].stock["ships"] = 25.0
		var pn2: Dictionary = world["nations"][game.player]
		pn2.gold = float(pn2.gold) + 2000.0
		game.sim.toggle_war_economy(game.player)
		game.sim.hire_mercs(game.player, game.sim.merc_offers(game.player)[0])
		for i in 24 * 60:
			game._advance_hour()
		world["pending"].clear()
		dialog.visible = false
		print("война: блокада игрока ", pn2.get("blockade", []), " флот ", game.sim.navy(game.player), " / ", game.sim.navy(foe))
	if OS.has_environment("STOLETIYA_PIR"):
		# пираты на морском пути игрока, камера у них
		var pr = game.sim.pirates
		for rk in game.sim.routes:
			var r: Dictionary = game.sim.routes[rk]
			if r.mode == "sea" and (int(r.a) == game.player or int(r.b) == game.player):
				var pts: PackedVector2Array = r.pts
				var sp := pts[pts.size() / 2]
				pr.P().fleets.append({"id": 99, "pos": [sp.x, sp.y], "goal": [sp.x, sp.y], "state": "raid", "rk": rk, "ships": 6, "loot": 40.0, "months": 2})
				camera.position = (sp + Vector2(0.5, 0.5)) * WorldGen.CELL
				break
		camera.zoom = Vector2(2.2, 2.2)
	if OS.has_environment("STOLETIYA_OCC"):
		# проверка оккупации: война с соседом, занятые города и деревни, разрушения, мобилизация
		var sim2 := game.sim
		var foe2 := -1
		for n2 in world["nations"]:
			if n2.id != game.player and n2.alive and sim2.are_neighbors(game.player, n2.id):
				foe2 = n2.id
				break
		world["truces"].clear()
		world["naps"].clear()
		world["allies"].clear()
		sim2._start_war(game.player, foe2)
		var fps: Array = sim2.provinces_of(foe2)
		fps.sort_custom(func(a2, b2): return Vector2(a2.x, a2.y).distance_to(Vector2(world["provinces"][cap].x, world["provinces"][cap].y)) < Vector2(b2.x, b2.y).distance_to(Vector2(world["provinces"][cap].x, world["provinces"][cap].y)))
		sim2.occup.occupy(fps[0].id, game.player, null, "штурмом")
		for sid2 in fps[1].subs:
			if world["subs"][sid2].kind == "village":
				world["subs"][sid2].occ = game.player
		for sid3 in fps[0].subs:
			if world["subs"][sid3].kind == "town":
				world["subs"][sid3].own = game.player
		for sid3 in fps[2].subs:
			if world["subs"][sid3].kind == "village":
				world["subs"][sid3].own = game.player
				break
		sim2.occup.mark_ceded()
		var myp: Array = sim2.provinces_of(game.player)
		sim2.occup.hurt(myp[1], {"houses": 0.7, "market": 0.6, "farms": 0.5})
		world["subs"][myp[1].city].ruin = 0.8
		sim2.occup.hurt(myp[2], {"houses": 0.4})
		myp[2].rebuild = 4
		sim2.mobil.set_level(game.player, 1)
		world["nations"][game.player].gold = 3000.0
		sim2.mobil.mobilize_all(game.player, 20)
		sim2.mobil.mobilize(game.player, myp[3].id, 3)
		map._build_palette()
		map._redraw()
		dialog.visible = false
		world["pending"].clear()
		if OS.has_environment("STOLETIYA_BATTLE"):
			var wr2 = sim2.war
			var bp2: Dictionary = fps[2]
			var fa := {"id": world["next_army"], "owner": foe2, "units": 14, "at": bp2.city, "path": [], "prog": 0.0, "edge": 0.0}
			world["next_army"] += 1
			world["armies"].append(fa)
			var ma := {"id": world["next_army"], "owner": game.player, "units": 18, "at": bp2.city, "path": [], "prog": 0.0, "edge": 0.0, "prev": myp[0].city}
			world["next_army"] += 1
			world["armies"].append(ma)
			wr2.comp(fa)
			wr2.comp(ma)
			ma.regs = {"spear": 6.0, "archer": 6.0, "lcav": 6.0}
			wr2.start_battle(ma, [fa], bp2)
			for hh in 3:
				wr2.battles_hour()
			var sp2: Dictionary = fps[3] if fps.size() > 3 else fps[1]
			sp2.fort = 2
			sp2.army = 3
			var sa2 := {"id": world["next_army"], "owner": game.player, "units": 10, "at": sp2.city, "path": [], "prog": 0.0, "edge": 0.0}
			world["next_army"] += 1
			world["armies"].append(sa2)
			wr2.comp(sa2)
			wr2.try_siege(sa2, sp2, 1.0, 10.0)
			var ss: Dictionary = wr2.siege_of(sp2.id)
			ss.food = float(ss.food0) * 0.45
			ss.equip = {"catapult": 1.0}
			var spot: Vector2i = wr2._sea_spot(game.player, foe2)
			if spot.x >= 0:
				wr2.D.sea.append({"id": 900, "x": spot.x, "y": spot.y, "a": game.player, "b": foe2, "hours": 5, "maxh": 20, "ka": 8.0, "kb": 6.0, "ka0": 8.0, "kb0": 6.0, "chance": 64.0, "la": 1.0, "lb": 2.0, "near": "тест"})
			var cpos2: Vector2 = Vector2(world["subs"][bp2.city].x, world["subs"][bp2.city].y) * WorldGen.CELL
			if OS.get_environment("STOLETIYA_BATTLE") == "sea" and spot.x >= 0:
				cpos2 = Vector2(spot.x, spot.y) * WorldGen.CELL
			elif OS.get_environment("STOLETIYA_BATTLE") == "siege":
				cpos2 = Vector2(world["subs"][sp2.city].x, world["subs"][sp2.city].y) * WorldGen.CELL
			camera.position = cpos2
			_select_armies([])
			map._redraw()
			return
		if OS.has_environment("STOLETIYA_TIP"):
			camera.position = Vector2(world["subs"][fps[0].city].x, world["subs"][fps[0].city].y) * WorldGen.CELL
			map.hover_pos = get_viewport().get_visible_rect().size / 2
			_mouse_ms = Time.get_ticks_msec() - 2000
			map.hover_ms = _mouse_ms + 10
			return
		if OS.has_environment("STOLETIYA_PROV"):
			_open_panel("province", myp[1].id if OS.get_environment("STOLETIYA_PROV") == "1" else fps[0].id)
			return
		if OS.has_environment("STOLETIYA_PEACE"):
			sim2._war_point(game.player, foe2, 30)
			_peace_sel = {fps[0].id: true}
			_peace_dialog(foe2)
			return
	if OS.has_environment("STOLETIYA_MODE"):
		_set_map_mode(OS.get_environment("STOLETIYA_MODE"))
	if OS.has_environment("STOLETIYA_GUILD"):
		var gn: Dictionary = world["nations"][game.player]
		gn.gold = float(gn.gold) + 3000.0
		game.sim._bdirty = true
		game.sim.set_guild(game.player, "smiths", "charter")
		game.sim.set_guild(game.player, "bakers", "banned")
		var tgs := game.sim.company_targets(game.player)
		for tq in tgs.slice(0, 2):
			game.sim.found_company(game.player, tq)
		for m in world["nations"]:
			if m.alive and m.id != game.player and game.sim.rel(game.player, m.id) >= 0:
				game.sim.add_rel(game.player, m.id, 40)
		for m in world["nations"]:
			if m.alive and m.id != game.player and game.sim.invest_abroad(game.player, m.id):
				break
		for m in world["nations"]:
			if m.alive and m.id != game.player:
				var pl := game.sim.invest_plan(m.id, game.player)
				if not pl.is_empty():
					game.sim._place_investment(m.id, game.player, int(pl.sub), String(pl.bld))
					break
		for i in 24 * 60:
			game._advance_hour()
		world["pending"].clear()
		dialog.visible = false
	if OS.has_environment("STOLETIYA_REVOLT"):
		var pn: Dictionary = world["nations"][game.player]
		game.sim._est_init(pn)
		for ek in ["peasants", "nobles"]:
			pn.estates[ek].loy = -95.0
			game.sim._bump_estate(pn, ek, -60.0)
		pn.tax_k = 1.4
		for i in 24 * 150:
			game._advance_hour()
			if game.sim.provinces_of(game.player).any(func(q): return q.get("revolt")):
				break
		world["pending"].clear()
		dialog.visible = false
		var rq: Array = game.sim.provinces_of(game.player).filter(func(q): return q.get("revolt"))
		print("мятежи у игрока: ", rq.map(func(q): return [q.name, q.revolt]))
		if rq.size() > 0:
			var rp: Dictionary = rq[0]
			camera.position = Vector2(rp.x, rp.y) * WorldGen.CELL
	if OS.has_environment("STOLETIYA_LOAN"):
		var offs := game.sim.loan_offers(game.player)
		if offs.size() > 0:
			game.sim.take_loan(game.player, offs[0], 800.0)
		if offs.size() > 1:
			game.sim.take_loan(game.player, offs[offs.size() - 1], 400.0)
		game.sim.debase(game.player)
		game.sim.set_budget(game.player, "tax_k", 1.2)
		for i in 24 * 90:
			game._advance_hour()
		world["pending"].clear()
		dialog.visible = false
	if OS.has_environment("STOLETIYA_BLD"):
		var cs0: Dictionary = world["subs"][world["provinces"][cap].city]
		for b in ["market", "bank", "treasury", "mill", "bakery", "tailor", "smithy", "armory", "castle", "wall_stone", "weaver", "toolsmith"]:
			if not cs0.bld.has(b):
				cs0.bld.append(b)
		var vs: Array = world["provinces"][cap].subs
		var vb := [["farm", "pasture", "mine", "smelter"], ["sawmill", "carpenter", "farm", "tannery", "hunt"], ["farm", "extract", "vineyard", "winery"], ["fishery", "pasture", "trade_port"]]
		for j in mini(vs.size() - 1, vb.size()):
			world["subs"][vs[j + 1]].bld = vb[j]
		world["subs"][vs[1]].cons = {"id": "market", "left": 1, "total": 3}
		for pp2 in game.sim.provinces_of(game.player):
			for sid2 in pp2.subs:
				var s2: Dictionary = world["subs"][sid2]
				if s2.get("coast", false):
					s2.bld = ["fishery", "trade_port", "war_port"] if s2.kind == "city" else ["fishery", "trade_port"]
					if OS.has_environment("STOLETIYA_PORTVIEW"):
						camera.position = Vector2(s2.x, s2.y) * WorldGen.CELL
		for pp in world["provinces"]:
			game.sim._recalc_region(pp)
		game.sim._bdirty = true
		map.update_province(cap)
		var stk: Dictionary = world["nations"][game.player]["stock"]
		for g0 in ["wool", "ore", "grapes", "hides", "flour", "cloth", "iron", "planks"]:
			stk[g0] = float(stk.get(g0, 0)) + 12.0
		for _m in 3:
			game.sim.month()
		game.sim.flush_month()
	if OS.has_environment("STOLETIYA_RUIN"):
		var subs0: Array = world["provinces"][cap].subs
		for j in mini(4, subs0.size()):
			world["subs"][subs0[j]].ruin = 1.0 - j * 0.2
		world["subs"][subs0[subs0.size() - 1]].occ = (game.player + 1) % world["nations"].size()
		map.update_province(cap)
	var r: Dictionary = game.sim.muster(game.player, cap)
	if r.ok:
		_select_armies([r.army.id])
		if OS.has_environment("STOLETIYA_RUN"):
			for aa in world["armies"]:
				if aa.owner == game.player:
					var nb: Array = world["subs"][aa.at].nb
					if nb.size() > 0:
						game.sim.order_move(aa, nb[0])
			game.paused = false
	var what := OS.get_environment("STOLETIYA_PANEL")
	if OS.has_environment("STOLETIYA_TUT"):
		var tv := OS.get_environment("STOLETIYA_TUT")
		if tv.begins_with("tier"):
			tut.show_tier(int(tv.substr(4)))
		else:
			tut._state().step = int(tv)
			tut.show_step()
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
	if what == "armyone" or what == "report":
		var pc: Dictionary = world["provinces"][cap]
		var a := {"id": world["next_army"], "owner": game.player, "units": maxi(8, int(pc.army)), "at": pc.city, "path": [], "prog": 0.0, "edge": 0.0}
		world["next_army"] += 1
		pc.army = 0
		world["armies"].append(a)
		game.sim.war.comp(a)
		a.exp = 24.0
		var gcs: Array = game.sim.war.gen_candidates(game.player)
		if gcs.size() > 0:
			game.sim.war.assign(a, int(gcs[0].id))
		camera.position = map.army_pos(a)
		if what == "report":
			var rs: Array = game.sim.war.D.reports
			var rp: Dictionary = {"y": game.year, "m": 3, "where": "Тестов брод", "terrain": "plains", "weather": "дождь", "att": game.player, "def": 1, "won": game.player,
				"ua": 18, "uf": 14, "la": 4, "lf": 9, "ca": game.sim.war.describe(a), "cf": "коп. 6, луч. 5, л.кон. 3", "ga": "Тест", "gf": "", "sa": "Натиск", "sf": "Оборона", "notes": ["простор для конницы", "искусный полководец"], "kind": "field"}
			rs.append(rp)
			_show_report(rp)
			return
		_select_armies([a.id])
		if OS.has_environment("STOLETIYA_SCROLL"):
			for _i in 4:
				await get_tree().process_frame
			side_scroll.scroll_vertical = int(OS.get_environment("STOLETIYA_SCROLL"))
		return
	if what == "all":
		await _test_all()
		return
	if what == "map":
		_select_armies([])
		_close_side()
		map.fit_view()
		return
	if what == "view":
		_select_armies([])
		_close_side()
		return
	if what == "history":
		_select_armies([])
		map.fit_view()
		_open_panel("history", int(OS.get_environment("STOLETIYA_ID")) if OS.has_environment("STOLETIYA_ID") else 0)
		return
	if what == "dip":
		_select_armies([])
		map.fit_view()
		var tid := int(OS.get_environment("STOLETIYA_ID")) if OS.has_environment("STOLETIYA_ID") else 0
		if OS.has_environment("STOLETIYA_TAB"):
			nation_tab[tid] = OS.get_environment("STOLETIYA_TAB")
		_open_panel("nation", tid)
		if OS.has_environment("STOLETIYA_SCROLL"):
			for _i in 4:
				await get_tree().process_frame
			side_scroll.scroll_vertical = int(OS.get_environment("STOLETIYA_SCROLL"))
		return
	if what == "build":
		_select_armies([])
		camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
		map.zoom_at(0.5, get_viewport().get_visible_rect().size / 2)
		_open_panel("build")
		return
	if OS.has_environment("STOLETIYA_PENDING"):
		_select_armies([])
		world["pending"].append({"type": OS.get_environment("STOLETIYA_PENDING"), "from": 8, "amount": 120})
		_show_pending()
		return
	if what == "flagsheet":
		# Для проверки: все государственные флаги крупно
		_select_armies([])
		_open_panel("realm")
		_clear(side_body)
		side_title.text = "Флаги стран"
		var g := _grid2()
		for n in world["nations"]:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			h.add_child(FlagRect.new().setup(world, n.id, Vector2(72, 48)))
			var l := UiTheme.label(n.base, 13)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			g.add_child(h)
		side_body.add_child(g)
		return
	if what == "free":
		# Для проверки: ближайший видимый вольный город с ополчением
		_select_armies([])
		_close_side()
		for pp in world["provinces"]:
			if pp.owner < 0 and pp.army > 0 and game.sim.region_visible(pp.id):
				var fcs: Dictionary = world["subs"][pp.city]
				camera.position = Vector2(fcs.x, fcs.y) * WorldGen.CELL
				break
		map._redraw()
		return
	if what == "troopsheet":
		# Для проверки: войска и флот трёх культур
		_select_armies([])
		_open_panel("realm")
		_clear(side_body)
		side_title.text = "Войска и флот культур"
		for nid in world["nations"].size():
			var nn: Dictionary = world["nations"][nid]
			if not PixelTroops.has_art(world, nid):
				continue
			side_body.add_child(UiTheme.group(nn.base))
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 2)
			for kd in ["spear", "bow", "horse", "knight"]:
				var tr := TextureRect.new()
				tr.texture = PixelTroops.frame(world, nid, kd, 0)
				tr.custom_minimum_size = Vector2(92 if kd in ["horse", "knight"] else 64, 74)
				tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				hb.add_child(tr)
			side_body.add_child(hb)
		return
	if what == "gamemenu":
		_select_armies([])
		_show_game_menu()
		return
	if what == "province":
		_select_armies([])
		var si := int(OS.get_environment("STOLETIYA_SUBI")) if OS.has_environment("STOLETIYA_SUBI") else 1
		if OS.has_environment("STOLETIYA_BRANCH"):
			bld_branch = OS.get_environment("STOLETIYA_BRANCH")
		_on_province_clicked(cap, world["provinces"][cap].subs[si], false)
		if OS.has_environment("STOLETIYA_FREE"):
			# проверка рисунков: камера на ближайший вольный город
			var cp: Vector2 = camera.position
			var best := -1
			var bd := INF
			for fp in world["provinces"]:
				if int(fp.owner) < 0 and fp.has("city"):
					var sv := Vector2(world["subs"][fp.city].x, world["subs"][fp.city].y) * WorldGen.CELL
					if sv.distance_to(cp) < bd:
						bd = sv.distance_to(cp)
						best = int(fp.city)
			if best >= 0:
				camera.position = Vector2(world["subs"][best].x, world["subs"][best].y) * WorldGen.CELL
		if OS.has_environment("STOLETIYA_SCROLL"):
			for _i in 4:
				await get_tree().process_frame
			side_scroll.scroll_vertical = int(OS.get_environment("STOLETIYA_SCROLL"))
	elif what == "settings":
		_show_settings()
		if OS.has_environment("STOLETIYA_STAB"):
			settings_ui.show_tab(OS.get_environment("STOLETIYA_STAB"), false)
	elif what == "settings_all":
		# снимки всех разделов настроек за один запуск: /tmp/set_<раздел>.png
		_show_settings()
		await get_tree().create_timer(0.8).timeout
		for t in SettingsUI.TABS:
			settings_ui.show_tab(String(t[0]), false)
			for _i in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("/tmp/set_%s.png" % String(t[0]))
		get_tree().quit()
	elif what == "animdemo":
		await _anim_demo()
	elif what == "playbot":
		await _play_bot()
		get_tree().quit()
	elif what == "gallery":
		await _gallery()
		get_tree().quit()
	elif what == "tabmeasure":
		# какие окна раздвигают боковую панель шире положенного (текст без переноса и т. п.)
		var limit: float = SIDE_W - 36.0
		var foe := -1
		for n in world["nations"]:
			if n.alive and n.id != game.player and game.sim.are_neighbors(game.player, n.id):
				foe = n.id
				break
		var jobs: Array = []
		for k in ["realm", "army", "mobil", "diplomacy", "economy", "overview", "provinces", "fleet", "population", "intel", "notifs", "market", "finance", "estates", "guilds", "stats", "news", "build", "journal"]:
			jobs.append([k, k, -1, ""])
		for t in ["dyn", "succ", "vass", "council", "laws", "unrest"]:
			jobs.append(["court " + t, "court", -1, "court:" + t])
		for t in ["rel", "church", "cul", "edu", "ev"]:
			jobs.append(["faith " + t, "faith", -1, "faith:" + t])
		for t in ["sum", "goods", "charts"]:
			jobs.append(["econ " + t, "economy", -1, "econ:" + t])
		for t in ["rel", "trade", "union", "court", "faith", "spy", "war"]:
			jobs.append(["nation " + t, "nation", foe, "nation:" + t])
		jobs.append(["province", "province", int(world["nations"][game.player].capital), ""])
		jobs.append(["char", "char", int(game.sim.court.ruler_of(game.player).get("id", -1)), ""])
		var vs0: Array = game.sim.court.vassals_of(game.player)
		if not vs0.is_empty():
			jobs.append(["vassal", "vassal", int(vs0[0].id), ""])
		var arms0: Array = game.sim.armies_of(game.player)
		if not arms0.is_empty():
			jobs.append(["army_one", "army_one", int(arms0[0].id), ""])
		var bad := 0
		for j in jobs:
			var tab: String = j[3]
			if tab.begins_with("court:"):
				court_tab = tab.substr(6)
			elif tab.begins_with("faith:"):
				faith_tab = tab.substr(6)
			elif tab.begins_with("econ:"):
				econ_tab = tab.substr(5)
			elif tab.begins_with("nation:"):
				nation_tab[int(j[2])] = tab.substr(7)
			_open_panel(j[1], j[2])
			for _i in 3:
				await get_tree().process_frame
			var mw: float = side_body.get_combined_minimum_size().x
			if mw > limit + 1:
				bad += 1
				# самый глубокий узел, который ещё шире предела
				var culprit: Control = side_body
				var going := true
				while going:
					going = false
					for ch in culprit.get_children():
						if ch is Control and (ch as Control).visible and (ch as Control).get_combined_minimum_size().x > limit + 1:
							culprit = ch
							going = true
							break
				printerr("ШИРОКО ", j[0], ": ", int(mw), " > ", int(limit), " — ", culprit.get_class(), " «", (_bot_text(culprit) if not (culprit is Label) else String((culprit as Label).text)).substr(0, 90), "»")
				var leaves: Array = []
				var st2: Array = [culprit]
				while not st2.is_empty():
					var nd: Node = st2.pop_back()
					for ch in nd.get_children():
						st2.append(ch)
						if ch is Control and (ch as Control).visible and ch.get_child_count() == 0:
							leaves.append([(ch as Control).get_combined_minimum_size().x, ch.get_class(), String(ch.get("text")).substr(0, 70) if ch.get("text") != null else ""])
				leaves.sort_custom(func(x, y): return x[0] > y[0])
				for lv in leaves.slice(0, 3):
					printerr("     лист: ", lv)
				var chain: Array = []
				var nd2: Node = culprit
				for _d in 4:
					var best: Control = null
					for ch in nd2.get_children():
						if ch is Control and (ch as Control).visible and (best == null or (ch as Control).get_combined_minimum_size().x > best.get_combined_minimum_size().x):
							best = ch
					if best == null:
						break
					chain.append("%s %d (своё %d)" % [best.get_class(), best.get_combined_minimum_size().x, best.custom_minimum_size.x])
					nd2 = best
				printerr("     цепочка: ", " → ".join(chain))
		printerr("ШИРИНА ИТОГ: окон ", jobs.size(), ", шире положенного ", bad)
		get_tree().quit()
	elif what == "merged_shot":
		# снимок окна «Держава вошла в состав другой»
		world["pending"].clear()
		dialog.visible = false
		var big2 := -1
		for n in world["nations"]:
			if n.alive and n.id != game.player and game.sim.are_neighbors(game.player, n.id):
				big2 = n.id
				break
		game.sim.court.vassalize(big2, game.player)
	elif what == "tutwar_shot":
		# снимок шага обучения «Объявите войну»: окно страны-цели сразу на вкладке «Война»
		await _start_tutorial()
		var st2: Dictionary = tut._state()
		var tg2 := int(st2.target)
		world["pending"].clear()
		dialog.visible = false
		for i in Tutorial.COURSE.size():
			if String(Tutorial.COURSE[i].wait) == "target":
				st2.step = i
		var tps2: Array = game.sim.provinces_of(tg2)
		map.province_clicked.emit(int(tps2[0].id), int(tps2[0].city), false)
		await get_tree().create_timer(0.6).timeout
		var c2: Dictionary = world["provinces"][int(tps2[0].id)]
		camera.position = Vector2(c2.x, c2.y) * WorldGen.CELL
	elif what == "battleshots":
		# битвы на разной местности и с разным перевесом: /tmp/bt_<n>.png
		world["pending"].clear()
		dialog.visible = false
		var me2 := game.player
		var foe2 := -1
		for n in world["nations"]:
			if n.alive and n.id != me2 and game.sim.are_neighbors(me2, n.id):
				foe2 = n.id
				break
		world["truces"].erase(game.sim.key(me2, foe2))
		world["naps"].erase(game.sim.key(me2, foe2))
		if not game.sim.at_war(me2, foe2):
			game.sim.declare_war(me2, foe2)
		world["pending"].clear()
		dialog.visible = false
		var pcb: Dictionary = world["provinces"][world["nations"][me2]["capital"]]
		var sid: int = int(pcb.subs[1]) if pcb.subs.size() > 1 else int(pcb.city)
		var mk := func(o: int, u: int) -> Dictionary:
			var a2 := {"id": world["next_army"], "owner": o, "units": u, "at": sid, "path": [], "prog": 0.0, "edge": 0.0}
			world["next_army"] += 1
			world["armies"].append(a2)
			game.sim.war.comp(a2)
			return a2
		var aa: Dictionary = mk.call(me2, 14)
		var ff: Dictionary = mk.call(foe2, 11)
		game.sim.war.start_battle(aa, [ff], pcb)
		var bb: Dictionary = game.sim.war.battles()[game.sim.war.battles().size() - 1]
		var sp: Dictionary = world["subs"][sid]
		camera.position = Vector2(sp.x + 0.5, sp.y + 0.2) * WorldGen.CELL
		camera.zoom = Vector2(3.0, 3.0)
		map._redraw()
		var sets := [["plains", "clear", 50.0, 2], ["forest", "rain", 70.0, 9], ["mountains", "snow", 22.0, 14], ["desert", "heat", 88.0, 20], ["swamp", "fog", 40.0, 6], ["taiga", "clear", 60.0, 4]]
		var orig: String = pcb.terrain
		for i in sets.size():
			var st3: Array = sets[i]
			pcb.terrain = st3[0]
			bb.info.weather = st3[1]
			bb.chance = st3[2]
			bb.hours = st3[3]
			map._redraw_dyn()
			for _i in 4:
				await get_tree().process_frame
			await get_tree().create_timer(0.4).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/bt_%d.png" % i)
			printerr("СНИМОК битва ", st3)
		pcb.terrain = orig
	elif what == "mainmenu":
		_show_menu()
		await get_tree().create_timer(2.5).timeout
	elif what == "roadshots":
		# дороги разных уровней, войско «стой» посреди дороги и войско в своей точке земли
		world["pending"].clear()
		dialog.visible = false
		var capr: int = world["nations"][game.player]["capital"]
		var prc: Dictionary = world["provinces"][capr]
		prc.road = 3
		for nq in prc.nb:
			if int(world["provinces"][int(nq)].owner) == game.player:
				world["provinces"][int(nq)].road = 2
				for nq2 in world["provinces"][int(nq)].nb:
					if int(world["provinces"][int(nq2)].owner) == game.player and int(world["provinces"][int(nq2)].get("road", 0)) == 0:
						world["provinces"][int(nq2)].road = 1
		world["road_ver"] = int(world.get("road_ver", 0)) + 1
		var arms3: Array = game.sim.armies_of(game.player)
		var a1: Dictionary = arms3[0]
		var far := -1
		var fd := 0.0
		for pp in game.sim.provinces_of(game.player):
			var dd: float = Vector2(pp.x, pp.y).distance_to(Vector2(prc.x, prc.y))
			if dd > fd:
				fd = dd
				far = int(pp.city)
		a1.at = prc.city
		a1.path = []
		game.sim.order_move(a1, far)
		var ms := 0
		while ms < 40 and (a1.path.is_empty() or float(a1.prog) < float(a1.edge) * 0.5 or ms < 4):
			game.sim._move_armies()
			ms += 1
		_halt([a1.id])
		var halted_at := map.army_pos(a1)
		var csr: Dictionary = world["subs"][prc.city]
		var cpos := Vector2(csr.x + 0.5, csr.y + 0.5) * WorldGen.CELL
		camera.position = cpos
		camera.zoom = Vector2(2.6, 2.6)
		if arms3.size() > 1:
			var a2: Dictionary = arms3[1]
			a2.path = []
			a2.at = prc.city
			a2.spot = [cpos.x + 14.0, cpos.y + 9.0]
		map._redraw()
		for _i in 6:
			await get_tree().process_frame
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/rd_map.png")
		printerr("СТОЙ: армия ", a1.id, " путь ", a1.path.size(), " ход ", a1.prog, "/", a1.edge, " стоит в ", halted_at, " после часа ", map.army_pos(a1))
		for i in 5:
			game.sim._move_armies()
		printerr("СТОЙ после 5 часов: ", map.army_pos(a1), " ход ", a1.prog)
		_open_panel("province", capr)
		for _i in 4:
			await get_tree().process_frame
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/rd_panel.png")
	elif what == "zoomshots":
		# города и войска при разном приближении: на экране должны быть одного размера
		world["pending"].clear()
		dialog.visible = false
		var capz: int = world["nations"][game.player]["capital"]
		var csz: Dictionary = world["subs"][world["provinces"][capz].city]
		for zz in [1.4, 2.2, 3.5, 6.0]:
			camera.position = Vector2(csz.x + 0.5, csz.y + 0.5) * WorldGen.CELL
			camera.zoom = Vector2(zz, zz)
			map._redraw()
			for _i in 4:
				await get_tree().process_frame
			await get_tree().create_timer(0.5).timeout
			get_viewport().get_texture().get_image().save_png("/tmp/zs_%s.png" % str(zz))
			printerr("СНИМОК приближение ", zz)
		# плавное приближение колесом: сколько стоит перерисовка городов за кадр
		map.bench.clear()
		for i in 60:
			map._zoom_light(1.02 if i < 30 else 0.98, get_viewport().get_visible_rect().size / 2)
			await get_tree().process_frame
		var bs0: Array = map.bench.get("settle_us", [0, 0])
		printerr("ГОРОДА за кадр: ", bs0[0], " перерисовок, в среднем ", int(bs0[1] / maxf(1, bs0[0])), " мкс")
	elif what == "tutwalk":
		await _tut_walk()
		get_tree().quit()
	elif what == "gameover":
		# страна игрока пала: что видит игрок и не ломается ли игра, если окно закрыть
		var foe := -1
		for n in world["nations"]:
			if n.alive and n.id != game.player and game.sim.are_neighbors(game.player, n.id):
				foe = n.id
				break
		for p in game.sim.provinces_of(game.player):
			game.sim.capture(int(p.id), foe, true)
		await get_tree().process_frame
		printerr("ПАЛА: окно ", dialog.visible, " ", _bot_text(dialog_box).substr(0, 120))
		dialog.visible = false
		for i in 24 * 60:
			game._advance_hour()
		for k in ["realm", "army", "economy", "diplomacy", "provinces", "court", "faith", "market"]:
			_open_panel(k)
			await get_tree().process_frame
		printerr("ПАЛА: дальше без ошибок?")
	elif what == "merged":
		# страна игрока вошла в состав другой (присяга по миру, уния по праву на трон)
		var big := -1
		for n in world["nations"]:
			if n.alive and n.id != game.player and game.sim.are_neighbors(game.player, n.id):
				big = n.id
				break
		game.sim.court.vassalize(big, game.player)
		await get_tree().process_frame
		printerr("ПРИСЯГА: окно ", dialog.visible, " ", _bot_text(dialog_box).substr(0, 200), " игрок ", game.player, " жив ", world["nations"][game.player].alive)
		var bs: Array = []
		_collect_buttons(dialog_box, bs)
		for b in bs:
			if String(b.text).begins_with("Играть за"):
				b.pressed.emit()
		await get_tree().process_frame
		printerr("ПРИСЯГА: теперь игрок ", game.player, " ", world["nations"][game.player].name, " жив ", world["nations"][game.player].alive, " окно ", dialog.visible)
		game.paused = false
		for i in 24 * 60:
			game._advance_hour()
		for k in ["realm", "army", "economy", "diplomacy", "provinces", "court"]:
			_open_panel(k)
			await get_tree().process_frame
		printerr("ПРИСЯГА: дальше без ошибок?")
	elif what == "zoomtest":
		# плавное приближение: колёсико трижды, ждём, смотрим масштаб
		_close_side()
		var z0 := camera.zoom.x
		var mid := get_viewport().get_visible_rect().size / 2.0
		for i in 3:
			map._wheel(MapView.zoom_step, mid)
		await get_tree().create_timer(1.2).timeout
		printerr("ПРИБЛИЖЕНИЕ %.3f → %.3f (ждали %.3f)" % [z0, camera.zoom.x, z0 * pow(MapView.zoom_step, 3)])
	elif what == "autosave":
		# автосохранение: три месяца игры, файл обновился и читается, дата совпадает
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		var worst := 0
		for i in 24 * 30 * 3 + 30:
			var t0 := Time.get_ticks_usec()
			game._advance_hour()
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			world["pending"].clear()
			dialog.visible = false
		_save_wait()
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var ok := f != null
		var d = JSON.parse_string(f.get_as_text()) if ok else null
		printerr("АВТОСОХРАНЕНИЕ ", "есть" if ok else "НЕТ", " дата ", d.date if d is Dictionary else "?", " игра ", [game.year, game.month, game.day], " худший час %.0f мс" % (worst / 1000.0))
		get_tree().quit()
	elif what == "economy" and OS.has_environment("STOLETIYA_ETAB"):
		econ_tab = OS.get_environment("STOLETIYA_ETAB")
		_open_panel("economy")
	elif what == "faith":
		if OS.has_environment("STOLETIYA_FTAB"):
			faith_tab = OS.get_environment("STOLETIYA_FTAB")
		_open_panel("faith")
	elif what == "char":
		_select_armies([])
		_open_panel("char", int(game.sim.court.ct(world["nations"][game.player]).ruler))
	elif what == "vassal":
		_select_armies([])
		var vv: Array = game.sim.court.vassals_of(game.player)
		_open_panel("vassal", int(vv[0].id) if vv.size() > 0 else -1)
	elif what != "":
		if OS.has_environment("STOLETIYA_CTAB"):
			court_tab = OS.get_environment("STOLETIYA_CTAB")
		_open_panel(what)
		if OS.has_environment("STOLETIYA_SCROLL"):
			for _i in 4:
				await get_tree().process_frame
			side_scroll.scroll_vertical = int(OS.get_environment("STOLETIYA_SCROLL"))


var _tip: PanelContainer
var _tip_l: RichTextLabel
var _mouse_ms := 0
var _tip_key := ""


var fullscreen := true


## Полный экран или обычное окно на весь экран
func _apply_window() -> void:
	if OS.has_environment("STOLETIYA_TEST"):
		return
	var w := get_window()
	if fullscreen:
		w.mode = Window.MODE_FULLSCREEN
	else:
		if w.mode != Window.MODE_WINDOWED:
			w.mode = Window.MODE_WINDOWED
		# окно выбранного размера посреди экрана (не больше самого экрана)
		var scr := DisplayServer.screen_get_usable_rect(w.current_screen)
		var sz := Vector2i(mini(win_size.x, scr.size.x), mini(win_size.y, scr.size.y))
		w.size = sz
		w.position = scr.position + (scr.size - sz) / 2


## Кадры: вертикальная синхронизация, предел кадров, счётчик в углу
func _apply_video() -> void:
	if not OS.has_environment("STOLETIYA_TEST"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_cap
	if fps_lbl:
		fps_lbl.visible = show_fps


## Звук идёт по трём шинам: общая (Master), музыка (Music) и звуки (Sfx)
func _setup_buses() -> void:
	for nm in ["Music", "Sfx"]:
		if AudioServer.get_bus_index(nm) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Master")


func _apply_sound() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	var si := AudioServer.get_bus_index("Sfx")
	if si >= 0:
		AudioServer.set_bus_volume_db(si, linear_to_db(maxf(sfx_volume, 0.0001)))
		AudioServer.set_bus_mute(si, sfx_volume <= 0.001)


## Сбросить раздел настроек как было в начале
func prefs_reset(tab: String) -> void:
	match tab:
		"screen":
			if not fullscreen:
				_toggle_fullscreen()
			win_size = Vector2i(1600, 900)
			vsync = true
			fps_cap = 0
			show_fps = false
			ui_scale = 1.0
			_apply_scale()
			_apply_video()
		"map":
			MapView.smooth_zoom = true
			MapView.zoom_step = 1.15
			MapView.pan_k = 1.0
			MapView.edge_pan = false
			MapView.bright = 1.0
			MapView.troop_anim = true
			MapView.troop_style = "chips"
			cam_glide = true
			if map:
				map.set_detail(true)
				for k in MapView.LAYERS:
					map.set_layer(k, k != "routes")
				map.apply_prefs()
		"sound":
			master_volume = 1.0
			sfx_volume = 0.8
			mute_unfocused = true
			if music:
				music.set_volume(0.6)
				music.set_muted(false)
			_apply_sound()
		"ui":
			UiAnim.speed = 1.0
			help_delay = 330
			toast_time = 4.0
			show_hint = true
		"game":
			autosave_months = 1
			start_speed = 1
			autopause = {"war": true, "dynasty": true, "politics": false, "econ": false, "dip": false, "religion": false, "people": false, "trade": false, "region": false}
		"keys":
			keys = KEY_DEFAULTS.duplicate()
			if map:
				map.wasd = false
	_settings_save()


func _restart_tutorial() -> void:
	dialog.visible = false
	_key_wait = ""
	_close_side()
	tut.restart()


func _on_settings_closed() -> void:
	_update_hud()


func _toggle_fullscreen() -> void:
	fullscreen = not fullscreen
	_apply_window()
	_settings_save()


func _input(event: InputEvent) -> void:
	# F11 или Alt+Enter — полный экран
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
		# F10 — настройки из любого места игры
		if event.keycode == KEY_F10 and settings_ui:
			if settings_ui.visible:
				settings_ui.hide_settings()
			else:
				_show_settings()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		_mouse_ms = Time.get_ticks_msec()
		if _tip and _tip.visible:
			_tip.visible = false


## Подсказка над областью: владелец, кто держит, разрушения, люди, хозяйство, гарнизон, резерв, восстановление
func _update_tip() -> void:
	if not map or not game or mode != "play" or dialog.visible:
		if _tip:
			_tip.visible = false
		return
	var now := Time.get_ticks_msec()
	# мышь ещё ни разу не двигалась в окне или ушла за окно — подсказки нет (иначе она висела в углу экрана)
	var over_map: bool = _mouse_ms > 0 and map.hover_ms >= _mouse_ms - 3
	if not over_map or now - _mouse_ms < 450 or map._dragging:
		return
	var pid: int = map.province_at_screen(map.hover_pos)
	if pid < 0 or not map._explored(pid):
		return
	var sid: int = map.sub_at_screen(map.hover_pos)
	# над войском: список отрядов, что стоят здесь
	var tk: Dictionary = map.token_at(map.hover_pos)
	var stack_ids: Array = []
	if not tk.is_empty() and tk.kind == "army":
		stack_ids = map.stack_of(int(tk.id))
	var key := "%d:%d:%d:%s" % [pid, sid, int(world.get("turn", 0)), str(stack_ids)]
	if _tip and _tip.visible and key == _tip_key:
		return
	_tip_key = key
	if not _tip:
		_tip = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.06, 0.94)
		sb.border_color = Color("#c9a24a")
		sb.set_border_width_all(1)
		sb.set_content_margin_all(8)
		_tip.add_theme_stylebox_override("panel", sb)
		_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_l = RichTextLabel.new()
		_tip_l.bbcode_enabled = true
		_tip_l.fit_content = true
		_tip_l.scroll_active = false
		_tip_l.custom_minimum_size = Vector2(250, 0)
		_tip_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_l.add_theme_font_size_override("normal_font_size", 13)
		_tip.add_child(_tip_l)
		ui.add_child(_tip)
	var p: Dictionary = world["provinces"][pid]
	var sim := game.sim
	var oc = sim.occup
	var lines: Array = []
	if not stack_ids.is_empty():
		var a0: Dictionary = sim.army_by_id(int(stack_ids[0]))
		var mine0: bool = not a0.is_empty() and int(a0.owner) == game.player
		lines.append("[b][color=#f5c518]Отряды здесь: %d[/color][/b]" % stack_ids.size())
		var tot := 0
		for aid in stack_ids:
			var a: Dictionary = sim.army_by_id(int(aid))
			if a.is_empty():
				continue
			tot += int(a.units)
			var gn := ""
			if int(a.get("gen", -1)) >= 0:
				var gc: Dictionary = sim.court.ch(int(a.gen))
				if not gc.is_empty():
					gn = sim.court.full_name(gc)
			var kinds := {"sword": "мечники", "spear": "копейщики", "bow": "лучники", "xbow": "арбалетчики", "horse": "конница", "knight": "рыцари"}
			var kd: String = kinds.get(sim.war.main_kind(a), "")
			lines.append("• Армия %d — %d тыс.%s%s" % [int(a.id), int(a.units), (", " + kd) if kd != "" else "", (" · " + gn) if gn != "" else ""])
		lines.append("Всего: %d тыс." % tot)
		if mine0 and stack_ids.size() > 1:
			lines.append("[color=#b8ad8e]Нажмите на отряд, чтобы выбрать его. Двойной щелчок выбирает все. Выбранные можно объединить или отправить вместе.[/color]")
		_tip_l.text = "\n".join(lines)
		_tip.reset_size()
		var vs0 := get_viewport().get_visible_rect().size
		var pos0: Vector2 = map.hover_pos + Vector2(18, 18)
		if pos0.x + 270 > vs0.x:
			pos0.x = map.hover_pos.x - 280
		if pos0.y + _tip.size.y > vs0.y - 60:
			pos0.y = vs0.y - 60 - _tip.size.y
		_tip.position = pos0
		_tip.visible = true
		return
	lines.append("[b][color=#f5c518]%s[/color][/b]" % p.name)
	if sid >= 0 and world["subs"][sid].region == pid:
		var sb2: Dictionary = world["subs"][sid]
		var kn := {"city": "главный город", "town": "посёлок", "village": "деревня"}
		lines.append("%s — %s" % [sb2.name, kn[sb2.kind]])
		var so: int = oc.sub_owner(sb2)
		if so != int(p.owner) and so >= 0:
			lines.append("поселение принадлежит: %s" % world["nations"][so].base)
	var vis: bool = map._vis(pid)
	var o: int = map._owner_of(pid)
	lines.append("Владелец: %s" % (world["nations"][o].name if o >= 0 else "вольные племена"))
	if vis and o >= 0:
		var ctrl: int = oc.controller(p)
		lines.append("Военный контроль: %s · %s" % [world["nations"][ctrl].base if ctrl >= 0 else "—", oc.status(p)])
		var lost: float = oc.control_lost(p)
		if lost > 0.0:
			lines.append("Под чужим контролем: %d%%" % int(lost * 100))
		var dm: float = maxf(oc.damage(p), sim.region_ruin(p))
		lines.append("Разрушения: %d%%%s" % [int(dm * 100), " · идёт восстановление (%d мес.)" % int(p.rebuild) if int(p.get("rebuild", 0)) > 0 else ""])
		lines.append("Население: %d тыс. · развитие %d" % [int(p.pop * 100 / 1000), int(p.dev)])
		lines.append("Гарнизон: %s · ополчение %.1f тыс." % ["нет" if int(p.army) <= 0 else "%d тыс." % int(p.army), sim.city_militia(p)])
		if o == game.player:
			lines.append("Резерв: можно призвать %d тыс. (призвано %.1f)" % [int(sim.mobil.available(p)), sim.mobil.drawn(p)])
		var occ: int = oc.occupied_by(p)
		if occ >= 0:
			lines.append("Сопротивление: %d из 100" % int(p.get("resist", 0.0)))
	elif not vis:
		lines.append("[color=#9a8f7f]Сведения устарели: нет разведки[/color]")
	_tip_l.text = "\n".join(lines)
	_tip.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var pos: Vector2 = map.hover_pos + Vector2(18, 18)
	if pos.x + 270 > vs.x:
		pos.x = map.hover_pos.x - 280
	if pos.y + _tip.size.y > vs.y - 60:
		pos.y = vs.y - 60 - _tip.size.y
	_tip.position = pos
	_tip.visible = true


## Проверка: открыть все разделы, вкладки, режимы карты, окна; сохранить и загрузить (STOLETIYA_PANEL=all)
func _test_all() -> void:
	var me := game.player
	var sim := game.sim
	game.paused = true
	var step := func(name: String) -> void:
		printerr("ПРОВЕРКА ", name)
	for i in 24 * 30 * 14:
		game._advance_hour()
	world["pending"].clear()
	var foe := -1
	for n in world["nations"]:
		if n.alive and n.id != me and sim.are_neighbors(me, n.id):
			foe = n.id
			break
	world["truces"].clear()
	world["naps"].clear()
	world["allies"].clear()
	if foe >= 0 and not sim.at_war(me, foe):
		sim.declare_war(me, foe)
	world["nations"][me].gold = 5000.0
	sim.mobil.mobilize_all(me, 20)
	for i in 24 * 20:
		game._advance_hour()
	world["pending"].clear()
	dialog.visible = false
	for k in ["realm", "army", "mobil", "diplomacy", "economy", "overview", "provinces", "fleet", "population", "intel", "notifs", "market", "finance", "estates", "guilds", "stats", "news", "build", "journal"]:
		step.call(k)
		_open_panel(k)
		await get_tree().process_frame
	for t in ["dyn", "succ", "vass", "council", "laws", "unrest"]:
		step.call("court " + t)
		court_tab = t
		_open_panel("court")
		await get_tree().process_frame
	for t in ["rel", "church", "cul", "edu", "ev"]:
		step.call("faith " + t)
		faith_tab = t
		_open_panel("faith")
		await get_tree().process_frame
	for t in ["sum", "goods", "charts"]:
		step.call("econ " + t)
		econ_tab = t
		_open_panel("economy")
		await get_tree().process_frame
	for nid in [foe, (foe + 1) % world["nations"].size(), me]:
		if nid < 0 or not world["nations"][nid].alive:
			continue
		for t in ["rel", "trade", "union", "court", "faith", "spy", "war"]:
			step.call("nation %d %s" % [nid, t])
			nation_tab[nid] = t
			_open_panel("nation", nid)
			await get_tree().process_frame
		step.call("history %d" % nid)
		_open_panel("history", nid)
		await get_tree().process_frame
	var r: Dictionary = sim.court.ruler_of(me)
	if not r.is_empty():
		step.call("char")
		_open_panel("char", int(r.id))
		await get_tree().process_frame
	var vs: Array = sim.court.vassals_of(me)
	if vs.size() > 0:
		step.call("vassal")
		_open_panel("vassal", int(vs[0].id))
		await get_tree().process_frame
	for p in world["provinces"].slice(0, world["provinces"].size(), 9):
		step.call("province %d" % p.id)
		_open_panel("province", p.id)
		await get_tree().process_frame
	var arms: Array = sim.armies_of(me)
	if arms.size() > 0:
		step.call("army_one")
		_select_armies([arms[0].id])
		await get_tree().process_frame
		if arms.size() > 1:
			step.call("army_group")
			_select_armies(arms.map(func(a): return a.id))
			await get_tree().process_frame
		_select_armies([])
	for m in MapView.MODES:
		step.call("mode " + String(m[0]))
		_set_map_mode(String(m[0]))
		await get_tree().process_frame
	_set_map_mode("")
	if foe >= 0 and sim.at_war(me, foe):
		step.call("peace dialog")
		_peace_dialog(foe)
		await get_tree().process_frame
		dialog.visible = false
	step.call("settings")
	_show_settings()
	await get_tree().process_frame
	dialog.visible = false
	step.call("game menu")
	_show_game_menu()
	await get_tree().process_frame
	dialog.visible = false
	step.call("pending")
	_show_pending()
	await get_tree().process_frame
	dialog.visible = false
	step.call("save")
	_save_game()
	step.call("load")
	_load_game()
	await get_tree().process_frame
	for i in 24 * 40:
		game._advance_hour()
	step.call("после загрузки — месяц игры")
	_open_panel("overview")
	await get_tree().process_frame
	printerr("ПРОВЕРКА ВСЁ")
	get_tree().quit()


var _voice: AudioStreamPlayer


## Правитель приветствует: «Привет» (sfx/greet.mp3) — у каждого свой голос:
## у мужчин ниже, у женщин выше, у стариков ниже и медленнее, у юных выше; плюс личная черта по номеру
func _greet(c: Dictionary) -> void:
	if c.is_empty() or (music and (music.muted or music.volume <= 0.001)):
		return
	if not _voice:
		_voice = AudioStreamPlayer.new()
		_voice.bus = "Sfx" if AudioServer.get_bus_index("Sfx") >= 0 else "Master"
		if ResourceLoader.exists("res://sfx/greet.mp3"):
			_voice.stream = load("res://sfx/greet.mp3")
		add_child(_voice)
	if not _voice.stream:
		return
	var age: int = game.sim.court.age(c)
	var p := 1.16 if c.get("female", false) else 0.88
	if age >= 60:
		p -= 0.07
	elif age < 22:
		p += 0.06
	var h := int(c.get("id", 0)) * 2654435761 % 1000
	p += (float(h) / 1000.0 - 0.5) * 0.16
	_voice.pitch_scale = clampf(p, 0.7, 1.35)
	_voice.volume_db = 2.0
	_voice.play()


func _process(delta: float) -> void:
	_update_tip()
	_help_tick()
	_menu_tick(delta)
	if atmo and camera:
		var am := atmo.material as ShaderMaterial
		var vs := get_viewport().get_visible_rect().size
		am.set_shader_parameter("close", smoothstep(1.8, 6.5, camera.zoom.x))
		am.set_shader_parameter("aspect", vs.x / maxf(1.0, vs.y))
	if game and mode == "play" and not dialog.visible:
		game.tick(delta)
	# Музыка следует за делами страны: война — боевая пьеса, мир — мирные
	_music_t -= delta
	if music and _music_t <= 0.0:
		_music_t = 1.0
		var war: bool = mode == "play" and game and not game.sim.enemies_of(game.player).is_empty()
		# главное меню и выбор страны — своя тема; в игре — мирная или военная музыка
		music.play_mood(("war" if war else "peace") if mode == "play" else "menu")
		if sfx and mode == "play" and game and game.player >= 0:
			sfx.watch(game.sim, game.player)
	if _toast_t > 0:
		_toast_t -= delta
		if _toast_t <= 0:
			UiAnim.fade_out(toast_pill, 0.35)
	# подсказка над картой: видна, когда есть текст (и не выключена в настройках)
	if hint_pill:
		var ht := hint_lbl.text if show_hint else ""
		if ht != _hint_last:
			_hint_last = ht
			if ht != "":
				_fit_pill(hint_pill, hint_lbl, 700.0)
			if ht == "":
				UiAnim.fade_out(hint_pill, 0.18)
			else:
				UiAnim.stop(hint_pill, "tw_f")
				hint_pill.visible = true
				UiAnim.fade_in(hint_pill, 0.22)
	# счётчик кадров
	if fps_lbl and fps_lbl.visible:
		_fps_t -= delta
		if _fps_t <= 0.0:
			_fps_t = 0.5
			fps_lbl.text = "%d кадр/с" % Engine.get_frames_per_second()


# ---------- Мир ----------

func _new_world(seed_value: int, key: String, save: Dictionary = {}) -> void:
	var gen := WorldGen.new()
	world = gen.generate(seed_value, key)
	game = Game.new(world, WorldPreset.START_YEAR if key == WorldPreset.KEY else 1000 + (seed_value % 6) * 100)
	game.sim.init_state()
	if not save.is_empty():
		game.sim.apply_save(save)
		game.player = int(save.player)
		game.year = int(save.date[0])
		game.month = int(save.date[1])
		game.day = int(save.date[2])
		game.hour = int(save.date[3])
		game.sim.update_vis()
	# торговые пути считаются при загрузке мира, а не посреди игры: иначе первый месяц подвисает
	if game.sim.routes.is_empty():
		game.sim.refresh_routes()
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
	map.load_layers()
	_region_names.clear()
	_log_seen = -1
	notifs.clear()


# ---------- Интерфейс: каркас ----------

## Режимы карты: столбик кнопок слева и подпись к режиму внизу
func _build_mode_bar() -> void:
	for md in MapView.MODES:
		var key: String = md[0]
		var b := _round_btn("", "", func(): pass, false, 30)
		b.icon = PixelIcons.tex(md[2])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 16)
		b.remove_theme_color_override("icon_normal_color")
		b.remove_theme_color_override("icon_hover_color")
		b.tooltip_text = "Карта: " + String(md[1]).to_lower()
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.pressed.connect(func():
			_set_map_mode(key)
			_settings_save())
		mode_box.add_child(b)
		mode_btns[key] = b
	mode_legend = PanelContainer.new()
	mode_legend.add_theme_stylebox_override("panel", UiTheme.card_skin())
	mode_legend.anchor_top = 1.0
	mode_legend.anchor_bottom = 1.0
	mode_legend.offset_left = 190
	mode_legend.offset_top = -200
	mode_legend.offset_bottom = -54
	mode_legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	mode_legend.visible = false
	ui.add_child(mode_legend)
	mode_legend_box = VBoxContainer.new()
	mode_legend_box.custom_minimum_size = Vector2(190, 0)
	mode_legend_box.add_theme_constant_override("separation", 2)
	mode_legend.add_child(mode_legend_box)
	_mark_mode_btns()


func _mark_mode_btns() -> void:
	var mm: String = map.map_mode if map else ""
	for k in mode_btns:
		var b: Button = mode_btns[k]
		b.modulate = Color(1, 1, 1) if k == mm else Color(0.62, 0.6, 0.56)


func _set_map_mode(m: String) -> void:
	map.set_mode(m)
	_mark_mode_btns()
	_clear(mode_legend_box)
	mode_legend.visible = m != ""
	if m == "":
		return
	var title := ""
	for md in MapView.MODES:
		if md[0] == m:
			title = md[1]
	mode_legend_box.add_child(UiTheme.label(title, 15, Color("#ffd84a")))
	for it in map.mode_legend():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var cr := ColorRect.new()
		var c: Color = it[0]
		c.a = 1.0
		cr.color = c
		cr.custom_minimum_size = Vector2(14, 14)
		cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cr)
		h.add_child(UiTheme.label(String(it[1]), 13))
		mode_legend_box.add_child(h)
	if m == "trade":
		mode_legend_box.add_child(UiTheme.label("Линии — торговые пути", 12, UiTheme.MUTED))


func _build_ui() -> void:
	# Атмосфера: слой между картой и интерфейсом
	var al := CanvasLayer.new()
	al.layer = 1
	add_child(al)
	atmo = ColorRect.new()
	atmo.set_anchors_preset(Control.PRESET_FULL_RECT)
	atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var am := ShaderMaterial.new()
	am.shader = load("res://scripts/atmosphere.gdshader")
	atmo.material = am
	al.add_child(atmo)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UiTheme.make()
	# Пиксельные рамки остаются чёткими, без размытия
	# Рамки и кнопки — гладкая рисованная графика; пиксельные значки задают себе NEAREST сами
	ui.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.add_child(ui)

	_build_shell()
	_build_mode_bar()

	# окно раздела открывается слева, рядом со столбиком меню
	side = PanelContainer.new()
	side.anchor_left = 0.0
	side.anchor_right = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = 56
	side.offset_top = 52
	side.offset_right = 56 + SIDE_W
	side.offset_bottom = -50
	side.visible = false
	ui.add_child(side)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	side.add_child(sv)
	var head := HBoxContainer.new()
	sv.add_child(head)
	side_back = Button.new()
	side_back.text = "←"
	side_back.tooltip_text = "Назад (Esc)"
	side_back.custom_minimum_size = Vector2(40, 34)
	side_back.add_theme_font_size_override("font_size", UiTheme.fs(20))
	side_back.pressed.connect(_side_back)
	head.add_child(side_back)
	side_emblem = TextureRect.new()
	side_emblem.custom_minimum_size = Vector2(40, 40)
	side_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	side_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	side_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	side_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(side_emblem)
	side_title = UiTheme.label("", 18)
	side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	side_body.add_theme_constant_override("separation", 10)
	side_scroll.add_child(side_body)

	# Подсказка над картой: тёмная «таблетка» с золотой каймой, читается на любой местности
	hint_pill = PanelContainer.new()
	hint_pill.add_theme_stylebox_override("panel", _pill_style(Color(0.02, 0.04, 0.10, 0.82), 0.55))
	hint_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_pill.offset_top = 62
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.visible = false
	ui.add_child(hint_pill)
	hint_lbl = UiTheme.label("", 15, Color("#ffe08a"))
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint_lbl.custom_minimum_size = Vector2(0, 0)
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.add_child(hint_lbl)
	# Короткие сообщения: такая же «таблетка» внизу, выезжает снизу и тает
	toast_pill = PanelContainer.new()
	toast_pill.add_theme_stylebox_override("panel", _pill_style(Color(0.03, 0.06, 0.15, 0.94), 0.85))
	toast_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_pill.offset_bottom = -62
	toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_pill.visible = false
	ui.add_child(toast_pill)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_pill.add_child(th)
	var tic := TextureRect.new()
	tic.texture = UiTheme.tex("v2_ic_bell")
	tic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tic.custom_minimum_size = Vector2(20, 20)
	tic.modulate = Color("#f2c66a")
	tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(tic)
	toast_lbl = UiTheme.label("", 15)
	toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(toast_lbl)

	menu = _overlay()
	menu_box = menu.get_meta("box")
	_menu_decor(menu)
	dialog = _overlay()
	dialog_box = dialog.get_meta("box")
	dialog.visible = false
	dialog.visibility_changed.connect(_on_dialog_vis)
	tut = Tutorial.new().setup(self)
	ui.add_child(tut)
	ui.move_child(tut, dialog.get_index())
	settings_ui = SettingsUI.new().setup(self)
	ui.add_child(settings_ui)
	# счётчик кадров в правом верхнем углу
	fps_lbl = UiTheme.label("", 13, Color("#9fe0a0"))
	fps_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fps_lbl.offset_left = -120
	fps_lbl.offset_right = -14
	fps_lbl.offset_top = 56
	fps_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_lbl.add_theme_constant_override("outline_size", 5)
	fps_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	fps_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_lbl.visible = show_fps
	ui.add_child(fps_lbl)


## Шторка: экран темнеет и плавно открывается (вход в игру, выход в меню)
func _curtain_out() -> void:
	if not UiAnim.on():
		return
	if curtain == null:
		var cl := CanvasLayer.new()
		cl.layer = 20
		add_child(cl)
		curtain = ColorRect.new()
		curtain.color = Color(0.01, 0.01, 0.02, 1.0)
		curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
		curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(curtain)
	curtain.visible = true
	curtain.modulate.a = 1.0
	var t := UiAnim.tw(curtain, "tw_f")
	t.tween_interval(UiAnim.dur(0.08))
	t.tween_property(curtain, "modulate:a", 0.0, UiAnim.dur(0.6)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): curtain.visible = false)


## «Таблетка» по размеру текста: короткий — одной строкой, длинный — переносится по ширине
func _fit_pill(pill: PanelContainer, lbl: Label, maxw: float) -> void:
	var f := lbl.get_theme_font("font")
	var fsz := lbl.get_theme_font_size("font_size")
	var w := f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	if w <= maxw:
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.custom_minimum_size.x = 0
	else:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		lbl.custom_minimum_size.x = maxw
	pill.reset_size()
	pill.call_deferred("reset_size")


## Фон «таблетки»: скруглённый, с тонкой золотой каймой и мягкой тенью
func _pill_style(bg: Color, border_a: float) -> StyleBoxFlat:
	var st := UiTheme.box(bg, Color(1.0, 0.82, 0.32, border_a), 1, 20, 9)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.shadow_color = Color(0, 0, 0, 0.4)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0, 2)
	return st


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
	mp.custom_minimum_size = Vector2(480, 0)
	center.add_child(mp)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	mp.add_child(box)
	o.set_meta("box", box)
	return o


func toast(text: String) -> void:
	toast_lbl.text = text
	var was := toast_pill.visible and _toast_t > 0.4
	# окошко обучения внизу — сообщение встаёт над ним, а не под ним
	var lift := 0.0
	if tut and tut.visible:
		lift = tut.size.y + 10.0
	toast_pill.offset_bottom = -62.0 - lift
	_fit_pill(toast_pill, toast_lbl, 640.0)
	UiAnim.stop(toast_pill, "tw_f")
	toast_pill.visible = true
	toast_pill.modulate.a = 1.0
	_toast_t = toast_time
	if was:
		UiAnim.bump(toast_pill, 1.05)
	else:
		UiAnim.slide_in(toast_pill, Vector2(0, 18), 0.26)


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _btn(text: String, cb: Callable, primary := false, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.disabled = disabled
	if disabled:
		b.tooltip_text = "Сейчас недоступно."
		b.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
	else:
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.autowrap_mode = TextServer.AUTOWRAP_WORD
	b.pressed.connect(cb)
	if primary:
		UiTheme.primary(b)
	return b


func _danger(b: Button) -> Button:
	b.add_theme_color_override("font_color", Color("#ff8a7a"))
	b.add_theme_stylebox_override("normal", UiTheme.btn_skin("normal", Color(1.0, 0.62, 0.55)))
	return b


func _note(text: String, color := UiTheme.MUTED) -> Label:
	var short := _short(text)
	var l := UiTheme.label(short, 13, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	if short != text:
		# остальное — по наведению, в окошке с прокруткой
		l.text = short + "  ⓘ"
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.mouse_default_cursor_shape = Control.CURSOR_HELP
		_help_attach(l, text)
	return l


## Первая фраза длинного пояснения (не длиннее ~90 знаков)
func _short(text: String) -> String:
	if text.length() <= 110:
		return text
	var best := -1
	for sep in [". ", ": ", "; ", " — "]:
		var i := text.find(sep)
		if i >= 25 and i <= 100 and (best < 0 or i < best):
			best = i + (1 if sep == ". " else 0)
	if best < 0:
		var cut := text.substr(0, 90)
		var sp := cut.rfind(" ")
		return (cut.substr(0, sp) if sp > 40 else cut) + "…"
	return text.substr(0, best).strip_edges()


# ---------- Подсказки «?» ----------
# Навёл на «?» (или на сокращённый текст) — через треть секунды окошко с пояснением.
# Пока курсор над значком или над окошком, оно не исчезает, его можно листать колесиком.
# Увёл курсор — окошко прячется.

var _help_hold := false     # для показа в видео: окошко не прячется само
var _help_pop: PanelContainer
var _help_txt: RichTextLabel
var _help_scroll: ScrollContainer
var _help_owner: Control
var _help_want: Control
var _help_at := 0


func _help_btn(text: String) -> Button:
	var b := Button.new()
	b.text = "?"
	b.custom_minimum_size = Vector2(22, 22)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", UiTheme.fs(13))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.13, 0.2)
	st.border_color = Color("#d9b84a")
	st.set_border_width_all(1)
	st.set_corner_radius_all(11)
	var sh := st.duplicate()
	sh.bg_color = Color(0.2, 0.24, 0.34)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	b.add_theme_color_override("font_color", Color("#f2c66a"))
	b.mouse_default_cursor_shape = Control.CURSOR_HELP
	_help_attach(b, text)
	return b


func _help_attach(c: Control, text: String) -> void:
	c.set_meta("help", text)
	c.mouse_entered.connect(func():
		_help_want = c
		_help_at = Time.get_ticks_msec())


func _help_hide() -> void:
	if _help_pop:
		_help_pop.visible = false
	_help_owner = null
	_help_want = null


func _help_show(c: Control) -> void:
	if not _help_pop:
		_help_pop = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.07, 0.12, 0.97)
		sb.border_color = Color("#d9b84a")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(10)
		_help_pop.add_theme_stylebox_override("panel", sb)
		_help_pop.z_index = 50
		_help_scroll = ScrollContainer.new()
		_help_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_help_pop.add_child(_help_scroll)
		_help_txt = RichTextLabel.new()
		_help_txt.bbcode_enabled = true
		_help_txt.fit_content = true
		_help_txt.scroll_active = false
		_help_txt.custom_minimum_size = Vector2(320, 0)
		_help_txt.add_theme_font_size_override("normal_font_size", UiTheme.fs(14))
		_help_txt.mouse_filter = Control.MOUSE_FILTER_PASS
		_help_scroll.add_child(_help_txt)
		ui.add_child(_help_pop)
	_help_owner = c
	_help_txt.text = String(c.get_meta("help", ""))
	_help_pop.visible = true
	UiAnim.fade_in(_help_pop, 0.14)
	_help_pop.reset_size()
	await get_tree().process_frame
	if not _help_pop.visible:
		return
	var h := minf(_help_txt.get_content_height() + 4, 300.0)
	_help_scroll.custom_minimum_size = Vector2(320, h)
	_help_pop.reset_size()
	var r := c.get_global_rect()
	var vs := get_viewport().get_visible_rect().size
	var pos := Vector2(r.end.x + 6, r.position.y - 6)
	if pos.x + _help_pop.size.x > vs.x - 6:
		pos.x = r.position.x - _help_pop.size.x - 6
	pos.y = clampf(pos.y, 50, vs.y - 50 - _help_pop.size.y)
	_help_pop.position = pos


## Каждый кадр: показать по задержке, спрятать, когда курсор ушёл и со значка, и с окошка
func _help_tick() -> void:
	var mp := get_viewport().get_mouse_position()
	if _help_want and is_instance_valid(_help_want):
		if not _help_want.is_visible_in_tree() or not _help_want.get_global_rect().has_point(mp):
			_help_want = null
		elif Time.get_ticks_msec() - _help_at > help_delay and _help_owner != _help_want:
			var w := _help_want
			_help_want = null
			_help_show(w)
	if _help_pop and _help_pop.visible and not _help_hold:
		var ok := _help_pop.get_global_rect().grow(4).has_point(mp)
		if _help_owner and is_instance_valid(_help_owner) and _help_owner.is_visible_in_tree():
			ok = ok or _help_owner.get_global_rect().grow(2).has_point(mp)
			# мостик между значком и окошком, чтобы перевести курсор
			var r1 := _help_owner.get_global_rect()
			var r2 := _help_pop.get_global_rect()
			var x0 := minf(r1.end.x, r2.position.x) if r2.position.x >= r1.position.x else r2.end.x
			var x1 := maxf(r1.end.x, r2.position.x) if r2.position.x >= r1.position.x else r1.position.x
			ok = ok or Rect2(Vector2(x0 - 2, r1.position.y - 4), Vector2(x1 - x0 + 4, r1.size.y + 8)).has_point(mp)
		if not ok:
			_help_hide()


## Пояснения к карточкам: значок «?» в заголовке (ключ — начало заголовка)
const HELP := {
	"Пираты": "[b]Пираты[/b] живут на дальнем острове. Их флоты встают на морские торговые пути и грабят купцов: обе страны теряют деньги, а торговля по пути дорожает.\n\nПошлите флот (чем он сильнее, тем больше шанс) или откупитесь — тогда год пираты вас не трогают. Сильный флот может сжечь само логово.",
	"Угроза войны": "[b]Угроза войны[/b]: соседи не нападают сразу. Сперва они объявляют сбор войска и стягивают его к границе — разведка это видит.\n\nУ вас есть пара месяцев: призвать войско, поставить его у границы, найти союзника или помириться подарком.",
	"Откуда деньги": "Доход за год: подати с народа, товары мастерских, паломники и сборы с занятых земель.",
	"Куда уходят": "Расход за год: войско, мастера, постройки, двор, займы. Крупное сверху — его и урезать в первую очередь.",
	"Выбранные": "[b]Управление войсками[/b]\n\nЛевой кнопкой — выбрать армию, рамкой — несколько. Shift — добавить к выбору. Двойной щелчок — все отряды в этом месте.\n\nTab — следующая армия, Ctrl+A — все армии, G — собрать выбранные в одну, H — разделить армию пополам. Нажатие на карту — идти туда.",
	"Казна": "[b]Казна[/b] — деньги страны. Пополняется податями, торговлей и пошлинами, уходит на войско, двор, постройки и долги.\n\nЕсли казна уходит в минус, растут займы, падает порядок, а войско без жалованья теряет боевой дух.",
	"Бюджет": "[b]Бюджет[/b] показывает, откуда приходят и куда уходят деньги за год. Зелёные строки — доход, красные — расход.\n\nЕсли расход больше дохода, урежьте войско, двор или поднимите подати.",
	"Доход и расход": "Сколько казна получает и тратит. Сравните, что приносит больше всего, и решите, что урезать.",
	"Почему так": "Короткий разбор: почему казна растёт или тает, что радует и что сердит народ. Подсказка внизу советует, что сделать.",
	"Подати": "[b]Подати[/b] — налог с народа. Чем выше подати, тем больше денег, но тем ниже довольство и порядок. Очень высокие подати ведут к мятежам.",
	"Налоги с сословий": "Каждое сословие платит свою долю. Знать и духовенство сердятся на высокие налоги сильнее всех, крестьяне — чаще всех бунтуют.",
	"Займы": "[b]Займы[/b] выручают, когда казна пуста, но каждый месяц нужно платить проценты. Много долгов — меньше денег на всё остальное.",
	"Если казна": "Что случится, если деньги кончатся: долги, недовольство и дезертирство войска.",
	"Монета": "Доля серебра в монете. Порча монеты даёт быстрые деньги, но цены растут, а купцы и народ недовольны.",
	"Торговые пути": "[b]Торговые пути[/b] связывают ваши города с чужими: по суше — караваны и телеги, по рекам — баржи, по морю — корабли.\n\nЧем больше товара идёт по пути, тем толще линия на карте и тем больше пошлин и прибыли. Пути закрываются войной, эмбарго и блокадой.",
	"Торговый союз": "Союз стран для торговли: пошлины между участниками ниже, купцы ходят свободнее.",
	"Эмбарго": "[b]Эмбарго[/b] — полный запрет торговли со страной. Пути и договор с ней закрываются, отношения падают на 25.\n\nНо и ваша торговля слабеет: каждое эмбарго отнимает часть торговых оборотов.",
	"Пошлина": "[b]Пошлина на ввоз[/b] — налог на чужие товары. Выше пошлина — больше денег в казну и защита своих мастеров, но меньше торговли и недовольные купцы.",
	"С кем торгуем": "Главные торговые партнёры. Если страна сильно зависит от вашей торговли, она не нападёт и с неё можно требовать уступок.",
	"Мировые цены": "Цены на товары меняются от спроса и предложения. Покупайте, когда дёшево, продавайте, когда дорого.",
	"Цены": "Цены на товары меняются от спроса и предложения. Покупайте, когда дёшево, продавайте, когда дорого.",
	"Наёмники": "[b]Наёмники[/b] — солдаты по контракту, за деньги. Хозяйство от них не страдает: это не ваши крестьяне.\n\nНо жалованье у них высокое, а если казна не платит, они уходят.",
	"Стража столицы": "[b]Стража[/b] — небольшой отряд в столице для борьбы с разбойниками и захвата вольных городов. Держится и в мирное время.",
	"Призыв по всей стране": "[b]Мобилизация[/b] собирает солдат из резервов всех областей в одном месте, обычно в столице. Сбор идёт несколько дней.\n\nПока люди служат, они не работают: меньше товаров и налогов, падает порядок.",
	"Призыв из области": "Собрать солдат только из одной области: быстрее, но меньше людей.",
	"Резервы областей": "Сколько мужчин можно призвать в каждой области. Резерв медленно восстанавливается после войны и потерь.",
	"Идёт сбор": "Отряды, которые сейчас собираются. Когда сбор закончится, они встанут на место сбора и соединятся с войском.",
	"Демобилизация": "[b]Распустить войско[/b]: люди за пару месяцев вернутся домой и снова будут работать. Хозяйство и порядок восстановятся.",
	"Уровень": "[b]Уровень мобилизации[/b]: чем выше, тем больше солдат, но тем сильнее бьёт по хозяйству и порядку.",
	"Полководец": "Полководец ведёт армию. Чем выше его искусство, тем сильнее армия в бою и тем меньше потери.",
	"Тактика": "Тактика определяет, как армия ведёт бой: натиск, оборона или изматывание. От неё зависят потери и шансы.",
	"Состав и дух": "[b]Боевой дух[/b] падает в бою и от голода. Когда дух кончается, армия бежит. [b]Снабжение[/b] — еда и припасы, далеко от дома их меньше.",
	"Осада": "Осада длится, пока у города есть еда и стены. Полоса на карте показывает, когда город падёт. Взятый город сначала занят, своим он станет по мирному договору.",
	"Мирные переговоры": "[b]Очки войны[/b] даются за победы и занятые города. На них вы выбираете условия: области, отдельные поселения, выплаты, вассалитет.\n\nЧем жёстче условия, тем меньше шанс, что противник согласится.",
	"Усталость от войны": "Чем дольше война, тем выше усталость: падают боевой дух, порядок и верность вассалов. Пора мириться.",
	"Война и хозяйство": "Как война бьёт по стране: снабжение, оружие, флот, блокада и контрибуции.",
	"Порядок": "[b]Порядок[/b] — насколько спокойно в стране. Низкий порядок — бунты, плохой сбор налогов, мятежники.",
	"Довольство народа": "Довольство растёт от хлеба, мира и низких податей, падает от голода, войны и тяжёлых налогов.",
	"Нужды народа": "Что народу нужно: хлеб, одежда, соль и прочее. Если нужды не закрыты, довольство падает.",
	"Шпионы": "Шпионы собирают сведения о других странах, мешают им и раскрывают заговоры.",
	"Постройки": "Постройки дают товары, деньги, войско или порядок. Каждая стоит денег и времени и требует содержания.",
	"Сейчас строится": "Что строится сейчас и сколько осталось ждать.",
	"Гильдии": "Гильдии ремесленников и купцов. Сильная гильдия даёт больше товаров и денег, но требует привилегий.",
	"Связи": "Ваши договоры: союзы, торговля, пакты о ненападении и вассалы.",
	"Династия": "Ваш правящий род. Наследник займёт престол после смерти правителя. Браки с другими дворами дают союзы и права на чужие престолы.",
	"Очередь на престол": "Кто унаследует престол. Если наследника нет, после смерти правителя начнётся смута.",
	"Законы": "Законы страны: как наследуется престол, как управляются области, какие права у сословий.",
	"Феодальная лестница": "Ваши вассалы: герцоги и графы внутри страны. Они дают налоги и войско, но могут взбунтоваться, если недовольны.",
	"Мятежи": "Где назревают бунты. Мятеж вспыхивает, когда порядок низкий, а народ недоволен.",
}


## Рисунок у заголовка карточки по первым словам заголовка
const CARD_ICONS := {
	"Порядок": "order", "Шпионы": "spy", "Довольство": "mood", "Усталость": "war", "Хозяйство": "economy",
	"Ресурсы": "gold", "Сейчас строится": "build", "Что дают запасы": "grain", "Постройки": "build",
	"Связи": "alliance", "Мирные переговоры": "peace", "Войско": "army", "Армии": "army_tab", "Новости": "news",
	"Правитель": "realm", "История": "journal", "Область": "region", "Казна": "coins", "Торговля": "trade",
	"В городах": "neighbor", "В поле": "army_tab", "Выбранные": "army_tab", "Край": "region", "Нанять": "people",
	"Провинции": "region", "Сейчас правит": "realm", "Ресурс": "gold", "Флаги": "region",
	"Бюджет": "finance", "Монета": "coin_purity", "Цены": "prices", "Займы": "loan", "Если казна": "finance",
	"Торговые пути": "routes", "Пошлина": "order", "Торговый союз": "alliance", "Эмбарго": "war",
	"Крестьяне": "est_peasants", "Ремесленники": "est_artisans", "Купцы": "est_merchants", "Духовенство": "est_clergy",
	"Знать": "est_nobles", "Учёные": "est_scholars", "Мятежи": "revolt",
	"Гильдии": "guild", "Торговые компании": "company", "Чужие мастерские": "invest", "Наши вложения": "invest",
	"Доход и расход": "income", "Вывоз и ввоз": "trade", "Народ и порядок": "people", "Сила хозяйства": "stats",
	"Мировые цены": "prices", "Что делаем": "build", "С кем торгуем": "trade",
	"Война и хозяйство": "war", "Наёмники": "army", "Контрибуции": "tribute",
	"Наёмные работники": "people", "Просьбы вассалов": "est_nobles", "Династия": "marriage", "Семья": "marriage",
	"Родня": "marriage", "Закон о престоле": "realm", "Наследник": "realm", "Регентство": "people", "Очередь": "realm",
	"Сменить закон": "order", "Претенденты": "revolt", "Ваши права": "war", "Королевский домен": "region",
	"Феодальная лестница": "est_nobles", "Владения": "region", "Подати": "coins", "Вассальный договор": "pact",
	"Привилегии": "order", "Приказы": "army", "Передать земли": "region", "Крайние меры": "revolt",
	"Казначей": "coins", "Главнокомандующий": "army", "Дипломатический": "relation", "Главный судья": "order",
	"Управляющий": "region", "Религиозный": "monastery", "Власть короны": "realm", "Законы": "order",
	"Налоги с сословий": "coins", "Государственные": "build", "Клика": "revolt", "Гражданская война": "war",
	"Война за престол": "war", "Смута у соседей": "neighbor", "Нрав": "people", "Личные отношения": "relation",
	"Права на престолы": "realm", "Сосватать": "marriage", "Жизнь": "journal",
	"Государственная вера": "monastery", "Отношение к иноверцам": "order", "Веры в стране": "monastery",
	"Религиозная реформа": "revolt", "Святыни": "monastery", "Священные походы": "war", "Договоры веры": "pact",
	"Что может правитель": "order", "Религиозные организации": "monastery", "Отлучение": "revolt",
	"Главный народ": "people", "Политика к народам": "order", "Народы": "people", "Ассимиляция": "region",
	"Грамотность": "journal", "Казна на школы": "coins", "Школы": "university", "Знания": "stats",
	"Идут сейчас": "news", "Летопись мира": "journal", "Народ и вера": "people",
}


func _card(title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.card_skin())
	side_body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	if title != "":
		var ic := ""
		for k in CARD_ICONS:
			if title.begins_with(k):
				ic = CARD_ICONS[k]
				break
		var hdr: Control = UiTheme.group_icon(title, ic) if ic != "" else UiTheme.group(title)
		var ht := _help_for(title)
		if ht != "":
			var hb := HBoxContainer.new()
			hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(hdr)
			hb.add_child(_help_btn(ht))
			v.add_child(hb)
		else:
			v.add_child(hdr)
		v.add_child(UiTheme.header_line())
	return v


## Пояснение к карточке по началу заголовка
func _help_for(title: String) -> String:
	for k in HELP:
		if title.begins_with(k):
			return HELP[k]
	return ""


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
	if active:
		# выбранный раздел: золотая лента со стрелкой
		var a := UiTheme.skin("v2_nav_active", [11, 11, 11, 11], [10, 4, 12, 4])
		b.add_theme_stylebox_override("normal", a)
		b.add_theme_stylebox_override("hover", a)
		b.add_theme_color_override("font_color", Color("#1f1204"))
		b.add_theme_color_override("font_hover_color", Color("#1f1204"))
		return
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.content_margin_top = 4
	n.content_margin_bottom = 4
	n.content_margin_left = 8
	n.content_margin_right = 6
	var h := n.duplicate()
	h.bg_color = Color(1, 0.85, 0.4, 0.1)
	h.border_color = UiTheme.GOLD_SOFT
	h.border_width_bottom = 1
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.remove_theme_color_override("font_color")
	b.remove_theme_color_override("font_hover_color")
	b.add_theme_stylebox_override("pressed", n)
	b.add_theme_color_override("font_color", Color("#ffd84a") if active else UiTheme.MUTED)
	b.add_theme_color_override("icon_normal_color", Color.WHITE if active else Color(0.95, 0.93, 0.88))
	b.add_theme_color_override("icon_hover_color", Color(1.12, 1.08, 0.95))


func _plain(b: Button) -> void:
	b.remove_theme_stylebox_override("normal")
	b.remove_theme_stylebox_override("hover")
	b.remove_theme_color_override("font_color")


# ---------- Главное меню ----------

func _show_menu() -> void:
	if mode == "play":
		_curtain_out()
	mode = "menu"
	if map:
		map.mode_select = false
	size_key = WorldPreset.KEY
	_hud_visible(false)
	side.visible = false
	hint_lbl.text = ""
	dialog.visible = false
	if tut:
		tut.visible = false
	menu.visible = true
	if map and not map.menu_all:
		_menu_prev_routes = map.show_routes
		map.show_routes = true
		map.menu_all = true
	if camera:
		camera.zoom = Vector2(1.6, 1.6)
	_clear(menu_box)
	menu_box.add_theme_constant_override("separation", 12)
	# лента с гербом над названием
	var rib := TextureRect.new()
	rib.texture = UiTheme.tex("v2_ribbon_crest")
	rib.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rib.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rib.custom_minimum_size = Vector2(0, 104)
	menu_box.add_child(rib)
	var title := UiTheme.label("СТОЛЕТИЯ", 56, Color("#f2c66a"))
	title.add_theme_font_override("font", UiTheme.font("title"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color(0.22, 0.12, 0.02))
	title.add_theme_constant_override("outline_size", 7)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 3)
	menu_box.add_child(title)
	var sub := UiTheme.label("Мир Столетий · 1200 год", 17, Color("#e8d9a8"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(sub)
	menu_box.add_child(_ornament())
	var about := _note("Три материка — Ардания, Тарсия и Сулейя. Семнадцать держав со своей историей, правителями и союзами. Сто лет, чтобы стать первой.")
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(about)
	var has_save := FileAccess.file_exists(SAVE_PATH)
	# золотая кнопка — главное действие: продолжить, если есть сохранение, иначе новая кампания
	if has_save:
		menu_box.add_child(_menu_btn("Продолжить игру", "play", _load_game, true))
	menu_box.add_child(_menu_btn("Начать кампанию", "crown", func(): _create_world(), not has_save))
	menu_box.add_child(_menu_btn("Обучение: первая война", "map", func(): _start_tutorial(), false))
	menu_box.add_child(_menu_btn("Выйти", "exit", func(): get_tree().quit(), false))
	menu_box.add_child(_music_row())
	if music:
		music.play_mood("menu")
	UiAnim.pop(menu_box.get_parent(), 0.36)
	UiAnim.stagger(menu_box.get_children(), 0.05, 0.3, 12)


## Громкость музыки и «без звука»
func _music_row() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var ni := TextureRect.new()
	ni.texture = UiTheme.tex("v2_ic_note")
	ni.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ni.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ni.custom_minimum_size = Vector2(22, 22)
	ni.modulate = Color("#f2c66a")
	ni.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ni)
	var l := UiTheme.label("Музыка", 15, UiTheme.TEXT)
	l.custom_minimum_size = Vector2(64, 0)
	h.add_child(l)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = music.volume if music else 0.6
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	h.add_child(sl)
	var mute := Button.new()
	mute.toggle_mode = true
	mute.button_pressed = music.muted if music else false
	mute.text = "Без звука" if not mute.button_pressed else "Включить"
	mute.icon = UiTheme.tex("v2_ic_speaker")
	mute.expand_icon = true
	mute.add_theme_constant_override("icon_max_width", 16)
	mute.add_theme_color_override("icon_normal_color", Color("#f2c66a"))
	mute.add_theme_color_override("icon_pressed_color", Color("#f2c66a"))
	mute.add_theme_color_override("icon_hover_color", Color("#fff0b8"))
	mute.custom_minimum_size = Vector2(130, 34)
	h.add_child(mute)
	var now := _note("")
	# в главном меню — только громкость, без строки «сейчас играет»
	now.visible = false
	v.add_child(now)
	var upd := func():
		if music and not music.muted and music.now_playing() != "":
			now.text = "Сейчас играет: «%s»" % music.now_playing()
		else:
			now.text = "Музыка выключена." if music and music.muted else ""
	upd.call()
	sl.value_changed.connect(func(val):
		if music:
			music.set_volume(val)
		upd.call())
	mute.icon = UiTheme.tex("v2_ic_speaker_mute" if mute.button_pressed else "v2_ic_speaker")
	mute.toggled.connect(func(on):
		mute.icon = UiTheme.tex("v2_ic_speaker_mute" if on else "v2_ic_speaker")
		if music:
			music.set_muted(on)
		mute.text = "Включить" if on else "Без звука"
		upd.call())
	return v


## Кнопка главного меню со значком: золотая (главная) или тёмная с золотой каймой
func _menu_btn(text: String, icon: String, cb: Callable, gold: bool) -> Button:
	var b := _btn(text, cb, gold)
	b.icon = UiTheme.tex("v2_ic_" + icon)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 20)
	b.add_theme_constant_override("h_separation", 12)
	b.custom_minimum_size = Vector2(0, 54 if gold else 48)
	b.add_theme_font_override("font", UiTheme.font("title"))
	b.add_theme_font_size_override("font_size", UiTheme.fs(20 if gold else 18))
	if not gold:
		b.add_theme_color_override("icon_normal_color", Color("#f2c66a"))
		b.add_theme_color_override("icon_hover_color", Color("#fff0b8"))
		b.add_theme_color_override("font_color", Color("#f3e6c2"))
	return b


## Убранство главного экрана: облака, золотая рамка, знамя, роза ветров, замки, круглые кнопки
var _menu_clouds: Array = []
var _menu_drift := Vector2(-1, 0.25)


## Главное меню: карта медленно плывёт, караваны идут, облака уходят влево, как от ветра
var _menu_prev_routes := false


func _menu_tick(delta: float) -> void:
	if map and map.menu_all and mode == "play":
		map.menu_all = false
		map.show_routes = _menu_prev_routes
		map.menu_hours = 0.0
	if not menu or not menu.visible or mode == "play":
		return
	if map:
		map._redraw_dyn()
	var vs := get_viewport().get_visible_rect().size
	for t in _menu_clouds:
		if not is_instance_valid(t):
			continue
		t.position.x -= float(t.get_meta("speed")) * delta
		if t.position.x + t.size.x < -40:
			t.position.x = vs.x + 40
	if map and camera and not world.is_empty():
		map.menu_hours += delta * 5.0
		camera.position += _menu_drift * 14.0 * delta
		var W: float = float(world["W"]) * MapView.CELL
		var H: float = float(world["H"]) * MapView.CELL
		if camera.position.x < W * 0.2 or camera.position.x > W * 0.8:
			_menu_drift.x = -_menu_drift.x
		if camera.position.y < H * 0.25 or camera.position.y > H * 0.75:
			_menu_drift.y = -_menu_drift.y


func _menu_decor(o: Control) -> void:
	# за окном — живая карта: размыта, края тёмные; по ней идут караваны, плывут облака
	var dim: ColorRect = o.get_child(0)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/menu_blur.gdshader")
	dim.material = sm
	dim.color = Color.WHITE
	var deco := Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.clip_contents = true
	o.add_child(deco)
	o.move_child(deco, 1)
	_menu_clouds = []
	var vs := get_viewport().get_visible_rect().size
	for i in 5:
		var t := TextureRect.new()
		t.texture = UiTheme.tex("v2_clouds")
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w := 700.0 + 260.0 * float(i % 3)
		t.size = Vector2(w, w * 0.32)
		t.position = Vector2(float(i) * vs.x / 4.0 - 200.0, 30.0 + float((i * 197) % 5) * vs.y / 6.0)
		t.flip_h = i % 2 == 1
		t.modulate.a = 0.22 + 0.06 * float(i % 3)
		t.set_meta("speed", 14.0 + 9.0 * float((i * 7) % 4))
		deco.add_child(t)
		_menu_clouds.append(t)
	# круглые кнопки справа вверху: настройки и полный экран
	var rb := HBoxContainer.new()
	rb.add_theme_constant_override("separation", 12)
	rb.anchor_left = 1
	rb.anchor_right = 1
	rb.offset_left = -130
	rb.offset_top = 24
	rb.offset_right = -24
	o.add_child(rb)
	rb.add_child(_round_btn("gear", "Настройки", func(): _show_settings(), false, 46))
	rb.add_child(_round_btn("full", "Полный экран (F11)", _toggle_fullscreen, false, 46))


## Золотой узор: линия, ромб, линия
func _ornament() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 14)
	c.draw.connect(func():
		var w := c.size.x
		var y := c.size.y / 2
		var gold := Color("#f5c518")
		c.draw_line(Vector2(w * 0.08, y), Vector2(w * 0.44, y), Color(gold, 0.6), 1.2, true)
		c.draw_line(Vector2(w * 0.56, y), Vector2(w * 0.92, y), Color(gold, 0.6), 1.2, true)
		c.draw_colored_polygon(PackedVector2Array([Vector2(w / 2, y - 6), Vector2(w / 2 + 6, y), Vector2(w / 2, y + 6), Vector2(w / 2 - 6, y)]), gold)
		c.draw_circle(Vector2(w * 0.47, y), 2, gold)
		c.draw_circle(Vector2(w * 0.53, y), 2, gold))
	return c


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

var _save_due := false
var _save_task := -1


## Сохранить игру. background — для автосохранения: в игре снимаем копию мира (быстро),
## а превращение в текст и запись на диск идут в фоне, без заминки
func _save_game(background := false) -> void:
	if not game or game.player < 0 or mode != "play":
		return
	_save_wait()
	var d: Dictionary = game.sim.to_save()
	if background:
		var copy: Dictionary = d.duplicate(true)
		_save_task = WorkerThreadPool.add_task(func(): _write_save(JSON.stringify(copy)), false, "автосохранение")
	else:
		_write_save(JSON.stringify(d))


## Записать во временный файл и подменить: если игру закроют посреди записи, старое сохранение цело
func _write_save(js: String) -> void:
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(js)
	f.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(SAVE_PATH)) != OK:
		# не удалось подменить (бывает на некоторых дисках) — пишем прямо
		var f2 := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f2:
			f2.store_string(js)
			f2.close()


## Дождаться фоновой записи (перед новой записью и при выходе)
func _save_wait() -> void:
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1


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
	map.mode_select = false
	menu.visible = false
	_hud_visible(false)
	hint_lbl.text = "Нажмите на страну на карте, за которую будете играть"
	pick_nation = -1
	_show_pick_panel()


func _show_pick_panel() -> void:
	side.visible = true
	side_back.visible = false
	side_title.text = "Выбор страны"
	side_emblem.texture = load("res://icons/emblem_nation.png")
	side_emblem.visible = true
	_clear(side_body)
	if pick_nation < 0:
		side_body.add_child(_note("Нажмите на цветную страну на карте. Светлые земли — вольные племена."))
	else:
		_nation_head(pick_nation)
		_ruler_block(pick_nation)
		_nation_tiles(pick_nation, true)
		side_body.add_child(_btn("Играть за эту страну", _begin_play, true))
	map.set_light("dip" if pick_nation >= 0 else "", pick_nation)
	side_body.add_child(_btn("Случайная страна", func():
		pick_nation = randi() % world["nations"].size()
		map.select(world["nations"][pick_nation]["capital"])
		_show_pick_panel()))
	side_body.add_child(_btn("В главное меню", _show_menu))


## Обучение из главного меню: Королевство Валдория, цель — взять землю у самого слабого соседа
func _start_tutorial() -> void:
	menu.visible = true
	_clear(menu_box)
	var l := UiTheme.label("Готовим обучение…", 20, Color("#ffd84a"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	size_key = WorldPreset.KEY
	_new_world(randi(), WorldPreset.KEY)
	var me := 0
	for n in world["nations"]:
		if String(n.get("base", "")) == "Валдория":
			me = int(n.id)
	game.player = me
	world["tut"] = Tutorial.war_course(game.sim, me)
	_enter_play()


func _begin_play() -> void:
	game.player = pick_nation
	world["tut"] = Tutorial.fresh()
	_enter_play()
	toast("Время на паузе. Нажмите 1×, чтобы оно пошло.")


func _enter_play() -> void:
	mode = "play"
	_curtain_out()
	menu.visible = false
	hint_lbl.text = ""
	_hud_visible(true)
	map.mode_select = true
	map.select(-1)
	_close_side()
	top_flag.setup(world, game.player, Vector2(36, 24))
	var bn := Flags.banner(world, game.player)
	top_banner.texture = bn
	top_banner.visible = bn != null
	top_flag.visible = bn == null
	top_shield.visible = bn == null
	# Включаем туман войны для выбранной страны
	game.sim.update_vis()
	map._build_texture()
	map._build_fog()
	map._build_borders()
	map._build_labels()
	map._redraw()
	var cap: int = world["nations"][game.player]["capital"]
	if cap >= 0:
		UiAnim.stop(camera, "tw_cam")
		camera.position = Vector2(world["provinces"][cap].x, world["provinces"][cap].y) * WorldGen.CELL
	game.speed = start_speed
	game.paused = true
	_layout_nav()
	var cfm := ConfigFile.new()
	if cfm.load("user://settings.cfg") == OK:
		var mm := String(cfm.get_value("ui", "map_mode", ""))
		if mm != "" and MapView.MODES.any(func(x): return x[0] == mm):
			_set_map_mode(mm)
	_update_hud()
	_apply_tiers(false)
	tut.show_step()
	_save_game()


## Простой режим: сложные разделы меню открываются по годам игры
func _apply_tiers(announce: bool) -> void:
	if not game or game.player < 0 or not tut:
		return
	var st: Dictionary = tut._state()
	var t := clampi(int(world.get("turn", 0)) / 12, 0, 3)
	if t > int(st.tier):
		st.tier = t
		if announce and simple_nav:
			tut.show_tier(t)
	for k in nav_btns:
		(nav_btns[k] as Button).visible = not simple_nav or int(Tutorial.TIER.get(k, 0)) <= int(st.tier)
	if map:
		map.simple = simple_nav
		map._redraw()
	_sync_map_menu()


# ---------- Боковая панель ----------

func _open_panel(kind: String, arg := -1, push := false) -> void:
	if mode != "play":
		return
	if push and side.visible and panel != "":
		_history.append([panel, panel_arg])
	elif not push:
		_history.clear()
	var same := panel == kind and panel_arg == arg
	panel = kind
	panel_arg = arg
	if not same:
		if kind == "nation" and arg >= 0 and arg != game.player:
			_greet(game.sim.court.ruler_of(arg))
		elif kind == "char" and arg >= 0:
			var gc: Dictionary = game.sim.court.ch(arg)
			if String(gc.get("role", "")) == "ruler":
				_greet(gc)
	if map:
		map.set_sel_nation(arg if kind == "nation" else -1)
	_render_panel()


func _side_back() -> void:
	if mode == "pick":
		_show_pick_panel()
		return
	if _history.is_empty():
		_close_side()
		return
	var h: Array = _history.pop_back()
	panel = h[0]
	panel_arg = h[1]
	_render_panel()


func _render_panel(keep_scroll := false) -> void:
	var sc := side_scroll.scroll_vertical
	var was_open := side.visible and not side.has_meta("closing")
	UiAnim.stop(side, "tw_s")
	side.remove_meta("closing")
	side.modulate.a = 1.0
	side.visible = true
	side_back.visible = true
	_layout_nav()
	if not was_open:
		UiAnim.slide_in(side, Vector2(-26, 0), 0.26)
	_clear(side_body)
	_mark_nav()
	var em := "res://icons/emblem_%s.png" % panel
	side_emblem.texture = load(em) if ResourceLoader.exists(em) else null
	side_emblem.visible = side_emblem.texture != null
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
		"mobil":
			_panel_mobil()
		"diplomacy":
			_panel_diplomacy()
		"economy":
			_panel_economy_tabs()
		"overview":
			_panel_overview()
		"provinces":
			_panel_provinces()
		"fleet":
			_panel_fleet()
		"population":
			_panel_population()
		"intel":
			_panel_intel()
		"notifs":
			_panel_notifs()
		"market":
			_panel_market()
		"finance":
			_panel_finance()
		"estates":
			_panel_estates()
		"court":
			_panel_court()
		"faith":
			_panel_faith()
		"char":
			_panel_char(panel_arg)
		"vassal":
			_panel_vassal(panel_arg)
		"guilds":
			_panel_guilds()
		"stats":
			_panel_stats()
		"news":
			_panel_news()
		"build":
			_panel_build()
		"journal":
			_panel_journal()
		"history":
			_history_body(panel_arg)
	_gridify(side_body)
	_divide(side_body, true)
	_update_light()
	# новый раздел или вкладка — карточки проявляются сверху вниз (обновление по времени — без этого)
	if not keep_scroll:
		UiAnim.stagger(side_body.get_children(), 0.03, 0.22, 14)
	if keep_scroll:
		await get_tree().process_frame
		side_scroll.scroll_vertical = sc


## Между карточками — только воздух; внутри карточки строки «название — значение» разделены
## еле заметной чертой, чтобы глаз не терял строку
func _divide(box: Container, top: bool) -> void:
	if box is VBoxContainer and not top:
		var kids := box.get_children()
		for i in range(kids.size() - 1, 0, -1):
			var a: Node = kids[i - 1]
			var b: Node = kids[i]
			if not (a.has_meta("row") and b.has_meta("row")):
				continue
			var l := ColorRect.new()
			l.color = Color(1.0, 0.82, 0.3, 0.09)
			l.custom_minimum_size = Vector2(0, 1)
			l.set_meta("hline", true)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(l)
			box.move_child(l, i)
	for ch in box.get_children():
		if ch is Container and not (ch is GridContainer) and not (ch is HBoxContainer) and not (ch is HFlowContainer):
			_divide(ch, false)


## Интерфейс сеткой: идущие подряд кнопки и строки стран раскладываются по две в ряд
func _gridify(box: Container) -> void:
	if not (box is VBoxContainer):
		for ch in box.get_children():
			if ch is Container and not (ch is GridContainer):
				_gridify(ch)
		return
	var kids := box.get_children()
	var run: Array = []
	var i := 0
	while i <= kids.size():
		var ch: Node = kids[i] if i < kids.size() else null
		var ok := ch != null and ch is Button and (ch.has_meta("tile") or (ch.get_child_count() == 0 and (ch as Button).text.length() <= 42 and not (ch as Button).text.contains("\n")))
		if ok:
			run.append(ch)
		else:
			# две длинные кнопки в ряд не влезают в окно и раздвигают его — тогда оставляем столбиком
			var c0 := 0.0
			var c1 := 0.0
			for ri in run.size():
				var mw: float = (run[ri] as Control).get_combined_minimum_size().x
				if ri % 2 == 0:
					c0 = maxf(c0, mw)
				else:
					c1 = maxf(c1, mw)
			if run.size() >= 2 and c0 + c1 + 6 <= SIDE_W - 80:
				var g := GridContainer.new()
				g.columns = 2
				g.add_theme_constant_override("h_separation", 6)
				g.add_theme_constant_override("v_separation", 6)
				box.add_child(g)
				box.move_child(g, run[0].get_index())
				for b in run:
					box.remove_child(b)
					b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					b.custom_minimum_size.x = 0
					g.add_child(b)
			run = []
			if ch is Container and not (ch is GridContainer):
				_gridify(ch)
		i += 1


## Подсветка карты по открытой панели: дипломатия — выбранная страна, стройки — ваши постройки
func _update_light() -> void:
	if not map:
		return
	match panel:
		"diplomacy":
			map.set_light("dip", game.player)
		"nation", "history":
			map.set_light("dip", panel_arg)
		"build":
			map.set_light("build", game.player)
		_:
			map.set_light("", -1)


func _close_side() -> void:
	if side.visible and not side.has_meta("closing") and UiAnim.on():
		side.set_meta("closing", true)
		UiAnim.slide_out(side, Vector2(-22, 0), 0.16, func():
			side.remove_meta("closing")
			_layout_nav())
	else:
		side.visible = false
	panel = ""
	_help_hide()
	_layout_nav()
	if map:
		map.set_light("", -1)
		map.set_sel_nation(-1)
	_history.clear()
	if map:
		map.select(-1)
	_mark_nav()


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
	h.add_child(FlagRect.new().setup(world, id, Vector2(72, 48)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	var nm := UiTheme.label(n.name, 17)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	var gov: Dictionary = WorldGen.GOVS[n.gov]
	v.add_child(_note(gov.name + " · " + PixelTroops.STYLE_NAMES[PixelTroops.style_of(n)] + " · " + gov.note))
	if id != game.player and n.has("strategy"):
		var stg: Dictionary = Sim.STRATEGIES[game.sim.strategy_of(id)]
		v.add_child(_note("Замысел: %s — %s." % [stg.name.to_lower(), stg.desc], Color("#ffd84a")))
	h.add_child(v)
	if right != "":
		h.add_child(UiTheme.label(right, 16, _rel_color(game.sim.rel(game.player, id))))
	side_body.add_child(h)
	side_body.add_child(HSeparator.new())


## Хозяйственные связи с другой страной: кто от кого зависит, торговая война, субсидия, займ, давление
func _econ_links(box: VBoxContainer, me: int, id: int) -> void:
	var sim := game.sim
	box.add_child(UiTheme.group_icon("Хозяйственные связи", "trade"))
	var d_me := sim.depends(me, id)
	var d_them := sim.depends(id, me)
	box.add_child(UiTheme.row("Ваша торговля с ними", "%d%% всей вашей" % int(round(d_me * 100))))
	box.add_child(UiTheme.row("Их торговля с вами", "%d%% всей их" % int(round(d_them * 100))))
	if d_them >= 0.18:
		box.add_child(_note("Они зависят от вас: на вас не нападут, и можно потребовать уступок.", Color("#7fd38a")))
	elif d_me >= 0.18:
		box.add_child(_note("Вы зависите от них: они могут потребовать от вас уступок под угрозой эмбарго.", Color("#ffb070")))
	if sim.trade_war(id, me):
		box.add_child(_note("Они ведут с вами торговую войну: ваши товары облагают особой пошлиной 25%.", Color("#ff8a7a")))
	var g := _grid2()
	box.add_child(g)
	if sim.trade_war(me, id):
		g.add_child(_fit(_btn("Кончить торговую войну", func():
			sim.set_trade_war(me, id, false)
			_after_action())))
	else:
		g.add_child(_fit(_danger(_btn("Торговая война", func():
			sim.set_trade_war(me, id, true)
			_after_action(), false, sim.embargoed(me, id)))))
	var sd := sim.subsidy_of(me, id)
	var amt := roundf(maxf(10.0, float(world["nations"][me].gold) * 0.01))
	if sd.is_empty():
		g.add_child(_fit(_btn("Субсидия %s/мес" % _fmt(amt), func():
			sim.start_subsidy(me, id, amt)
			_after_action(), false, sim.at_war(me, id))))
	else:
		g.add_child(_fit(_btn("Снять субсидию", func():
			sim.stop_subsidy(me, id)
			_after_action())))
	g.add_child(_fit(_btn("Дать в долг 500", func():
		var r := sim.lend_to(me, id, 500.0)
		toast("Займ выдан под %d%%." % int(round(sim.lend_rate(me, id) * 100)) if r.ok else r.why)
		_after_action(), false, float(world["nations"][me].gold) < 500)))
	var pchk := sim.pressure_ok(me, id)
	var pb := _btn("Потребовать уступок", func():
		var r := sim.econ_pressure(me, id)
		if not r.ok:
			toast(r.why)
		elif r.get("yield", false):
			toast("Уступили: %d монет и без пошлин для ваших купцов." % int(r.amount))
		else:
			toast("Отказали. Отношения испорчены.")
		_after_action(), false, not pchk.ok)
	pb.tooltip_text = "" if pchk.ok else pchk.why
	g.add_child(_fit(pb))
	if not sd.is_empty():
		box.add_child(_note("Вы платите им %s в месяц, ещё %d мес. Отношения растут." % [_fmt(sd.amount), int(sd.left)]))
	box.add_child(_note("Торговая война — особая пошлина 25%% на их товары. Субсидия — деньги каждый месяц два года, отношения растут. Займ под %d%% на 5 лет, если им нужны деньги. Уступок можно требовать, если они ведут с вами пятую часть торговли." % int(round(sim.lend_rate(me, id) * 100))))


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
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	c.add_child(h)
	h.add_child(PortraitRect.new().setup(r, n, age, Vector2(64, 77)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	var nm := UiTheme.label("%s %s" % [Sim.ruler_title(n), r.name], 15)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	v.add_child(_note("%d %s, правит с %d года" % [age, Sim.plural(age, "год", "года", "лет"), int(r.since)]))
	var crt = game.sim.court
	var rc: Dictionary = crt.ruler_of(id)
	if not rc.is_empty():
		var hr: Dictionary = crt.ch(crt.ct(n).get("heir", -1))
		v.add_child(_note("Дом %s · наследник: %s" % [crt.surname(rc), crt.full_name(hr) if not hr.is_empty() else "по выбору"], UiTheme.TEXT))
	var bn := game.sim.bloc_name(id)
	if bn != "":
		v.add_child(_note("Союз «%s»" % bn, Color("#9cc3ff")))
	var hb := _btn("Читать историю страны", func(): _show_history(id))
	c.add_child(hb)
	var rc2: Dictionary = game.sim.court.ruler_of(id)
	if mode == "play" and not rc2.is_empty():
		var rcid: int = int(rc2.id)
		c.add_child(_btn("Правитель и его семья", func(): _open_panel("char", rcid, true)))


## История страны: прежние правители, их дела, летопись
func _show_history(id: int) -> void:
	if mode == "play":
		_open_panel("history", id, true)
	else:
		side_back.visible = true
		_history_body(id)


func _history_body(id: int) -> void:
	var n: Dictionary = world["nations"][id]
	side_title.text = "История: " + n.base
	side_emblem.texture = load("res://icons/emblem_history.png")
	side_emblem.visible = true
	_clear(side_body)
	var lore: Dictionary = n.get("lore", {})
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 12)
	hh.add_child(FlagRect.new().setup(world, id, Vector2(72, 48)))
	var t := UiTheme.label(n.name, 17)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(t)
	side_body.add_child(hh)
	if lore.has("founded"):
		var age_n: int = game.year - int(lore.founded)
		side_body.add_child(_note("Основана в %d году, %d %s назад." % [int(lore.founded), age_n, Sim.plural(age_n, "год", "года", "лет")], Color("#ffd84a")))
	if lore.get("desc", "") != "":
		var d := _note(lore.desc, UiTheme.TEXT)
		side_body.add_child(d)
	# Нынешний правитель и его дела
	var r: Dictionary = n.ruler
	var age: int = game.year - int(r.born)
	var c := _card("Сейчас правит")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	c.add_child(h)
	h.add_child(PortraitRect.new().setup(r, n, age, Vector2(84, 101)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var nm := UiTheme.label("%s %s" % [Sim.ruler_title(n), r.name], 16)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	v.add_child(_note("С %d года, %d %s" % [int(r.since), age, Sim.plural(age, "год", "года", "лет")]))
	var dt := _note(game.sim.deeds_text(r), UiTheme.TEXT)
	v.add_child(dt)
	# Прежние правители, начиная с последних
	var past: Array = lore.get("past", [])
	if past.size() > 0:
		side_body.add_child(UiTheme.group("Правители прошлого"))
		for i in range(past.size() - 1, -1, -1):
			var pr: Dictionary = past[i]
			var row := _card("")
			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 10)
			row.add_child(rh)
			var page: int = int(pr.to) - int(pr.from) + 30
			rh.add_child(PortraitRect.new().setup(pr, n, page, Vector2(48, 58)))
			var rv := VBoxContainer.new()
			rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rv.add_theme_constant_override("separation", 1)
			rh.add_child(rv)
			var ttl: String = pr.get("title", Sim.ruler_title(n, pr))
			var pn := UiTheme.label("%s %s" % [ttl, pr.name], 14)
			pn.autowrap_mode = TextServer.AUTOWRAP_WORD
			rv.add_child(pn)
			rv.add_child(UiTheme.label("%d–%d" % [int(pr.from), int(pr.to)], 12, Color("#ffd84a")))
			rv.add_child(_note(pr.text, UiTheme.TEXT))
	# Летопись этой страны в игре
	var notes: Array = []
	for l in world.get("log", []):
		if l.about.has(id) or l.about.has(float(id)):
			notes.append(l)
	if notes.size() > 0:
		side_body.add_child(UiTheme.group("Летопись"))
		var shown := 0
		for l in notes:
			side_body.add_child(UiTheme.label("%s %d" % [Game.MONTHS[int(l.month)], int(l.year)], 11, UiTheme.MUTED))
			side_body.add_child(_note(l.text, UiTheme.TEXT))
			shown += 1
			if shown >= 14:
				break
	if mode != "play":
		side_body.add_child(_btn("← К выбору страны", _show_pick_panel))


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
	h.add_child(PixelIcons.rect(r, 24))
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
	if owner >= 0:
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 10)
		rh.add_child(FlagRect.new().setup(world, owner, Vector2(54, 36), pid))
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 0)
		rv.add_child(UiTheme.label("Флаг области " + p.name, 14))
		rv.add_child(_note("Висит над главным городом и посёлками области. Над столицей страны — государственный флаг."))
		rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rv)
		side_body.add_child(rh)
	side_body.add_child(HSeparator.new())
	side_body.add_child(UiTheme.tiles([
		["Город", p.dev],
		["Войско", "%d тыс." % p.army],
		["Народ", "%d тыс." % int(p.pop * 100 / 1000.0)],
	]))
	_province_summary(pid)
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
	# Разрушенная область: «Состояние» с кнопкой «Восстановить» — наверх, чтобы не искать
	var ruined := owner == me and (float(game.sim.occup.damage(p)) > 0.02 or game.sim.region_ruin(p) > 0.02)
	if ruined:
		_war_status_card(pid)
	# Дорога области: уровень, скорость походов, прокладка следующей
	var rl: int = game.sim.road_of(pid)
	var rdc := _card("Дорога")
	var RD: Dictionary = Sim.ROADS[rl]
	rdc.add_child(UiTheme.row("Сейчас", String(RD.name)))
	rdc.add_child(UiTheme.row("Походы по области", "обычная скорость" if rl == 0 else "быстрее на %d%%" % int(round((1.0 / float(RD.speed) - 1.0) * 100))))
	if p.has("road_build"):
		var rbd: Dictionary = p.road_build
		rdc.add_child(_note("Строится: %s, осталось %d мес." % [String(Sim.ROADS[int(rbd.to)].name).to_lower(), int(rbd.left)], UiTheme.GOLD))
	elif owner == me:
		var ro: Dictionary = game.sim.road_offer(me, pid)
		if rl < Sim.ROADS.size() - 1:
			var nx: Dictionary = Sim.ROADS[rl + 1]
			var lbl := "Проложить: %s · %d мон., %d мес." % [String(nx.name).to_lower(), int(ro.get("cost", nx.cost)), int(nx.months)]
			var bt := _btn(lbl, func():
				var r2: Dictionary = game.sim.start_road(me, pid)
				toast(("Начали прокладывать: %s." % String(r2.name).to_lower()) if r2.ok else ("Нельзя: %s." % String(r2.why)))
				_refresh_panel(), true, not bool(ro.ok))
			rdc.add_child(bt)
			if not bool(ro.ok):
				rdc.add_child(_note("Нельзя: %s." % String(ro.why)))
			rdc.add_child(_note("Тракт, мощёная дорога, царский тракт — войска и караваны идут быстрее. В горах, лесах и болотах дорога дороже."))
		else:
			rdc.add_child(_note("Лучше дороги не бывает."))
	# Провинции области
	var pc := _card("Провинции области")
	var kinds := {"city": "главный город", "town": "посёлок", "village": "деревня"}
	for sid in p.subs:
		var sb: Dictionary = world["subs"][sid]
		var state: String = kinds[sb.kind]
		if int(sb.get("own", -1)) >= 0 and int(sb.own) != int(p.owner):
			state += ", принадлежит: " + world["nations"][int(sb.own)]["base"]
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
		if owner == me and p.get("mine", 0) == 0:
			resc.add_child(_note("Чтобы добывать, постройте «%s» (Производство)." % R.mine))
	_region_faith_card(pid)
	var sg: Dictionary = game.sim.war.siege_of(pid)
	if not sg.is_empty():
		_siege_card(pid, int(sg.owner) == game.player)
	if not ruined:
		_war_status_card(pid)
	if owner == me:
		var n: Dictionary = world["nations"][me]
		var mo = game.sim.mobil
		var rc := _card("Призыв из области")
		var uc := game.sim.unit_cost(me)
		rc.add_child(UiTheme.row("Годных к службе", "%.1f тыс." % mo.reserve(p)))
		rc.add_child(UiTheme.row("Уже призвано", "%.1f тыс." % mo.drawn(p)))
		rc.add_child(UiTheme.row("Можно призвать сейчас", "%d тыс." % int(mo.available(p))))
		rc.add_child(_note("Войско собирается в городе области несколько дней (5 тыс. — около %d дн.), стоит %d монет за тысячу. Уровень мобилизации меняют в разделе «Мобилизация»." % [mo.days_for(5, me), int(uc)]))
		var g := _grid2()
		rc.add_child(g)
		for k in [1, 3, 5, 10]:
			g.add_child(_fit(_btn("Призвать %d тыс. · %d мон." % [k, int(k * uc)], func():
				var r: Dictionary = mo.mobilize(me, pid, k)
				toast(("Сбор начат: %s, будут готовы через %d дн." % [_men(r.count), int(r.days)]) if r.ok else r.why)
				_after_action(), false, n.gold < uc or mo.available(p) < 1.0)))
		g.add_child(_fit(_btn("Городское ополчение", func():
			var r: Dictionary = mo.mobilize(me, pid, 99, true)
			toast(("Горожане вооружаются: %s за %d дн." % [_men(r.count), int(r.days)]) if r.ok else r.why)
			_after_action(), false, mo.available(p) < 1.0)))
		if p.army > 0:
			var mc := _card("Войско в городе: " + _men(p.army))
			var g2 := _grid2()
			mc.add_child(g2)
			g2.add_child(_fit(_btn("Вывести всех в поле", func(): _muster(pid, false), true)))
			g2.add_child(_fit(_btn("Вывести половину", func(): _muster(pid, true), false, p.army < 2)))
		var sid: int = map.sel_sub if map.sel_sub >= 0 and world["subs"][map.sel_sub].region == pid else p.city
		_settlement_builds(p, sid)
		# Сведения о крае — в самом низу, постройки важнее
		side_body.move_child(c.get_parent(), side_body.get_child_count() - 1)
	elif owner >= 0:
		side_body.add_child(_btn("Дипломатия: " + world["nations"][owner]["name"], func(): _open_panel("nation", owner, true)))
	else:
		side_body.add_child(_note("Вольные земли можно занять без войны: выведите войско и пошлите его на их стойбище. Его защищают %s." % _men(p.army)))


# ---------- Постройки поселения ----------

var bld_branch := "eco"


func _settlement_builds(p: Dictionary, sid: int) -> void:
	var me := game.player
	var sb: Dictionary = world["subs"][sid]
	var roof: Color = world["nations"][me]["color"]
	var kinds := {"city": "главный город области", "town": "посёлок", "village": "деревня"}
	var have: Array = sb.get("bld", [])
	var c := _card("Постройки: %s" % sb.name)
	var kn: String = kinds[sb.kind]
	c.add_child(UiTheme.row(kn.substr(0, 1).to_upper() + kn.substr(1), "занято мест %d из %d" % [have.size(), Buildings.slots(sb)]))
	if sb.kind == "city" and world["nations"][me]["capital"] == p.id:
		c.add_child(_note("Столица страны.", UiTheme.GOLD))
	# Что уже стоит
	if have.size() > 0:
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 4)
		c.add_child(g)
		for b in have:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(BldIcon.new().setup(b, roof, 34))
			var l := UiTheme.label(Buildings.name_of(b, p.get("res", "")), 13)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			g.add_child(h)
	else:
		c.add_child(_note("Пока ничего не построено."))
	var cons = sb.get("cons")
	if cons:
		c.add_child(_note("Строится: %s. Осталось %d мес." % [Buildings.name_of(cons.id, p.get("res", "")), int(cons.left)], UiTheme.TEXT))
	# Расширить город (рост области) — отдельно от мест под постройки
	if sb.kind == "city":
		if p.get("build"):
			c.add_child(_note("Город растёт: ещё %d мес." % int(p.build.left), UiTheme.TEXT))
		else:
			var cb := game.sim.can_build(me, p, "dev")
			var pid: int = p.id
			c.add_child(_btn("Расширить город (%d → %d) · %d мон. · %d мес." % [p.dev, p.dev + 1, int(game.sim.build_cost(p, "dev")), game.sim.build_months(p, "dev")], func():
				var r := game.sim.start_build(me, pid, "dev")
				toast("Город начал расти." if r.ok else r.why)
				_after_action(), false, not cb.ok))
	# Направления
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	tabs.add_theme_constant_override("v_separation", 4)
	side_body.add_child(tabs)
	for br in Buildings.BRANCHES:
		var key: String = br[0]
		var tb := _btn(br[1], func():
			bld_branch = key
			_refresh_panel())
		tb.autowrap_mode = TextServer.AUTOWRAP_OFF
		tb.custom_minimum_size = Vector2(80, 36)
		if key == bld_branch:
			UiTheme.primary(tb)
		tabs.add_child(tb)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	side_body.add_child(list)
	for bid in Buildings.DEFS:
		var D: Dictionary = Buildings.DEFS[bid]
		if D.branch != bld_branch or have.has(bid):
			continue
		if D.where == "city" and sb.kind != "city":
			continue
		if D.where == "small" and sb.kind == "city":
			continue
		var chk := game.sim.can_build_b(me, sid, bid)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiTheme.card_skin())
		list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		row.add_child(h)
		h.add_child(BldIcon.new().setup(bid, roof, 56, not chk.ok))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UiTheme.label(Buildings.name_of(bid, p.get("res", "")), 16, Color("#ffd84a") if chk.ok else UiTheme.MUTED))
		var d := _note(D.desc, UiTheme.TEXT if chk.ok else UiTheme.MUTED)
		v.add_child(d)
		var price := "%d мон. · %d мес." % [int(game.sim.build_cost_b(sb, bid)), game.sim.build_months_b(sb, bid)]
		if int(D.upkeep) > 0:
			price += " · содержание %d в год" % int(D.upkeep)
		v.add_child(_note(price, Color("#e8d9a8")))
		if D.has("make"):
			var e := Buildings.econ(bid, world.get("prices", {}))
			v.add_child(_note("%s в месяц · работников %d · зарплаты %d в год · прибыль ≈ %s в год" % [Buildings.recipe(bid), e.workers, int(round(e.wages * 12)), ("+" if e.profit >= 0 else "") + str(int(round(e.profit * 12)))], Color("#9fd89a") if e.profit >= 0 else Color("#f0a090")))
		if chk.ok:
			var b2: String = bid
			var bt := _btn("Строить", func():
				var r := game.sim.start_build_b(me, sid, b2)
				toast(("Стройка началась: %d мес." % r.months) if r.ok else r.why)
				_after_action(), true)
			v.add_child(bt)
		else:
			v.add_child(_note(chk.why, Color("#ff9a7a")))


# ---------- Журнал: запасы и производство ----------

func _panel_journal() -> void:
	var me := game.player
	var n: Dictionary = world["nations"][me]
	side_title.text = "Журнал"
	var st: Dictionary = n.get("stock", {})
	var gain: Dictionary = n.get("last_gain", {})
	var eat := float(game.sim.strength(me)) * 0.04
	side_body.add_child(_note("Запасы страны и сколько прибавилось за последний месяц."))
	var em: Dictionary = n.get("eco_m", {})
	var used: Dictionary = em.get("used", {})
	var expd: Dictionary = em.get("exported", {})
	for tier in [[0, "Сырьё"], [1, "Полуфабрикаты"], [2, "Готовые товары"]]:
		side_body.add_child(UiTheme.group(tier[1]))
		var tiles: Array = []
		for g in Buildings.GOODS:
			if int(Buildings.GOODS[g]["tier"]) != tier[0]:
				continue
			var d := float(gain.get(g, 0.0)) - float(used.get(g, 0.0)) - float(expd.get(g, 0.0)) if not em.is_empty() else float(gain.get(g, 0.0))
			var sign := "+" if d >= 0 else ""
			tiles.append([Buildings.GOODS[g]["name"], "%d  (%s%d)" % [int(st.get(g, 0)), sign, int(round(d))], Color("#7fd38a") if d > 0.5 else (Color("#ff8a7a") if d < -0.5 else UiTheme.TEXT), g])
		side_body.add_child(UiTheme.tiles(tiles, 2))
	var c := _card("Что дают запасы")
	for g in Buildings.GOODS:
		var gh := HBoxContainer.new()
		gh.add_theme_constant_override("separation", 6)
		gh.add_child(PixelIcons.rect(g, 24))
		var gl := _note("%s — %s" % [Buildings.GOODS[g]["name"], Buildings.GOODS[g]["note"]], UiTheme.TEXT)
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gh.add_child(gl)
		c.add_child(gh)
	c.add_child(_note("Войско сейчас сильнее на %d%% благодаря мечам, коням и оружию." % int(round(game.sim.gear_bonus(me) * 100)), Color("#ffd84a")))
	c.add_child(_note("Войско съедает %.1f зерна в месяц." % eat))
	var bc := game.sim.bld_count(me)
	var c2 := _card("Постройки страны")
	if bc.is_empty():
		c2.add_child(_note("Построек пока нет. Нажмите на город или деревню своей области."))
	for br in Buildings.BRANCHES:
		var parts: Array = []
		for b in bc:
			if Buildings.DEFS[b]["branch"] == br[0]:
				parts.append("%s ×%d" % [Buildings.DEFS[b]["name"], bc[b]])
		if parts.size() > 0:
			c2.add_child(UiTheme.group(br[1]))
			var l := _note(", ".join(parts), UiTheme.TEXT)
			c2.add_child(l)
	var eco := game.sim.economy(me)
	c2.add_child(UiTheme.row("Доход построек", "+%d в год" % int(eco.get("buildings", 0))))
	c2.add_child(UiTheme.row("Содержание построек", "−%d в год" % int(eco.get("b_upkeep", 0))))
	# Идущие стройки
	var c3 := _card("Сейчас строится")
	var any := false
	for p in game.sim.provinces_of(me):
		for sid in p.subs:
			var sb: Dictionary = world["subs"][sid]
			if sb.get("cons"):
				any = true
				var pid: int = p.id
				var s2: int = sid
				c3.add_child(_btn("%s: %s · ещё %d мес." % [sb.name, Buildings.name_of(sb.cons.id, p.get("res", "")), int(sb.cons.left)], func():
					_goto_province(pid)
					map.select_sub(s2)
					_refresh_panel()))
	if not any:
		c3.add_child(_note("Ничего не строится."))


func _after_action() -> void:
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
		hint_lbl.text = "Нажмите, куда идти. Рамка или Shift — добавить войска. Tab — следующая армия, G — собрать, H — разделить, X — стой."
		if ids.size() == 1:
			_open_panel("army_one", ids[0])
		else:
			_open_panel("army_group")
	map._redraw()


var _cycle_i := -1


## Следующая своя армия: выбрать и показать на карте
func _cycle_army(step: int) -> void:
	var arms: Array = game.sim.armies_of(game.player)
	if arms.is_empty():
		toast("Армий нет. Призовите войско в разделе «Мобилизация».")
		return
	arms.sort_custom(func(x, y): return int(x.id) < int(y.id))
	_cycle_i = posmod(_cycle_i + step, arms.size())
	var a: Dictionary = arms[_cycle_i]
	_cam_to(map.army_pos(a))
	_select_armies([a.id])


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
		var where: String = ("идёт к " + world["subs"][a.path.back()].name) if not a.path.is_empty() else ("у " + world["subs"][a.at].name)
		var aid: int = int(i)
		c.add_child(_card_btn("Армия %d · %s" % [aid, _men(a.units)], where + " · " + game.sim.war.describe(a), "army", func():
			var aa := game.sim.army_by_id(aid)
			if not aa.is_empty():
				_cam_to(map.army_pos(aa))
				_select_armies([aid])))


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
	if panel in ["army_one", "army_group"]:
		_close_side()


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


func _panel_army_one(aid: int) -> void:
	var a: Dictionary = game.sim.army_by_id(aid)
	if a.is_empty():
		_close_side()
		return
	var own: bool = a.owner == game.player
	side_title.text = "Ваше войско" if own else "Чужое войско"
	_nation_head(a.owner)
	var sb: Dictionary = world["subs"][a.at]
	side_body.add_child(UiTheme.tiles([["Воинов", "%d тыс." % a.units], ["Стоит у", sb.name], ["В пути", _hours(game.sim.path_hours(a.path, a.at)) if not a.path.is_empty() else "нет"]]))
	var ac := _card("Армия %d" % int(a.id))
	ac.add_child(UiTheme.row("Где", "%s, область %s" % [sb.name, world["provinces"][sb.region].name]))
	var dest: String = world["subs"][a.path[a.path.size() - 1]].name if not a.path.is_empty() else ""
	ac.add_child(UiTheme.row("Приказ", ("идёт к %s" % dest) if dest != "" else "стоит на месте"))
	if int(a.get("levy", -1)) >= 0:
		var lv: Dictionary = game.sim.court.vassal(a.levy)
		ac.add_child(UiTheme.row("Чьё войско", "дружина: " + (game.sim.court.vassal_name(lv) if not lv.is_empty() else "вассал")))
	if own:
		ac.add_child(UiTheme.row("Снабжение", "хлеба и оружия на %.1f мес." % game.sim.war_supply_months(a.owner) if not game.sim.enemies_of(a.owner).is_empty() else "в мире войско сыто"))
		ac.add_child(UiTheme.row("Усталость страны", "%d из 100" % int(world["nations"][a.owner].get("weary", 0))))
	var bt: Dictionary = game.sim.war.battle_of(a)
	if not bt.is_empty():
		var mine_att: bool = int(a.id) in bt.att
		var ch := float(bt.chance) if mine_att else 100.0 - float(bt.chance)
		var bc := _card("Идёт битва у %s" % world["subs"][int(bt.sub)].name)
		var bar := ProgressBar.new()
		bar.value = ch
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		bc.add_child(bar)
		bc.add_child(UiTheme.row("Шансы на победу", "%d%%" % int(round(ch))))
		bc.add_child(UiTheme.row("Наших / врагов", "%d / %d тыс." % [game.sim.war.side_units(bt, "att" if mine_att else "def"), game.sim.war.side_units(bt, "def" if mine_att else "att")]))
		bc.add_child(UiTheme.row("Дух наших / врагов", "%d / %d" % [int(bt.ma if mine_att else bt.md), int(bt.md if mine_att else bt.ma)]))
		bc.add_child(UiTheme.row("Идёт", "%d ч из %d" % [int(bt.hours), int(bt.maxh)]))
		bc.add_child(_note("Бой длится часами: кто первым дрогнет или лишится войска — проиграл. Подведите другие армии — они вступят в бой."))
		if own:
			bc.add_child(_danger(_btn("Отступить из боя (−10% войска, дух падает)", func():
				var home := game.sim._nearest_own_city(a.owner, a.at)
				if home >= 0:
					game.sim.order_move(a, home)
				else:
					game.sim.war.withdraw(a)
				_after_action())))
	_army_war_cards(a, own)
	if not own:
		return
	var g := _grid2()
	side_body.add_child(g)
	g.add_child(_fit(_btn("Разделить 50 / 50", func():
		game.sim.split(a)
		_after_action(), false, a.units < 2)))
	if not a.path.is_empty() and a.get("halt", false):
		g.add_child(_fit(_btn("Идти дальше", func():
			a.erase("halt")
			_after_action(), true)))
	else:
		g.add_child(_fit(_btn("Стой (X)", func():
			_halt([a.id])
			_after_action(), false, a.path.is_empty())))
	var p: Dictionary = world["provinces"][sb.region]
	var mo = game.sim.mobil
	if p.owner == game.player and sb.kind == "city" and a.path.is_empty() and int(world["nations"][game.player].capital) == p.id and int(p.army) + int(a.units) <= mo.guard_cap(game.player):
		g.add_child(_fit(_btn("В стражу столицы", func():
			game.sim.disband_into_city(a)
			_select_armies([])
			_close_side()
			map._redraw())))
	g.add_child(_fit(_danger(_btn("Распустить по домам", func():
		var r: Dictionary = mo.demobilize(a)
		toast("Войско распущено: %s вернутся к работе за два месяца." % _men(int(r.back)))
		_select_armies([])
		_close_side()
		map._redraw()))))
	side_body.add_child(_note("Чтобы послать войско, нажмите на карту или перетащите фигурку. Чужие земли можно брать только у тех, с кем идёт война, и у вольных племён."))


## Война и хозяйство: снабжение, оружие, флот и блокада, военное хозяйство, наёмники, контрибуции
func _war_econ_card(me: int) -> void:
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	var c := _card("Война и хозяйство")
	var st: Dictionary = n.get("stock", {})
	var men := maxf(1.0, float(sim.strength(me)))
	var sm := sim.war_supply_months(me)
	c.add_child(UiTheme.row("Зерна для войска", ("на %d мес." % int(sm)) if sm < 99 else "хватает"))
	if n.get("hungry_army", false):
		c.add_child(_note("Войску в поле не хватает зерна: воины слабеют и бегут.", Color("#ff8a7a")))
	c.add_child(UiTheme.row("Мечи на тысячу воинов", "%.1f" % (float(st.get("swords", 0)) / men)))
	c.add_child(UiTheme.row("Луки и копья на тысячу", "%.1f" % (float(st.get("weapons", 0)) / men)))
	c.add_child(UiTheme.row("Кони на тысячу", "%.1f" % (float(st.get("horses", 0)) / men)))
	c.add_child(_note("Оружие и кони делают войско сильнее (до +35%), в боях они ломаются и гибнут. На войне казна сама докупает их на рынке."))
	var nv := sim.navy(me)
	var enemy_navy := 0.0
	for e in sim.enemies_of(me):
		enemy_navy = maxf(enemy_navy, sim.navy(e.id))
	c.add_child(UiTheme.row("Флот: ваш / сильнейший враг", "%d / %d" % [int(nv), int(enemy_navy)]))
	if sim.blockaded(me):
		c.add_child(_note("Блокада! Флот врага запер ваши гавани: морские пути и заморские купцы закрыты.", Color("#ff8a7a")))
	else:
		c.add_child(_note("Флот — корабли в запасе, военные порты (по 5) и верфи. Кто вдвое сильнее на море (и не меньше 5), запирает гавани врага."))
	var we: bool = n.get("war_economy", false)
	c.add_child(_fit(_btn("Вернуть мирное хозяйство" if we else "Военное хозяйство", func():
		sim.toggle_war_economy(me)
		_refresh_panel(), not we)))
	c.add_child(_note("Военное хозяйство: кузни, оружейные, конные заводы и плавильни +50%, ткачи, портные, винодельни и пекарни −30%, налоги +10%. Знать рада, народ и купцы недовольны.", Color("#ffd84a") if we else UiTheme.MUTED))
	# наёмники (в окне армии они уже есть сверху)
	if panel != "army":
		# наёмники
		var mc := _card("Наёмники")
		var mm := int(n.get("mercs", 0))
		if mm > 0:
			mc.add_child(UiTheme.row("Наёмников в войске", "%d тыс." % mm))
			mc.add_child(UiTheme.row("Их содержание", "−%s в год" % _fmt(eco.get("mercs_upk", 0))))
			mc.add_child(_danger(_btn("Распустить наёмников", func():
				sim.dismiss_mercs(me)
				_refresh_panel())))
		for of in sim.merc_offers(me):
			var o: Dictionary = of
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			var l := UiTheme.label("«%s»: %d тыс." % [o.name, int(o.units)], 14)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var b := _btn("Нанять −" + _fmt(o.cost), func():
				var r := sim.hire_mercs(me, o)
				toast("Наёмники пришли в столицу." if r.ok else r.why)
				_refresh_panel(), false, float(n.gold) < float(o.cost))
			b.autowrap_mode = TextServer.AUTOWRAP_OFF
			h.add_child(b)
			mc.add_child(h)
		mc.add_child(_note("Наёмники — по контракту: хозяйство не страдает, но жалованье высокое. Без денег уходят, разграбив окрестности."))
	# контрибуции
	var rp: Array = n.get("reparations", [])
	var rin: Array = []
	for m in world["nations"]:
		for r in m.get("reparations", []):
			if int(r.to) == me:
				rin.append([m, r])
	if rp.size() > 0 or rin.size() > 0:
		var rc := _card("Контрибуции")
		for r in rp:
			rc.add_child(UiTheme.row("Платим стране %s" % world["nations"][int(r.to)]["base"], "−%s/мес, ещё %d мес." % [_fmt(r.amount), int(r.left)]))
		for it in rin:
			rc.add_child(UiTheme.row("Платит %s" % it[0].base, "+%s/мес, ещё %d мес." % [_fmt(it[1].amount), int(it[1].left)]))


## Состав, дух, полководец, тактика и осада армии
func _army_war_cards(a: Dictionary, own: bool) -> void:
	var wr = game.sim.war
	var cr = game.sim.court
	wr.comp(a)
	var cc := _card("Состав и дух")
	var r: Dictionary = a.regs
	for k in War.ORDER:
		if float(r.get(k, 0.0)) >= 0.05:
			var U: Dictionary = War.UNITS[k]
			var rw := UiTheme.row(U.name, "%.1f тыс. · %s" % [float(r[k]), U.note])
			# пояснение длинное: переносится, а не раздвигает окно
			var vl: Label = rw.get_child(1)
			vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vl.size_flags_stretch_ratio = 2.4
			cc.add_child(rw)
	for it in [["Боевой дух", float(a.morale), "дух растёт на своей земле и падает от поражений и голода; при низком духе армия бьётся хуже"], ["Опыт", float(a.exp), "опыт копится в битвах: до +30% к силе"], ["Снабжение", float(a.supply), "на чужой земле обоз пустеет, фуражиры разоряют край; без хлеба воины бегут"]]:
		cc.add_child(UiTheme.row(it[0], "%d из 100" % int(it[1])))
		var bar := ProgressBar.new()
		bar.value = it[1]
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.tooltip_text = it[2]
		cc.add_child(bar)
	cc.add_child(_note("Копья бьют конницу, конница — стрелков, стрелки — пехоту. В лесу, холмах и болоте конница вязнет, на равнине сильна. В дождь луки слабеют, в снег и зной тяжело всем."))
	# полководец
	var gc := _card("Полководец")
	var g: Dictionary = wr.general(a)
	if g.is_empty():
		gc.add_child(_note("Армию никто не ведёт: она бьётся на 8% хуже и дольше идёт по чужой земле."))
	else:
		gc.add_child(UiTheme.row(wr.gen_rank(g), cr.full_name(g)))
		gc.add_child(UiTheme.row("Военное искусство", "%d" % int(wr.gen_skill(g))))
		gc.add_child(UiTheme.row("Победы / поражения", "%d / %d" % [int(g.get("wins", 0)), int(g.get("losses", 0))]))
	if own:
		var ob := OptionButton.new()
		ob.add_item("— без полководца —", 0)
		ob.set_item_metadata(0, -1)
		var sel := 0
		for c in wr.gen_candidates(game.player):
			var busy: Dictionary = wr.commanding(int(c.id))
			var tag := ""
			if not busy.is_empty() and busy != a:
				tag = " (ведёт армию %d)" % int(busy.id)
			ob.add_item("%s · искусство %d%s" % [cr.full_name(c), int(wr.gen_skill(c)), tag])
			var idx := ob.item_count - 1
			ob.set_item_metadata(idx, int(c.id))
			if int(c.id) == int(a.gen):
				sel = idx
		ob.select(sel)
		ob.item_selected.connect(func(i):
			wr.assign(a, int(ob.get_item_metadata(i)))
			_refresh_panel())
		gc.add_child(ob)
		gc.add_child(_note("Полководцем можно поставить правителя, родню, придворных и нанятых воевод (в разделе «Армия»). Победы растят его чин и искусство, в бою он может пасть."))
	# тактика
	var tc := _card("Тактика: " + String(War.STANCES[String(a.stance)].name))
	tc.add_child(_note(String(War.STANCES[String(a.stance)].note)))
	if own:
		var tg := _grid2()
		tc.add_child(tg)
		for k in War.STANCES:
			var kk: String = k
			tg.add_child(_fit(_btn(String(War.STANCES[k].name), func():
				a.stance = kk
				_refresh_panel(), kk == String(a.stance))))
		# разделить по родам войск
		var sc := _card("Разделить по родам войск")
		var sg := _grid2()
		sc.add_child(sg)
		for k in War.ORDER:
			if float(r.get(k, 0.0)) >= 1.0 and int(a.units) > 1:
				var kk: String = k
				sg.add_child(_fit(_btn("Отделить: " + String(War.UNITS[k].name).to_lower(), func():
					var b: Dictionary = wr.split_kind(a, kk)
					if not b.is_empty():
						toast("Отделено: %s." % _men(int(b.units)))
					_after_action())))
		# передать тысячу соседней армии
		for b in game.sim.armies_of(game.player):
			if b != a and b.at == a.at:
				var bid: int = b.id
				var hb := HBoxContainer.new()
				hb.add_child(UiTheme.label("Армии %d передать:" % bid, 13))
				for k in War.ORDER:
					if float(r.get(k, 0.0)) >= 1.0:
						var kk: String = k
						var bt := _btn(String(War.UNITS[k].short), func():
							wr.transfer(a, game.sim.army_by_id(bid), kk)
							_after_action())
						bt.tooltip_text = "Передать тысячу: " + String(War.UNITS[k].name).to_lower()
						hb.add_child(bt)
				sc.add_child(hb)
	# осада
	var sp := int(a.get("siege", -1))
	if sp >= 0:
		_siege_card(sp, own)


func _siege_card(pid: int, own: bool) -> void:
	var wr = game.sim.war
	var s: Dictionary = wr.siege_of(pid)
	if s.is_empty():
		return
	var p: Dictionary = world["provinces"][pid]
	var c := _card("Осада: " + String(p.name))
	c.add_child(UiTheme.row("Идёт", "%d дн." % int(s.days)))
	c.add_child(UiTheme.row("Хлеба в городе", "на %d дн." % int(s.food)))
	c.add_child(UiTheme.row("Гарнизон", _men(int(p.army))))
	c.add_child(UiTheme.row("Стены", "%.1f из %d" % [wr.walls_eff(p), int(p.fort)]))
	c.add_child(UiTheme.row("Сила: ваша / города", "%d / %d" % [int(wr.siege_att(pid)), int(wr.siege_def(p))]))
	for k in War.EQUIP:
		var E: Dictionary = War.EQUIP[k]
		if s.equip.has(k):
			var v := float(s.equip[k])
			c.add_child(UiTheme.row(E.name, "готов" if v >= 1.0 else "строят: %d%%" % int(v * 100)))
	if not own:
		return
	var g := _grid2()
	c.add_child(g)
	for k in War.EQUIP:
		if not s.equip.has(k):
			var kk: String = k
			var E: Dictionary = War.EQUIP[k]
			var b := _btn("%s · %d мон." % [E.name, int(E.days) * 3], func():
				var r: Dictionary = wr.build_equip(pid, kk)
				if not r.ok:
					toast(r.why)
				_refresh_panel())
			b.tooltip_text = "%s. Строят около %d дн. (инженеры ускоряют)." % [E.note, int(E.days)]
			g.add_child(_fit(b))
	g.add_child(_fit(_btn("Штурм", func():
		var r: Dictionary = wr.assault(pid)
		toast(("Город взят!" if r.won else "Штурм отбит.") if r.ok else r.why)
		_after_action(), true)))
	g.add_child(_fit(_btn("Предложить сдаться", func():
		var r: Dictionary = wr.offer_surrender(pid)
		toast(r.why)
		_after_action())))
	c.add_child(_note("Город со стенами не взять с ходу. Пока стоит осада, в городе кончается хлеб; осадные машины рушат стены и ослабляют защиту. Голодный город сдаётся сам."))


## Состав набора: какие воины приходят при найме
func _doctrine_card(me: int) -> void:
	var wr = game.sim.war
	var n: Dictionary = world["nations"][me]
	var cur := String(wr.mil(n).doc)
	var c := _card("Состав набора: " + String(War.DOCTRINES[cur].name))
	var mix: Dictionary = wr.doc_mix(me)
	var parts: Array = []
	for k in War.ORDER:
		if mix.has(k):
			parts.append("%s %d%%" % [String(War.UNITS[k].name).to_lower(), int(round(float(mix[k]) * 100))])
	c.add_child(_note(", ".join(parts), UiTheme.TEXT))
	c.add_child(UiTheme.row("Цена найма и содержания", "×%.2f / ×%.2f" % [wr.doc_cost(me), wr.doc_upkeep(me)]))
	var g := _grid2()
	c.add_child(g)
	for k in War.DOCTRINES:
		var kk: String = k
		g.add_child(_fit(_btn(String(War.DOCTRINES[k].name), func():
			wr.mil(n).doc = kk
			_refresh_panel(), kk == cur)))
	c.add_child(_note("Без коней вместо конницы приходят копейщики (или мечники вместо рыцарей), без железа мечники становятся копейщиками, а арбалетчики — лучниками."))


func _generals_card(me: int) -> void:
	var wr = game.sim.war
	var cr = game.sim.court
	var c := _card("Полководцы")
	var list: Array = wr.gen_candidates(me).slice(0, 6)
	for g in list:
		var a: Dictionary = wr.commanding(int(g.id))
		c.add_child(UiTheme.row("%s · %d" % [cr.full_name(g), int(wr.gen_skill(g))], ("ведёт армию %d" % int(a.id)) if not a.is_empty() else "свободен"))
	var cost: float = wr.gen_cost(me)
	c.add_child(_btn("Нанять опытного воеводу · %d мон." % int(cost), func():
		var r: Dictionary = wr.hire_general(me)
		toast(("На службу пришёл %s." % cr.full_name(r.c)) if r.ok else r.why)
		_refresh_panel(), false, float(world["nations"][me].gold) < cost))
	c.add_child(_note("Поставить полководца во главе армии можно в карточке армии."))


func _reports_card(me: int) -> void:
	var reps: Array = game.sim.war.D.get("reports", []).filter(func(r): return int(r.att) == me or int(r.def) == me)
	if reps.is_empty():
		return
	var c := _card("Отчёты о битвах")
	for r in reps.slice(-6):
		var rr: Dictionary = r
		var won: bool = int(rr.won) == me
		c.add_child(_btn("%d г. · %s · %s" % [int(rr.y), rr.where, "победа" if won else "поражение"], func(): _show_report(rr)))


func _show_report(r: Dictionary) -> void:
	var me := game.player
	var na := func(i: int) -> String: return String(world["nations"][i].name) if i >= 0 else "вольные"
	_open_dialog(("Штурм " if r.get("kind", "") == "assault" else "Битва у ") + String(r.where))
	var mine_won: bool = int(r.won) == me
	dialog_box.add_child(_note("%d г. · %s · %s" % [int(r.y), String(War.TERRAIN_RU.get(String(r.terrain), r.terrain)), String(r.weather)], UiTheme.TEXT))
	dialog_box.add_child(_note(("Победа!" if mine_won else "Поражение.") if int(r.att) == me or int(r.def) == me else "Победила страна " + na.call(int(r.won)), Color("#7ee08a") if mine_won else Color("#ff8a7a")))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	for row in [["", na.call(int(r.att)), na.call(int(r.def))], ["Воинов", "%d тыс." % int(r.ua), "%d тыс." % int(r.uf)], ["Потери", "%d тыс." % int(r.la), "%d тыс." % int(r.lf)],
			["Состав", String(r.ca), String(r.cf)], ["Полководец", String(r.ga) if String(r.ga) != "" else "—", String(r.gf) if String(r.gf) != "" else "—"], ["Тактика", String(r.sa), String(r.sf)]]:
		for x in row:
			var l := UiTheme.label(x, 13)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(150, 0)
			g.add_child(l)
	dialog_box.add_child(g)
	if r.notes.size() > 0:
		dialog_box.add_child(_note("Что решило бой: " + ", ".join(r.notes) + "."))
	dialog_box.add_child(_btn("Закрыть", func(): dialog.visible = false, true))


## Состояние области на войне: кто держит, разрушения, восстановление, управление занятым краем
func _war_status_card(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	var oc = game.sim.occup
	var me := game.player
	var c := _card("Состояние: " + String(oc.status(p)))
	var ctrl := int(oc.controller(p))
	if ctrl >= 0 and ctrl != int(p.owner):
		c.add_child(UiTheme.row("Владелец / держит", "%s / %s" % [world["nations"][p.owner].base, world["nations"][ctrl].base]))
	var lost: float = oc.control_lost(p)
	if lost > 0.0:
		c.add_child(UiTheme.row("Под чужим контролем", "%d%% области" % int(lost * 100)))
	var dmg: Dictionary = p.get("dmg", {})
	var tot: float = oc.damage(p)
	c.add_child(UiTheme.row("Разрушения", "%d%%" % int(maxf(tot, game.sim.region_ruin(p)) * 100)))
	for k in Occup.DMG:
		if float(dmg.get(k, 0.0)) >= 0.05:
			c.add_child(UiTheme.row("· " + String(Occup.DMG[k]), "разрушено на %d%%" % int(float(dmg[k]) * 100)))
	if int(p.get("rebuild", 0)) > 0:
		c.add_child(_note("Идёт восстановление: ещё %d мес." % int(p.rebuild), Color("#7ee08a")))
	elif p.owner == me and (tot > 0.02 or game.sim.region_ruin(p) > 0.02):
		var cost: float = oc.rebuild_cost(p)
		c.add_child(_btn("Восстановить · %d мон." % int(cost), func():
			var r: Dictionary = oc.start_rebuild(p)
			toast("Начали отстраивать: полгода работ." if r.ok else r.why)
			_refresh_panel(), true, float(world["nations"][me].gold) < cost))
		c.add_child(_note("Само понемногу отстраивается в мире; за деньги — втрое быстрее. Лес и камень удешевляют работы."))
	var occ: int = oc.occupied_by(p)
	if occ == me:
		c.add_child(UiTheme.row("Сопротивление", "%d из 100" % int(p.get("resist", 0.0))))
		c.add_child(UiTheme.row("Отряд в городе", _men(int(world["subs"][p.city].get("gar", 0)))))
		var cur := String(p.get("adm", "temp"))
		c.add_child(_note("Управление: %s — %s." % [Occup.ADM[cur].name, Occup.ADM[cur].note]))
		var g := _grid2()
		c.add_child(g)
		for k in Occup.ADM:
			var kk: String = k
			g.add_child(_fit(_btn(String(Occup.ADM[k].name), func():
				var r: Dictionary = oc.set_adm(p, kk)
				if not r.ok:
					toast(r.why)
				_refresh_panel(), kk == cur)))
		c.add_child(_note("Область оккупирована: её доходы частью идут вам, но присоединить её можно только миром."))


## Мобилизация: резервы областей, сбор войск, расходы и удар по хозяйству
func _panel_mobil() -> void:
	side_title.text = "Мобилизация"
	var me := game.player
	var mo = game.sim.mobil
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	var lvl := int(mo.st(n).level)
	side_body.add_child(_big_pair("Призвано", "%d тыс." % int(mo.total_drawn(me)), "Можно призвать", "%d тыс." % int(mo.total_available(me))))
	# уровень: три карточки, выбранная — золотая
	var lc := _card("Уровень")
	var LV := {0: ["Мирное время", "Служат добровольцы. Хозяйство не страдает.", "peace"],
		1: ["Частичная мобилизация", "Больше людей и быстрее сбор. Хозяйство слабеет.", "army"],
		2: ["Полная мобилизация", "Все годные мужчины. Сильный удар по хозяйству, порядок падает.", "war"]}
	for k in [0, 1, 2]:
		var kk: int = k
		var b := _card_btn(String(LV[k][0]) + ("  ✓" if k == lvl else ""), String(LV[k][1]), String(LV[k][2]), func():
			mo.set_level(me, kk)
			_refresh_panel())
		if k == lvl:
			_card_mark(b, true)
		lc.add_child(b)
	# цена для хозяйства — коротко
	var ec := _card("Цена для хозяйства")
	ec.add_child(UiTheme.row("Ушло из хозяйства", "%d%%" % int(float(eco.get("labor_loss", 0.0)) * 100)))
	ec.add_child(UiTheme.row("Товары", "%+d%%" % int(round((float(eco.get("mob_goods_k", 1.0)) - 1.0) * 100))))
	ec.add_child(UiTheme.row("Налоги", "%+d%%" % int(round((float(eco.get("mob_tax_k", 1.0)) - 1.0) * 100))))
	ec.add_child(UiTheme.row("Паёк призванным", "−%s в год" % _fmt(float(eco.get("mob_upk", 0.0)))))
	var mm: int = mo.months_under_arms(me)
	if mm > 0:
		ec.add_child(UiTheme.row("Под ружьём", "%d мес.%s" % [mm, " — кризис растёт" if mm > 6 else ""]))
	# призвать
	var ac := _card("Призвать")
	var uc := game.sim.unit_cost(me)
	var ag := _grid2()
	ac.add_child(ag)
	for k in [5, 10, 20, 40]:
		var kk: int = k
		var can: bool = float(n.gold) >= uc * 2 and mo.total_available(me) >= 1
		var b2 := _card_btn("%d тыс." % k, "%d дн. · %d мон." % [mo.days_for(k, me), int(k * uc)], "", func():
			var r: Dictionary = mo.mobilize_all(me, kk)
			toast(("Сбор начат: %s." % _men(int(r.count))) if r.ok else r.why)
			_refresh_panel(), not can)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if not can:
			b2.tooltip_text = "Нет людей в резерве." if mo.total_available(me) < 1 else "Не хватает монет."
		ag.add_child(b2)
	ac.add_child(_note("Люди идут из всех областей в столицу."))
	# сбор идёт
	var q: Array = mo.st(n).queue
	if not q.is_empty():
		var qc := _card("Идёт сбор")
		for i in q.size():
			var it: Dictionary = q[i]
			var ii := i
			var h := HBoxContainer.new()
			var l := UiTheme.label("%s · %s · ещё %d дн." % [world["provinces"][int(it.pid)].name, _men(int(it.units)), int(it.left)], 13)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			h.add_child(_btn("Отменить", func():
				mo.cancel(me, ii)
				_refresh_panel()))
			qc.add_child(h)
	# стража
	var cp: Dictionary = world["provinces"][int(n.capital)]
	var gc := _card("Стража столицы")
	gc.add_child(UiTheme.row("В столице", "%s из %d тыс." % [_men(int(cp.army)), mo.guard_cap(me)]))
	var full: bool = int(cp.army) >= mo.guard_cap(me)
	var gb := _card_btn("Нанять в стражу 1 тыс.", "%d монет" % int(uc * 1.2), "people", func():
		var r: Dictionary = mo.hire_guard(me, 1)
		toast("Стража пополнена." if r.ok else r.why)
		_refresh_panel(), full)
	if full:
		gb.tooltip_text = "Стража уже полная."
	gc.add_child(gb)
	# распустить
	var idle: Array = game.sim.armies_of(me).filter(func(a): return a.path.is_empty() and int(a.get("siege", -1)) < 0)
	var dc := _card("Демобилизация")
	var tot: int = idle.reduce(func(s2, a): return s2 + int(a.units), 0)
	var db := _card_btn("Распустить стоящие войска · %d тыс." % tot, "Люди вернутся домой за 2 месяца.", "people", func():
		for a in idle:
			mo.demobilize(a)
		toast("Войска распущены по домам.")
		_after_action(), idle.is_empty())
	if idle.is_empty():
		db.tooltip_text = "Нет стоящих войск."
	dc.add_child(db)
	var rt: Array = mo.st(n).ret
	if rt.size() > 0:
		dc.add_child(UiTheme.row("Возвращаются домой", "%d тыс." % rt.reduce(func(s2, r): return s2 + int(r.units), 0)))
	# резервы: только 6 крупнейших, остальное — на карте «Мобилизация»
	var tc := _card("Резервы областей")
	var provs: Array = game.sim.provinces_of(me)
	provs.sort_custom(func(a, b): return mo.available(a) > mo.available(b))
	for pp in provs.slice(0, 6):
		var pid: int = pp.id
		var rb := _card_btn("%s · можно %d тыс." % [pp.name, int(mo.available(pp))], "призвано %.1f из %.1f" % [mo.drawn(pp), mo.reserve(pp)], "", func(): _open_panel("province", pid, true))
		tc.add_child(rb)
	if provs.size() > 6:
		tc.add_child(_note("Остальные — на карте в режиме «Мобилизация»."))


## Мирные переговоры: игрок выбирает отдельные области, контрибуцию и вассалитет; видно цену и вероятность согласия
var _peace_sel := {}
var _peace_subs := {}
var _peace_rep := 0
var _peace_vassal := false


func _peace_dialog(foe: int) -> void:
	var me := game.player
	var sim := game.sim
	var oc = sim.occup
	game.paused = true
	_open_dialog("Переговоры: " + String(world["nations"][foe].name))
	var my_pts: int = oc.available_pts(me, foe)
	var their_pts: int = oc.available_pts(foe, me)
	var info := GridContainer.new()
	info.columns = 3
	info.add_theme_constant_override("h_separation", 16)
	for row in [["", "Вы", String(world["nations"][foe].base)], ["Очки войны", str(maxi(0, sim.war_score(me, foe))), str(maxi(0, sim.war_score(foe, me)))],
			["Можно потребовать", str(my_pts), str(their_pts)], ["Усталость", str(int(world["nations"][me].weary)), str(int(world["nations"][foe].weary))],
			["Войско", "%d тыс." % sim.strength(me), "%d тыс." % sim.strength(foe)],
			["Занято городов", str(sim.provinces_of(foe).filter(func(q): return oc.occupied_by(q) == me).size()), str(sim.provinces_of(me).filter(func(q): return oc.occupied_by(q) == foe).size())]]:
		for x in row:
			info.add_child(UiTheme.label(x, 13))
	dialog_box.add_child(info)
	dialog_box.add_child(_note("Отметьте области целиком или отдельные посёлки и деревни. Занятые вами — дешевле. Главный город области переходит только вместе со всей областью."))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, 230)
	var lst := VBoxContainer.new()
	sc.add_child(lst)
	dialog_box.add_child(sc)
	var provs: Array = sim.provinces_of(foe)
	provs.sort_custom(func(a, b): return int(oc.occupied_by(a) == me) > int(oc.occupied_by(b) == me) or (oc.occupied_by(a) == oc.occupied_by(b) and oc.demand_cost(a.id, me) < oc.demand_cost(b.id, me)))
	var total_l := UiTheme.label("", 14, Color("#f5c518"))
	var upd := func():
		var t := {"provs": _peace_sel.keys(), "subs": _peace_subs.keys(), "rep": _peace_rep, "vassal": _peace_vassal}
		var c: int = oc.treaty_cost(me, foe, t)
		var ch: float = oc.accept_chance(me, foe, c)
		total_l.text = "Требования: %d очков из %d · согласятся с вероятностью %d%%" % [c, my_pts, int(ch * 100)]
	for pp in provs:
		var pid: int = pp.id
		var cb := CheckBox.new()
		var tag := " · занята вами" if oc.occupied_by(pp) == me else (" · столица" if int(world["nations"][foe].capital) == pid else "")
		cb.text = "%s — %d очк. (развитие %d, стены %d)%s" % [pp.name, oc.demand_cost(pid, me), int(pp.dev), int(pp.fort), tag]
		cb.button_pressed = _peace_sel.has(pid)
		cb.add_theme_font_size_override("font_size", 13)
		cb.toggled.connect(func(on):
			if on:
				_peace_sel[pid] = true
			else:
				_peace_sel.erase(pid)
			upd.call())
		lst.add_child(cb)
		# отдельные посёлки и деревни: можно взять часть области
		for sid in pp.subs:
			var sbx: Dictionary = world["subs"][sid]
			if sbx.kind == "city" or int(oc.sub_owner(sbx)) != foe:
				continue
			var ssid: int = sid
			var scb := CheckBox.new()
			scb.text = "      · %s (%s) — %d очк.%s" % [sbx.name, "посёлок" if sbx.kind == "town" else "деревня", oc.sub_cost(sid, me), " · занята вами" if int(sbx.occ) == me else ""]
			scb.button_pressed = _peace_subs.has(ssid)
			scb.add_theme_font_size_override("font_size", 12)
			scb.toggled.connect(func(on):
				if on:
					_peace_subs[ssid] = true
				else:
					_peace_subs.erase(ssid)
				upd.call())
			lst.add_child(scb)
	var rh := HBoxContainer.new()
	rh.add_child(UiTheme.label("Контрибуция:", 13))
	for m in [0, 12, 24, 36]:
		var mm: int = m
		var b := _btn("нет" if m == 0 else "%d мес." % m, func():
			_peace_rep = mm
			_peace_dialog(foe), mm == _peace_rep)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.custom_minimum_size = Vector2(78, 30)
		rh.add_child(b)
	dialog_box.add_child(rh)
	if foe != me and sim.provinces_of(foe).size() <= 6:
		var vc := CheckBox.new()
		vc.text = "Сделать страну вассалом"
		vc.button_pressed = _peace_vassal
		vc.toggled.connect(func(on):
			_peace_vassal = on
			upd.call())
		dialog_box.add_child(vc)
	dialog_box.add_child(total_l)
	upd.call()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_fit(_btn("Предложить мир", func():
		var t := {"provs": _peace_sel.keys(), "subs": _peace_subs.keys(), "rep": _peace_rep, "vassal": _peace_vassal}
		var c: int = oc.treaty_cost(me, foe, t)
		var ch: float = oc.accept_chance(me, foe, c)
		if randf() < ch:
			oc.apply_treaty(me, foe, t)
			toast("Мир подписан на ваших условиях.")
			_peace_sel.clear()
			_peace_subs.clear()
			_peace_rep = 0
			_peace_vassal = false
			dialog.visible = false
			_after_action()
		else:
			toast("Они отказались: условия слишком тяжелы для их положения.")
			game.sim.add_rel(me, foe, -3), true)))
	h.add_child(_fit(_btn("Белый мир", func():
		if randf() < oc.accept_chance(me, foe, 0):
			game.sim.make_peace(me, foe, true)
			toast("Мир без условий.")
			dialog.visible = false
			_after_action()
		else:
			toast("Они не хотят мира без условий."))))
	h.add_child(_fit(_btn("Закрыть", func(): dialog.visible = false)))
	dialog_box.add_child(h)


func _panel_army() -> void:
	side_title.text = "Армия"
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco: Dictionary = sim.economy(me)
	var field: Array = sim.armies_of(me)
	var towns: Array = sim.provinces_of(me).filter(func(p): return p.army > 0)
	var mb = sim.mobil
	# две главные цифры крупно
	side_body.add_child(_big_pair("В строю", "%d тыс." % sim.strength(me), "Можно призвать", "%d тыс." % int(mb.total_available(me))))
	# из кого войско и сколько стоит
	var c0 := _card("Из кого войско")
	c0.add_child(UiTheme.row("Призванные · паёк", "%d тыс. · −%s в год" % [int(eco.get("mob_units", 0)), _fmt(float(eco.get("mob_upk", 0.0)))]))
	c0.add_child(UiTheme.row("Наёмники · контракт", "%d тыс. · −%s в год" % [int(eco.get("mercs", 0)), _fmt(float(eco.get("mercs_upk", 0.0)))]))
	c0.add_child(UiTheme.row("Стража и постоянные", "%d тыс. · −%s в год" % [int(eco.get("reg_units", 0)), _fmt(float(eco.get("reg_upk", 0.0)))]))
	var mo: int = mb.months_under_arms(me)
	var hit := 1.0 - float(mb.econ_k(me)[0])
	if hit > 0.005:
		c0.add_child(_note("Хозяйство без рабочих рук: товары −%d%%%s." % [int(round(hit * 100)), (", под ружьём %d мес." % mo) if mo > 0 else ""], Color("#ffb070")))
	# как набрать войско: три карточки
	var c1 := _card("Набрать войско")
	c1.add_child(_card_btn("Мобилизация", "Дёшево (паёк), но хозяйство слабеет. Сбор несколько дней.", "people", func(): _open_panel("mobil", -1, true)))
	var offs: Array = sim.merc_offers(me)
	for of in offs:
		var o: Dictionary = of
		var can: bool = float(n.gold) >= float(o.cost)
		var b := _card_btn("Наёмники «%s» · %d тыс." % [o.name, int(o.units)], "Задаток %s · жалованье %s в год. Хозяйство не страдает." % [_fmt(o.cost), _fmt(int(o.units) * sim.MERC_PAY)], "coins", func():
			var r: Dictionary = sim.hire_mercs(me, o)
			toast("Наёмники пришли в столицу." if r.ok else r.why)
			_refresh_panel(), not can)
		if not can:
			b.tooltip_text = "Не хватает монет: нужно %s." % _fmt(o.cost)
		c1.add_child(b)
	if int(n.get("mercs", 0)) > 0:
		c1.add_child(_fit(_btn("Распустить наёмников (%d тыс.)" % int(n.mercs), func():
			sim.dismiss_mercs(me)
			_refresh_panel())))
	# войска: каждое — карточка, нажал — выбрано и показано на карте
	var c := _card("Войска · %d" % field.size())
	if field.is_empty():
		c.add_child(_note("Войск в поле нет."))
	var wr = sim.war
	for a in field:
		var aid: int = a.id
		var where: String = ("в пути, ещё " + _hours(sim.path_hours(a.path, a.at))) if not a.path.is_empty() else world["subs"][a.at].name
		var gch: Dictionary = wr.general(a)
		var tag := " · наёмники" if a.get("merc", false) else ""
		var sub := "%s · %s · дух %d%s" % [where, wr.describe(a), int(a.morale), (" · " + sim.court.full_name(gch)) if not gch.is_empty() else ""]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var cb := _card_btn("Армия %d · %s%s" % [aid, _men(a.units), tag], sub, "army_tab", func():
			_cam_to(map.army_pos(sim.army_by_id(aid)))
			_select_armies([aid]))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cb)
		var sp := _btn("Делить", func():
			sim.split(sim.army_by_id(aid))
			_after_action(), false, a.units < 2)
		sp.tooltip_text = "Разделить пополам"
		sp.custom_minimum_size = Vector2(96, 0)
		row.add_child(sp)
		c.add_child(row)
	var ids: Array = field.map(func(a): return a.id)
	if ids.size() > 1:
		var g := _grid2()
		c.add_child(g)
		g.add_child(_fit(_btn("Выбрать все", func(): _select_armies(ids))))
		g.add_child(_fit(_btn("Объединить все", func():
			var m := sim.merge(ids)
			if not m.is_empty():
				toast("Армии объединены: %s." % _men(m.units))
			_after_action(), true)))
	if not towns.is_empty():
		var c2 := _card("В городах")
		for p in towns:
			var pid: int = p.id
			c2.add_child(_card_btn("%s · %s" % [p.name, _men(p.army)], "Нажмите — вывести всех в поле", "neighbor", func(): _muster(pid, false)))
	_doctrine_card(me)
	_generals_card(me)
	_reports_card(me)
	_war_econ_card(me)


## Две крупные цифры рядом: «в строю» и «можно призвать»
func _big_pair(t1: String, v1: String, t2: String, v2: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for pr in [[t1, v1], [t2, v2]]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiTheme.card_skin())
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		var a := UiTheme.label(String(pr[0]).to_upper(), 12, Color("#d9b84a"))
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(a)
		var b := UiTheme.label(String(pr[1]), 26, Color("#f3e6c2"))
		b.add_theme_font_override("font", UiTheme.font("title"))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(b)
		h.add_child(p)
	return h


## Кнопка-карточка: значок, заголовок и строчка пояснения; рамка, подсветка при наведении
func _card_btn(title: String, sub: String, icon: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.disabled = disabled
	b.tooltip_text = title + ("\n" + sub if sub != "" else "") if title.length() + sub.length() > 70 else ""
	b.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if disabled else Control.CURSOR_POINTING_HAND
	var base := 52.0 if sub != "" else 40.0
	b.custom_minimum_size = Vector2(0, base)
	b.add_theme_stylebox_override("normal", UiTheme.card_skin())
	var hv := UiTheme.card_skin().duplicate()
	hv.modulate_color = Color(1.35, 1.25, 1.05)
	b.add_theme_stylebox_override("hover", hv)
	var pr := UiTheme.card_skin().duplicate()
	pr.modulate_color = Color(0.8, 0.8, 0.85)
	b.add_theme_stylebox_override("pressed", pr)
	var ds := UiTheme.card_skin().duplicate()
	ds.modulate_color = Color(0.6, 0.6, 0.6)
	b.add_theme_stylebox_override("disabled", ds)
	# содержимое — подписи внутри кнопки: заголовок жирнее, пояснение мельче и тусклее
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side_k in ["margin_left", "margin_right"]:
		mc.add_theme_constant_override(side_k, 13)
	mc.add_theme_constant_override("margin_top", 7)
	mc.add_theme_constant_override("margin_bottom", 7)
	b.add_child(mc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 11)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(h)
	if icon != "":
		var ic := PixelIcons.rect(icon, 28)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if disabled:
			ic.modulate = Color(1, 1, 1, 0.5)
		h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var tl := UiTheme.label(title, 15, Color("#f6ecd2") if not disabled else Color(0.75, 0.71, 0.6, 0.6))
	tl.add_theme_font_override("font", UiTheme.font("bold"))
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tl)
	b.set_meta("title_lbl", tl)
	if sub != "":
		var sl := UiTheme.label(sub, 12, Color("#bfb391") if not disabled else Color(0.6, 0.58, 0.5, 0.55))
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(sl)
		b.set_meta("sub_lbl", sl)
	if not disabled:
		var arr := UiTheme.label("›", 22, Color("#d9b14a"))
		arr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(arr)
		b.mouse_entered.connect(func():
			tl.add_theme_color_override("font_color", Color("#ffe8a8"))
			arr.add_theme_color_override("font_color", Color("#ffe27a")))
		b.mouse_exited.connect(func():
			tl.add_theme_color_override("font_color", Color(b.get_meta("title_col", Color("#f6ecd2"))))
			arr.add_theme_color_override("font_color", Color("#d9b14a")))
	# высота кнопки следует за подписями (длинный текст переносится)
	mc.minimum_size_changed.connect(func():
		b.custom_minimum_size.y = maxf(base, mc.get_combined_minimum_size().y))
	b.pressed.connect(cb)
	return b


## Выбранная или особая кнопка-карточка: золотая рамка или свой цвет заголовка
func _card_mark(b: Button, gold: bool, col := Color(-1, 0, 0)) -> void:
	var tl: Label = b.get_meta("title_lbl", null)
	var sl: Label = b.get_meta("sub_lbl", null)
	if gold:
		b.add_theme_stylebox_override("normal", UiTheme.btn_skin("primary"))
		b.add_theme_stylebox_override("hover", UiTheme.btn_skin("primary_hover"))
		col = Color("#2a1806")
		if sl:
			sl.add_theme_color_override("font_color", Color("#4a3410"))
	if col.r >= 0 and tl:
		b.set_meta("title_col", col)
		tl.add_theme_color_override("font_color", col)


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
	_region_flags_card(me)


## Нужды народа: сколько еды, одежды, вина и инструментов он смог купить за месяц
func _needs_card(id: int) -> void:
	var em: Dictionary = world["nations"][id].get("eco_m", {})
	var c := _card("Нужды народа")
	if em.is_empty():
		c.add_child(_note("Сведения появятся через месяц игры."))
		return
	var cov: Dictionary = em.get("cover", {})
	for nd in [["food", "Еда", "bread", "хлеб, рыба и зерно"], ["clothes", "Одежда", "clothes", "сукно и кожа → портняжная"], ["wine", "Вино", "wine", "виноград → винодельня"], ["tools", "Инструменты", "tools", "железо и доски → инструментальная"]]:
		var v := clampf(float(cov.get(nd[0], 0)), 0.0, 1.0)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.add_child(PixelIcons.rect(nd[2], 24))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		var l := UiTheme.label(nd[1], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(l)
		top.add_child(UiTheme.label("%d%%" % int(v * 100), 14, Color("#7fd38a") if v >= 0.95 else (Color("#e8d27a") if v >= 0.5 else Color("#ff8a7a"))))
		vb.add_child(top)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.value = v
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		vb.add_child(bar)
		vb.add_child(_note(nd[3]))
		h.add_child(vb)
		c.add_child(h)
	c.add_child(_note("Народ покупает товары из запасов страны, выручка идёт в казну. Сытый и одетый народ растёт быстрее и довольнее."))


## Мастерские страны: сколько их, работники, выпуск и прибыль в год по нынешним ценам
func _workshops_card(id: int) -> void:
	var bc := game.sim.bld_count(id)
	var em: Dictionary = world["nations"][id].get("eco_m", {})
	var c := _card("Мастерские и промыслы")
	var any := false
	var total := 0.0
	var prices: Dictionary = world.get("prices", {})
	for b in Buildings.DEFS:
		var D: Dictionary = Buildings.DEFS[b]
		if not bc.has(b) or not D.has("make"):
			continue
		any = true
		var e := Buildings.econ(b, prices)
		var k: int = bc[b]
		total += e.profit * 12.0 * k
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var main_g: String = D.make.keys()[0]
		h.add_child(PixelIcons.rect(main_g, 24))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		var l := UiTheme.label("%s ×%d" % [D.name, k], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(l)
		var pr: float = e.profit * 12.0 * k
		top.add_child(UiTheme.label(("+" if pr >= 0 else "") + _fmt(pr) + " в год", 14, Color("#7fd38a") if pr >= 0 else Color("#ff8a7a")))
		vb.add_child(top)
		vb.add_child(_note("%s · работников %d" % [Buildings.recipe(b), e.workers * k]))
		h.add_child(vb)
		c.add_child(h)
	if not any:
		c.add_child(_note("Мастерских пока нет. Постройте ферму, овчарню, рудник, а потом мельницу, ткацкую или плавильню (вкладки «Сырьё» и «Ремесло» в окне города)."))
		return
	c.add_child(UiTheme.row("Прибыль всех мастерских", ("+" if total >= 0 else "") + _fmt(total) + " в год"))
	c.add_child(UiTheme.row("Работников в мастерских", "%d тыс." % int(float(em.get("workers", 0)) * 0.1 + 0.5) if int(em.get("workers", 0)) >= 10 else "%d чел." % (int(em.get("workers", 0)) * 100)))
	if int(em.get("idle", 0)) > 0:
		c.add_child(_note("Стоят без сырья: %d мастерских. Постройте промыслы, которые их кормят." % int(em.idle), Color("#f0a090")))
	if float(em.get("tools", 0)) > 0.05:
		c.add_child(_note("Инструменты прибавляют мастерским %d%% выпуска." % int(float(em.tools) * 20), Color("#7fd38a")))


## Цепочки производства картинками: сырьё → мастерская → товар
func _chains_card() -> void:
	var c := _card("Цепочки производства")
	for ch in Buildings.CHAINS:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		for i in ch.size():
			var k: String = ch[i]
			if i % 2 == 0:
				var ic := PixelIcons.rect(k, 24)
				ic.tooltip_text = Buildings.GOODS[k]["name"]
				ic.mouse_filter = Control.MOUSE_FILTER_PASS
				h.add_child(ic)
			else:
				h.add_child(UiTheme.label("→ " + Buildings.DEFS[k]["name"] + " →", 12, UiTheme.MUTED))
		c.add_child(h)


## Флаги всех областей страны: косицы со знаками, по две в ряд
func _region_flags_card(id: int) -> void:
	var list: Array = game.sim.provinces_of(id)
	if list.is_empty():
		return
	var c := _card("Флаги областей")
	var g := _grid2()
	for p in list:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: bool = world["nations"][id]["capital"] == p.id
		h.add_child(FlagRect.new().setup(world, id, Vector2(36, 24), -1 if cap else int(p.id)))
		var l := UiTheme.label(p.name + (" · столица" if cap else ""), 13, Color("#ffd84a") if cap else UiTheme.TEXT)
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		g.add_child(h)
	c.add_child(g)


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
	side_body.add_child(_big_pair("Казна", _fmt(n.gold), "Итог за год", ("+" if eco.net >= 0 else "−") + _fmt(absf(float(eco.net)))))
	# Приход и расход — отдельными карточками, крупное сверху, пустое не показываем
	var pl := float(eco.get("price_lvl", 1.0))
	var inc: Array = [["Подати", eco.get("taxes", 0)], ["Товары мастерских", eco.get("goods", 0)], ["Паломники", eco.get("pilgrims", 0)],
		["Занятые земли", eco.get("occ_inc", 0)]]
	var known := float(eco.army_upk) + float(eco.wages) * pl + float(eco.get("b_upk_pl", 0)) + float(eco.court) + float(eco.get("debt_pay", 0)) + float(eco.get("inst_upk", 0))
	var out: Array = [["Жалованье войску", eco.get("army_upk", 0)], ["Зарплаты мастеров", float(eco.get("wages", 0)) * pl], ["Содержание построек", eco.get("b_upk_pl", 0)],
		["Двор и чиновники", eco.get("court", 0)], ["Выплаты по займам", eco.get("debt_pay", 0)], ["Церковь и учреждения", eco.get("inst_upk", 0)],
		["Прочее", maxf(0.0, float(eco.upkeep) - known)]]
	# доход в минусе (мастерские работают в убыток) показываем в расходах
	for it in inc:
		if float(it[1]) < -0.5:
			out.append([it[0] + ": убыток", -float(it[1])])
	for pair in [["Откуда деньги", inc, "+", Color("#7fd38a")], ["Куда уходят", out, "−", Color("#ff9a8a")]]:
		var lst: Array = (pair[1] as Array).filter(func(x): return float(x[1]) >= 0.5)
		lst.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
		var cc := _card(pair[0])
		if lst.is_empty():
			cc.add_child(_note("Пока ничего."))
		for it in lst:
			var rw := UiTheme.row(it[0], pair[2] + _fmt(float(it[1])))
			cc.add_child(rw)
	var c := _card("Страна")
	c.add_child(UiTheme.row("Народ", "%.1f млн" % (eco.pop * 100 / 1000000.0)))
	c.add_child(UiTheme.row("Размер городов", str(eco.dev)))
	c.add_child(UiTheme.row("Новобранцы", "%d из %d тыс." % [int(n.manpower), int(eco.mp_cap)]))
	var partners: Array = game.sim.partners_of(me).map(func(m): return m.base)
	c.add_child(UiTheme.row("Договоры", ", ".join(partners) if partners.size() > 0 else "нет"))
	# Куда пойти дальше: разделы хозяйства одной кнопкой
	var g := VBoxContainer.new()
	g.add_theme_constant_override("separation", 4)
	side_body.add_child(g)
	for it in [["Бюджет и подати", "Налоги, займы, монета", "finance", "finance"], ["Рынок", "Цены, пути, договоры", "trade", "market"],
			["Постройки", "Что строить и где", "build", "build"], ["Сословия", "Знать, духовенство, купцы", "est_nobles", "estates"]]:
		var key: String = it[3]
		g.add_child(_card_btn(it[0], it[1], it[2], func(): _open_panel(key, -1, true)))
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
	_needs_card(me)
	_workshops_card(me)
	_chains_card()
	_mood_card(me)


# ---------- Мировой рынок ----------

## Торговые пути страны: как везут товар к каждому партнёру, во что обходится доставка, проливы
func _routes_card(me: int) -> void:
	var sim := game.sim
	if sim.routes.is_empty():
		sim.refresh_routes()
	var tm: Dictionary = world["nations"][me].get("trade_m", {})
	var rc := _card("Торговые пути")
	rc.add_child(_fit(_btn("Убрать пути с карты" if map.show_routes else "Показать пути на карте", func():
		map.show_routes = not map.show_routes
		map._redraw_dyn()
		_refresh_panel(), not map.show_routes)))
	var del_y := float(tm.get("delivery", 0)) * 12.0
	var tp_y := float(tm.get("toll_paid", 0)) * 12.0
	var tl_y := float(tm.get("tolls", 0)) * 12.0
	rc.add_child(UiTheme.tiles([["Доставка", "−" + _fmt(del_y), UiTheme.TEXT, "route_cart"], ["Проливы", "−" + _fmt(tp_y), UiTheme.TEXT, "strait"],
		["Сбор", "+" + _fmt(tl_y), Color("#7fd38a") if tl_y > 0 else UiTheme.TEXT, "coins"]], 3))
	var port := sim.trade_port(me)
	if port < 0:
		rc.add_child(_note("У вас нет выхода к морю: товар ходит только караванами и по рекам.", Color("#ffb070")))
	else:
		var pb: Array = world["subs"][port].get("bld", [])
		var kind := "торговый порт" if pb.has("trade_port") else ("пристань" if pb.has("fishery") or pb.has("shipyard") or pb.has("war_port") else "берег без пристани, морская доставка дороже")
		rc.add_child(_note("Корабли уходят из %s (%s). Торговый порт, склад и караван-сарай удешевляют доставку. Значок у страны: корабль — морем, барка — по реке, караван — по суше." % [world["subs"][port].name, kind]))
	var list: Array = []
	for m in world["nations"]:
		if not m.alive or m.id == me:
			continue
		var r: Dictionary = sim.route_of(me, m.id)
		list.append([m, r, float(sim.route_flow.get(sim.key(me, m.id), 0.0))])
	list.sort_custom(func(u, v): return u[2] > v[2] if u[2] != v[2] else (float(u[1].get("cost", 9)) < float(v[1].get("cost", 9))))
	var shown := 0
	for it in list:
		if shown >= 8:
			break
		shown += 1
		var m: Dictionary = it[0]
		var r: Dictionary = it[1]
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var fr := FlagRect.new().setup(world, m.id, Vector2(27, 18))
		fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(fr)
		var nm := UiTheme.label(m.base, 14)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		if r.is_empty():
			h.add_child(UiTheme.label("пути нет", 13, Color("#ff8a7a")))
		else:
			var ic: String = {"sea": "route_ship", "river": "route_barge", "land": "route_cart"}.get(r.mode, "routes")
			if r.mode == "land" and PixelTroops.style_of(world["nations"][me]) != "knights":
				ic = "route_camel"
			var ir := TextureRect.new()
			ir.texture = PixelIcons.tex(ic)
			ir.custom_minimum_size = Vector2(22, 22)
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			h.add_child(ir)
			var tot := float(r.cost) + float(r.get("toll", 0.0))
			var txt := "%d дн. +%d%%" % [maxi(1, int(round(float(r.hours) / 8.0))), int(round(tot * 100))]
			var col := UiTheme.TEXT if tot <= Sim.ROUTE_MAX else Color("#ff8a7a")
			var tl := UiTheme.label(txt, 13, col)
			h.add_child(tl)
			var tips: Array = ["Везут %s, в пути %d дн. Доставка дороже цены товара на %d%%." % [Sim.ROUTE_MODE[r.mode], maxi(1, int(round(float(r.hours) / 8.0))), int(round(float(r.cost) * 100))]]
			for t2 in r.get("tolls", []):
				var st: Dictionary = sim.straits[int(t2[0])]
				tips.append("%s: страна %s берёт %d%% за проход." % [st.name, world["nations"][int(t2[1])]["base"], int(Sim.STRAIT_TOLL * 100)])
			if tot > Sim.ROUTE_MAX:
				tips.append("Слишком далеко: везти невыгодно, торговли нет.")
			h.tooltip_text = "\n".join(tips)
		rc.add_child(h)
	if list.size() > shown:
		rc.add_child(_note("Ещё %d стран дальше по списку." % (list.size() - shown)))
	# свои проливы
	var mine_st: Array = []
	for st in sim.straits:
		if sim.strait_owner(st) == me:
			var on_route := false
			for rk in sim.routes:
				if sim.routes[rk].get("straits", []).has(st.id):
					on_route = true
					break
			if on_route:
				mine_st.append(st.name)
	if mine_st.size() > 0:
		rc.add_child(_note("Ваши проливы на торговых путях: %s. Чужие корабли платят вам за проход, а в войну вы закрываете их для врага." % ", ".join(mine_st), Color("#ffd84a")))


## Числа: графики хозяйства страны за десять лет, сравнение с соседями, что делаем и с кем торгуем
func _panel_stats() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	side_title.text = "Числа и графики"
	var alive: Array = world["nations"].filter(func(x): return x.alive)
	alive.sort_custom(func(a, b): return sim.econ_power(a.id) > sim.econ_power(b.id))
	var rank := 1
	for i in alive.size():
		if alive[i].id == me:
			rank = i + 1
	var inc: Array = sim.stat(me, "income")
	var gr := 0.0
	if inc.size() >= 13:
		gr = float(inc[inc.size() - 1]) / maxf(1.0, float(inc[inc.size() - 13])) - 1.0
	side_body.add_child(UiTheme.tiles([["Место", "%d/%d" % [rank, alive.size()], UiTheme.TEXT, "coins"],
		["Доход", "%+.0f%%" % (gr * 100.0), Color("#7fd38a") if gr >= 0 else Color("#ff8a7a"), "income"],
		["Сила", _fmt(sim.econ_power(me)), UiTheme.TEXT, "stats"]], 3))
	side_body.add_child(_note("Место среди всех стран по силе хозяйства, рост дохода за год. Записи за последние десять лет, по месяцам. Сила хозяйства — доход за год и стоимость всего, что сделали мастерские."))
	var c1 := _card("Доход и расход")
	c1.add_child(LineChart.new().setup([{"data": sim.stat(me, "income"), "color": Color("#7fd38a"), "name": "доход"},
		{"data": sim.stat(me, "upkeep"), "color": Color("#ff8a7a"), "name": "расход"}], 150.0, false, "10 лет назад"))
	var c2 := _card("Казна")
	c2.add_child(LineChart.new().setup([{"data": sim.stat(me, "gold"), "color": Color("#f5c518"), "name": "казна"}], 110.0, true))
	var c3 := _card("Вывоз и ввоз")
	c3.add_child(LineChart.new().setup([{"data": sim.stat(me, "export"), "color": Color("#6fb8ff"), "name": "вывоз"},
		{"data": sim.stat(me, "import"), "color": Color("#e8a04a"), "name": "ввоз"}], 130.0))
	var c4 := _card("Народ и порядок")
	c4.add_child(LineChart.new().setup([{"data": sim.stat(me, "mood"), "color": Color("#d8a0ff"), "name": "настроение"},
		{"data": sim.stat(me, "stab"), "color": Color("#9cc3ff"), "name": "порядок"}], 130.0, true))
	c4.add_child(LineChart.new().setup([{"data": sim.stat(me, "pop"), "color": Color("#7fd38a"), "name": "народ, млн"}], 90.0))
	# сравнение с соседями и сильнейшими
	var cmp: Array = []
	var cols := [Color("#f5c518"), Color("#6fb8ff"), Color("#ff8a7a"), Color("#7fd38a"), Color("#d8a0ff")]
	cmp.append(n)
	for a in alive:
		if cmp.size() >= 5:
			break
		if a.id != me:
			cmp.append(a)
	var c5 := _card("Сила хозяйства: вы и сильнейшие")
	var ser: Array = []
	for i in cmp.size():
		ser.append({"data": sim.stat(cmp[i].id, "power"), "color": cols[i], "name": "вы" if cmp[i].id == me else String(cmp[i].base)})
	c5.add_child(LineChart.new().setup(ser, 170.0))
	# цены главных товаров
	var c6 := _card("Мировые цены за три года")
	var pser: Array = []
	var pc := [["grain", Color("#e8c64a")], ["cloth", Color("#ff8a7a")], ["iron", Color("#9cc3ff")], ["wine", Color("#d8a0ff")]]
	for it in pc:
		pser.append({"data": world["market"].get(it[0], {}).get("hist", []), "color": it[1], "name": Buildings.GOODS[it[0]]["name"].to_lower()})
	c6.add_child(LineChart.new().setup(pser, 140.0))
	# что делаем
	var made: Dictionary = n.get("eco_m", {}).get("made", {})
	var mr: Array = []
	for g in made:
		if float(made[g]) > 0.05:
			mr.append([g, Buildings.GOODS[g]["name"], float(made[g]) * sim.price(g) * 12.0, Color("#c9a24a")])
	mr.sort_custom(func(a, b): return a[2] > b[2])
	var c7 := _card("Что делаем: стоимость за год")
	if mr.is_empty():
		c7.add_child(_note("Мастерских пока нет."))
	else:
		c7.add_child(BarChart.new().setup(mr.slice(0, 8)))
	# с кем торгуем
	var pt: Dictionary = n.get("trade_m", {}).get("partners", {})
	var tr: Array = []
	for k in pt:
		var m: Dictionary = world["nations"][int(k)]
		tr.append(["", m.base, float(pt[k]) * 12.0, m.color])
	var ext := float(n.get("trade_m", {}).get("ext", 0.0)) * 12.0
	if ext > 0.5:
		tr.append(["route_ship", "заморье", ext, Color("#6fb8ff")])
	tr.sort_custom(func(a, b): return a[2] > b[2])
	var c8 := _card("С кем торгуем: оборот за год")
	if tr.is_empty():
		c8.add_child(_note("Торговли пока нет."))
	else:
		c8.add_child(BarChart.new().setup(tr.slice(0, 8)))


## Гильдии, торговые компании, вложения в чужие страны и чужие мастерские у нас
func _panel_guilds() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	side_title.text = "Гильдии и компании"
	side_body.add_child(UiTheme.tiles([["Компании", "+" + _fmt(eco.get("div", 0)), UiTheme.TEXT, "company"],
		["Вложения", "+" + _fmt(eco.get("inv_in", 0)), UiTheme.TEXT, "invest"],
		["Чужим", "−" + _fmt(eco.get("inv_out", 0)), UiTheme.TEXT, "coins"]], 3))
	side_body.add_child(_note("Суммы за год: доля казны в прибыли компаний, доход с наших мастерских за границей и то, что забирают чужие купцы. Гильдии собираются сами, когда в стране две мастерские одного ремесла."))
	# гильдии
	var gc := _card("Гильдии")
	var any_g := false
	for g in Sim.GUILDS:
		var G: Dictionary = Sim.GUILDS[g]
		var st := sim.guild_status(n, g)
		var size := sim.guild_size(me, g)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var ir := TextureRect.new()
		ir.texture = PixelIcons.tex(G.icon)
		ir.custom_minimum_size = Vector2(24, 24)
		ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ir.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		h.add_child(ir)
		var txt := "%s: %s" % [G.name, ("нет, мастерских %d из 2" % size) if st == "" else ("%s, мастерских %d" % [Sim.GUILD_STATUS[st], size])]
		var l := UiTheme.label(txt, 14, UiTheme.MUTED if st == "" else (Color("#ffd84a") if st == "charter" else (Color("#ff8a7a") if st == "banned" else UiTheme.TEXT)))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		gc.add_child(h)
		if st == "":
			continue
		any_g = true
		var gg := GridContainer.new()
		gg.columns = 3
		gg.add_theme_constant_override("h_separation", 4)
		gc.add_child(gg)
		for opt in [["charter", "Грамота"], ["free", "Вольная"], ["banned", "Запрет"]]:
			var o2: String = opt[0]
			var gk: String = g
			var b := _btn(opt[1], func():
				sim.set_guild(me, gk, o2)
				_refresh_panel(), false, st == o2)
			if o2 == "banned":
				_danger(b)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gg.add_child(b)
	gc.add_child(_note("Вольная: выпуск +5%. С грамотой: выпуск +15%, товар дороже на 10%, ремесленники довольны, но новые мастерские этого ремесла дороже на четверть. Запрет: выпуск −5%, мастерские дешевле на 10%, ремесленники злятся."))
	if not any_g:
		gc.add_child(_note("Гильдий пока нет: постройте две мастерские одного ремесла (ткачи, кузнецы, пекари, виноделы, плотники, кожевники)."))
	# компании
	var cc := _card("Торговые компании")
	var cs: Array = n.get("companies", [])
	for i in cs.size():
		var c: Dictionary = cs[i]
		var idx: int = i
		var h2 := HBoxContainer.new()
		h2.add_theme_constant_override("separation", 6)
		if int(c.target) >= 0:
			var fr := FlagRect.new().setup(world, int(c.target), Vector2(27, 18))
			fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h2.add_child(fr)
		else:
			var ir2 := TextureRect.new()
			ir2.texture = PixelIcons.tex("route_ship")
			ir2.custom_minimum_size = Vector2(24, 24)
			ir2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir2.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			h2.add_child(ir2)
		var l2 := UiTheme.label("%s\nприбыль %s в год, доля казны %d%%%s" % [c.name, _fmt(float(c.profit) * 12.0), int(round(float(c.share) * 100)),
			(", без торговли %d мес." % int(c.idle)) if int(c.idle) > 0 else ""], 13)
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(l2)
		var hs: Array = c.get("hist", [])
		if hs.size() >= 2:
			h2.add_child(Spark.new().setup(hs, 0.0, Vector2(54, 22)))
		cc.add_child(h2)
		var g3 := _grid2()
		cc.add_child(g3)
		var v := sim.company_value(c) * 0.1
		g3.add_child(_fit(_btn("Продать +%s" % _fmt(v), func():
			sim.trade_shares(me, idx, true)
			_refresh_panel(), false, float(c.share) < 0.1)))
		g3.add_child(_fit(_btn("Выкупить −%s" % _fmt(v * 1.1), func():
			sim.trade_shares(me, idx, false)
			_refresh_panel(), false, float(c.share) > 0.91 or float(n.gold) < v * 1.1)))
	if cs.is_empty():
		cc.add_child(_note("Компаний нет."))
	cc.add_child(_note("Компания торгует с одной страной или за морем: доставка туда дешевле на 30%%, 4%% оборота — прибыль, казна получает свою долю, купцы довольны. Год без торговли — разорится. Кнопки продают или выкупают десятую часть доли казны. Основать: %s." % _fmt(sim.company_cost(me))))
	var tg: Array = sim.company_targets(me)
	tg.sort_custom(func(a, b): return float(game.sim.route_flow.get(game.sim.key(me, a), 0.0)) > float(game.sim.route_flow.get(game.sim.key(me, b), 0.0)) if a >= 0 and b >= 0 else a < b)
	for t in tg.slice(0, 5):
		var tt: int = t
		var h3 := HBoxContainer.new()
		h3.add_theme_constant_override("separation", 6)
		var nm: String = "за море (заморские купцы)" if t < 0 else String(world["nations"][t]["base"])
		var fl := float(world["nations"][me].get("trade_m", {}).get("ext", 0.0)) if t < 0 else float(sim.route_flow.get(sim.key(me, t), 0.0))
		var l3 := UiTheme.label("%s, оборот %s в год" % [nm, _fmt(fl * 12.0)], 13)
		l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l3.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h3.add_child(l3)
		var fb := _btn("Основать", func():
			sim.found_company(me, tt)
			_refresh_panel(), false, float(n.gold) < sim.company_cost(me))
		fb.autowrap_mode = TextServer.AUTOWRAP_OFF
		h3.add_child(fb)
		cc.add_child(h3)
	# чужие мастерские у нас
	var ic := _card("Чужие мастерские")
	var here := sim.investments_of(me, true)
	for iv in here:
		var ivd: Dictionary = iv
		var h4 := HBoxContainer.new()
		h4.add_theme_constant_override("separation", 6)
		var fr2 := FlagRect.new().setup(world, int(iv.inv), Vector2(27, 18))
		fr2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h4.add_child(fr2)
		var l4 := UiTheme.label("%s в городе %s: им %s в год" % [Buildings.DEFS[iv.bld].name, world["subs"][int(iv.sub)].name, _fmt(sim.invest_share(iv) * 12.0)], 13)
		l4.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l4.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h4.add_child(l4)
		var nb := _danger(_btn("Отобрать", func():
			sim.nationalize(me, ivd)
			_refresh_panel()))
		nb.autowrap_mode = TextServer.AUTOWRAP_OFF
		h4.add_child(nb)
		ic.add_child(h4)
	if here.is_empty():
		ic.add_child(_note("Чужих мастерских нет. Богатые друзья иногда предлагают построить мастерскую за свой счёт и забирать половину прибыли."))
	else:
		ic.add_child(_note("Отобрать можно, но хозяева обидятся, купцы испугаются, а доверие банкиров упадёт."))
	# наши вложения
	var oc := _card("Наши вложения")
	var ours := sim.investments_of(me, false)
	for iv in ours:
		var h5 := HBoxContainer.new()
		h5.add_theme_constant_override("separation", 6)
		var fr3 := FlagRect.new().setup(world, int(iv.host), Vector2(27, 18))
		fr3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h5.add_child(fr3)
		var l5 := UiTheme.label("%s в городе %s: нам %s в год" % [Buildings.DEFS[iv.bld].name, world["subs"][int(iv.sub)].name, _fmt(sim.invest_share(iv) * 12.0)], 13)
		l5.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l5.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h5.add_child(l5)
		oc.add_child(h5)
	oc.add_child(_note("Вложить в друга: казна платит за стройку мастерской в его стране и получает половину её прибыли, пока нет войны и эмбарго."))
	var shown := 0
	for m in world["nations"]:
		if shown >= 4:
			break
		if not m.alive or m.id == me or sim.rel(me, m.id) < 10 or sim.at_war(me, m.id):
			continue
		var pl := sim.invest_plan(me, m.id)
		if pl.is_empty():
			continue
		shown += 1
		var mid: int = m.id
		var h6 := HBoxContainer.new()
		h6.add_theme_constant_override("separation", 6)
		var fr4 := FlagRect.new().setup(world, mid, Vector2(27, 18))
		fr4.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h6.add_child(fr4)
		var l6 := UiTheme.label("%s: %s, нам ~%s в год" % [m.base, Buildings.DEFS[pl.bld].name, _fmt(float(pl.profit) * 6.0)], 13)
		l6.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l6.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h6.add_child(l6)
		var ib := _btn("Вложить −" + _fmt(pl.cost), func():
			sim.invest_abroad(me, mid)
			_refresh_panel(), false, float(n.gold) < float(pl.cost))
		ib.autowrap_mode = TextServer.AUTOWRAP_OFF
		h6.add_child(ib)
		oc.add_child(h6)
	if shown == 0:
		oc.add_child(_note("Сейчас вложиться не во что: нужны друзья (отношения от +10) без войны с вами."))


## Сословия: доля, сила, верность и её причины; привилегии, подарки и поборы; мятежи
func _panel_estates() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	sim._est_init(n)
	side_title.text = "Сословия"
	var rvs: Array = sim.provinces_of(me).filter(func(p): return p.get("revolt"))
	var strongest := ""
	var sp := -1.0
	for k in Sim.EST_ORDER:
		if float(n.estates[k].power) > sp:
			sp = float(n.estates[k].power)
			strongest = Sim.ESTATES[k].name
	side_body.add_child(UiTheme.tiles([["Мятежи", str(rvs.size()), Color("#ff8a7a") if rvs.size() > 0 else UiTheme.TEXT, "revolt"],
		["Привилегий", str(n.get("privileges", {}).size()), UiTheme.TEXT, "order"],
		["Сильнее всех", strongest, UiTheme.TEXT, "est_nobles"]], 3))
	side_body.add_child(_note("Верность каждого сословия тянется к тому, что ему нужно. Довольные помогают, обиженные вредят, а в гневе поднимают мятеж в одной из областей."))
	if rvs.size() > 0:
		var rc := _card("Мятежи")
		for p in rvs:
			var pid: int = p.id
			var rv: Dictionary = p.revolt
			rc.add_child(UiTheme.label("Область %s: %s, %d тыс. мятежников" % [p.name, Sim.ESTATES[rv.estate].name.to_lower(), int(rv.units)], 15, Color("#ff8a7a")))
			rc.add_child(_note("Отложится через %d мес. Пошлите туда войско: если ваших воинов в области не меньше, чем мятежников, мятеж подавят. Или уступите." % maxi(0, Sim.REVOLT_MONTHS - int(rv.months))))
			var g := _grid2()
			rc.add_child(g)
			g.add_child(_fit(_btn("Показать на карте", func():
				_goto_province(pid))))
			var c := sim.revolt_cost(n, p)
			g.add_child(_fit(_btn("Уступить (−%s)" % _fmt(c), func():
				sim.concede_revolt(me, pid)
				_refresh_panel(), false, float(n.gold) < c)))
	for k in Sim.EST_ORDER:
		var kk: String = k
		var E: Dictionary = Sim.ESTATES[k]
		var e: Dictionary = n.estates[k]
		var loy := float(e.loy)
		var c2 := _card(E.name)
		var eco_e := game.economy(me)
		c2.add_child(UiTheme.row("Людей", "%s тыс. (%.1f%%)" % [_fmt(float(e.share) * float(eco_e.pop) * 100.0 / 1000.0), float(e.share) * 100.0]))
		c2.add_child(UiTheme.row("Сила", "%d%%" % int(round(float(e.power)))))
		var etl := int(game.sim.court.ct(n).get("est_tax", {}).get(k, 0))
		c2.add_child(UiTheme.row("Налог", ["льгота", "обычный", "высокий"][etl + 1] + " · даёт казне ≈%s в год" % _fmt(float(eco_e.taxes) * float(Court.EST_TAXW.get(k, 0.0)) * 6.0 * (1.0 + 0.5 * etl))))
		c2.add_child(UiTheme.row("Достаток", "%s" % ("богаты" if float(e.power) / maxf(0.001, float(e.share) * 100.0) > 2.5 else ("в достатке" if float(e.power) / maxf(0.001, float(e.share) * 100.0) > 0.8 else "бедны"))))
		c2.add_child(_note("Хотят: %s." % Sim.EST_WANTS.get(k, "")))
		var word := "в ярости" if loy < -50 else ("недовольны" if loy < -15 else ("спокойны" if loy < 25 else ("довольны" if loy < 60 else "преданы")))
		var col := Color("#ff8a7a") if loy < -15 else (UiTheme.TEXT if loy < 25 else Color("#7fd38a"))
		c2.add_child(UiTheme.label("Верность: %+d (%s)" % [int(round(loy)), word], 15, col))
		var pb := ProgressBar.new()
		pb.min_value = -100
		pb.max_value = 100
		pb.value = loy
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 12)
		c2.add_child(pb)
		var tg: Array = sim.estate_target(me, k)
		var why: Array = []
		for pt in tg[1]:
			why.append("%s %+d" % [pt[0], int(pt[1])])
		c2.add_child(_note("Тянется к %+d: %s." % [int(tg[0]), ", ".join(why)]))
		c2.add_child(_note("Когда довольны: %s." % E.good))
		var has_p: bool = n.get("privileges", {}).has(k)
		c2.add_child(_note("Привилегия «%s»: %s, зато %s, верность +30." % [E.priv, E.priv_cost, E.priv_gain], Color("#ffd84a") if has_p else UiTheme.MUTED))
		var g2 := GridContainer.new()
		g2.columns = 3
		g2.add_theme_constant_override("h_separation", 4)
		c2.add_child(g2)
		var ac := sim.appease_cost(me, k)
		var b1 := _btn("Задобрить −%s" % _fmt(ac), func():
			sim.appease(me, kk)
			_refresh_panel(), false, float(n.gold) < ac)
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g2.add_child(b1)
		var b2 := _danger(_btn("Прижать +%s" % _fmt(sim.squeeze_gain(me, k)), func():
			sim.squeeze(me, kk)
			_refresh_panel()))
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g2.add_child(b2)
		var b3 := _btn("Отнять права" if has_p else "Даровать права", func():
			sim.toggle_privilege(me, kk)
			_refresh_panel(), not has_p)
		b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g2.add_child(b3)


## Казна: бюджет, монета, цены, займы и доверие банкиров
func _panel_finance() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	side_title.text = "Казна"
	var iy := sim.infl_year(me)
	var debt := sim.debt_of(me)
	side_body.add_child(UiTheme.tiles([["Казна", _fmt(n.gold), Color("#ff8a7a") if float(n.gold) < 0 else UiTheme.TEXT, "finance"],
		["За год", ("+" if eco.net >= 0 else "") + _fmt(eco.net), Color("#7fd38a") if eco.net >= 0 else Color("#ff8a7a"), "income"],
		["Цены", "×%.2f" % float(n.get("price_lvl", 1.0)), UiTheme.TEXT, "prices"],
		["Рост цен", "%+.1f%%" % (iy * 100.0), Color("#ff8a7a") if iy > 0.05 else UiTheme.TEXT, "prices"],
		["Долг", _fmt(debt), Color("#ffb070") if debt > 0 else UiTheme.TEXT, "loan"],
		["Доверие", sim.credit_grade(me), UiTheme.TEXT, "order"]], 3))
	# бюджет
	var bc := _card("Бюджет")
	bc.add_child(UiTheme.row("Налоги и сборы", "+" + _fmt(eco.get("taxes", 0))))
	var gi := float(eco.get("goods", 0))
	bc.add_child(UiTheme.row("Товары и торговля", ("+" if gi >= 0 else "−") + _fmt(absf(gi))))
	bc.add_child(UiTheme.row("Жалованье войску", "−" + _fmt(eco.get("army_upk", 0))))
	bc.add_child(UiTheme.row("Двор и чиновники", "−" + _fmt(eco.get("court", 0))))
	bc.add_child(UiTheme.row("Содержание построек", "−" + _fmt(eco.get("b_upk_pl", 0))))
	bc.add_child(UiTheme.row("Выплаты по займам", "−" + _fmt(eco.get("debt_pay", 0))))
	for k in ["tax_k", "army_k", "court_k"]:
		var B: Dictionary = Sim.BUDGET[k]
		var v := float(n.get(k, 1.0))
		var kk: String = k
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var l := UiTheme.label("%s: %d%%" % [B.name, int(round(v * 100))], 15, Color("#ffd84a") if absf(v - 1.0) > 0.01 else UiTheme.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		for d in [-1, 1]:
			var dd: int = d
			var b := _btn("−" if d < 0 else "+", func():
				sim.set_budget(me, kk, float(n.get(kk, 1.0)) + dd * float(B.step))
				_refresh_panel(), false, (d < 0 and v <= float(B.min) + 0.001) or (d > 0 and v >= float(B.max) - 0.001))
			b.custom_minimum_size = Vector2(36, 30)
			b.autowrap_mode = TextServer.AUTOWRAP_OFF
			h.add_child(b)
		bc.add_child(h)
		bc.add_child(_note("Выше: %s. Ниже: %s." % [B.up, B.down]))
	# монета
	var coin := sim.coin_of(me)
	var cc := _card("Монета: серебра %d%%" % int(round(coin * 100)))
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.value = coin * 100
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 14)
	cc.add_child(pb)
	cc.add_child(_note("Порча монеты сразу даёт казне денег, но цены начинают расти: дороже войско, постройки и мастера, а налоги отстают от цен, и народ злится. Перечеканка возвращает полное серебро."))
	var cg := _grid2()
	cc.add_child(cg)
	cg.add_child(_fit(_danger(_btn("Испортить (+%s)" % _fmt(sim.debase_gain(me)), func():
		sim.debase(me)
		_refresh_panel(), false, coin <= Sim.COIN_MIN + 0.001))))
	cg.add_child(_fit(_btn("Перечеканить (−%s)" % _fmt(sim.recoin_cost(me)), func():
		sim.recoin(me)
		_refresh_panel(), false, coin >= 0.999 or float(n.gold) < sim.recoin_cost(me))))
	var ph: Array = n.get("pl_hist", [])
	if ph.size() >= 2:
		var pc := _card("Цены за три года")
		var sp := Spark.new()
		sp.setup(ph, 1.0, Vector2(0, 60))
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_child(sp)
		pc.add_child(_note("Сейчас всё стоит в %.2f раза дороже, чем в начале. За последний год цены выросли на %.1f%%." % [float(n.get("price_lvl", 1.0)), iy * 100.0]))
	# займы
	var lc := _card("Займы")
	var lns: Array = n.get("loans", [])
	for i in lns.size():
		var ln: Dictionary = lns[i]
		var idx: int = i
		var left := sim.loan_left(ln)
		var h2 := HBoxContainer.new()
		h2.add_theme_constant_override("separation", 6)
		if int(ln.lender) >= 0:
			var fr := FlagRect.new().setup(world, int(ln.lender), Vector2(27, 18))
			fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h2.add_child(fr)
		else:
			var ir := TextureRect.new()
			ir.texture = PixelIcons.tex("loan")
			ir.custom_minimum_size = Vector2(22, 22)
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			h2.add_child(ir)
		var l2 := UiTheme.label("%s\n%d%%, %s в месяц, ещё %d мес., долг %s" % [ln.name, int(round(float(ln.rate) * 100)), _fmt(ln.pay), int(ln.left), _fmt(left)], 13)
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(l2)
		var rb := _btn("Погасить", func():
			sim.repay_loan(me, idx)
			_refresh_panel(), false, float(n.gold) < left)
		rb.autowrap_mode = TextServer.AUTOWRAP_OFF
		h2.add_child(rb)
		lc.add_child(h2)
	if lns.is_empty():
		lc.add_child(_note("Долгов нет."))
	var offers := sim.loan_offers(me)
	if offers.is_empty():
		lc.add_child(_note("Сейчас никто не даст в долг: доверия мало или долгов уже слишком много.", Color("#ffb070")))
	else:
		lc.add_child(_note("Займ на 5 лет, платёж каждый месяц. Ставка зависит от доверия (%s): долгов, порядка в стране, войн и прошлых отказов платить." % sim.credit_grade(me)))
		for of in offers.slice(0, 4):
			var o: Dictionary = of
			var h3 := HBoxContainer.new()
			h3.add_theme_constant_override("separation", 6)
			var l3 := UiTheme.label("%s: %d%%" % [o.name, int(round(float(o.rate) * 100))], 13)
			l3.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h3.add_child(l3)
			for amt in [500.0, 1500.0]:
				var a2: float = minf(amt, float(o.max))
				if a2 < 50:
					continue
				var tb := _btn("Взять " + _fmt(a2), func():
					sim.take_loan(me, o, a2)
					_refresh_panel())
				tb.autowrap_mode = TextServer.AUTOWRAP_OFF
				h3.add_child(tb)
			lc.add_child(h3)
	var dc := _card("Если казна опустеет")
	dc.add_child(_note("Без долгов: воины уходят, пока казна в минусе. С долгами: когда минус станет глубоким, страна объявит банкротство. Долги спишут, но заимодавцы обидятся, в долг не дадут десять лет, порядок и настроение упадут, пятая часть войска разбежится, а монету испортят.", Color("#f0a090")))


func _panel_market() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	side_title.text = "Мировой рынок"
	var tm: Dictionary = n.get("trade_m", {})
	var exp_y := float(tm.get("export", 0)) * 12.0
	var imp_y := float(tm.get("import", 0)) * 12.0
	var dut_y := float(tm.get("duties", 0)) * 12.0
	var bal := exp_y + dut_y - imp_y
	side_body.add_child(UiTheme.tiles([["Вывоз", "+" + _fmt(exp_y), UiTheme.TEXT, "ships"], ["Ввоз", "−" + _fmt(imp_y), UiTheme.TEXT, "coins"],
		["Пошлины", "+" + _fmt(dut_y), UiTheme.TEXT, "order"], ["Сальдо", ("+" if bal >= 0 else "") + _fmt(bal), Color("#7fd38a") if bal >= 0 else Color("#ff8a7a"), "income"]], 2))
	side_body.add_child(_note("Суммы за год по прошлому месяцу. Излишки страна продаёт сама, а покупает то, чего не хватило народу и мастерским."))
	_routes_card(me)
	_pirates_card(me)
	# пошлина
	var tc := _card("Пошлина на ввоз: %d%%" % int(round(sim.tariff_of(me) * 100)))
	tc.add_child(_note("Её платят чужие купцы в вашу казну. Торговые партнёры и страны вашего торгового союза не платят. Высокая пошлина злит продавцов и меньше товаров везут к вам."))
	var tg := _grid2()
	tc.add_child(tg)
	for d in [-0.05, 0.05]:
		var dd: float = d
		tg.add_child(_fit(_btn(("Снизить на 5%" if d < 0 else "Поднять на 5%"), func():
			sim.set_tariff(me, sim.tariff_of(me) + dd)
			_refresh_panel(), false, (d < 0 and sim.tariff_of(me) <= 0.0) or (d > 0 and sim.tariff_of(me) >= Sim.TARIFF_MAX - 0.001))))
	# торговый союз
	var uc := _card("Торговый союз")
	var ui := sim.union_of(me)
	if ui >= 0:
		var un: Dictionary = world["unions"][ui]
		var uh := HBoxContainer.new()
		uh.add_theme_constant_override("separation", 4)
		var ul := UiTheme.label("«%s»" % un.name, 15, Color("#ffd84a"))
		ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		uh.add_child(ul)
		for m in un.members:
			var fr := FlagRect.new().setup(world, int(m), Vector2(27, 18))
			fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fr.tooltip_text = world["nations"][int(m)]["name"]
			uh.add_child(fr)
		uc.add_child(uh)
		uc.add_child(_note("Внутри союза пошлин нет, и союзники покупают друг у друга в первую очередь."))
		uc.add_child(_danger(_btn("Выйти из союза", func():
			sim.leave_union(me)
			_refresh_panel())))
	else:
		uc.add_child(_note("Вы не в торговом союзе. Позвать страну можно в её окне, на вкладке «Торговля»."))
	var others: Array = []
	for i in world["unions"].size():
		if i != ui:
			var u2: Dictionary = world["unions"][i]
			others.append("«%s» (%d стран)" % [u2.name, u2.members.size()])
	if others.size() > 0:
		uc.add_child(_note("В мире: " + ", ".join(others)))
	# эмбарго
	var ec := _card("Эмбарго")
	var anyem := false
	for m in world["nations"]:
		if m.alive and m.id != me and sim.embargoed(me, m.id):
			anyem = true
			var mid: int = m.id
			var eh := HBoxContainer.new()
			eh.add_theme_constant_override("separation", 6)
			eh.add_child(FlagRect.new().setup(world, mid, Vector2(27, 18)))
			var el := UiTheme.label(m.base, 14)
			el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			eh.add_child(el)
			var lb := _btn("Снять", func():
				sim.set_embargo(me, mid, false)
				_refresh_panel())
			lb.autowrap_mode = TextServer.AUTOWRAP_OFF
			eh.add_child(lb)
			ec.add_child(eh)
	if not anyem:
		ec.add_child(_note("Эмбарго нет. Ввести его можно в окне страны, на вкладке «Торговля»: торговля с ней закроется, отношения упадут."))
	# события рынка
	var shocks: Array = world.get("shocks", [])
	if shocks.size() > 0:
		var sc := _card("События на рынке")
		for sh in shocks:
			var sh_h := HBoxContainer.new()
			sh_h.add_theme_constant_override("separation", 6)
			sh_h.add_child(PixelIcons.rect(sh.g, 24))
			var sl := _note("%s Ещё %d мес." % [sh.text, int(sh.left)], UiTheme.TEXT)
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sh_h.add_child(sl)
			sc.add_child(sh_h)
	# цены
	var pc := _card("Цены мирового рынка")
	pc.add_child(_note("Линия — цена за 3 года, пунктир — обычная цена. Кнопки запрещают вывоз или ввоз товара."))
	var sold: Dictionary = tm.get("sold", {})
	var bought: Dictionary = tm.get("bought", {})
	for g in Buildings.GOODS:
		var m: Dictionary = world["market"].get(g, {})
		var p := sim.price(g)
		var base := float(Buildings.GOODS[g]["price"])
		var h: Array = m.get("hist", [p])
		var old := float(h[maxi(0, h.size() - 13)])
		var ch := (p - old) / maxf(0.01, old) * 100.0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(PixelIcons.rect(g, 24))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		var nl := UiTheme.label(Buildings.GOODS[g]["name"], 14)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nl)
		var arrow := "▲" if ch > 2 else ("▼" if ch < -2 else "•")
		top.add_child(UiTheme.label("%s %s  %s%d%%" % [_price_txt(p), arrow, "+" if ch >= 0 else "", int(round(ch))], 14, Color("#ff9a7a") if p > base * 1.15 else (Color("#7fd38a") if p < base * 0.87 else UiTheme.TEXT)))
		vb.add_child(top)
		var info := "спрос %d · предложение %d" % [int(m.get("d", 0)), int(m.get("s", 0))]
		if float(sold.get(g, 0)) > 0.1:
			info += " · вы продали %d" % int(round(float(sold[g])))
		if float(bought.get(g, 0)) > 0.1:
			info += " · купили %d" % int(round(float(bought[g])))
		vb.add_child(_note(info))
		var rules := HBoxContainer.new()
		rules.add_theme_constant_override("separation", 4)
		var rule := sim.trade_rule(me, g)
		for rr in [["no_export", "Не вывозить"], ["no_import", "Не ввозить"]]:
			var key: String = rr[0]
			var gg: String = g
			var on := rule == key
			var b := Button.new()
			b.text = rr[1]
			b.add_theme_font_size_override("font_size", UiTheme.fs(11))
			b.custom_minimum_size = Vector2(0, 26)
			if on:
				UiTheme.primary(b)
			b.pressed.connect(func():
				sim.set_trade_rule(me, gg, "" if on else key)
				_refresh_panel())
			rules.add_child(b)
		vb.add_child(rules)
		row.add_child(vb)
		row.add_child(Spark.new().setup(h, base))
		pc.add_child(row)
	# с кем торгуем
	var parts: Dictionary = tm.get("partners", {})
	if not parts.is_empty():
		var tc2 := _card("Главные торговые партнёры за месяц")
		var ids: Array = parts.keys()
		ids.sort_custom(func(a, b): return float(parts[a]) > float(parts[b]))
		for id in ids.slice(0, 6):
			var nn: Dictionary = world["nations"][int(id)]
			var ph := HBoxContainer.new()
			ph.add_theme_constant_override("separation", 6)
			ph.add_child(FlagRect.new().setup(world, int(id), Vector2(27, 18)))
			var pl := UiTheme.label(nn.base, 14)
			pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ph.add_child(pl)
			ph.add_child(UiTheme.label(_fmt(float(parts[id])) + " мон.", 14, UiTheme.MUTED))
			tc2.add_child(ph)


func _price_txt(p: float) -> String:
	return ("%.1f" % p) if p < 10 else str(int(round(p)))


func _panel_build() -> void:
	var me := game.player
	side_title.text = "Стройки"
	var own: Array = game.sim.provinces_of(me)
	side_body.add_child(_note("Нажмите на город или деревню своей области. В главном городе до 12 построек, в посёлке и деревне до 5. Направления: экономика, производство, военное и морское."))
	var c := _card("Сейчас строится")
	var any := false
	for p in own:
		var pid: int = p.id
		if p.get("build"):
			any = true
			c.add_child(_btn("%s: город растёт · ещё %d мес." % [p.name, int(p.build.left)], func(): _goto_province(pid)))
		for sid in p.subs:
			var sb: Dictionary = world["subs"][sid]
			if sb.get("cons"):
				any = true
				var s2: int = sid
				c.add_child(_btn("%s: %s · ещё %d мес." % [sb.name, Buildings.name_of(sb.cons.id, p.get("res", "")), int(sb.cons.left)], func():
					_goto_province(pid)
					map.select_sub(s2)
					_refresh_panel()))
	if not any:
		c.add_child(_note("Ничего не строится."))
	var c2 := _card("Области")
	own.sort_custom(func(x, y): return x.dev > y.dev)
	for p in own:
		var pid: int = p.id
		var used := 0
		var total := 0
		for sid in p.subs:
			used += world["subs"][sid].get("bld", []).size()
			total += Buildings.slots(world["subs"][sid])
		c2.add_child(_btn("%s · построек %d из %d" % [p.name, used, total], func(): _goto_province(pid)))


## Камера летит к месту (или прыгает, если в настройках выключено)
func _cam_to(pos: Vector2) -> void:
	if not cam_glide or not UiAnim.on() or camera.position.distance_to(pos) < 4.0:
		camera.position = pos
		return
	var t := UiAnim.tw(camera, "tw_cam")
	var d := camera.position.distance_to(pos) * camera.zoom.x
	t.tween_property(camera, "position", pos, UiAnim.dur(clampf(0.25 + d / 4000.0, 0.3, 0.75))).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _goto_province(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	_cam_to(Vector2(p.x, p.y) * WorldGen.CELL)
	map.select(pid)
	_open_panel("province", pid, true)


# ---------- Новости ----------

func _panel_news() -> void:
	side_title.text = "Новости мира"
	var tabs := [["all", "Все"], ["mine", "Моя страна"], ["war", "Войны"], ["ruler", "Правители"], ["dip", "Переговоры"], ["culture", "Культура"], ["disaster", "Беды"], ["economy", "Богатство"]]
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
	var se := LineEdit.new()
	se.placeholder_text = "Найти страну…"
	se.text = dip_search
	se.text_changed.connect(func(t):
		dip_search = t
		_refresh_panel()
		await get_tree().process_frame
		for ch in side_body.get_children():
			if ch is LineEdit:
				ch.grab_focus()
				ch.caret_column = ch.text.length())
	side_body.add_child(se)
	var groups := [["Война", [], "war"], ["Союзники", [], "alliance"], ["Соседи", [], "neighbor"], ["Остальные", [], "world"]]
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
		if dip_search.strip_edges() != "" and not String(n.name).to_lower().contains(dip_search.strip_edges().to_lower()):
			continue
		var gi := 3
		if game.sim.at_war(me, n.id):
			gi = 0
		elif game.sim.allied(me, n.id):
			gi = 1
		elif game.sim.are_neighbors(me, n.id):
			gi = 2
		groups[gi][1].append(n)
	# Разведка: кто стягивает войска к нашей границе
	var threats: Array = world["nations"].filter(func(x): return x.alive and x.id != me and x.has("war_plan") and int(x.war_plan.t) == me \
		and (game.sim.are_neighbors(me, x.id) or game.sim.spied_targets(me).has(x.id)))
	if not threats.is_empty():
		var tc := _card("Угроза войны")
		for x in threats:
			var xid: int = x.id
			tc.add_child(_card_btn("%s собирает войско" % x.base, "Скорее всего нападёт через пару месяцев. Укрепите границу, ищите союзников.", "war", func(): _open_panel("nation", xid, true)))
	for g in groups:
		if g[1].is_empty():
			continue
		side_body.add_child(UiTheme.group_icon(g[0], g[2]))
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
			var info := "%d обл. · %d тыс." % [game.sim.provinces_of(n.id).size(), game.sim.strength(n.id)] if game.sim.knows_nation(n.id) else "в тумане"
			var nm := UiTheme.label("%s\n%s" % [n.base, info], 12)
			row.set_meta("tile", true)
			var marks: Array = []
			if game.sim.trading(me, n.id):
				marks.append("торговля")
			if game.sim.nap_left(me, n.id) > 0:
				marks.append("пакт")
			if game.sim.court.C.ties.has(game.sim.key(me, n.id)):
				marks.append("родня")
			if not game.sim.faith.pact(me, n.id).is_empty():
				marks.append("свобода веры")
			if String(n.get("faith", "")) == String(world["nations"][me].get("faith", "")):
				marks.append("единоверцы")
			row.tooltip_text = n.name + ("\n" + ", ".join(marks) if marks.size() > 0 else "")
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
	# Богатейшие страны и их замыслы
	var rich: Array = world["nations"].filter(func(x): return x.alive)
	rich.sort_custom(func(a, b): return game.sim.econ_power(a.id) > game.sim.econ_power(b.id))
	side_body.add_child(UiTheme.group_icon("Богатейшие страны", "coins"))
	for i in mini(6, rich.size()):
		var rn: Dictionary = rich[i]
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		rh.add_child(UiTheme.label("%d." % (i + 1), 14, UiTheme.MUTED))
		var rf := FlagRect.new().setup(world, rn.id, Vector2(27, 18))
		rf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rh.add_child(rf)
		var st_txt: String = "вы" if rn.id == me else Sim.STRATEGIES[game.sim.strategy_of(rn.id)].name.to_lower()
		var rl := UiTheme.label("%s · %s" % [rn.base, st_txt], 14, Color("#ffd84a") if rn.id == me else UiTheme.TEXT)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		rh.add_child(UiTheme.label(_fmt(game.sim.econ_power(rn.id)), 14, UiTheme.MUTED))
		side_body.add_child(rh)
	var wars_t: Array = []
	for a in world["nations"]:
		for k in a.get("tariff_vs", {}):
			if a.alive and world["nations"][int(k)].alive:
				wars_t.append("%s → %s" % [a.base, world["nations"][int(k)]["base"]])
	if wars_t.size() > 0:
		side_body.add_child(_note("Торговые войны: " + ", ".join(wars_t) + ".", Color("#ffb070")))
	# Союзы мира с названиями
	var blocs: Array = world.get("blocs", [])
	if blocs.size() > 0:
		side_body.add_child(UiTheme.group_icon("Союзы мира", "bloc"))
		for b in blocs:
			var bh := HBoxContainer.new()
			bh.add_theme_constant_override("separation", 4)
			var mine: bool = b.members.has(me)
			var bl := UiTheme.label("«%s»" % b.name, 14, Color("#ffd84a") if mine else Color("#9cc3ff"))
			bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bh.add_child(bl)
			for m in b.members:
				var fr := FlagRect.new().setup(world, int(m), Vector2(27, 18))
				fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				fr.tooltip_text = world["nations"][int(m)]["name"]
				bh.add_child(fr)
			side_body.add_child(bh)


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
	if sim.knows_nation(id):
		_region_flags_card(id)
	var c := _card("Связи")
	var al: Array = sim.allies_of(id).map(func(m): return m.base)
	var en: Array = sim.enemies_of(id).map(func(m): return m.base)
	var bn := sim.bloc_name(id)
	if bn != "":
		c.add_child(UiTheme.row("Союз", "«%s»" % bn))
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
		pc.add_child(PixelIcons.on(_btn("Переговоры: выбрать условия", func(): _peace_dialog(id), true), "peace"))
		pc.add_child(_btn("Предложить мир (условия по очкам войны)", func(): _propose("peace", id)))
		var sc := _card("Шпионы на войне")
		_spy_box(sc, id)
		var price := sim.peace_price(me, id)
		pc.add_child(_btn("Мир за выкуп · %s мон." % _fmt(price), func():
			var res := sim.peace_with_payment(me, id)
			toast("Мир заключён." if res.ok else res.why)
			_after_action(), false, world["nations"][me].gold < price))
		return
	var tab: String = nation_tab.get(id, "rel")
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 2)
	tabs.add_theme_constant_override("v_separation", 2)
	side_body.add_child(tabs)
	for t in [["rel", "Отношения", "relation"], ["trade", "Торговля", "trade"], ["union", "Союз", "alliance"], ["court", "Двор", "marriage"], ["faith", "Вера", "monastery"], ["spy", "Шпионы", "spy"], ["war", "Война", "war"]]:
		var b := Button.new()
		b.text = t[1]
		PixelIcons.on(b, t[2])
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
			box.add_child(PixelIcons.on(_btn("Подарок · %d мон. · отношения +12" % int(Sim.GIFT), func():
				var res := sim.gift(me, id)
				toast("Подарок принят." if res.ok else res.why)
				_after_action(), false, world["nations"][me].gold < Sim.GIFT), "gift"))
			box.add_child(PixelIcons.on(_btn("Показать на карте", func(): _goto_province(world["nations"][id]["capital"])), "region"))
		"trade":
			if sim.trading(me, id):
				box.add_child(_note("Торговый договор действует: обе страны получают монеты каждый год. Война его разрывает."))
				box.add_child(_danger(_btn("Разорвать договор", func():
					sim.end_trade(me, id)
					_after_action())))
			else:
				box.add_child(_note("Купцы ходят между странами, обе получают монеты каждый год. Без договоров доход ниже."))
				if not sim.embargoed(me, id):
					box.add_child(PixelIcons.on(_btn("Предложить торговый договор", func(): _propose("trade", id), true), "trade"))
			box.add_child(UiTheme.row("Их пошлина на ввоз", "%d%%" % int(round(sim.tariff_of(id) * 100))))
			var ui2 := sim.union_of(id)
			box.add_child(UiTheme.row("Торговый союз", ("«%s»" % world["unions"][ui2].name) if ui2 >= 0 else "нет"))
			if sim.same_union(me, id):
				box.add_child(_note("Вы в одном торговом союзе: пошлин между вами нет.", Color("#7fd38a")))
			elif not sim.embargoed(me, id):
				box.add_child(PixelIcons.on(_btn("Позвать в торговый союз", func():
					var ru := sim.invite_union(me, id)
					toast("Торговый союз заключён." if ru.ok else ru.why)
					_after_action()), "alliance"))
			if sim.embargoed(me, id):
				box.add_child(_note("Эмбарго: торговли между вами нет.", Color("#ff8a7a")))
				box.add_child(PixelIcons.on(_btn("Снять эмбарго", func():
					sim.set_embargo(me, id, false)
					_after_action()), "peace"))
			else:
				box.add_child(_danger(PixelIcons.on(_btn("Ввести эмбарго", func():
					sim.set_embargo(me, id, true)
					_after_action()), "war")))
			_econ_links(box, me, id)
		"union":
			if sim.allied(me, id):
				box.add_child(_note("Вы союзники: защищаете друг друга."))
				box.add_child(_danger(_btn("Разорвать союз", func():
					sim.break_alliance(me, id)
					_after_action())))
			else:
				box.add_child(_note("Союзники вступают в войны друг за друга. Пакт о ненападении запрещает нападать 10 лет."))
				box.add_child(PixelIcons.on(_btn("Предложить союз", func(): _propose("alliance", id), true), "alliance"))
				if sim.nap_left(me, id) <= 0:
					box.add_child(PixelIcons.on(_btn("Пакт о ненападении", func(): _propose("nap", id)), "pact"))
		"spy":
			_spy_box(box, id)
		"court":
			_nation_court_box(box, id)
		"faith":
			_nation_faith_box(box, id)
		"war":
			box.add_child(UiTheme.row("Их войско", ("%d тыс." % sim.strength(id)) if sim.knows_nation(id) else "неизвестно"))
			box.add_child(UiTheme.row("Ваше войско", "%d тыс." % sim.strength(me)))
			box.add_child(_note("Война разорвёт торговлю с ними, их союзники вступят в войну. Войско на войне на 30% дороже, народ устаёт, а земли, куда придёт враг, разоряются."))
			var cd := sim.can_declare(me, id)
			if not cd.ok:
				box.add_child(_note(cd.why, Color("#f0c050")))
			box.add_child(_danger(PixelIcons.on(_btn("Объявить войну", func(): _confirm_war(id), false, not cd.ok), "war")))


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
	if not dialog.visible:
		UiAnim.pop(dialog_box.get_parent())
		UiAnim.fade_in(dialog.get_child(0), 0.2)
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
	var texts := {"peace": "предлагает мир. Будет перемирие на 4 года.", "alliance": "предлагает союз: вы будете защищать друг друга.",
		"nap": "предлагает пакт о ненападении на 10 лет.", "trade": "предлагает торговый договор: обе страны получат монеты."}
	var r: Dictionary = pend[0]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(FlagRect.new().setup(world, int(r.from), Vector2(30, 20)))
	texts["marriage"] = "предлагает свадьбу. Отношения станут намного лучше, дома породнятся."
	if r.type == "marriage" and r.has("a"):
		var cr = game.sim.court
		var ca: Dictionary = cr.ch(r.a)
		var cb: Dictionary = cr.ch(r.b)
		texts["marriage"] = "предлагает свадьбу: %s (%s, %s) и %s из вашего дома (%s). Отношения станут лучше, дети получат права на их престол." % [cr.full_name(ca), cr.kin_word(ca, cr.ruler_of(int(r.from))), _age_txt(ca), cr.full_name(cb), _age_txt(cb)]
	if r.type == "church":
		var fo: Dictionary = game.sim.faith.org(r.org)
		texts["church"] = ": " + game.sim.faith.demand_text(String(r.kind), fo)
	if r.type == "crusade":
		var fo2: Dictionary = game.sim.faith.org(r.org)
		texts["crusade"] = ": %s зовёт вас возглавить священный поход за святыню %s. Ваши единоверцы пойдут с вами. Откажете — церковь обидится." % [fo2.get("name", ""), world["provinces"][int(r.pid)].name]
	if r.type == "faction":
		var cr2 = game.sim.court
		var f: Dictionary = cr2.faction_by_id(int(r.fid))
		texts["faction"] = ": " + (cr2.faction_text(f) if not f.is_empty() else "клика распалась.")
	if r.type == "capit":
		var tm: Dictionary = r.get("terms", {})
		var nm: Array = tm.get("provs", []).map(func(q): return world["provinces"][int(q)].name) + tm.get("subs", []).map(func(q): return world["subs"][int(q)].name)
		texts["capit"] = "капитулирует и просит мира. Условия: %s%s." % [("вам отходят " + ", ".join(nm)) if nm.size() > 0 else "земель не отдаёт", (", контрибуция на %d мес." % int(tm.get("rep", 0))) if int(tm.get("rep", 0)) > 0 else ""]
	if r.type == "econ_demand":
		texts["econ_demand"] = "пользуется тем, что вы много торгуете с ней, и требует %d монет и снятия пошлин с её купцов. Если откажете, она объявит эмбарго или торговую войну." % int(r.get("amount", 0))
	if r.type == "invest":
		var ibld := String(r.get("bld", ""))
		var isb: Dictionary = world["subs"][int(r.get("sub", 0))]
		var yr := game.sim.invest_share({"bld": ibld}) * 12.0
		texts["invest"] = "предлагает за свой счёт построить у вас мастерскую «%s» в городе %s. Вам — работа для людей, товар и продажи, а их купцам — половина прибыли, около %d монет в год." % [Buildings.DEFS[ibld].name, isb.name, int(yr)]
	texts["tribute"] = "требует дань: %d %s. Если откажете, отношения испортятся, а сильный сосед может напасть." % [int(r.get("amount", 0)), Sim.plural(int(r.get("amount", 0)), "монету", "монеты", "монет")]
	var l := _note("%s %s" % [world["nations"][int(r.from)]["name"], texts.get(r.type, "")], UiTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	dialog_box.add_child(h)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	dialog_box.add_child(hb)
	hb.add_child(_fit(_btn("Отказать" if r.type != "faction" else "Отказать — война", func(): _answer(false))))
	hb.add_child(_fit(_btn("Заплатить" if r.type in ["tribute", "econ_demand"] else ("Уступить" if r.type == "faction" else "Согласиться"), func(): _answer(true), true)))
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
	if map.sel_armies.size() > 0 and sub < 0:
		# Нажали в море: просто отпускаем войска
		_select_armies([])
		if panel in ["army_one", "army_group"]:
			_close_side()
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
				# встанет ровно туда, куда щёлкнули (если щёлкнули по этой земле), армии рядом — веером
				var wp: Vector2 = map.last_click_world
				if map.sub_at_screen(map.get_viewport().get_mouse_position()) == sub or wp != Vector2.ZERO:
					var idx := map.sel_armies.find(aid)
					var off := Vector2(cos(idx * 2.1), sin(idx * 2.1)) * (6.0 if idx > 0 else 0.0)
					var sp: Vector2 = wp + off
					if Vector2(sp).distance_to(Vector2(world["subs"][sub].x + 0.5, world["subs"][sub].y + 0.5) * WorldGen.CELL) < 40.0:
						a.spot = [sp.x, sp.y]
				ok_any = true
				hours = maxf(hours, r.hours)
			else:
				why = r.why
		toast(("Войско идёт: %s." % _hours(hours)) if ok_any else why)
		# После приказа войска сразу отпускаются: следующее нажатие свободно
		_select_armies([])
		map.hover = -1
		if panel in ["army_one", "army_group"]:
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


## «Стой»: войска останавливаются там, где идут, хоть посреди дороги; новый приказ — с этого места
func _halt(ids: Array) -> void:
	var n := 0
	for aid in ids:
		var a: Dictionary = game.sim.army_by_id(aid)
		if a.is_empty() or a.path.is_empty() or int(a.get("battle", -1)) >= 0:
			continue
		a.halt = true
		n += 1
	if n > 0:
		toast("Войска остановились." if n > 1 else "Войско остановилось.")


# ---------- Время и верхняя панель ----------

func _toggle_pause() -> void:
	game.paused = not game.paused
	_update_hud()


func _set_speed(s: int) -> void:
	game.speed = s
	game.paused = false
	_update_hud()


func _on_hour() -> void:
	_poll_log()
	if _save_task >= 0 and WorkerThreadPool.is_task_completed(_save_task):
		_save_wait()
	if _save_due and game.sim._month_q.is_empty():
		_save_due = false
		_save_game(true)
	if game.hour == 0:
		_update_hud()


func _on_month() -> void:
	if mode == "play":
		_monitors()
		_apply_tiers(true)
	_update_hud()
	_refresh_panel()
	# автосохранение — когда месячный ход доделается по часам (иначе он сделался бы рывком)
	if autosave_months <= 1 or int(world.get("turn", 0)) % autosave_months == 0:
		_save_due = true
	_show_pending()


func _on_sim_event(kind: String, data: Dictionary) -> void:
	var me := game.player
	match kind:
		"toast":
			toast(data.text)
			if mode == "play":
				_add_notif(String(data.text), "info", [me])
		"captured":
			if data.by == me:
				toast("Взята провинция %s." % world["provinces"][data.pid].name)
				if sfx and mode == "play":
					sfx.play("victory")
			elif data.from == me:
				toast("Враг взял вашу провинцию %s!" % world["provinces"][data.pid].name)
		"battle_start":
			if data.get("mine", false) and music:
				music.battle_cue()
		"occupied":
			if data.by == me:
				toast("Занят город области %s. Она отойдёт к вам только по мирному договору." % world["provinces"][data.pid].name)
				if sfx and mode == "play":
					sfx.play("victory")
			elif data.from == me:
				toast("Враг занял город области %s!" % world["provinces"][data.pid].name)
		"repelled":
			if data.att == me:
				toast("Штурм %s отбит." % world["provinces"][data.pid].name)
			elif data.def == me:
				toast("Вы отбили штурм %s." % world["provinces"][data.pid].name)
		"battle_report":
			var rep: Dictionary = game.sim.war.D.reports[int(data.i)]
			if int(rep.ua) + int(rep.uf) >= 12 and mode == "play" and not dialog.visible:
				_show_report(rep)
		"battle":
			if data.mine:
				toast("Битва у %s: %s." % [world["subs"][data.sub].name, "победа" if data.won_by == me else "поражение"])
		"built":
			toast("Стройка в %s закончена." % world["provinces"][data.pid].name)
		"fallen":
			if data.id == me:
				game.paused = true
				_open_dialog("Держава пала")
				dialog_box.add_child(_note("Ваша страна исчезла с карты.", UiTheme.TEXT))
				dialog_box.add_child(_btn("Новая игра", func():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
					_show_menu(), true))
		"nation_merged":
			# страну игрока поглотила другая (присяга, уния по праву на трон): раньше игра молча шла дальше за мёртвую страну
			if int(data.from) == me and int(data.into) >= 0 and world["nations"][int(data.into)].alive:
				game.paused = true
				var big: Dictionary = world["nations"][int(data.into)]
				_open_dialog("Держава вошла в состав другой")
				dialog_box.add_child(_note("%s теперь часть страны %s. Можно продолжить игру за неё или начать заново." % [world["nations"][me].name, big.name], UiTheme.TEXT))
				var into := int(data.into)
				dialog_box.add_child(_btn("Играть за %s" % big.name, func():
					dialog.visible = false
					game.player = into
					_enter_play(), true))
				dialog_box.add_child(_btn("Новая игра", func():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
					_show_menu()))


func _update_hud() -> void:
	if not game or game.player < 0:
		return
	var me := game.player
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	var cr = game.sim.court
	var r: Dictionary = cr.ruler_of(me)
	lbl_nation.text = n.name
	lbl_ruler.text = "дом %s · %s %s" % [cr.surname(r), Sim.ruler_title(n).to_lower(), n.ruler.name] if not r.is_empty() else ""
	lbl_date.text = game.date_text() + (" · пауза" if game.paused else "")
	if lbl_date2:
		lbl_date2.text = game.date_text() + (" · пауза" if game.paused else "")
	lbl_stats.text = ""
	if top_chips.size() > 0:
		var tc := top_chips
		var g_old := float(tc.coins.get_meta("count_val", float(n.gold)))
		UiAnim.count(tc.coins, float(n.gold), func(v): return _fmt(v))
		if absf(float(n.gold) - g_old) >= maxf(25.0, absf(g_old) * 0.04):
			UiAnim.flash(tc.coins, Color(0.7, 1.5, 0.7) if float(n.gold) > g_old else Color(1.6, 0.7, 0.6))
		tc.coins.add_theme_color_override("font_color", UiTheme.TEXT if float(n.gold) >= 0 else Color("#ff8a7a"))
		tc.coins.tooltip_text = "Казна: %s монет.\nЗа год: доход %s, расход %s, итог %s%s.\nДолг: %s.\nНажмите — казна и бюджет." % [_fmt(n.gold), _fmt(eco.income), _fmt(eco.upkeep), "+" if eco.net >= 0 else "", _fmt(eco.net), _fmt(float(eco.debt))]
		tc.net.text = ("+" if float(eco.net) >= 0 else "") + _fmt(eco.net) + " в год"
		tc.net.add_theme_color_override("font_color", Color("#9fe0a0") if float(eco.net) >= 0 else Color("#ff8a7a"))
		tc.net.tooltip_text = "Итог за год: %s%s.\nДоходы %s: подати %s, торговля и продажи %s, паломники %s.\nРасходы %s: войско %s, двор %s, постройки и мастера %s, учреждения %s, долги %s.\nНажмите — казна." % ["+" if eco.net >= 0 else "", _fmt(eco.net), _fmt(eco.income), _fmt(eco.taxes), _fmt(eco.goods), _fmt(float(eco.get("pilgrims", 0.0))), _fmt(eco.upkeep), _fmt(eco.army_upk), _fmt(eco.court), _fmt(float(eco.b_upk_pl) + float(eco.wages) * float(eco.price_lvl)), _fmt(float(eco.get("inst_upk", 0.0))), _fmt(eco.debt_pay)]
		tc.people.text = "%.1f млн" % (eco.pop * 100 / 1000000.0)
		var mb = game.sim.mobil
		tc.people.tooltip_text = "Народ: %.2f млн, настроение %+d.\nВ строю сейчас: %d тыс.\nМожно призвать: %d тыс. (весь резерв %d тыс.)\nСейчас служат из народа: %.1f тыс.\nНажмите — население." % [eco.pop * 100 / 1000000.0, int(n.mood), game.sim.strength(me), int(mb.total_available(me)), int(mb.total_reserve(me)), mb.total_drawn(me)]
		tc.army.text = "%d тыс. · +%d" % [game.sim.strength(me), int(mb.total_available(me))]
		tc.army.tooltip_text = "В строю: %d тыс. (в поле и в городах).\nМожно призвать: %d тыс.\nНаёмников: %d тыс.\nНажмите — армия." % [game.sim.strength(me), int(mb.total_available(me)), int(n.get("mercs", 0))]
		tc.order.text = "%d" % int(n.stability)
		tc.order.tooltip_text = "Порядок (стабильность): %d из 100.\nЗаконность правителя %d. Нажмите — обзор государства." % [int(n.stability), int(cr.ct(n).get("legit", 70))]
		var dy: Dictionary = cr.dyn(r.get("dyn", -1))
		var pres := int(dy.get("prestige", 0)) + int(game.sim.faith.fa(n).get("prestige", 0))
		tc.prestige.text = str(pres)
		tc.prestige.visible = not simple_nav or (tut != null and int(tut._state().tier) >= 2)
		tc.prestige.tooltip_text = "Престиж: слава династии %d и храмов со святынями %d.\nНажмите — династия." % [int(dy.get("prestige", 0)), int(game.sim.faith.fa(n).get("prestige", 0))]
		tc.date.text = "%d %s %d" % [game.day + 1, Game.MONTHS[game.month], game.year]
		tc.date.tooltip_text = "Дата. Нажмите — хроника мира."
	var pic := UiTheme.tex("v2_ic_play" if game.paused else "v2_ic_pause")
	pause_btn.icon = pic
	pause_btn.tooltip_text = "Пуск (пробел)" if game.paused else "Пауза (пробел)"
	if top_pause:
		top_pause.icon = pic
	for s in speed_btns:
		_pill(speed_btns[s], s == game.speed and not game.paused)


func _show_game_menu() -> void:
	if mode != "play":
		return
	game.paused = true
	_update_hud()
	if not menu.visible:
		UiAnim.pop(menu_box.get_parent())
		UiAnim.fade_in(menu.get_child(0), 0.2)
	menu.visible = true
	_clear(menu_box)
	var t := UiTheme.label("Меню игры", 24, Color("#f5c518"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(t)
	menu_box.add_child(_btn("Вернуться в игру", func(): menu.visible = false, true))
	menu_box.add_child(_btn("Настройки", func():
		menu.visible = false
		_show_settings()))
	menu_box.add_child(_btn("Сохранить игру", func():
		_save_game()
		toast("Игра сохранена.")))
	menu_box.add_child(_btn("Выйти в главное меню", func():
		_save_game()
		_show_menu()))
	menu_box.add_child(_btn("Выйти из игры", func():
		_save_game()
		get_tree().quit()))
	menu_box.add_child(_music_row())
	# окно обучения не лезет поверх меню; вернётся, когда меню закроют
	if tut and tut.visible:
		tut.visible = false
		if not menu.visibility_changed.is_connected(_on_game_menu_vis):
			menu.visibility_changed.connect(_on_game_menu_vis)


func _on_game_menu_vis() -> void:
	if not menu.visible and mode == "play" and tut and tut.active() and not dialog.visible:
		tut.visible = true
	if not menu.visible and menu.visibility_changed.is_connected(_on_game_menu_vis):
		menu.visibility_changed.disconnect(_on_game_menu_vis)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	var close_key: int = int(keys.get("close", KEY_ESCAPE))
	if event.keycode != close_key and _hotkey(event):
		get_viewport().set_input_as_handled()
		return
	if event.keycode == close_key:
		if search_pop and search_pop.visible:
			search_pop.visible = false
			return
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
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_ms = 0
		if _tip:
			_tip.visible = false
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mute_unfocused:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, master_volume <= 0.001)


# ---------- Двор: династия, наследование, вассалы, совет, законы, смуты ----------

var court_tab := "dyn"
var grant_pick := -1        # какую область жалуем
var seat_pick := ""         # какое место в совете меняем


func _age_txt(c: Dictionary) -> String:
	var a := game.sim.court.age(c)
	return "%d %s" % [a, Sim.plural(a, "год", "года", "лет")]


func _loy_word(v: float) -> String:
	return "в ярости" if v < -50 else ("недоволен" if v < -15 else ("спокоен" if v < 25 else ("доволен" if v < 60 else "предан")))


func _loy_col(v: float) -> Color:
	return Color("#ff8a7a") if v < -15 else (UiTheme.TEXT if v < 25 else Color("#7fd38a"))


func _bar(c: VBoxContainer, v: float, lo := -100.0, hi := 100.0) -> void:
	var pb := ProgressBar.new()
	pb.min_value = lo
	pb.max_value = hi
	pb.value = v
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 10)
	c.add_child(pb)


## Строка человека: портрет, имя, подпись и кнопка «Подробнее»
func _char_row(box: VBoxContainer, c: Dictionary, sub: String, extra: Button = null) -> void:
	if c.is_empty():
		return
	var cr = game.sim.court
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var nid: int = clampi(int(c.get("nat", 0)), 0, world["nations"].size() - 1)
	h.add_child(PortraitRect.new().setup(c, world["nations"][nid], cr.age(c), Vector2(36, 43)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	var nm := UiTheme.label(cr.full_name(c) + ("" if c.alive else " †"), 14, UiTheme.TEXT if c.alive else UiTheme.MUTED)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	if sub != "":
		v.add_child(_note(sub))
	h.add_child(v)
	if extra:
		h.add_child(extra)
	var cid: int = int(c.id)
	var b := Button.new()
	b.text = "›"
	b.custom_minimum_size = Vector2(32, 32)
	b.tooltip_text = "Подробнее"
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): _open_panel("char", cid, true))
	h.add_child(b)
	box.add_child(h)


func _traits_txt(c: Dictionary) -> String:
	var out: Array = []
	for t in c.get("traits", []):
		out.append(Court.TRAITS[t].name.to_lower())
	return ", ".join(out) if out.size() > 0 else "без особых черт"


func _court_tabs(tabs: Array, cur: String, cb: Callable) -> void:
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 2)
	fl.add_theme_constant_override("v_separation", 2)
	side_body.add_child(fl)
	for t in tabs:
		var b := Button.new()
		b.text = t[1]
		if t.size() > 2:
			PixelIcons.on(b, t[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if t[0] == cur:
			UiTheme.primary(b)
		var key: String = t[0]
		b.pressed.connect(func(): cb.call(key))
		fl.add_child(b)


func _panel_court() -> void:
	var me := game.player
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var t: Dictionary = cr.ct(n)
	side_title.text = "Двор"
	var r: Dictionary = cr.ruler_of(me)
	var lg := float(t.get("legit", 70))
	var cw: int = cr.civil_war_of(me)
	side_body.add_child(UiTheme.tiles([
		["Законность", "%d" % int(lg), Color("#ff8a7a") if lg < 40 else UiTheme.TEXT, "order"],
		["Корона", Court.AUTH_NAMES[int(t.auth)], UiTheme.TEXT, "realm"],
		["Вассалы", str(cr.vassals_of(me).size()), UiTheme.TEXT, "est_nobles"],
		["Подати", "%d%%" % int(round(cr.tax_mult(me) * 100)), UiTheme.TEXT, "coins"],
		["Регент", "есть" if int(t.regent) >= 0 else "нет", Color("#f0c050") if int(t.regent) >= 0 else UiTheme.TEXT, "people"],
		["Смута", "война" if cw >= 0 else ("клика" if cr.C.factions.any(func(f): return int(f.nat) == me) else "нет"), Color("#ff8a7a") if cw >= 0 else UiTheme.TEXT, "revolt"],
	], 3))
	# просьбы вассалов
	var my_asks: Array = []
	for i in cr.C.asks.size():
		var v0: Dictionary = cr.vassal(cr.C.asks[i].vid)
		if not v0.is_empty() and int(v0.nat) == me:
			my_asks.append(i)
	if my_asks.size() > 0:
		var ac := _card("Просьбы вассалов")
		for i in my_asks:
			var a: Dictionary = cr.C.asks[i]
			ac.add_child(_note(cr.ask_text(a), UiTheme.TEXT))
			var g := _grid2()
			ac.add_child(g)
			var ii: int = i
			g.add_child(_fit(_btn("Отказать", func():
				cr.answer_ask(ii, false)
				_after_action())))
			g.add_child(_fit(_btn("Согласиться", func():
				cr.answer_ask(ii, true)
				_after_action(), true)))
		ac.add_child(_note("Отказ обидит вассала, согласие сделает его вернее."))
	_court_tabs([["dyn", "Династия", "marriage"], ["succ", "Наследование", "realm"], ["vass", "Вассалы", "est_nobles"],
		["council", "Совет", "people"], ["laws", "Законы", "order"], ["unrest", "Смуты", "revolt"]], court_tab, func(k):
			court_tab = k
			_refresh_panel())
	match court_tab:
		"dyn":
			_court_dyn(me, r)
		"succ":
			_court_succ(me)
		"vass":
			_court_vassals(me)
		"council":
			_court_council(me)
		"laws":
			_court_laws(me)
		"unrest":
			_court_unrest(me)


func _court_dyn(me: int, r: Dictionary) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var dy: Dictionary = cr.dyn(r.get("dyn", -1))
	var c := _card("Правитель")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	c.add_child(h)
	h.add_child(PortraitRect.new().setup(r, n, cr.age(r), Vector2(72, 86)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 1)
	h.add_child(v)
	var nm := UiTheme.label("%s %s" % [Sim.ruler_title(n), cr.full_name(r)], 16)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	v.add_child(_note("%s, правит с %d года. %s." % [_age_txt(r), int(n.ruler.since), _traits_txt(r).capitalize()]))
	v.add_child(_note("Управление %d · Дипломатия %d · Война %d · Здоровье %d" % [cr.skill(r, "adm"), cr.skill(r, "dip"), cr.skill(r, "mil"), int(r.health)], UiTheme.TEXT))
	var rid: int = int(r.id)
	c.add_child(_btn("Жизнь и родня правителя", func(): _open_panel("char", rid, true)))
	c.add_child(_note("Управление прибавляет податей, дипломатия — обходительности со знатью, война — силы войску. Черты нрава меняют верность вассалов."))
	if not dy.is_empty():
		var dc := _card("Династия: " + dy.name)
		var members: Array = cr.C.chars.values().filter(func(x): return x.alive and int(x.dyn) == int(dy.id))
		dc.add_child(UiTheme.row("Живых в роду", str(members.size())))
		dc.add_child(UiTheme.row("Престиж", str(int(dy.get("prestige", 0)))))
		dc.add_child(UiTheme.row("Основан", "%d год" % int(dy.founded) if int(dy.founded) < game.year - 1 else "в начале правления"))
		var ties: Array = []
		for k in cr.C.ties:
			var pr: PackedStringArray = k.split("|")
			if int(pr[0]) == me or int(pr[1]) == me:
				var o: int = int(pr[1]) if int(pr[0]) == me else int(pr[0])
				if world["nations"][o].alive:
					ties.append(world["nations"][o].base)
		dc.add_child(UiTheme.row("Породнились с", ", ".join(ties) if ties.size() > 0 else "ни с кем"))
	var fc := _card("Семья правителя")
	var fam: Array = cr.family(me)
	for x in fam:
		if int(x.id) == rid:
			continue
		var word: String = cr.kin_word(x, r)
		var sub := "%s, %s" % [word if word != "" else "родня", _age_txt(x)]
		if int(x.spouse) >= 0:
			sub += ", в браке с %s" % cr.full_name(cr.ch(x.spouse))
		elif cr.age(x) >= 16:
			sub += ", не в браке"
		if int(x.nat) != me:
			sub += ", живёт в стране %s" % world["nations"][int(x.nat)].base
		_char_row(fc, x, sub)
	if fam.size() <= 1:
		fc.add_child(_note("У правителя нет близкой родни. Без наследника род может угаснуть."))
	var singles: Array = fam.filter(func(x): return int(x.spouse) < 0 and cr.age(x) >= 16 and int(x.nat) == me)
	if singles.size() > 0 and String(cr.ct(n).succ) != "priestly":
		fc.add_child(_note("Не в браке: %s. Брак с чужим домом сближает страны, даёт детям права на чужой престол и иногда объединяет державы. Откройте человека, чтобы сосватать." % ", ".join(singles.map(func(x): return x.name)), Color("#ffd84a")))
	# родня за границей
	var abroad: Array = cr.C.chars.values().filter(func(x): return x.alive and int(x.nat) != me and int(x.origin) == me and int(x.dyn) == int(r.dyn))
	if abroad.size() > 0:
		var ab := _card("Родня за границей")
		for x in abroad.slice(0, 6):
			_char_row(ab, x, "живёт в стране %s, %s" % [world["nations"][int(x.nat)].base, _age_txt(x)])


func _court_succ(me: int) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var t: Dictionary = cr.ct(n)
	var law: String = t.succ
	var c := _card("Закон о престоле: " + Court.SUCC[law].name)
	c.add_child(_note(Court.SUCC[law].note, UiTheme.TEXT))
	var hid: int = cr.heir_of(n)
	var heir: Dictionary = cr.ch(hid) if hid >= 0 else {}
	if law in ["priestly", "consul"]:
		c.add_child(_note("Наследника нет: нового правителя выберут, когда придёт время." + (" Следующие выборы в %d году." % int(t.get("elect_at", game.year + 6)) if law == "consul" else "")))
	elif heir.is_empty():
		c.add_child(_note("Наследника нет! Если правитель умрёт, трон займёт дальняя родня или сильнейший вассал — начнётся смута.", Color("#ff8a7a")))
	else:
		c.add_child(UiTheme.group("Наследник"))
		_char_row(c, heir, "%s, %s%s" % [cr.kin_word(heir, cr.ruler_of(me)), _age_txt(heir), " — будет регентство" if cr.age(heir) < 16 else ""])
	if int(t.regent) >= 0:
		var rc := _card("Регентство")
		rc.add_child(_note("Правитель ещё мал. Пока он растёт, страной правит регент. Знать вольничает, подати меньше, а честолюбивый регент может забрать трон себе."))
		_char_row(rc, cr.ch(t.regent), "регент, " + _traits_txt(cr.ch(t.regent)))
	var line: Array = cr.succession_line(n)
	if line.size() > 0 and not (law in ["priestly", "consul"]):
		var lc := _card("Очередь на престол")
		var i := 1
		for x in line:
			var sub := "%d-й · %s, %s" % [i, cr.kin_word(x, cr.ruler_of(me)), _age_txt(x)]
			if law == "elective":
				for e in cr.elect_candidates(n, cr.ruler_of(me)):
					if int(e[0].id) == int(x.id):
						sub += ", голосов %s" % str(e[1])
			_char_row(lc, x, sub)
			i += 1
	# сменить закон
	var opts: Array = Court.SUCC_BY_GOV.get(n.gov, [])
	if opts.size() > 1:
		var sc := _card("Сменить закон о престоле")
		sc.add_child(_note("Стоит %s монет. Знать не любит перемен, особенно если у неё отнимают право выбора." % _fmt(cr.succ_cost(me))))
		for k in opts:
			if k == law:
				continue
			var kk: String = k
			var ok: Dictionary = cr.can_change_succ(me, k)
			var b := _btn("%s — %s" % [Court.SUCC[k].name, Court.SUCC[k].note], func():
				var res = cr.change_succ(me, kk)
				toast("Закон изменён." if res.ok else res.why)
				_after_action(), false, not ok.ok)
			b.tooltip_text = ok.get("why", "")
			sc.add_child(b)
		var why0: String = cr.can_change_succ(me, opts[0] if opts[0] != law else opts[1]).get("why", "")
		if why0 != "":
			sc.add_child(_note(why0, Color("#f0c050")))
	# претенденты
	var cls: Array = cr.claimants(me)
	if cls.size() > 0:
		var pc := _card("Претенденты на ваш трон")
		pc.add_child(_note("Если права правителя шатки, претенденты собирают знать. Иноземные претенденты — повод для войны."))
		for cl in cls:
			_char_row(pc, cl[0], "%s · сила права %d" % [cl[2], int(cl[1])])
	# наши права на чужие престолы
	var ours: Array = []
	for m in world["nations"]:
		if not m.alive or int(m.id) == me:
			continue
		for cl in cr.claimants(int(m.id)):
			if int(cl[0].nat) == me:
				ours.append([m, cl])
	if ours.size() > 0:
		var oc := _card("Ваши права на чужие престолы")
		for o in ours.slice(0, 6):
			var m: Dictionary = o[0]
			var cl: Array = o[1]
			var mid: int = int(m.id)
			var cid: int = int(cl[0].id)
			var cd: Dictionary = game.sim.can_declare(me, mid)
			var b2 := _danger(_btn("Война за престол", func():
				var res = cr.press_claim(me, mid, cid)
				toast("Война за престол началась." if res.ok else res.why)
				_after_action(), false, not cd.ok))
			_char_row(oc, cl[0], "на престол страны %s: %s" % [m.base, cl[2]], b2)
		oc.add_child(_note("Если выиграете войну за престол, ваш претендент сядет на трон. Если претендент — вы сами, а их держава не больше вашей, страны объединятся."))


func _court_vassals(me: int) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var dem: Array = cr.demesne(me)
	var lim: int = cr.demesne_limit(me)
	var dc := _card("Королевский домен")
	dc.add_child(UiTheme.row("Областей в домене", "%d из %d" % [dem.size(), lim]))
	dc.add_child(_note("Домен платит короне всё. Вассальные земли — только часть, зато вассалы дают войско. Если домен больше предела, знать ропщет, что корона жадна." if dem.size() <= lim else "Домен больше предела: знать считает корону жадной. Пожалуйте лишние области.", UiTheme.MUTED if dem.size() <= lim else Color("#f0c050")))
	for p in dem:
		if p.id == n.capital:
			dc.add_child(UiTheme.row(p.name, "столица"))
			continue
		var pid: int = p.id
		if grant_pick == pid:
			dc.add_child(UiTheme.label("Кому пожаловать %s?" % p.name, 14, Color("#ffd84a")))
			var cands: Array = cr.family(me).filter(func(x): return cr.age(x) >= 16 and int(x.id) != int(cr.ct(n).ruler) and int(x.nat) == me and not cr.vassals_of(me).any(func(v): return int(v.cid) == int(x.id)))
			for x in cands:
				var xid: int = int(x.id)
				dc.add_child(_btn("%s (%s)" % [cr.full_name(x), cr.kin_word(x, cr.ruler_of(me))], func():
					var res = cr.grant_region(me, pid, xid)
					grant_pick = -1
					toast("Лен пожалован." if res.ok else res.why)
					_after_action()))
			dc.add_child(_btn("Новому вассалу из знати", func():
				var res = cr.grant_region(me, pid, -1)
				grant_pick = -1
				toast("Лен пожалован." if res.ok else res.why)
				_after_action(), true))
			dc.add_child(_btn("Отмена", func():
				grant_pick = -1
				_refresh_panel()))
		else:
			var h := HBoxContainer.new()
			var l := UiTheme.label(p.name, 14)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var b := Button.new()
			b.text = "Пожаловать"
			b.pressed.connect(func():
				grant_pick = pid
				_refresh_panel())
			h.add_child(b)
			dc.add_child(h)
	# лестница
	var tops: Array = cr.vassals_of(me).filter(func(v): return int(v.liege) < 0)
	tops.sort_custom(func(a, b): return int(a.rank) < int(b.rank) or (int(a.rank) == int(b.rank) and float(a.troops) > float(b.troops)))
	var hc := _card("Феодальная лестница")
	hc.add_child(_note("Король → %s → %s → %s. Нажмите на вассала, чтобы менять подати, договор, привилегии, звать войско или отнять титул." % [Court.RANK_NAMES[0], Court.RANK_NAMES[1], Court.RANK_NAMES[2]]))
	var tot_tr := 0.0
	for v in cr.vassals_of(me):
		tot_tr += float(v.troops)
	hc.add_child(UiTheme.row("Дружины знати", "%d тыс. воинов" % int(tot_tr)))
	if tops.is_empty():
		hc.add_child(_note("Вассалов нет: вся земля в домене."))
	for v in tops:
		_vassal_row(hc, v, 0)
		for sv in cr.sub_vassals(int(v.id)):
			_vassal_row(hc, sv, 1)
			for bv in cr.sub_vassals(int(sv.id)):
				_vassal_row(hc, bv, 2)


func _vassal_row(box: VBoxContainer, v: Dictionary, depth: int) -> void:
	var cr = game.sim.court
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(depth * 16, 0)
	h.add_child(pad)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	var loy := float(v.loy)
	var nm := UiTheme.label(cr.vassal_name(v), 14)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(nm)
	var army_txt := " · войско в поле" if int(v.army) >= 0 else ""
	var info := UiTheme.label("%s · верность %+d (%s) · подати %d%% · %d тыс.%s" % [cr.full_name(cr.ch(v.cid)), int(loy), _loy_word(loy), int(round(float(v.tax) * 100)), int(v.troops), army_txt], 12, _loy_col(loy))
	# длинная строка без переноса раздвигала окно шире экрана меню
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(info)
	h.add_child(vb)
	var vid: int = int(v.id)
	var b := Button.new()
	b.text = "›"
	b.custom_minimum_size = Vector2(32, 32)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): _open_panel("vassal", vid, true))
	h.add_child(b)
	box.add_child(h)


func _panel_vassal(vid: int) -> void:
	var me := game.player
	var cr = game.sim.court
	var v: Dictionary = cr.vassal(vid)
	if v.is_empty():
		_side_back()
		return
	var own: bool = int(v.nat) == me
	var c: Dictionary = cr.ch(v.cid)
	side_title.text = cr.vassal_name(v)
	var n: Dictionary = world["nations"][int(v.nat)]
	_char_row(side_body, c, "%s, %s. %s." % [cr.rank_title(v), _age_txt(c), _traits_txt(c).capitalize()])
	var loy := float(v.loy)
	var tg: Array = cr.vassal_target(v)
	side_body.add_child(UiTheme.tiles([
		["Верность", "%+d" % int(loy), _loy_col(loy), "order"],
		["Дружина", "%d тыс." % int(v.troops), UiTheme.TEXT, "army"],
		["Казна", _fmt(float(v.gold)), UiTheme.TEXT, "coins"],
	], 3))
	var ic := _card("Владения и нрав")
	var regs: Array = v.regs.map(func(r): return world["provinces"][int(r)].name)
	if int(v.rank) == 2 and int(v.sub) >= 0:
		regs = [world["subs"][int(v.sub)].name]
	ic.add_child(UiTheme.row("Земли", ", ".join(regs)))
	var lg: Dictionary = cr.vassal(v.liege)
	ic.add_child(UiTheme.row("Сюзерен", cr.vassal_name(lg) if not lg.is_empty() else Sim.ruler_title(n).to_lower()))
	ic.add_child(UiTheme.row("Чего хочет", "%s — %s" % [Court.INTERESTS[v.interest].name, Court.INTERESTS[v.interest].note]))
	ic.add_child(UiTheme.row("Договор", "%s: %s" % [Court.CONTRACTS[v.contract].name, Court.CONTRACTS[v.contract].note]))
	ic.add_child(UiTheme.row("Подати сюзерену", "%d%%" % int(round(cr._crown_take(v) * 100))))
	ic.add_child(UiTheme.row("Служба войском", "%d%% дружины" % int(round((0.4 + float(v.levy)) * 100)) if not v.privs.has("exempt") else "освобождён"))
	var pv: Array = v.privs.map(func(k): return Court.VPRIVS[k].name)
	ic.add_child(UiTheme.row("Привилегии", ", ".join(pv) if pv.size() > 0 else "нет"))
	var why: Array = []
	for pt in tg[1]:
		why.append("%s %+d" % [pt[0], int(pt[1])])
	ic.add_child(_note("Верность тянется к %+d: %s." % [int(tg[0]), ", ".join(why)]))
	if not own:
		return
	var tc := _card("Подати")
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 4)
	tc.add_child(g)
	for tx in [0.1, 0.2, 0.3, 0.45]:
		var tv: float = tx
		var b := _btn("%d%%" % int(tv * 100), func():
			cr.set_tax(vid, tv)
			_refresh_panel(), absf(float(v.tax) - tv) < 0.01)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)
	tc.add_child(_note("Выше договора — больше денег короне, но вассал злится (жадный до богатства — вдвое)."))
	var kc := _card("Вассальный договор")
	for k in Court.CONTRACTS:
		var kk: String = k
		kc.add_child(_btn("%s: %s" % [Court.CONTRACTS[k].name, Court.CONTRACTS[k].note], func():
			var res = cr.set_contract(me, vid, kk)
			toast("Договор заключён." if res.ok else res.why)
			_after_action(), k == v.contract, k == v.contract))
	var prc := _card("Привилегии")
	for k in Court.VPRIVS:
		var kk2: String = k
		var has: bool = v.privs.has(k)
		prc.add_child(_btn("%s %s — %s" % ["Отнять" if has else "Даровать", Court.VPRIVS[k].name.to_lower(), Court.VPRIVS[k].note], func():
			cr.grant_priv(vid, kk2)
			_after_action(), not has))
	var ac := _card("Приказы")
	if int(v.army) >= 0:
		ac.add_child(_btn("Распустить его войско", func():
			cr.release_levy(vid)
			_after_action()))
	else:
		ac.add_child(PixelIcons.on(_btn("Созвать войско (%d тыс.)" % int(round(float(v.troops) * (0.4 + float(v.levy)))), func():
			var res = cr.call_levy(me, vid)
			if res.ok:
				toast("Вассал привёл %d тыс. воинов. Казна их не кормит." % int(res.units))
				_select_armies([res.army.id])
			else:
				toast(res.why)
			_after_action(), true, v.privs.has("exempt")), "army"))
	ac.add_child(PixelIcons.on(_btn("Подарок · %s мон." % _fmt(cr.gift_cost(v)), func():
		toast("Вассал благодарит." if cr.gift_vassal(me, vid) else "Не хватает монет.")
		_after_action(), false, float(world["nations"][me].gold) < cr.gift_cost(v)), "gift"))
	if v.regs.size() > 0:
		var pid: int = int(v.regs[0])
		ac.add_child(_btn("Показать на карте", func(): _goto_province(pid)))
	# передать область
	if v.regs.size() > 0:
		var trc := _card("Передать земли")
		for r in v.regs:
			var rp: int = int(r)
			var others: Array = cr.vassals_of(me).filter(func(x): return int(x.id) != vid and int(x.rank) < 2)
			trc.add_child(UiTheme.label(world["provinces"][rp].name, 14))
			var fl := HFlowContainer.new()
			fl.add_theme_constant_override("h_separation", 4)
			fl.add_theme_constant_override("v_separation", 4)
			trc.add_child(fl)
			var b0 := Button.new()
			b0.text = "В домен"
			b0.pressed.connect(func():
				cr.transfer_region(me, rp, -1)
				_after_action())
			fl.add_child(b0)
			for o in others.slice(0, 5):
				var oid: int = int(o.id)
				var b1 := Button.new()
				b1.text = cr.vassal_name(o)
				b1.pressed.connect(func():
					cr.transfer_region(me, rp, oid)
					_after_action())
				fl.add_child(b1)
		trc.add_child(_note("Отнять землю — обида и слава тирана."))
	var dg := _card("Крайние меры")
	var guilty: bool = int(world["turn"]) - int(v.refused) < 36
	dg.add_child(_note("Отнять титул без вины — тирания: вся знать запомнит. Если вассал недавно отказал в службе, это законно." + (" Сейчас вина есть: он отказал в службе." if guilty else ""), Color("#7fd38a") if guilty else UiTheme.MUTED))
	dg.add_child(_danger(_btn("Отнять титул", func():
		var res = cr.revoke(me, vid)
		toast("Титул отнят." if res.ok else res.why)
		_side_back())))
	dg.add_child(_btn("Даровать независимость", func():
		var res = cr.grant_independence(me, vid)
		toast("Вассал стал правителем своей страны." if res.ok else res.why)
		_side_back(), false, int(v.rank) == 2))


func _court_council(me: int) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var t: Dictionary = cr.ct(n)
	side_body.add_child(_note("Совет помогает править. Чем выше навык советника, тем сильнее польза. Нелояльный советник работает вполсилы. Сменённый советник обижается."))
	for s in Court.SEAT_ORDER:
		var S: Dictionary = Court.SEATS[s]
		var sc := _card(S.name)
		var cur: Dictionary = cr.ch(t.council.get(s, -1))
		var sk: String = S.skill
		var skn: String = {"adm": "управление", "dip": "дипломатия", "mil": "война"}[sk]
		sc.add_child(_note("Отвечает за %s. Навык: %s." % [S.note, skn]))
		if cur.is_empty() or not cur.alive:
			sc.add_child(_note("Место пустует.", Color("#f0c050")))
		else:
			var ly: float = cr._loyalty_of(cur, me)
			_char_row(sc, cur, "%s %d · верность %+d (%s)" % [skn, cr.skill(cur, sk), int(ly), _loy_word(ly)])
		var ss: String = s
		if seat_pick == s:
			for x in cr.council_candidates(me, s):
				var xid: int = int(x.id)
				sc.add_child(_btn("%s — %s %d" % [cr.full_name(x), skn, cr.skill(x, sk)], func():
					cr.appoint(me, ss, xid)
					seat_pick = ""
					_after_action(), int(x.id) == int(cur.get("id", -1))))
			sc.add_child(_btn("Отмена", func():
				seat_pick = ""
				_refresh_panel()))
		else:
			sc.add_child(_btn("Назначить другого", func():
				seat_pick = ss
				_refresh_panel()))


func _court_laws(me: int) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var t: Dictionary = cr.ct(n)
	var ac := _card("Власть короны: " + Court.AUTH_NAMES[int(t.auth)])
	ac.add_child(_note("Сильная корона берёт больше с вассальных земель и держит больше домена, но знать её не любит. Слабая — наоборот."))
	var g := _grid2()
	ac.add_child(g)
	var ok: Dictionary = cr.can_raise_auth(me)
	g.add_child(_fit(_btn("Усилить · %s мон." % _fmt(cr.auth_cost(me)), func():
		var res = cr.change_auth(me, true)
		toast("Корона усилена." if res.ok else res.why)
		_after_action(), true, not ok.ok)))
	g.add_child(_fit(_btn("Уступить знати", func():
		var res = cr.change_auth(me, false)
		toast("Знать довольна." if res.ok else res.why)
		_after_action(), false, int(t.auth) <= 0)))
	if not ok.ok:
		ac.add_child(_note(ok.why, Color("#f0c050")))
	var lc := _card("Законы")
	for k in Court.LAWS:
		var L: Dictionary = Court.LAWS[k]
		var on: bool = t.laws.get(k, false)
		var kk: String = k
		lc.add_child(UiTheme.label("%s: %s" % [L.name, "действует" if on else "нет"], 14, Color("#ffd84a") if on else UiTheme.TEXT))
		lc.add_child(_note(L.on if on else ("если принять: " + L.on)))
		lc.add_child(_btn("Отменить" if on else "Принять", func():
			cr.toggle_law(me, kk)
			_after_action(), not on))
	var tc := _card("Налоги с сословий")
	tc.add_child(_note("Высокий налог даёт казне больше, но сословие злится. Льгота — наоборот. Крестьяне и купцы злятся сильнее всех."))
	game.sim._est_init(n)
	for k in Sim.EST_ORDER:
		var kk2: String = k
		var lv := int(t.est_tax.get(k, 0))
		tc.add_child(UiTheme.label("%s · верность %+d" % [Sim.ESTATES[k].name, int(n.estates[k].loy)], 14))
		var h := GridContainer.new()
		h.columns = 3
		h.add_theme_constant_override("h_separation", 4)
		for o in [[-1, "Льгота"], [0, "Обычный"], [1, "Высокий"]]:
			var ov: int = o[0]
			var b := Button.new()
			b.text = o[1]
			if ov == lv:
				UiTheme.primary(b)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func():
				cr.set_est_tax(me, kk2, ov)
				_after_action())
			h.add_child(b)
		tc.add_child(h)
	var ic := _card("Государственные учреждения")
	for k in Court.INST:
		var I: Dictionary = Court.INST[k]
		var has: bool = t.inst.has(k)
		var kk3: String = k
		var cost: float = float(I.cost) * float(n.get("price_lvl", 1.0))
		if has:
			ic.add_child(UiTheme.row(I.name, "работает · %s в год" % _fmt(float(I.upkeep))))
			ic.add_child(_note(I.note))
			ic.add_child(_btn("Распустить", func():
				cr.close_inst(me, kk3)
				_after_action()))
		else:
			ic.add_child(_btn("Учредить: %s · %s мон., %s в год — %s" % [I.name, _fmt(cost), _fmt(float(I.upkeep)), I.note], func():
				var res = cr.build_inst(me, kk3)
				toast("Учреждено." if res.ok else res.why)
				_after_action(), false, float(n.gold) < cost))
	side_body.add_child(_btn("Сословия: верность, доход, нужды", func(): _open_panel("estates", -1, true)))


func _court_unrest(me: int) -> void:
	var cr = game.sim.court
	var n: Dictionary = world["nations"][me]
	var any := false
	for f in cr.C.factions:
		if int(f.nat) != me:
			continue
		any = true
		var fc := _card("Клика знати")
		fc.add_child(_note(cr.faction_text(f), UiTheme.TEXT))
		fc.add_child(UiTheme.row("Сила клики", "%d тыс." % int(cr.faction_power(f))))
		fc.add_child(UiTheme.row("Ваше войско", "%d тыс." % game.sim.strength(me)))
		fc.add_child(_note("Когда клика наберёт треть вашей силы, она выдвинет требования. Задобрите её членов — подарками, привилегиями, меньшими податями — и клика распадётся."))
		for vid in f.members:
			var v: Dictionary = cr.vassal(vid)
			if not v.is_empty():
				_vassal_row(fc, v, 0)
	var cw: int = cr.civil_war_of(me)
	if cw >= 0:
		any = true
		var rn: Dictionary = world["nations"][cw]
		var cc := _card("Гражданская война")
		cc.add_child(UiTheme.label(rn.name, 15, Color("#ff8a7a")))
		for e in cr.C.civil:
			if int(e.rebel) == cw:
				cc.add_child(_note("Мятежники хотят %s. Вождь: %s." % [Court.GOALS[e.goal], cr.full_name(cr.ch(e.leader))], UiTheme.TEXT))
		var s: int = game.sim.war_score(me, cw)
		cc.add_child(UiTheme.row("Ход войны", "вы побеждаете" if s >= 4 else ("мятежники берут верх" if s <= -4 else "равная")))
		cc.add_child(UiTheme.row("У мятежников", "%d тыс. воинов, %d обл." % [game.sim.strength(cw), game.sim.provinces_of(cw).size()]))
		cc.add_child(_note("Разбейте мятежников или верните их земли — война кончится, их вожди потеряют титулы. Если мятежники возьмут столицу или победят, их цель исполнится."))
		var rid: int = cw
		cc.add_child(_btn("Показать на карте", func(): _goto_province(world["nations"][rid]["capital"])))
	var rvs: Array = game.sim.provinces_of(me).filter(func(p): return p.get("revolt"))
	if rvs.size() > 0:
		any = true
		var rc := _card("Мятежи")
		for p in rvs:
			var rv: Dictionary = p.revolt
			var lead: String = rv.get("leader", "")
			var what: String = ("иноверцы (%s)" % rv.faith) if rv.has("faith") else Sim.ESTATES[rv.estate].name.to_lower()
			rc.add_child(_note("Область %s: %s, %d тыс.%s. Отложится через %d мес." % [p.name, what, int(rv.units), (", вожак " + lead) if lead != "" else "", maxi(0, Sim.REVOLT_MONTHS - int(rv.months))], Color("#ff8a7a")))
		rc.add_child(_btn("Сословия и мятежи", func(): _open_panel("estates", -1, true)))
	for k in cr.C.claim_wars:
		var cwd: Dictionary = cr.C.claim_wars[k]
		if int(cwd.by) == me or int(cwd.target) == me:
			any = true
			var kc := _card("Война за престол")
			kc.add_child(_note("%s воюет со страной %s, чтобы посадить на трон %s." % [world["nations"][int(cwd.by)].name, world["nations"][int(cwd.target)].name, cr.full_name(cr.ch(cwd.claimant))], UiTheme.TEXT))
	# смута у соседей — возможность
	var weak: Array = []
	for m in world["nations"]:
		if m.alive and int(m.id) != me and game.sim.are_neighbors(me, int(m.id)) and cr.in_crisis(int(m.id)):
			weak.append(m)
	if weak.size() > 0:
		var wc := _card("Смута у соседей")
		for m in weak:
			var why := "гражданская война" if cr.civil_war_of(int(m.id)) >= 0 else ("регентство" if int(cr.ct(m).regent) >= 0 else "шаткий трон")
			var mid: int = int(m.id)
			wc.add_child(_btn("%s: %s" % [m.name, why], func(): _open_panel("nation", mid, true)))
		wc.add_child(_note("Ослабевший сосед — лёгкая добыча. Можно напасть или принять его присягу."))
	if not any:
		side_body.add_child(_note("В стране спокойно: клик, мятежей и гражданских войн нет. Следите за верностью вассалов и сословий: недовольные сбиваются в клики."))
	var fac_all: Array = []
	for f in cr.C.factions:
		if int(f.nat) != me:
			fac_all.append(world["nations"][int(f.nat)].base)
	var cw_all: Array = cr.C.civil.map(func(e): return world["nations"][int(e.parent)].base)
	if fac_all.size() + cw_all.size() > 0:
		side_body.add_child(_note("В мире: гражданские войны — %s; клики знати — %s." % [", ".join(cw_all) if cw_all.size() > 0 else "нет", ", ".join(fac_all) if fac_all.size() > 0 else "нет"]))


func _panel_char(cid: int) -> void:
	var me := game.player
	var cr = game.sim.court
	var c: Dictionary = cr.ch(cid)
	if c.is_empty():
		_side_back()
		return
	side_title.text = cr.full_name(c)
	var nid: int = clampi(int(c.nat), 0, world["nations"].size() - 1)
	var n: Dictionary = world["nations"][nid]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(PortraitRect.new().setup(c, n, cr.age(c), Vector2(84, 101)))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var role := ""
	if cr._rules(c):
		role = "%s, %s" % [Sim.ruler_title(n), n.name]
	else:
		for vs in cr.vassals_of(nid):
			if int(vs.cid) == cid:
				role = cr.vassal_name(vs)
		for s in cr.ct(n).council:
			if int(cr.ct(n).council[s]) == cid:
				role = (role + ", " if role != "" else "") + Court.SEATS[s].name.to_lower()
	if role == "" and String(c.get("role", "")) == "deposed":
		role = "свергнутый правитель"
	if role == "":
		role = "при дворе страны %s" % n.base
	var nm := UiTheme.label(cr.full_name(c), 17)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(nm)
	v.add_child(_note(role, Color("#ffd84a")))
	if c.alive:
		v.add_child(_note("%s, %s. Здоровье %d%s." % ["женщина" if c.female else "мужчина", _age_txt(c), int(c.health), (", болеет: " + String(c.ill)) if c.has("ill") else ""]))
	else:
		v.add_child(_note("%d–%d: %s." % [int(c.born), int(c.died), c.cause]))
	v.add_child(_note("Дом %s · %s" % [cr.surname(c), "вера: " + String(n.get("faith", ""))]))
	side_body.add_child(h)
	side_body.add_child(UiTheme.tiles([["Управление", str(cr.skill(c, "adm")), UiTheme.TEXT, "coins"], ["Дипломатия", str(cr.skill(c, "dip")), UiTheme.TEXT, "relation"], ["Война", str(cr.skill(c, "mil")), UiTheme.TEXT, "army"]], 3))
	var tc := _card("Нрав")
	for t in c.get("traits", []):
		tc.add_child(UiTheme.row(Court.TRAITS[t].name, Court.TRAITS[t].note))
	if c.get("traits", []).is_empty():
		tc.add_child(_note("Ничем особым не выделяется."))
	var fc := _card("Семья")
	for k in ["father", "mother", "spouse"]:
		var x: Dictionary = cr.ch(c.get(k, -1))
		if not x.is_empty():
			var w0: String = {"father": "отец", "mother": "мать", "spouse": "супруга" if x.female else "супруг"}[k]
			_char_row(fc, x, "%s, %s" % [w0, _age_txt(x) if x.alive else "умер%s в %d" % ["ла" if x.female else "", int(x.died)]])
	for x in cr.kids_of(c, false):
		_char_row(fc, x, "%s, %s" % ["дочь" if x.female else "сын", _age_txt(x) if x.alive else "умер%s" % ["ла" if x.female else ""]])
	for x in cr.siblings(c):
		_char_row(fc, x, "%s, %s" % ["сестра" if x.female else "брат", _age_txt(x)])
	# родство с правителями
	var rel_l: Array = []
	for m in world["nations"]:
		if not m.alive:
			continue
		var r: Dictionary = cr.ruler_of(int(m.id))
		if r.is_empty() or int(r.id) == cid:
			continue
		var wd: String = cr.kin_word(c, r)
		if wd != "":
			rel_l.append("%s правителя страны %s" % [wd, m.base])
	if rel_l.size() > 0:
		var kc := _card("Родство с правителями")
		for s in rel_l.slice(0, 6):
			kc.add_child(_note(s, UiTheme.TEXT))
	if cr._rules(c):
		var pr := _card("Личные отношения с правителями")
		var lst: Array = []
		for m in world["nations"]:
			if m.alive and int(m.id) != nid and game.sim.knows_nation(int(m.id)):
				lst.append([m, game.sim.rel(nid, int(m.id))])
		lst.sort_custom(func(a, b): return a[1] > b[1])
		for e in lst.slice(0, 3) + lst.slice(maxi(3, lst.size() - 2)):
			var r2: Dictionary = cr.ruler_of(int(e[0].id))
			pr.add_child(UiTheme.row("%s (%s)" % [cr.full_name(r2), e[0].base], "%+d" % int(e[1])))
	var cl: Array = cr.claims_of(c)
	if cl.size() > 0:
		var cc := _card("Права на престолы")
		for e in cl:
			cc.add_child(UiTheme.row(e[0].name, e[1]))
	# сватовство
	if c.alive and int(c.nat) == me and int(c.spouse) < 0 and cr.age(c) >= 16 and String(cr.ct(n).succ) != "priestly":
		var mc := _card("Сосватать")
		mc.add_child(_note("Брак с чужим домом: отношения +15, торговля и союз охотнее, дети получат права на их трон."))
		var opts: Array = cr.match_options(c)
		for o in opts:
			var x: Dictionary = o[0]
			var m: Dictionary = o[1]
			var acc: Dictionary = o[2]
			var xid: int = int(x.id)
			var b := _btn("Предложить", func():
				var a2 = cr.marriage_accept(cr.ch(cid), cr.ch(xid))
				if a2.ok:
					cr.marry(cr.ch(cid), cr.ch(xid))
					toast("Свадьба! Дома породнились.")
				else:
					toast(a2.why)
				_after_action(), acc.ok)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_char_row(mc, x, "%s, %s, %s · %s" % [m.base, cr.kin_word(x, cr.ruler_of(int(m.id))), _age_txt(x), "согласятся" if acc.ok else "вряд ли"], b)
		if opts.is_empty():
			mc.add_child(_note("Подходящих невест и женихов при знакомых дворах нет."))
		mc.add_child(_btn("Брак с местной знатью", func():
			cr.local_match(cr.ch(cid))
			toast("Свадьба: знатный род у трона доволен.")
			_after_action()))
	var bc := _card("Жизнь")
	var bio: Array = c.get("bio", [])
	for i in range(bio.size() - 1, -1, -1):
		bc.add_child(_note("%d — %s" % [int(bio[i][0]), bio[i][1]], UiTheme.TEXT))


## Двор чужой страны: в панели страны
func _nation_court_box(box: VBoxContainer, id: int) -> void:
	var me := game.player
	var cr = game.sim.court
	var n: Dictionary = world["nations"][id]
	var t: Dictionary = cr.ct(n)
	var r: Dictionary = cr.ruler_of(id)
	_char_row(box, r, "%s · %s" % [Court.SUCC[t.succ].name.to_lower(), _traits_txt(r)])
	var heir: Dictionary = cr.ch(t.get("heir", -1))
	box.add_child(UiTheme.row("Наследник", cr.full_name(heir) if not heir.is_empty() else ("по выбору" if t.succ in ["priestly", "consul"] else "нет")))
	box.add_child(UiTheme.row("Законность", str(int(t.get("legit", 70)))))
	box.add_child(UiTheme.row("Вассалов", str(cr.vassals_of(id).size())))
	if cr.in_crisis(id):
		box.add_child(_note("Смута: " + ("гражданская война" if cr.civil_war_of(id) >= 0 else ("регентство" if int(t.regent) >= 0 else "шаткий трон")), Color("#ff8a7a")))
	if cr.C.ties.has(game.sim.key(me, id)):
		box.add_child(_note("Ваши дома породнились.", Color("#7fd38a")))
	# сватовство: их неженатые
	var theirs: Array = cr.family(id).filter(func(x): return int(x.spouse) < 0 and cr.age(x) >= 16)
	var mine: Array = cr.family(me).filter(func(x): return int(x.spouse) < 0 and cr.age(x) >= 16 and int(x.nat) == me)
	var shown := 0
	for x in theirs:
		for y in mine:
			if y.female == x.female or absi(cr.age(x) - cr.age(y)) > 15 or shown >= 3:
				continue
			var acc: Dictionary = cr.marriage_accept(y, x)
			var xid: int = int(x.id)
			var yid: int = int(y.id)
			box.add_child(PixelIcons.on(_btn("Брак: %s и %s" % [y.name, x.name], func():
				var a2 = cr.marriage_accept(cr.ch(yid), cr.ch(xid))
				if a2.ok:
					cr.marry(cr.ch(yid), cr.ch(xid))
					toast("Свадьба! Дома породнились.")
				else:
					toast(a2.why)
				_after_action(), acc.ok, not acc.ok), "marriage"))
			if not acc.ok:
				box.add_child(_note(acc.why))
			shown += 1
	if shown == 0:
		box.add_child(_note("Неженатых ровесников для брака нет."))
	var vk: Dictionary = cr.vassalage_ok(me, id)
	box.add_child(_btn("Принять их присягу (стать вассалом)", func():
		var res = cr.offer_vassalage(me, id)
		toast("Они присягнули вам." if res.ok else res.why)
		_after_action(), false, not vk.ok))
	if not vk.ok and vk.why != "":
		box.add_child(_note(vk.why))
	for cl in cr.claimants(id):
		if int(cl[0].nat) == me:
			var cid: int = int(cl[0].id)
			var cd: Dictionary = game.sim.can_declare(me, id)
			box.add_child(_danger(_btn("Война за престол для %s" % cr.full_name(cl[0]), func():
				var res = cr.press_claim(me, id, cid)
				toast("Война за престол." if res.ok else res.why)
				_after_action(), false, not cd.ok)))
			break
	box.add_child(_btn("История страны", func(): _show_history(id)))


# ---------- Вера: религия, церковь, народы, образование, события ----------

var faith_tab := "rel"
var land_pick := false


func _pct(v: float) -> String:
	return "%d%%" % int(round(v * 100.0))


func _share_rows(box: VBoxContainer, list: Array, is_rel: bool, limit := 6) -> void:
	var fs = game.sim.faith
	for e in list.slice(0, limit):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var cr := ColorRect.new()
		cr.custom_minimum_size = Vector2(12, 12)
		cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cr.color = fs.rel_color(e[0]) if is_rel else _cul_color(int(e[0]))
		h.add_child(cr)
		var nm: String = e[0] if is_rel else String(fs.cul(int(e[0])).get("name", "?"))
		var l := UiTheme.label(nm, 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UiTheme.label(_pct(float(e[1])), 13))
		box.add_child(h)


func _cul_color(cid: int) -> Color:
	return game.sim.faith.cul_color(cid)


func _panel_faith() -> void:
	var me := game.player
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][me]
	var a: Dictionary = fs.fa(n)
	side_title.text = "Вера и народ"
	var o: Dictionary = fs.church_of(me)
	var op: float = fs.opinion(o, me)
	side_body.add_child(UiTheme.tiles([
		["Единство веры", _pct(float(a.unity)), Color("#ff8a7a") if float(a.unity) < 0.6 else UiTheme.TEXT, "monastery"],
		["Церковь", "%+d" % int(op), _loy_col(op), "order"],
		["Грамотность", "%d%%" % int(a.lit), UiTheme.TEXT, "journal"],
	], 3))
	_court_tabs([["rel", "Религия", "monastery"], ["church", "Церковь", "order"], ["cul", "Народы", "people"],
		["edu", "Образование", "journal"], ["ev", "События", "news"]], faith_tab, func(k):
			faith_tab = k
			_refresh_panel())
	match faith_tab:
		"rel":
			_faith_rel(me)
		"church":
			_faith_church(me)
		"cul":
			_faith_cul(me)
		"edu":
			_faith_edu(me)
		"ev":
			_faith_events(me)


func _faith_rel(me: int) -> void:
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][me]
	var a: Dictionary = fs.fa(n)
	var f: String = n.faith
	var R: Dictionary = fs.rel_info(f)
	var c := _card("Государственная вера: " + f)
	c.add_child(_note(String(R.get("note", "")), UiTheme.TEXT))
	var tr: Array = R.get("trad", []).map(func(t): return "%s (%s)" % [Faith.TRADS[t].name, Faith.TRADS[t].note])
	c.add_child(UiTheme.row("Традиции", ""))
	for t in tr:
		c.add_child(_note("· " + t))
	c.add_child(UiTheme.row("Единство веры", _pct(float(a.unity))))
	_bar(c, float(a.unity) * 100.0, 0.0, 100.0)
	c.add_child(_note("Иноверцы платят меньше податей и бунтуют. Чем выше единство, тем крепче порядок и сильнее церковь."))
	var pc := _card("Отношение к иноверцам")
	for k in Faith.POLICIES:
		var kk: String = k
		pc.add_child(_btn("%s — %s" % [Faith.POLICIES[k].name, Faith.POLICIES[k].note], func():
			fs.set_policy(me, kk)
			_after_action(), String(a.policy) == k, String(a.policy) == k))
	var cc := _card("Веры в стране")
	_share_rows(cc, fs.composition(me, true), true)
	# сменить веру
	var opts: Array = fs.composition(me, true).filter(func(e): return e[0] != f and float(e[1]) >= 0.2)
	if opts.size() > 0:
		var rc := _card("Религиозная реформа")
		rc.add_child(_note("Сменить государственную веру: старая церковь и её страны обидятся, порядок и законность упадут, зато единоверцы новой веры станут друзьями."))
		for e in opts:
			var ff: String = e[0]
			rc.add_child(_danger(_btn("Принять веру «%s» (%s народа) · 300 мон." % [ff, _pct(float(e[1]))], func():
				var res = fs.convert_state(me, ff)
				toast("Вера сменена." if res.ok else res.why)
				_after_action())))
	var hc := _card("Святыни")
	for ff in fs.F.holy:
		for pid in fs.F.holy[ff]:
			var o2: int = world["provinces"][int(pid)].owner
			var own_txt: String = world["nations"][o2].base if o2 >= 0 else "вольные"
			var col := UiTheme.TEXT if fs.faith_of(o2) == ff else Color("#ff8a7a")
			hc.add_child(UiTheme.label("%s — святыня веры «%s», владеет: %s" % [world["provinces"][int(pid)].name, ff, own_txt], 13, col))
	hc.add_child(_note("Святыня даёт паломников и престиж. Если она у иноверцев, церковь может объявить священный поход. Защитники своей святыни сильнее на четверть."))
	if fs.F.crusades.size() > 0:
		var crc := _card("Священные походы")
		for cr in fs.F.crusades:
			var oo: Dictionary = fs.org(cr.org)
			crc.add_child(_note("%s за %s: ведёт %s, защищает %s." % [oo.name, world["provinces"][int(cr.pid)].name, world["nations"][int(cr.members[0])].base, world["nations"][int(cr.holder)].base], UiTheme.TEXT))
	var pac: Array = []
	for k in fs.F.pacts:
		var pc2: Dictionary = fs.F.pacts[k]
		if int(pc2.by) == me or int(pc2.to) == me:
			var other: int = int(pc2.to) if int(pc2.by) == me else int(pc2.by)
			pac.append("%s со страной %s до %d г." % ["Свобода веры" if pc2.kind == "freedom" else "Гарантия единоверцам", world["nations"][other].base, int(pc2.until)])
	if pac.size() > 0:
		var dc := _card("Договоры веры")
		for t in pac:
			dc.add_child(_note(t, UiTheme.TEXT))


func _faith_church(me: int) -> void:
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][me]
	var a: Dictionary = fs.fa(n)
	var o: Dictionary = fs.church_of(me)
	if o.is_empty():
		side_body.add_child(_note("У вашей веры нет церкви."))
		return
	var c := _card(o.name)
	c.add_child(UiTheme.row("Вид", Faith.KINDS.get(o.kind, "")))
	c.add_child(UiTheme.row("Глава", "%s, %d лет — %s" % [o.head.name, game.year - int(o.head.born), Faith.HEAD_TRAITS[o.head.trait]]))
	c.add_child(UiTheme.row("Влияние", str(int(o.infl))))
	c.add_child(UiTheme.row("Казна церкви", _fmt(float(o.gold))))
	c.add_child(UiTheme.row("Земли", ", ".join(o.holdings.map(func(p): return world["provinces"][int(p)].name)) if o.holdings.size() > 0 else "нет"))
	var par: Dictionary = fs.org(o.get("parent", -1))
	if not par.is_empty():
		c.add_child(UiTheme.row("Подчиняется", par.name))
	var op: float = fs.opinion(o, me)
	c.add_child(UiTheme.label("Мнение о вас: %+d" % int(op), 15, _loy_col(op)))
	_bar(c, op)
	var tg: Array = fs.church_target(me, o)
	var why: Array = []
	for pt in tg[1]:
		why.append("%s %+d" % [pt[0], int(pt[1])])
	c.add_child(_note("Тянется к %+d: %s." % [int(tg[0]), ", ".join(why)]))
	c.add_child(_note("Довольная церковь (от +50) крепит законность и порядок. Недовольная (ниже нуля) осуждает правителя, а в гневе (ниже −40) отлучает: храмы закрыты, народ ропщет."))
	if a.excom:
		var ec := _card("Отлучение")
		ec.add_child(_note("Вы отлучены от церкви: порядок и законность тают, подати и паломники меньше, духовенство поднимает людей.", Color("#ff8a7a")))
		ec.add_child(_btn("Покаяться и принести дары", func():
			var r = fs.repent(me)
			toast("Отлучение снято." if r.ok else r.why)
			_after_action(), true))
	var ac := _card("Что может правитель")
	var dg := 100.0 * float(n.get("price_lvl", 1.0))
	ac.add_child(PixelIcons.on(_btn("Пожертвовать церкви · %s мон." % _fmt(dg), func():
		toast("Церковь благодарит." if fs.donate(me) else "Не хватает монет.")
		_after_action(), false, float(n.gold) < dg), "gift"))
	ac.add_child(_btn(("Перестать кормить монастыри" if a.monk else "Финансировать монастыри") + " · %s в год" % _fmt(20.0 + int(game.sim.bld_count(me).get("monastery", 0)) * 4.0), func():
		fs.set_monk(me, not a.monk)
		_after_action(), not a.monk))
	if land_pick:
		ac.add_child(UiTheme.label("Какую область отдать церкви?", 14, Color("#ffd84a")))
		for p in game.sim.provinces_of(me):
			if p.id == n.capital or o.holdings.has(p.id):
				continue
			var pid: int = p.id
			ac.add_child(_btn(p.name, func():
				fs.grant_lands(me, pid)
				land_pick = false
				_after_action()))
		ac.add_child(_btn("Отмена", func():
			land_pick = false
			_refresh_panel()))
	else:
		ac.add_child(_btn("Отдать церкви земли области", func():
			land_pick = true
			_refresh_panel()))
	ac.add_child(_note("Церковные земли платят короне меньше, зато церковь и духовенство довольны."))
	ac.add_child(_danger(_btn("Отнять церковные земли и права", func():
		toast("Казна получила %d монет. Церковь в гневе." % int(fs.seize_lands(me)))
		_after_action())))
	ac.add_child(_btn(("Вернуть церкви право ставить епископов" if a.invest else "Самому ставить епископов"), func():
		fs.set_invest(me, not a.invest)
		_after_action()))
	ac.add_child(_note("Если король сам назначает епископов, церковь меньше вредит ему, но злится."))
	var ck: Dictionary = fs.concordat_ok(me)
	ac.add_child(_btn("Конкордат с церковью на 20 лет" if int(a.concordat) <= game.year else "Конкордат действует до %d г." % int(a.concordat), func():
		var r = fs.concordat(me)
		toast("Конкордат заключён." if r.ok else r.why)
		_after_action(), true, not ck.ok))
	var ak: Dictionary = fs.autocephaly_ok(me)
	ac.add_child(_btn("Реформа: своя церковь, независимая от главы веры", func():
		var r = fs.autocephaly(me)
		toast("Своя церковь провозглашена." if r.ok else r.why)
		_after_action(), false, not ak.ok))
	if not ak.ok:
		ac.add_child(_note(ak.why))
	# все церкви мира
	var wc := _card("Религиозные организации мира")
	var all: Array = fs.F.orgs.values()
	all.sort_custom(func(x, y): return float(x.infl) > float(y.infl))
	for oo in all:
		var opp: float = fs.opinion(oo, me)
		wc.add_child(UiTheme.label("%s · %s" % [oo.name, Faith.KINDS.get(oo.kind, "")], 14))
		wc.add_child(_note("Вера «%s» · глава %s (%s) · влияние %d · земель %d · о вас %+d" % [oo.faith, oo.head.name, Faith.HEAD_TRAITS[oo.head.trait], int(oo.infl), oo.holdings.size(), int(opp)], _loy_col(opp)))
		if String(oo.faith) != String(n.faith) and int(oo.parent) < 0 and not a.get("recognize", []).has(int(oo.id)):
			var oid: int = int(oo.id)
			wc.add_child(_btn("Признать главу этой веры", func():
				fs.recognize(me, oid)
				_after_action()))


func _faith_cul(me: int) -> void:
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][me]
	var a: Dictionary = fs.fa(n)
	var pc: Dictionary = fs.cul(a.primary)
	if not pc.is_empty():
		var c := _card("Главный народ: " + pc.name)
		c.add_child(UiTheme.row("Группа", Faith.GROUPS[pc.group].name))
		c.add_child(UiTheme.row("Язык", pc.lang))
		c.add_child(UiTheme.row("Традиции", ", ".join(pc.trad)))
		c.add_child(UiTheme.row("Обычаи", ", ".join(pc.cust)))
		c.add_child(UiTheme.row("Вера народа", String(n.faith)))
		c.add_child(UiTheme.row("Развитие культуры", str(int(pc.dev))))
		_bar(c, float(pc.dev), 0.0, 100.0)
	var pl := _card("Политика к народам")
	for k in Faith.CPOLS:
		var kk: String = k
		pl.add_child(_btn("%s — %s" % [Faith.CPOLS[k].name, Faith.CPOLS[k].note], func():
			fs.set_cpol(me, kk)
			_after_action(), String(a.cpol) == k, String(a.cpol) == k))
	var cc := _card("Народы страны")
	cc.add_child(_note("Чужие народы платят меньше податей (до −20%), дают меньше новобранцев (до −30%) и бунтуют. Признанный народ считается своим."))
	for e in fs.composition(me, false).slice(0, 8):
		var cid: int = int(e[0])
		var cu: Dictionary = fs.cul(cid)
		var acc: bool = fs.accepted(me, cid)
		var main: bool = cid == int(a.primary)
		var att := 25 if String(cu.group) == String(pc.get("group", "")) else (5 if Faith.GROUPS[pc.get("group", "west")].near.has(cu.group) else -15)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var cr := ColorRect.new()
		cr.custom_minimum_size = Vector2(12, 12)
		cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cr.color = _cul_color(cid)
		h.add_child(cr)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 0)
		vb.add_child(UiTheme.label("%s — %s" % [cu.name, _pct(float(e[1]))], 14))
		vb.add_child(_note("%s · %s · к вам %+d%s" % [Faith.GROUPS[cu.group].name, cu.lang, att, " · свой" if main else (" · признан" if acc else "")]))
		h.add_child(vb)
		if not main:
			var b := Button.new()
			b.text = "Снять" if acc else "Признать"
			var ok: Dictionary = fs.accept_ok(me, cid)
			b.disabled = not acc and not ok.ok
			b.tooltip_text = ok.get("why", "")
			b.pressed.connect(func():
				fs.accept_culture(me, cid, not acc)
				_after_action())
			h.add_child(b)
		cc.add_child(h)
	var asc := _card("Ассимиляция по областям")
	var rows := 0
	for p in game.sim.provinces_of(me):
		var al: float = fs.alien_share(p.id)
		var inf: float = fs.infidel_share(p.id)
		if al < 0.05 and inf < 0.05:
			continue
		var pid: int = p.id
		var b2 := _btn("%s: чужих %s, иноверцев %s" % [p.name, _pct(al), _pct(inf)], func(): _goto_province(pid))
		asc.add_child(b2)
		rows += 1
		if rows >= 10:
			break
	if rows == 0:
		asc.add_child(_note("Во всех областях живёт ваш народ вашей веры."))
	asc.add_child(_note("Слияние идёт медленно: быстрее при принудительной политике, общей вере, близком народе, школах; дальние области сливаются медленнее."))


func _faith_edu(me: int) -> void:
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][me]
	var a: Dictionary = fs.fa(n)
	var c := _card("Грамотность: %d%%" % int(a.lit))
	_bar(c, float(a.lit), 0.0, 100.0)
	var tg: Array = fs.lit_target(n)
	var why: Array = []
	for pt in tg[1]:
		why.append("%s +%d" % [pt[0], int(pt[1])])
	c.add_child(_note("Растёт к %d: %s." % [int(tg[0]), ", ".join(why)]))
	c.add_child(_note("Грамотность даёт толковых чиновников (подати +%d%%), учёных и новые знания." % int(float(a.lit) * 0.12)))
	var fc := _card("Казна на школы")
	for i in Faith.EDU_COST.size():
		var ii: int = i
		fc.add_child(_btn("%s · %s в год" % [Faith.EDU_NAMES[i].capitalize(), _fmt(Faith.EDU_COST[i] * float(n.get("price_lvl", 1.0)))], func():
			fs.set_edu(me, ii)
			_after_action(), int(a.edu) == i, int(a.edu) == i))
	var sc := _card("Школы")
	var bc: Dictionary = game.sim.bld_count(me)
	var cat := 0
	var sch := 0
	for p in game.sim.provinces_of(me):
		if int(fs.F.tem[p.id]) >= 2:
			cat += 1
		sch += int(fs.F.sch[p.id])
	sc.add_child(UiTheme.row("Монастырские школы", str(int(bc.get("monastery", 0)))))
	sc.add_child(UiTheme.row("Соборные школы", str(cat)))
	sc.add_child(UiTheme.row("Церковные школы", str(sch)))
	sc.add_child(UiTheme.row("Университеты", str(int(bc.get("university", 0)))))
	sc.add_child(UiTheme.row("Королевские школы", "есть" if int(a.edu) >= 3 else "нет"))
	sc.add_child(_note("Монастыри и университеты строятся в «Стройках», храмы и церковные школы — в панели области."))
	var kc := _card("Знания")
	kc.add_child(_note("Накоплено %d. Знания открываются по порядку, быстрее при высокой грамотности и с университетами." % int(a.tech)))
	for t in Faith.TECHS:
		var have: bool = a.techs.has(t[0])
		var tl := UiTheme.label("%s %s — %s%s" % ["✓" if have else "·", t[1], t[3], "" if have else " (нужно %d)" % int(t[2])], 13, Color("#7fd38a") if have else UiTheme.MUTED)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		kc.add_child(tl)


func _faith_events(me: int) -> void:
	var fs = game.sim.faith
	var ac := _card("Идут сейчас")
	var any := false
	for e in fs.F.events:
		var nid: int = int(e.nat)
		ac.add_child(UiTheme.label("%s%s" % [Faith.EV_NAMES.get(e.kind, "Событие"), (" · " + world["nations"][nid].base) if nid >= 0 else ""], 14, Color("#ffd84a") if nid == me else UiTheme.TEXT))
		ac.add_child(_note("Этап %d. %s" % [int(e.stage) + 1, fs.event_text(e)]))
		any = true
	if fs.F.plague.size() > 0:
		ac.add_child(_note("Мор охватил %d обл.: %s." % [fs.F.plague.size(), ", ".join(fs.F.plague.keys().slice(0, 6).map(func(k): return world["provinces"][int(k)].name))], Color("#ff8a7a")))
	if not any:
		ac.add_child(_note("Больших событий сейчас нет."))
	var hc := _card("Летопись мира")
	var ch: Array = fs.F.chron.duplicate()
	ch.reverse()
	for e in ch.slice(0, 30):
		hc.add_child(UiTheme.label("%s %d · %s" % [Game.MONTHS[int(e.m)], int(e.y), e.t], 12, Color("#ffd84a") if int(e.n) == me else UiTheme.MUTED))
		hc.add_child(_note(e.x, UiTheme.TEXT))


## Народ и вера области: в панели области
func _region_faith_card(pid: int) -> void:
	var fs = game.sim.faith
	var me := game.player
	var p: Dictionary = world["provinces"][pid]
	var c := _card("Народ и вера")
	var rc: Array = []
	for k in fs.region_cul(pid):
		rc.append([String(k), float(fs.region_cul(pid)[k])])
	rc.sort_custom(func(x, y): return x[1] > y[1])
	var rr: Array = []
	for k in fs.region_rel(pid):
		rr.append([String(k), float(fs.region_rel(pid)[k])])
	rr.sort_custom(func(x, y): return x[1] > y[1])
	c.add_child(UiTheme.label("Народы", 13, UiTheme.MUTED))
	_share_rows(c, rc, false, 4)
	c.add_child(UiTheme.label("Веры", 13, UiTheme.MUTED))
	_share_rows(c, rr, true, 4)
	var hf: String = fs.is_holy(pid)
	if hf != "":
		c.add_child(_note("Святыня веры «%s»: паломники, престиж, защитники сильнее." % hf, Color("#ffd84a")))
	var o: int = p.owner
	var f: String = fs.faith_of(o) if o >= 0 else ""
	var lvl: int = int(fs.F.tem[pid])
	c.add_child(UiTheme.row("Храм", fs.temple_name(f if f != "" else top_of_dict(fs.region_rel(pid)), lvl)))
	c.add_child(UiTheme.row("Церковная школа", "есть" if int(fs.F.sch[pid]) > 0 else "нет"))
	if o == me:
		var tc: float = fs.temple_cost(me, pid)
		if tc > 0:
			c.add_child(_btn("Построить: %s · %s мон." % [fs.temple_name(f, lvl + 1), _fmt(tc)], func():
				var r = fs.build_temple(me, pid)
				toast("Построено." if r.ok else r.why)
				_after_action(), false, float(world["nations"][me].gold) < tc))
		if int(fs.F.sch[pid]) == 0:
			c.add_child(_btn("Церковная школа · %s мон." % _fmt(Faith.SCHOOL_COST * float(world["nations"][me].get("price_lvl", 1.0))), func():
				var r2 = fs.build_school(me, pid)
				toast("Школа открыта." if r2.ok else r2.why)
				_after_action(), false, lvl < 1))
		c.add_child(_note("Храм ускоряет обращение, приносит паломников и престиж; собор открывает соборную школу. Церковная школа учит грамоте и сближает народы."))


func top_of_dict(d: Dictionary) -> String:
	return game.sim.faith.top_of(d)


## Вера в панели чужой страны
func _nation_faith_box(box: VBoxContainer, id: int) -> void:
	var me := game.player
	var fs = game.sim.faith
	var n: Dictionary = world["nations"][id]
	var a: Dictionary = fs.fa(n)
	box.add_child(UiTheme.row("Вера", String(n.faith)))
	box.add_child(UiTheme.row("Политика", Faith.POLICIES[a.policy].name))
	box.add_child(UiTheme.row("Народ", String(fs.cul(a.primary).get("name", "?"))))
	box.add_child(UiTheme.row("Грамотность", "%d%%" % int(a.lit)))
	var same: bool = String(n.faith) == String(world["nations"][me].faith)
	box.add_child(_note("Единоверцы: отношения понемногу теплеют." if same else "Иная вера: отношения понемногу холодеют, особенно если вера другой семьи.", Color("#7fd38a") if same else UiTheme.MUTED))
	for pid in fs.F.holy.get(String(world["nations"][me].faith), []):
		if int(world["provinces"][int(pid)].owner) == id and not same:
			box.add_child(_note("Они держат вашу святыню %s." % world["provinces"][int(pid)].name, Color("#ff8a7a")))
	if not same:
		var fk: Dictionary = fs.freedom_ok(me, id)
		box.add_child(PixelIcons.on(_btn("Договор о свободе веры", func():
			var r = fs.freedom_pact(me, id)
			toast("Договор подписан." if r.ok else r.why)
			_after_action(), false, not fk.ok), "pact"))
		if not fk.ok:
			box.add_child(_note(fk.why))
	else:
		box.add_child(PixelIcons.on(_btn("Гарантировать защиту единоверцам", func():
			var r2 = fs.guarantee(me, id)
			toast("Гарантия дана: если на них нападут иноверцы, вы вступите в войну." if r2.ok else r2.why)
			_after_action(), false, fs.F.pacts.has("g%d|%d" % [me, id])), "alliance"))
		if not game.sim.allied(me, id) and not game.sim.at_war(me, id):
			box.add_child(PixelIcons.on(_btn("Союз единоверцев", func():
				if game.sim.rel(me, id) >= 35:
					game.sim._accept("alliance", me, id)
					toast("Союз единоверцев заключён.")
				else:
					toast("Нужны отношения от +35.")
				_after_action()), "alliance"))


# ---------- Оболочка интерфейса: верхняя полоса, левое меню, нижняя полоса ----------

## Разделы левого меню: [ключ, название, значок]. "-" — разделитель
const NAV := [
	["overview", "Обзор государства", "realm"], ["economy", "Экономика", "economy"], ["market", "Торговля", "trade"],
	["provinces", "Провинции", "region"], ["build", "Строительство", "build"], ["army", "Армия", "army_tab"], ["mobil", "Мобилизация", "war"],
	["fleet", "Флот", "ships"], ["diplomacy", "Дипломатия", "diplomacy"], ["vassals", "Вассалы", "est_nobles"],
	["dynasty", "Династия", "marriage"], ["politics", "Внутренняя политика", "order"], ["religion", "Религия", "monastery"],
	["culture", "Культура", "people"], ["population", "Население", "people"], ["tech", "Технологии", "university"],
	["intel", "Разведка", "spy"], ["chronicle", "Хроника", "journal"], ["-", "", ""],
	["finance", "Казна", "finance"], ["estates", "Сословия", "est_nobles"], ["guilds", "Гильдии", "guild"],
	["stats", "Графики", "stats"], ["news", "Новости", "news"],
	["realm", "Страна", "realm"], ["journal", "Журнал", "journal"], ["menu", "Меню и настройки", "menu"],
]
## Раздел меню → [панель, вкладка]
const NAV_PANEL := {"vassals": ["court", "vass"], "dynasty": ["court", "dyn"], "politics": ["court", "laws"],
	"religion": ["faith", "rel"], "culture": ["faith", "cul"], "tech": ["faith", "edu"], "chronicle": ["faith", "ev"]}

const NOTIF_CATS := {"econ": "Экономика", "war": "Война", "dip": "Дипломатия", "politics": "Внутренняя политика",
	"dynasty": "Династия", "religion": "Религия", "people": "Население", "trade": "Торговля", "region": "Провинции"}

const KEY_ACTIONS := {"pause": "Пауза", "speed1": "Нормальная скорость", "speed2": "Ускорение", "speed3": "Максимальная скорость",
	"map": "Карта (закрыть панели)", "economy": "Экономика", "army": "Армия", "diplomacy": "Дипломатия",
	"provinces": "Провинции", "notifs": "Уведомления", "close": "Закрыть окно"}
const KEY_DEFAULTS := {"pause": KEY_SPACE, "speed1": KEY_1, "speed2": KEY_2, "speed3": KEY_3, "map": KEY_M,
	"economy": KEY_E, "army": KEY_A, "diplomacy": KEY_D, "provinces": KEY_P, "notifs": KEY_N, "close": KEY_ESCAPE}

var nav_panel: PanelContainer
var nav_box: VBoxContainer
var nav_collapsed := false
var nav_collapse_btn: Button
var bottom_bar: PanelContainer
var lbl_date2: Label
var ticker_btn: Button
var notif_btn: Button
var mode_box: HBoxContainer
var layers_btn: MenuButton
var search_edit: LineEdit
var search_pop: PanelContainer
var search_box: VBoxContainer
var quick_btn: MenuButton
var top_chips := {}
var lbl_ruler: Label
var notifs: Array = []
var notif_unread := 0
var notif_filter := {}
var autopause := {"war": true, "dynasty": true, "politics": false, "econ": false, "dip": false, "religion": false, "people": false, "trade": false, "region": false}
var keys := {}
var ui_scale := 1.0
# Настройки окна, звука и интерфейса (окно «Настройки»)
var win_size := Vector2i(1600, 900)
var vsync := true
var fps_cap := 0
var show_fps := false
var master_volume := 1.0
var sfx_volume := 0.8
var mute_unfocused := true
var help_delay := 330
var toast_time := 4.0
var show_hint := true
var autosave_months := 1
var start_speed := 1
var cam_glide := true
var settings_ui: SettingsUI
var fps_lbl: Label
var toast_pill: PanelContainer
var hint_pill: PanelContainer
var curtain: ColorRect
var _hint_last := ""
var _fps_t := 0.0
var _log_seen := -1
var _key_wait := ""
var econ_tab := "sum"
var goods_sort := "name"
var goods_cat := -1
var prov_sort := "dev"
var dip_search := ""
var _region_names: Array = []
var cap_army_i := 0


func _settings_load() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		keys = KEY_DEFAULTS.duplicate()
		return
	ui_scale = float(cf.get_value("ui", "scale", 1.0))
	fullscreen = bool(cf.get_value("ui", "fullscreen", true))
	_apply_window()
	nav_collapsed = bool(cf.get_value("ui", "nav_collapsed", false))
	var ap: Dictionary = cf.get_value("ui", "autopause", {})
	for k in ap:
		autopause[k] = bool(ap[k])
	notif_filter = cf.get_value("ui", "notif_filter", {})
	keys = KEY_DEFAULTS.duplicate()
	var kk: Dictionary = cf.get_value("ui", "keys", {})
	for k in kk:
		if keys.has(k):
			keys[k] = int(kk[k])
	goods_sort = String(cf.get_value("ui", "goods_sort", "name"))
	goods_cat = int(cf.get_value("ui", "goods_cat", -1))
	prov_sort = String(cf.get_value("ui", "prov_sort", "dev"))
	simple_nav = bool(cf.get_value("ui", "simple_nav", true))
	win_size = cf.get_value("video", "win_size", Vector2i(1600, 900))
	vsync = bool(cf.get_value("video", "vsync", true))
	fps_cap = int(cf.get_value("video", "fps_cap", 0))
	show_fps = bool(cf.get_value("video", "show_fps", false))
	master_volume = float(cf.get_value("sound", "master", 1.0))
	sfx_volume = float(cf.get_value("sound", "sfx", 0.8))
	mute_unfocused = bool(cf.get_value("sound", "mute_unfocused", true))
	UiAnim.speed = float(cf.get_value("ui", "anim", 1.0))
	help_delay = int(cf.get_value("ui", "help_delay", 330))
	toast_time = float(cf.get_value("ui", "toast_time", 4.0))
	show_hint = bool(cf.get_value("ui", "show_hint", true))
	autosave_months = int(cf.get_value("game", "autosave_months", 1))
	start_speed = int(cf.get_value("game", "start_speed", 1))
	cam_glide = bool(cf.get_value("map", "cam_glide", true))
	MapView.smooth_zoom = bool(cf.get_value("map", "smooth_zoom", true))
	MapView.zoom_step = float(cf.get_value("map", "zoom_step", 1.15))
	MapView.pan_k = float(cf.get_value("map", "pan_k", 1.0))
	MapView.edge_pan = bool(cf.get_value("map", "edge_pan", false))
	MapView.bright = float(cf.get_value("map", "bright", 1.0))
	MapView.troop_anim = bool(cf.get_value("map", "troop_anim", true))
	MapView.troop_style = String(cf.get_value("map", "troop_style", "chips"))
	_apply_video()
	_apply_sound()


func _settings_save() -> void:
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("ui", "scale", ui_scale)
	cf.set_value("ui", "fullscreen", fullscreen)
	cf.set_value("ui", "nav_collapsed", nav_collapsed)
	cf.set_value("ui", "autopause", autopause)
	cf.set_value("ui", "notif_filter", notif_filter)
	cf.set_value("ui", "keys", keys)
	cf.set_value("ui", "goods_sort", goods_sort)
	cf.set_value("ui", "goods_cat", goods_cat)
	cf.set_value("ui", "prov_sort", prov_sort)
	cf.set_value("ui", "simple_nav", simple_nav)
	cf.set_value("video", "win_size", win_size)
	cf.set_value("video", "vsync", vsync)
	cf.set_value("video", "fps_cap", fps_cap)
	cf.set_value("video", "show_fps", show_fps)
	cf.set_value("sound", "master", master_volume)
	cf.set_value("sound", "sfx", sfx_volume)
	cf.set_value("sound", "mute_unfocused", mute_unfocused)
	cf.set_value("ui", "anim", UiAnim.speed)
	cf.set_value("ui", "help_delay", help_delay)
	cf.set_value("ui", "toast_time", toast_time)
	cf.set_value("ui", "show_hint", show_hint)
	cf.set_value("game", "autosave_months", autosave_months)
	cf.set_value("game", "start_speed", start_speed)
	cf.set_value("map", "cam_glide", cam_glide)
	cf.set_value("map", "smooth_zoom", MapView.smooth_zoom)
	cf.set_value("map", "zoom_step", MapView.zoom_step)
	cf.set_value("map", "pan_k", MapView.pan_k)
	cf.set_value("map", "edge_pan", MapView.edge_pan)
	cf.set_value("map", "bright", MapView.bright)
	cf.set_value("map", "troop_anim", MapView.troop_anim)
	cf.set_value("map", "troop_style", MapView.troop_style)
	if map:
		cf.set_value("ui", "map_mode", map.map_mode)
		cf.set_value("ui", "layers", map.layers)
	cf.save("user://settings.cfg")


func _apply_scale() -> void:
	get_tree().root.content_scale_factor = ui_scale


func _flat(b: Button) -> Button:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.content_margin_left = 6
	n.content_margin_right = 6
	n.content_margin_top = 2
	n.content_margin_bottom = 2
	var h := n.duplicate()
	h.bg_color = Color(1, 0.85, 0.4, 0.10)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("focus", n)
	return b


func _build_shell() -> void:
	_settings_load()
	_apply_scale()
	# ---- верхняя полоса ----
	top_bar = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.add_theme_stylebox_override("panel", UiTheme.topbar_skin())
	ui.add_child(top_bar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	top_bar.add_child(hb)
	# герб страны в золотом щите: флаг внутри, щит поверх
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(44, 46)
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(crest)
	top_flag = FlagRect.new()
	top_flag.position = Vector2(4, 4)
	top_flag.size = Vector2(36, 26)
	top_flag.custom_minimum_size = Vector2(36, 26)
	crest.add_child(top_flag)
	var shield_tr := TextureRect.new()
	shield_tr.texture = UiTheme.tex("v2_shield")
	shield_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shield_tr.stretch_mode = TextureRect.STRETCH_SCALE
	shield_tr.position = Vector2(0, 0)
	shield_tr.size = Vector2(44, 50)
	shield_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crest.add_child(shield_tr)
	top_shield = shield_tr
	# нарисованное знамя страны, если есть, — вместо флага в щите
	top_banner = TextureRect.new()
	top_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_banner.position = Vector2(2, -2)
	top_banner.size = Vector2(40, 50)
	top_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_banner.visible = false
	crest.add_child(top_banner)
	var nb := VBoxContainer.new()
	nb.add_theme_constant_override("separation", -2)
	nb.custom_minimum_size = Vector2(220, 0)
	hb.add_child(nb)
	lbl_nation = UiTheme.label("", 18, Color("#f3e6c2"))
	lbl_nation.add_theme_font_override("font", UiTheme.font("title"))
	lbl_nation.clip_text = true
	nb.add_child(lbl_nation)
	lbl_ruler = UiTheme.label("", 12, Color("#d9b867"))
	lbl_ruler.clip_text = true
	nb.add_child(lbl_ruler)
	lbl_date = UiTheme.label("", 13, UiTheme.MUTED)
	lbl_stats = UiTheme.label("", 12)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 2)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.clip_contents = true
	hb.add_child(chips)
	for st in [["coins", "coins", "finance"], ["net", "income", "finance"],
			["people", "people", "population"], ["army", "army", "army"], ["order", "order", "overview"],
			["prestige", "realm", "dynasty"], ["date", "date", "chronicle"]]:
		var b := _flat(Button.new())
		b.icon = PixelIcons.tex(st[1])
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 20)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_font_size_override("font_size", UiTheme.fs(13))
		var target: String = st[2]
		b.pressed.connect(func(): _nav_go(target))
		chips.add_child(b)
		top_chips[st[0]] = b
		stat_lbls[st[0]] = b
	search_edit = LineEdit.new()
	search_edit.placeholder_text = "Поиск: страна, город, человек…"
	search_edit.custom_minimum_size = Vector2(190, 0)
	search_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_edit.text_changed.connect(_on_search)
	search_edit.focus_exited.connect(func(): get_tree().create_timer(0.25).timeout.connect(func(): search_pop.visible = false))
	hb.add_child(search_edit)
	quick_btn = MenuButton.new()
	quick_btn.text = "Быстро"
	quick_btn.icon = PixelIcons.tex("menu")
	quick_btn.expand_icon = false
	quick_btn.add_theme_constant_override("icon_max_width", 18)
	quick_btn.flat = false
	var qp := quick_btn.get_popup()
	for qa in ["Открыть казну", "Найти армию", "Перейти к столице", "Список провинций", "Активные войны", "Торговля", "Уведомления"]:
		qp.add_item(qa)
	qp.id_pressed.connect(_quick_action)
	# «Быстро» повторяло левое меню: кнопку убрали, список остался в коде
	search_edit.custom_minimum_size = Vector2(120, 0)
	# круглые золотые кнопки: пауза, ход, ускорение, настройки
	# пауза и скорость — только внизу; здесь одна кнопка: меню игры и настройки
	hb.add_child(_round_btn("gear", "Меню игры и настройки", _show_game_menu))
	# результаты поиска
	search_pop = PanelContainer.new()
	search_pop.add_theme_stylebox_override("panel", UiTheme.card_skin())
	search_pop.visible = false
	search_pop.z_index = 10
	ui.add_child(search_pop)
	var ss := ScrollContainer.new()
	ss.custom_minimum_size = Vector2(320, 300)
	ss.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	search_pop.add_child(ss)
	search_box = VBoxContainer.new()
	search_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.add_child(search_box)
	# ---- левое меню ----
	nav_panel = PanelContainer.new()
	nav_panel.add_theme_stylebox_override("panel", UiTheme.skin("v2_panel", [24, 24, 24, 24], [12, 14, 12, 14], [4, 4, 4, 4]))
	nav_panel.anchor_bottom = 1.0
	nav_panel.offset_left = 4
	nav_panel.offset_top = 52
	nav_panel.offset_bottom = -50
	ui.add_child(nav_panel)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 2)
	nav_panel.add_child(nv)
	var nh := HBoxContainer.new()
	nv.add_child(nh)
	nav_title = UiTheme.label("Меню", 18, Color("#f5d27a"))
	nav_title.add_theme_font_override("font", UiTheme.font("title"))
	nav_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(nav_title)
	nav_collapse_btn = _flat(Button.new())
	nav_collapse_btn.tooltip_text = "Свернуть меню до значков"
	nav_collapse_btn.pressed.connect(func():
		nav_collapsed = not nav_collapsed
		_layout_nav()
		_settings_save())
	nh.add_child(nav_collapse_btn)
	nv.add_child(UiTheme.divider())
	var nsc := ScrollContainer.new()
	nsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nv.add_child(nsc)
	nav_box = VBoxContainer.new()
	nav_box.add_theme_constant_override("separation", 1)
	nsc.add_child(nav_box)
	for it in NAV:
		if it[0] == "-":
			var sep := HSeparator.new()
			nav_box.add_child(sep)
			continue
		var b := Button.new()
		b.icon = PixelIcons.tex(it[2])
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 20)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", UiTheme.fs(13))
		b.custom_minimum_size = Vector2(0, 28)
		b.set_meta("label", it[1])
		b.tooltip_text = it[1]
		var key: String = it[0]
		b.pressed.connect(func(): _nav_go(key))
		_nav_style(b, false)
		nav_box.add_child(b)
		nav_btns[key] = b
	# ---- нижняя полоса ----
	bottom_bar = PanelContainer.new()
	bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_bar.offset_top = -46
	bottom_bar.add_theme_stylebox_override("panel", UiTheme.bottombar_skin())
	ui.add_child(bottom_bar)
	var bb := HBoxContainer.new()
	bb.add_theme_constant_override("separation", 6)
	bottom_bar.add_child(bb)
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 4)
	bb.add_child(sp)
	var spl := UiTheme.label("Скорость игры:", 13, Color("#d9c48a"))
	spl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sp.add_child(spl)
	for s in [1, 2, 3, 5]:
		var b := Button.new()
		b.text = "%dx" % s
		b.tooltip_text = {1: "Нормальная скорость (1)", 2: "Чуть быстрее", 3: "Ускорение (2)", 5: "Максимальная скорость (3)"}[s]
		b.custom_minimum_size = Vector2(40, 30)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_set_speed.bind(s))
		_pill(b, false)
		sp.add_child(b)
		speed_btns[s] = b
	pause_btn = _round_btn("pause", "Пауза (пробел)", _toggle_pause, false, 34)
	sp.add_child(pause_btn)
	ticker_btn = _flat(Button.new())
	ticker_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ticker_btn.clip_text = true
	ticker_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ticker_btn.text = ""
	ticker_btn.tooltip_text = "Последнее важное событие. Нажмите — покажем на карте."
	ticker_btn.pressed.connect(func():
		if notifs.size() > 0:
			_notif_go(notifs[0]))
	bb.add_child(ticker_btn)
	notif_btn = Button.new()
	notif_btn.text = "Уведомления"
	notif_btn.icon = UiTheme.tex("v2_ic_bell")
	notif_btn.expand_icon = true
	notif_btn.add_theme_constant_override("icon_max_width", 18)
	notif_btn.add_theme_color_override("icon_normal_color", Color("#ffd98a"))
	notif_btn.add_theme_color_override("icon_hover_color", Color("#fff0c0"))
	notif_btn.custom_minimum_size = Vector2(0, 34)
	notif_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var nst := UiTheme.skin("v2_btn_notif", [12, 12, 12, 12], [14, 6, 16, 6])
	for st2 in ["normal", "hover", "pressed"]:
		notif_btn.add_theme_stylebox_override(st2, nst)
	notif_btn.add_theme_color_override("font_color", Color("#fff1d6"))
	notif_btn.add_theme_color_override("font_hover_color", Color("#ffffff"))
	notif_btn.pressed.connect(func(): _nav_go("notifs"))
	bb.add_child(notif_btn)
	# Режимы карты (17 значков) и слои собраны в одну кнопку «Карта»
	mode_box = HBoxContainer.new()
	mode_box.visible = false
	bb.add_child(mode_box)
	layers_btn = MenuButton.new()
	layers_btn.text = "Карта"
	layers_btn.icon = PixelIcons.tex("region")
	layers_btn.expand_icon = false
	layers_btn.add_theme_constant_override("icon_max_width", 18)
	layers_btn.flat = false
	layers_btn.tooltip_text = "Вид карты и что на ней показывать"
	var lp := layers_btn.get_popup()
	lp.hide_on_checkable_item_selection = false
	lp.add_radio_check_item("Обычная карта", 1000)
	var mi := 0
	for md in MapView.MODES:
		lp.add_radio_check_item("Карта: " + String(md[1]).to_lower(), 2000 + mi)
		mi += 1
	lp.add_separator("Показывать на карте")
	var li := 0
	for k in MapView.LAYERS:
		lp.add_check_item(MapView.LAYERS[k], li)
		li += 1
	lp.id_pressed.connect(func(id):
		if id == 1000:
			_set_map_mode("")
			_settings_save()
			_sync_map_menu()
			return
		if id >= 2000:
			_set_map_mode(String(MapView.MODES[id - 2000][0]))
			_settings_save()
			_sync_map_menu()
			return
		var lk: String = MapView.LAYERS.keys()[id]
		map.set_layer(lk, not bool(map.layers.get(lk, true)))
		_sync_map_menu()
		_settings_save())
	layers_btn.about_to_popup.connect(_sync_map_menu)
	bb.add_child(layers_btn)
	_layout_nav()


var top_pause: Button
var _side_by_dialog := false
var _tut_by_dialog := false


## Отметки в меню «Карта»: какой вид выбран и какие слои включены
func _sync_map_menu() -> void:
	if not layers_btn or not map:
		return
	var lp := layers_btn.get_popup()
	lp.set_item_checked(lp.get_item_index(1000), map.map_mode == "")
	var nm := "Карта"
	for i in MapView.MODES.size():
		var on: bool = map.map_mode == String(MapView.MODES[i][0])
		lp.set_item_checked(lp.get_item_index(2000 + i), on)
		if on:
			nm = "Карта: " + String(MapView.MODES[i][1]).to_lower()
	layers_btn.text = nm
	var j := 0
	for k2 in MapView.LAYERS:
		lp.set_item_checked(lp.get_item_index(j), bool(map.layers.get(k2, true)))
		j += 1


## Одно окно за раз: пока открыт диалог, боковая панель и подсказка обучения прячутся
func _on_dialog_vis() -> void:
	if dialog.visible:
		if side.visible:
			side.visible = false
			_side_by_dialog = true
		if tut and tut.visible:
			tut.visible = false
			_tut_by_dialog = true
		if search_pop:
			search_pop.visible = false
	else:
		if _side_by_dialog and mode == "play" and panel != "":
			_render_panel(true)
		_side_by_dialog = false
		if _tut_by_dialog and tut and mode == "play":
			tut.visible = true
		_tut_by_dialog = false
var top_banner: TextureRect
var top_shield: TextureRect
var nav_title: Label


## Круглая золотая кнопка-медальон со значком (ui/v2_ic_*.png)
func _round_btn(icon: String, tip: String, cb: Callable, red := false, size := 38) -> Button:
	var b := Button.new()
	if icon != "":
		b.icon = UiTheme.tex("v2_ic_" + icon)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", int(size * 0.45))
	b.add_theme_color_override("icon_normal_color", Color("#f2c968"))
	b.add_theme_color_override("icon_hover_color", Color("#fff0b8"))
	b.add_theme_color_override("icon_pressed_color", Color("#ffe08a"))
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(size, size)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st := StyleBoxTexture.new()
	st.texture = UiTheme.tex("v2_round_red" if red else "v2_round")
	st.content_margin_left = size * 0.22
	st.content_margin_right = size * 0.22
	st.content_margin_top = size * 0.22
	st.content_margin_bottom = size * 0.22
	var sth := st.duplicate()
	sth.modulate_color = Color(1.25, 1.2, 1.1)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", sth)
	b.add_theme_stylebox_override("pressed", st)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


## Кнопка-«таблетка» скорости: золотая, если выбрана
func _pill(b: Button, on: bool) -> void:
	var st := UiTheme.skin("v2_pill_on" if on else "v2_pill", [14, 14, 14, 14], [8, 4, 8, 4])
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, st)
	b.add_theme_color_override("font_color", Color("#2a1806") if on else Color("#f3e6c2"))
	b.add_theme_color_override("font_hover_color", Color("#1a0e02") if on else Color("#ffe27a"))


const SIDE_W := 430


func _layout_nav() -> void:
	var icons_only: bool = nav_collapsed or (side != null and side.visible)
	var wdt := 46 if icons_only else 178
	if side:
		side.offset_left = 4 + wdt + 6
		side.offset_right = side.offset_left + SIDE_W
	nav_panel.offset_right = 4 + wdt
	nav_collapse_btn.text = "»" if nav_collapsed else "«"
	if nav_title:
		nav_title.visible = not icons_only
	if nav_collapse_btn:
		nav_collapse_btn.visible = not (side != null and side.visible)
	for k in nav_btns:
		var b: Button = nav_btns[k]
		b.text = "" if icons_only else String(b.get_meta("label", ""))
		b.tooltip_text = String(b.get_meta("label", "")) if icons_only else ""
	if mode_legend:
		mode_legend.offset_left = 4 + wdt + 8 + (SIDE_W + 6 if side != null and side.visible else 0)


func _hud_visible(on: bool) -> void:
	top_bar.visible = on
	if nav_panel:
		nav_panel.visible = on
		bottom_bar.visible = on
	if not on and search_pop:
		search_pop.visible = false


## Перейти в раздел меню
func _nav_go(key: String) -> void:
	if mode != "play":
		return
	match key:
		"menu":
			_show_game_menu()
			return
		"settings":
			_show_settings()
			return
		"overview", "provinces", "fleet", "population", "intel", "notifs", "mobil":
			_open_panel(key)
			return
	if NAV_PANEL.has(key):
		var pt: Array = NAV_PANEL[key]
		if pt[0] == "court":
			court_tab = pt[1]
		else:
			faith_tab = pt[1]
		_open_panel(pt[0])
		return
	_open_panel(key)


## Какой раздел меню подсветить для открытой панели
func _nav_key_for(p: String) -> String:
	if p == "court":
		return {"vass": "vassals", "dyn": "dynasty", "laws": "politics"}.get(court_tab, "politics")
	if p == "faith":
		return {"rel": "religion", "cul": "culture", "edu": "tech", "ev": "chronicle"}.get(faith_tab, "religion")
	return p


func _mark_nav() -> void:
	var cur := _nav_key_for(panel) if side.visible else ""
	for k in nav_btns:
		_nav_style(nav_btns[k], k == cur)


# ---------- Поиск ----------

func _on_search(t: String) -> void:
	_clear(search_box)
	t = t.strip_edges().to_lower()
	if t.length() < 2:
		search_pop.visible = false
		return
	var res: Array = []
	var me := game.player
	for n in world["nations"]:
		if n.alive and (String(n.name).to_lower().contains(t) or String(n.base).to_lower().contains(t)) and (n.id == me or game.sim.knows_nation(n.id) or game.sim.shown_owner(n.capital) == n.id):
			res.append(["Страна", n.name, "nation", n.id])
	for p in world["provinces"]:
		if String(p.name).to_lower().contains(t) and game.sim.region_explored(p.id):
			res.append(["Область", p.name, "region", p.id])
	for sb in world["subs"]:
		if String(sb.name).to_lower().contains(t) and game.sim.region_explored(sb.region):
			res.append(["Город" if sb.kind == "city" else ("Посёлок" if sb.kind == "town" else "Деревня"), sb.name, "sub", sb.id])
		if res.size() > 40:
			break
	var cr = game.sim.court
	for c in cr.C.chars.values():
		if c.alive and cr.full_name(c).to_lower().contains(t):
			var nid: int = int(c.nat)
			if nid == me or game.sim.knows_nation(nid):
				res.append(["Человек", "%s (%s)" % [cr.full_name(c), world["nations"][nid].base], "char", int(c.id)])
	for a in game.sim.armies_of(me):
		var an := "армия %d" % int(a.id)
		if an.contains(t) or "армия".contains(t) or world["subs"][a.at].name.to_lower().contains(t):
			res.append(["Армия", "Армия %d · %d тыс. · у %s" % [int(a.id), int(a.units), world["subs"][a.at].name], "army", int(a.id)])
	for r in Sim.RESOURCES:
		if String(Sim.RESOURCES[r].name).to_lower().contains(t):
			for p in world["provinces"]:
				if String(p.get("res", "")) == r and game.sim.region_explored(p.id):
					res.append(["Ресурс", "%s — %s" % [Sim.RESOURCES[r].name, p.name], "region", p.id])
	for k in game.sim.routes:
		var pr: PackedStringArray = String(k).split("|")
		if pr.size() == 2:
			var a0 := int(pr[0])
			var b0 := int(pr[1])
			if (a0 == me or b0 == me) and (String(world["nations"][a0].base).to_lower().contains(t) or String(world["nations"][b0].base).to_lower().contains(t) or "путь".contains(t)):
				res.append(["Торговый путь", "%s — %s" % [world["nations"][a0].base, world["nations"][b0].base], "route", b0 if a0 == me else a0])
	for r in res.slice(0, 24):
		var b := _flat(Button.new())
		b.text = "%s: %s" % [r[0], r[1]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		var rr: Array = r
		b.pressed.connect(func():
			search_pop.visible = false
			search_edit.release_focus()
			_search_go(rr))
		search_box.add_child(b)
	if res.is_empty():
		search_box.add_child(_note("Ничего не найдено."))
	var gp := search_edit.get_global_rect()
	search_pop.position = Vector2(gp.position.x - 140, gp.end.y + 4) / ui_scale
	search_pop.visible = true


func _search_go(r: Array) -> void:
	match String(r[2]):
		"nation":
			var n: Dictionary = world["nations"][int(r[3])]
			_cam_to_region(n.capital)
			_open_panel("nation", int(r[3]))
		"region":
			_goto_province(int(r[3]))
		"sub":
			var sb: Dictionary = world["subs"][int(r[3])]
			_cam_to(Vector2(sb.x, sb.y) * WorldGen.CELL)
			_on_province_clicked(sb.region, sb.id, false)
		"char":
			var c: Dictionary = game.sim.court.ch(int(r[3]))
			var nid: int = int(c.nat)
			_cam_to_region(world["nations"][nid].capital)
			_open_panel("char", int(r[3]))
		"army":
			var a: Dictionary = game.sim.army_by_id(int(r[3]))
			if not a.is_empty():
				_cam_to(map.army_pos(a))
				_select_armies([a.id])
		"route":
			map.show_routes = true
			map.set_layer("routes", true)
			_open_panel("market")


func _cam_to_region(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	_cam_to(Vector2(p.x, p.y) * WorldGen.CELL)
	map._redraw()


func _quick_action(id: int) -> void:
	var me := game.player
	match id:
		0:
			_nav_go("finance")
		1:
			var arm: Array = game.sim.armies_of(me)
			if arm.is_empty():
				toast("Войск в поле нет.")
				_nav_go("army")
			else:
				cap_army_i = (cap_army_i + 1) % arm.size()
				var a: Dictionary = arm[cap_army_i]
				_cam_to(map.army_pos(a))
				_select_armies([a.id])
		2:
			_goto_province(world["nations"][me].capital)
		3:
			_nav_go("provinces")
		4:
			_nav_go("diplomacy")
		5:
			_nav_go("market")
		6:
			_nav_go("notifs")


# ---------- Уведомления ----------

func _notif_cat(kind: String, text: String) -> String:
	var t := text.to_lower()
	if kind == "war" or t.contains("войн") or t.contains("штурм") or t.contains("битв"):
		return "war"
	if t.contains("поссорил") or t.contains("просит о милости") or t.contains("клика") or t.contains("смута"):
		return "politics"
	if kind == "ruler" or t.contains("наследник") or t.contains("свадьб") or t.contains("престол") or t.contains("регент") or t.contains("родил") or t.contains("умер"):
		return "dynasty"
	if kind == "dip" or t.contains("союз") or t.contains("договор") or t.contains("пакт"):
		return "dip"
	if t.contains("церк") or t.contains("вер") and (t.contains("иновер") or t.contains("веру")) or t.contains("храм") or t.contains("поход") or t.contains("проповед"):
		return "religion"
	if t.contains("голод") or t.contains("мор") or t.contains("беженц") or t.contains("переселен") or t.contains("грамот"):
		return "people"
	if t.contains("торгов") or t.contains("рынок") or t.contains("пошлин") or t.contains("эмбарго") or t.contains("блокад") or t.contains("купц"):
		return "trade"
	if kind == "economy" or t.contains("казн") or t.contains("монет") or t.contains("займ") or t.contains("долг"):
		return "econ"
	if t.contains("област") or t.contains("стройк") or t.contains("построил"):
		return "region"
	return "politics"


func _notif_important(kind: String, text: String) -> bool:
	var t := text.to_lower()
	if kind in ["war", "bad"]:
		return true
	for w0 in ["восст", "мятеж", "смерт", "умер", "скончал", "погиб", "наследник", "отлуч", "голод", "мор!", "независим", "гражданская", "дефицит", "кризис", "блокад", "объявляет", "раскол", "переворот"]:
		if t.contains(w0):
			return true
	return false


## Где показать событие: первая область, названная в тексте, иначе столица страны
func _notif_loc(text: String, about: Array) -> int:
	if _region_names.is_empty():
		for p in world["provinces"]:
			_region_names.append([String(p.name), p.id])
		_region_names.sort_custom(func(a, b): return String(a[0]).length() > String(b[0]).length())
	for e in _region_names:
		if text.contains(String(e[0])):
			return int(e[1])
	for a in about:
		var nid := int(a)
		if nid >= 0 and nid < world["nations"].size() and world["nations"][nid].alive:
			return int(world["nations"][nid].capital)
	return -1


func _add_notif(text: String, kind: String, about: Array, force_imp := false) -> void:
	if notifs.size() > 0 and String(notifs[0].text) == text:
		return
	var cat := _notif_cat(kind, text)
	var imp := force_imp or _notif_important(kind, text)
	var nf := {"text": text, "cat": cat, "imp": imp, "loc": _notif_loc(text, about), "date": game.date_text().split(",")[0]}
	notifs.push_front(nf)
	if notifs.size() > 120:
		notifs.resize(120)
	notif_unread += 1
	if imp:
		ticker_btn.text = "● " + text
		ticker_btn.add_theme_color_override("font_color", Color("#ff9a7a") if cat == "war" else Color("#ffd84a"))
		if bool(autopause.get(cat, false)) and not game.paused:
			game.paused = true
			toast("Пауза: " + text)
	_update_notif_btn()


func _update_notif_btn() -> void:
	if notif_btn:
		notif_btn.text = "Уведомления" + (" (%d)" % notif_unread if notif_unread > 0 else "")
		# непрочитанное — колокольчик мерцает
		if notif_unread > 0:
			UiAnim.pulse(notif_btn)
		else:
			UiAnim.stop_pulse(notif_btn)


## Новые записи летописи, которые касаются игрока, становятся уведомлениями
func _poll_log() -> void:
	var tot := int(world.get("log_total", 0))
	if _log_seen < 0:
		_log_seen = tot
		return
	var diff := tot - _log_seen
	_log_seen = tot
	if diff <= 0:
		return
	var L: Array = world["log"]
	var me := game.player
	for i in range(maxi(0, L.size() - diff), L.size()):
		var l: Dictionary = L[i]
		var ab: Array = l.get("about", [])
		if ab.has(me) or ab.has(float(me)):
			_add_notif(String(l.text), String(l.get("kind", "info")), ab)


## Проверки положения страны раз в месяц: дефицит, снабжение, голод
func _monitors() -> void:
	var me := game.player
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	if float(eco.net) < 0 and float(n.gold) < -float(eco.net) * 0.5:
		_add_notif("Казна уходит в дефицит: расходы больше доходов на %s в год." % _fmt(-float(eco.net)), "economy", [me], true)
	if game.sim.enemies_of(me).size() > 0 and game.sim.war_supply_months(me) < 2.0:
		_add_notif("Войску не хватает припасов: хлеба и оружия на %.1f мес." % game.sim.war_supply_months(me), "war", [me], true)
	var fc := float(n.get("eco_m", {}).get("cover", {}).get("food", 1.0))
	if fc < 0.8:
		_add_notif("Народу не хватает хлеба: накормлено %d%%. Возможен голод." % int(fc * 100), "people", [me], true)
	if game.sim.blockaded(me):
		_add_notif("Ваши порты в блокаде: морская торговля заблокирована.", "trade", [me], true)


func _notif_go(nf: Dictionary) -> void:
	var pid := int(nf.get("loc", -1))
	if pid >= 0:
		_goto_province(pid)
	else:
		_nav_go("notifs")


func _panel_notifs() -> void:
	side_title.text = "Уведомления"
	notif_unread = 0
	_update_notif_btn()
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 3)
	fl.add_theme_constant_override("v_separation", 3)
	side_body.add_child(fl)
	for k in NOTIF_CATS:
		var b := Button.new()
		b.text = NOTIF_CATS[k]
		b.toggle_mode = true
		b.button_pressed = bool(notif_filter.get(k, true))
		var kk: String = k
		b.toggled.connect(func(on):
			notif_filter[kk] = on
			_settings_save()
			_refresh_panel())
		fl.add_child(b)
	var only_imp := CheckButton.new()
	only_imp.text = "Только важные"
	only_imp.button_pressed = bool(notif_filter.get("_imp", false))
	only_imp.toggled.connect(func(on):
		notif_filter["_imp"] = on
		_settings_save()
		_refresh_panel())
	side_body.add_child(only_imp)
	var shown := 0
	for nf in notifs:
		if not bool(notif_filter.get(nf.cat, true)):
			continue
		if bool(notif_filter.get("_imp", false)) and not nf.imp:
			continue
		var c := _card("")
		c.add_child(UiTheme.label("%s · %s%s" % [nf.date, NOTIF_CATS[nf.cat], " · важно" if nf.imp else ""], 11, Color("#ffb070") if nf.imp else UiTheme.MUTED))
		var l := _note(String(nf.text), Color("#ffe2c0") if nf.imp else UiTheme.TEXT)
		c.add_child(l)
		if int(nf.loc) >= 0:
			var nn: Dictionary = nf
			c.add_child(_btn("Показать на карте: " + world["provinces"][int(nf.loc)].name, func(): _notif_go(nn)))
		shown += 1
		if shown >= 60:
			break
	if shown == 0:
		side_body.add_child(_note("Уведомлений нет. Здесь появятся войны, восстания, смерти, голод, кризисы и другие события вашей страны."))
	var ac := _card("Автопауза")
	ac.add_child(_note("Время встанет само, когда придёт важное уведомление этих видов."))
	for k in NOTIF_CATS:
		var cb := CheckButton.new()
		cb.text = NOTIF_CATS[k]
		cb.button_pressed = bool(autopause.get(k, false))
		var kk2: String = k
		cb.toggled.connect(func(on):
			autopause[kk2] = on
			_settings_save())
		ac.add_child(cb)


# ---------- Настройки ----------

func _show_settings() -> void:
	if game and mode == "play":
		game.paused = true
		_update_hud()
	settings_ui.show_settings()


func _hotkey(event: InputEventKey) -> bool:
	if _key_wait != "":
		keys[_key_wait] = event.keycode
		_key_wait = ""
		_settings_save()
		_show_settings()
		return true
	if mode != "play" or menu.visible:
		return false
	if settings_ui and settings_ui.visible:
		return false
	if search_edit and search_edit.has_focus():
		return false
	var kc := event.keycode
	# Войска с клавиатуры: Tab — следующая армия, Ctrl+A — все армии, G — собрать выбранные, H — разделить
	if kc == KEY_TAB:
		_cycle_army(-1 if event.shift_pressed else 1)
		return true
	if kc == KEY_A and (event.ctrl_pressed or event.meta_pressed):
		var all: Array = []
		for a in game.sim.armies_of(game.player):
			all.append(a.id)
		if not all.is_empty():
			_select_armies(all)
		return true
	if kc == KEY_G and map.sel_armies.size() >= 2:
		var r := game.sim.gather(map.sel_armies)
		if r.ok:
			toast("Армии собираются в одну." if r.moving > 0 else "Армии объединены: %s." % _men(r.leader.units))
			_select_armies([r.leader.id])
		return true
	if kc == KEY_X and map.sel_armies.size() > 0:
		_halt(map.sel_armies)
		return true
	if kc == KEY_H and map.sel_armies.size() == 1:
		var a0 := game.sim.army_by_id(map.sel_armies[0])
		if not a0.is_empty() and int(a0.units) >= 2 and int(a0.get("battle", -1)) < 0:
			var b := game.sim.split(a0)
			if not b.is_empty():
				toast("Армия разделена: %s и %s." % [_men(a0.units), _men(b.units)])
				_select_armies([a0.id, b.id])
		return true
	var act := ""
	for k in keys:
		if int(keys[k]) == kc:
			act = k
			break
	match act:
		"pause":
			_toggle_pause()
		"speed1":
			_set_speed(1)
		"speed2":
			_set_speed(3)
		"speed3":
			_set_speed(5)
		"map":
			_close_side()
			_select_armies([])
		"economy":
			_nav_go("economy")
		"army":
			if map.wasd:
				return false
			_nav_go("army")
		"diplomacy":
			if map.wasd:
				return false
			_nav_go("diplomacy")
		"provinces":
			_nav_go("provinces")
		"notifs":
			_nav_go("notifs")
		_:
			return false
	return true


# ---------- Новые разделы ----------

func _sec(title: String) -> VBoxContainer:
	return _card(title)


## «Почему так»: откуда деньги, куда уходят, что радует и сердит народ — простыми словами
func _why_card(me: int, eco: Dictionary) -> void:
	var n: Dictionary = world["nations"][me]
	var c := _card("Почему так")
	var net := float(eco.net)
	c.add_child(UiTheme.label(("Казна растёт: +%s монет в год." if net >= 0 else "Казна тает: %s монет в год.") % _fmt(net), 15, Color("#7fd38a") if net >= 0 else Color("#ff8a7a")))
	var inc := [["подати с народа", float(eco.taxes)], ["торговля и продажи товаров", float(eco.goods)], ["паломники", float(eco.get("pilgrims", 0.0))]]
	var out := [["войско", float(eco.army_upk)], ["двор и чиновники", float(eco.court)],
		["постройки и мастера", float(eco.b_upk_pl) + float(eco.wages) * float(eco.price_lvl)],
		["школы, храмы и учреждения", float(eco.get("inst_upk", 0.0))], ["выплаты по долгам", float(eco.debt_pay)]]
	inc.sort_custom(func(a, b): return a[1] > b[1])
	out.sort_custom(func(a, b): return a[1] > b[1])
	var il: Array = []
	for it in inc.slice(0, 2):
		if it[1] > 0.5:
			il.append("%s (%s)" % [it[0], _fmt(it[1])])
	var ol: Array = []
	for it in out.slice(0, 2):
		if it[1] > 0.5:
			ol.append("%s (%s)" % [it[0], _fmt(it[1])])
	if il.size() > 0:
		c.add_child(_note("Больше всего денег дают " + ", ".join(il) + ".", UiTheme.TEXT))
	if ol.size() > 0:
		c.add_child(_note("Больше всего уходит на " + ", ".join(ol) + ".", UiTheme.TEXT))
	if net < 0:
		var tip := {"войско": "Распустите часть войска в мирное время или поставьте его в города.",
			"двор и чиновники": "Двор дорожает вместе с ростом страны: стройте рынки и мастерские, чтобы доход рос быстрее.",
			"постройки и мастера": "Мастерские без сырья работают в убыток: проверьте их в Экономике.",
			"школы, храмы и учреждения": "Не стройте новых учреждений, пока доход не вырастет.",
			"выплаты по долгам": "Долги съедают доход: не берите новых займов, пока не расплатитесь."}
		c.add_child(_note("Совет: " + String(tip.get(out[0][0], "Стройте рынки, фермы и мастерские, заключайте торговые договоры.")), Color("#ffd84a")))
	# Настроение народа
	var mt: Dictionary = game.sim.mood_target(me)
	var parts: Array = mt.get("parts", [])
	var good: Array = parts.filter(func(x): return float(x[1]) > 0 and String(x[0]) != "Обычная жизнь")
	var bad: Array = parts.filter(func(x): return float(x[1]) < 0)
	good.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	bad.sort_custom(func(a, b): return float(a[1]) < float(b[1]))
	var mood := int(n.get("mood", 0))
	c.add_child(UiTheme.label("Настроение народа: %+d %s." % [mood, "(довольны)" if mood >= 20 else ("(терпят)" if mood >= -20 else "(злы)")], 15, UiTheme.TEXT))
	if good.size() > 0:
		c.add_child(_note("Радует: " + ", ".join(good.slice(0, 3).map(func(x): return String(x[0]).to_lower())) + ".", Color("#7fd38a")))
	if bad.size() > 0:
		c.add_child(_note("Сердит: " + ", ".join(bad.slice(0, 3).map(func(x): return String(x[0]).to_lower())) + ".", Color("#ff8a7a")))


func _panel_overview() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	side_title.text = "Обзор государства"
	_why_card(me, eco)
	_ruler_block(me)
	# Финансы
	var f := _sec("Финансы")
	f.add_child(UiTheme.row("Подати", _fmt(float(eco.taxes))))
	f.add_child(UiTheme.row("Торговля и продажи", _fmt(float(eco.goods))))
	f.add_child(UiTheme.row("Паломники", _fmt(float(eco.get("pilgrims", 0.0)))))
	f.add_child(UiTheme.row("Доходы всего", _fmt(float(eco.income))))
	f.add_child(UiTheme.row("Войско", "−" + _fmt(float(eco.army_upk))))
	f.add_child(UiTheme.row("Двор и чиновники", "−" + _fmt(float(eco.court))))
	f.add_child(UiTheme.row("Постройки и мастера", "−" + _fmt(float(eco.b_upk_pl) + float(eco.wages) * float(eco.price_lvl))))
	f.add_child(UiTheme.row("Учреждения, школы, храмы", "−" + _fmt(float(eco.get("inst_upk", 0.0)))))
	f.add_child(UiTheme.row("Выплаты по долгам", "−" + _fmt(float(eco.debt_pay))))
	f.add_child(UiTheme.row("Долг", _fmt(float(eco.debt))))
	f.add_child(UiTheme.label("Баланс за год: %s%s" % ["+" if eco.net >= 0 else "", _fmt(float(eco.net))], 15, Color("#7fd38a") if eco.net >= 0 else Color("#ff8a7a")))
	f.add_child(_btn("Казна и бюджет", func(): _nav_go("finance")))
	# Экономика
	var e := _sec("Экономика")
	var em: Dictionary = n.get("eco_m", {})
	var made := 0.0
	for g in em.get("made", {}):
		made += float(em.made[g]) * game.sim.price(g)
	var used := 0.0
	for g in em.get("used", {}):
		used += float(em.used[g]) * game.sim.price(g)
	e.add_child(UiTheme.row("Производство в месяц", _fmt(made)))
	e.add_child(UiTheme.row("Потребление в месяц", _fmt(used)))
	e.add_child(UiTheme.row("Вывоз за год", _fmt(float(eco.export))))
	e.add_child(UiTheme.row("Ввоз за год", _fmt(float(eco.import))))
	var res: Array = sim.mines_of(me).keys().map(func(r): return Sim.RESOURCES[r].name)
	e.add_child(UiTheme.row("Свои ресурсы", ", ".join(res) if res.size() > 0 else "нет"))
	var short: Array = []
	for g in em.get("short", {}):
		if float(em.short[g]) > 0.5 and Buildings.GOODS.has(g):
			short.append(Buildings.GOODS[g].name)
	e.add_child(UiTheme.row("Не хватает", ", ".join(short.slice(0, 5)) if short.size() > 0 else "всего хватает"))
	var big: Array = sim.provinces_of(me)
	big.sort_custom(func(a, b): return a.dev > b.dev)
	e.add_child(UiTheme.row("Крупнейшие города", ", ".join(big.slice(0, 3).map(func(p): return "%s (%d)" % [p.name, p.dev]))))
	e.add_child(_btn("Экономика подробно", func(): _nav_go("economy")))
	# Население
	var pp := _sec("Население")
	var ph: Array = sim.stat(me, "pop")
	pp.add_child(UiTheme.row("Всего", "%.2f млн" % (float(eco.pop) * 100 / 1000000.0)))
	if ph.size() >= 13:
		var gr: float = (float(ph[ph.size() - 1]) - float(ph[ph.size() - 13])) / maxf(0.001, float(ph[ph.size() - 13]))
		pp.add_child(UiTheme.row("Прирост за год", "%+.1f%%" % (gr * 100.0)))
	pp.add_child(UiTheme.row("Настроение народа", "%+d" % int(n.mood)))
	var ev_people: Array = sim.faith.F.events.filter(func(x): return int(x.nat) == me and String(x.kind) in ["famine", "plague", "migration"])
	pp.add_child(UiTheme.row("Беды", ", ".join(ev_people.map(func(x): return Faith.EV_NAMES[x.kind].to_lower())) if ev_people.size() > 0 else "нет"))
	pp.add_child(_btn("Население подробно", func(): _nav_go("population")))
	# Политика
	var po := _sec("Политика")
	var cr = sim.court
	po.add_child(UiTheme.row("Порядок", str(int(n.stability))))
	var vl := 0.0
	var vs: Array = cr.vassals_of(me)
	for v in vs:
		vl += float(v.loy)
	po.add_child(UiTheme.row("Верность вассалов", ("%+d в среднем" % int(vl / vs.size())) if vs.size() > 0 else "вассалов нет"))
	var angry: Array = []
	for k in Sim.EST_ORDER:
		if float(n.estates[k].loy) < -15:
			angry.append(Sim.ESTATES[k].name.to_lower())
	po.add_child(UiTheme.row("Недовольны", ", ".join(angry) if angry.size() > 0 else "никто"))
	var conf: Array = []
	var rv: int = sim.provinces_of(me).filter(func(p): return p.get("revolt")).size()
	if rv > 0:
		conf.append("мятежей %d" % rv)
	if cr.civil_war_of(me) >= 0:
		conf.append("гражданская война")
	if cr.C.factions.any(func(x): return int(x.nat) == me):
		conf.append("клика знати")
	if sim.enemies_of(me).size() > 0:
		conf.append("войн %d" % sim.enemies_of(me).size())
	po.add_child(UiTheme.row("Конфликты", ", ".join(conf) if conf.size() > 0 else "нет"))
	var t: Dictionary = cr.ct(n)
	var laws: Array = []
	for k in Court.LAWS:
		if t.laws.get(k, false):
			laws.append(Court.LAWS[k].name.to_lower())
	po.add_child(UiTheme.row("Власть короны", Court.AUTH_NAMES[int(t.auth)]))
	po.add_child(UiTheme.row("Законы", ", ".join(laws) if laws.size() > 0 else "нет особых"))
	var g2 := _grid2()
	po.add_child(g2)
	g2.add_child(_fit(_btn("Двор и законы", func(): _nav_go("politics"))))
	g2.add_child(_fit(_btn("Сословия", func(): _nav_go("estates"))))


func _panel_provinces() -> void:
	var me := game.player
	var sim := game.sim
	var fs = sim.faith
	side_title.text = "Провинции"
	var own: Array = sim.provinces_of(me)
	side_body.add_child(_note("%d областей. Нажмите на карточку — карта покажет область." % own.size()))
	# разрушенные войной области — сразу с кнопкой восстановления
	var ruins: Array = own.filter(func(q): return float(sim.occup.damage(q)) > 0.02 or sim.region_ruin(q) > 0.02)
	if not ruins.is_empty():
		var rc0 := _card("Разрушенные области")
		var gold_now := float(world["nations"][me].gold)
		for q in ruins:
			var qq: Dictionary = q
			var dm := maxf(float(sim.occup.damage(qq)), sim.region_ruin(qq))
			if int(qq.get("rebuild", 0)) > 0:
				rc0.add_child(UiTheme.row(qq.name, "разрушено %d%% · отстраивают, ещё %d мес." % [int(dm * 100), int(qq.rebuild)]))
				continue
			var cost0: float = sim.occup.rebuild_cost(qq)
			var occ0: bool = sim.occup.occupied_by(qq) >= 0 or qq.get("revolt", false)
			var bt0 := _btn("%s · разрушено %d%% · восстановить за %d мон." % [qq.name, int(dm * 100), int(cost0)], func():
				var r0: Dictionary = sim.occup.start_rebuild(qq)
				toast("Начали отстраивать %s: полгода работ." % qq.name if r0.ok else String(r0.why))
				_refresh_panel(), true, occ0 or gold_now < cost0)
			rc0.add_child(_fit(bt0))
		rc0.add_child(_note("Без денег отстраивается само, но втрое медленнее. Под врагом и в мятеже не строят."))
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 2)
	side_body.add_child(fl)
	for s in [["dev", "Развитие"], ["pop", "Люди"], ["income", "Доход"], ["army", "Гарнизон"], ["alien", "Чужие"], ["name", "Имя"]]:
		var b := Button.new()
		b.text = s[1]
		if s[0] == prov_sort:
			UiTheme.primary(b)
		var key: String = s[0]
		b.pressed.connect(func():
			prov_sort = key
			_settings_save()
			_refresh_panel())
		fl.add_child(b)
	var inc_of := func(p): return float(p.dev) * 14.0 * (1.0 - 0.4 * sim.region_ruin(p))
	match prov_sort:
		"pop":
			own.sort_custom(func(a, b): return a.pop > b.pop)
		"income":
			own.sort_custom(func(a, b): return inc_of.call(a) > inc_of.call(b))
		"army":
			own.sort_custom(func(a, b): return a.army > b.army)
		"alien":
			own.sort_custom(func(a, b): return fs.alien_share(a.id) + fs.infidel_share(a.id) > fs.alien_share(b.id) + fs.infidel_share(b.id))
		"name":
			own.sort_custom(func(a, b): return String(a.name) < String(b.name))
		_:
			own.sort_custom(func(a, b): return a.dev > b.dev)
	# Области карточками: имя и главное крупно, остальное строкой ниже; нажатие показывает область
	for p in own:
		var pid: int = p.id
		var bits: Array = ["%d тыс. людей" % int(p.pop * 100 / 1000.0), "доход %s" % _fmt(inc_of.call(p))]
		if int(p.army) > 0:
			bits.append("гарнизон %dк" % int(p.army))
		var al: float = fs.alien_share(p.id) + fs.infidel_share(p.id)
		if al >= 0.2:
			bits.append("чужих %d%%" % int(al * 100))
		if sim.region_ruin(p) > 0.15:
			bits.append("разорена %d%%" % int(sim.region_ruin(p) * 100))
		var icon := "revolt" if p.get("revolt") else ("region" if int(nation_cap_of(me)) != pid else "realm")
		var title := "%s%s · развитие %d" % ["Мятеж! " if p.get("revolt") else "", String(p.name), int(p.dev)]
		var b := _card_btn(title, " · ".join(bits), icon, func(): _goto_province(pid))
		if p.get("revolt"):
			_card_mark(b, false, Color("#ff8a7a"))
		side_body.add_child(b)


func nation_cap_of(id: int) -> int:
	return int(world["nations"][id].capital)


## Пираты на ваших путях: послать флот, откупиться; логово — разгромить
func _pirates_card(me: int) -> void:
	var pr = game.sim.pirates
	if pr == null or not pr.alive():
		return
	var raids: Array = pr.raids_on(me)
	var c := _card("Пираты")
	if raids.is_empty():
		c.add_child(_note("Ваши морские пути сейчас свободны."))
	for f in raids:
		var r: Dictionary = game.sim.routes.get(String(f.rk), {})
		var other: int = int(r.b) if int(r.a) == me else int(r.a)
		var fid: int = int(f.id)
		var hunting: bool = pr.hunting(me, fid)
		var b := _card_btn("Путь со страной %s · %d кор." % [world["nations"][other].base, int(f.ships)],
			("Флот уже идёт на них." if hunting else "Послать флот: шанс %d%%" % int(100.0 * game.sim.navy(me) / maxf(1.0, game.sim.navy(me) + float(f.ships) * 1.5))), "ships", func():
			var res: Dictionary = pr.send_navy(me, fid)
			toast(("Флот вышел, будет на месте через %d дн." % int(res.days)) if res.ok else res.why)
			_refresh_panel(), hunting or game.sim.navy(me) < 2.0)
		if game.sim.navy(me) < 2.0:
			b.tooltip_text = "Нет флота: постройте верфь или военный порт."
		c.add_child(b)
	if not raids.is_empty():
		var cost: int = pr.payoff_cost(me)
		var pb := _card_btn("Откупиться · %d монет" % cost, "Пираты год не тронут ваших купцов.", "coins", func():
			var res: Dictionary = pr.pay_off(me)
			toast("Пираты взяли выкуп и ушли." if res.ok else res.why)
			_refresh_panel(), float(world["nations"][me].gold) < cost)
		c.add_child(pb)
	var sb := _card_btn("Разгромить логово · 120 монет", "Нужен флот от 8. Шанс %d%%. Через 5 лет пираты заведутся снова." % int(pr.storm_chance(me) * 100), "war", func():
		var res: Dictionary = pr.storm_base(me)
		if not res.ok:
			toast(res.why)
		elif res.won:
			toast("Логово сожжено! Добыча: %d монет." % int(res.loot))
		else:
			toast("Штурм не удался: потеряно 3 корабля.")
		_refresh_panel(), game.sim.navy(me) < 8.0 or float(world["nations"][me].gold) < 120)
	if game.sim.navy(me) < 8.0:
		sb.tooltip_text = "Нужен флот хотя бы 8 кораблей."
	c.add_child(sb)
	var go := _btn("Показать логово на карте", func():
		_cam_to((pr.base_pos() + Vector2(0.5, 0.5)) * WorldGen.CELL))
	c.add_child(go)


func _panel_fleet() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	side_title.text = "Флот"
	var ships := float(n.get("stock", {}).get("ships", 0.0))
	side_body.add_child(UiTheme.tiles([["Корабли", str(int(ships)), UiTheme.TEXT, "ships"],
		["Сила флота", str(int(sim.navy(me))), UiTheme.TEXT, "ships"],
		["Блокада", "да" if sim.blockaded(me) else "нет", Color("#ff8a7a") if sim.blockaded(me) else UiTheme.TEXT, "war"]], 3))
	side_body.add_child(_note("Корабли строят верфи и порты. Сила флота решает морские бои, блокады и охоту на пиратов."))
	_pirates_card(me)
	var pc := _card("Порты")
	var any := false
	for p in sim.provinces_of(me):
		for sid in p.subs:
			var sb: Dictionary = world["subs"][sid]
			var b: Array = sb.get("bld", [])
			var hb: Array = b.filter(func(x): return x in Sim.HARBOR_BLD)
			if hb.size() > 0:
				any = true
				var pid: int = p.id
				pc.add_child(_btn("%s (%s): %s" % [sb.name, p.name, ", ".join(hb.map(func(x): return Buildings.DEFS[x].name.to_lower()))], func(): _goto_province(pid)))
	if not any:
		pc.add_child(_note("Портов нет. Пристань, верфь или торговый порт строятся в прибрежных поселениях («Строительство»)."))
	var en: Array = sim.enemies_of(me)
	if en.size() > 0:
		var wc := _card("Война на море")
		for e in en:
			wc.add_child(UiTheme.row(e.base, "их флот %d · %s" % [int(sim.navy(e.id)), "в блокаде" if sim.blockaded(e.id) else "моря открыты"]))
	_war_econ_card(me)


func _panel_population() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	var eco := game.economy(me)
	side_title.text = "Население"
	var ph: Array = sim.stat(me, "pop")
	var gr := 0.0
	if ph.size() >= 13:
		gr = (float(ph[ph.size() - 1]) - float(ph[ph.size() - 13])) / maxf(0.001, float(ph[ph.size() - 13]))
	side_body.add_child(UiTheme.tiles([["Народ", "%.2f млн" % (float(eco.pop) * 100 / 1000000.0), UiTheme.TEXT, "people"],
		["Прирост за год", "%+.1f%%" % (gr * 100.0), Color("#7fd38a") if gr >= 0 else Color("#ff8a7a"), "income"],
		["Настроение", "%+d" % int(n.mood), UiTheme.TEXT, "mood"]], 3))
	if ph.size() > 2:
		var c := _card("Численность за 10 лет")
		c.add_child(LineChart.new().setup([{"data": ph, "color": Color("#7fd38a"), "name": "народ"}], 110.0))
	var dc := _card("Смертность и переселения")
	var fs = sim.faith
	var evs: Array = fs.F.events.filter(func(x): return int(x.nat) == me and String(x.kind) in ["famine", "plague", "migration"])
	if evs.is_empty() and not fs.F.plague.keys().any(func(k): return int(world["provinces"][int(k)].owner) == me):
		dc.add_child(_note("Голода, мора и переселений сейчас нет."))
	for e in evs:
		dc.add_child(_note("%s: %s" % [Faith.EV_NAMES[e.kind], fs.event_text(e)], Color("#ffb070")))
	var pl: Array = fs.F.plague.keys().filter(func(k): return int(world["provinces"][int(k)].owner) == me)
	if pl.size() > 0:
		dc.add_child(_note("Мор в областях: " + ", ".join(pl.map(func(k): return world["provinces"][int(k)].name)), Color("#ff8a7a")))
	var fc := float(n.get("eco_m", {}).get("cover", {}).get("food", 1.0))
	dc.add_child(UiTheme.row("Хлеба хватает", "%d%%" % int(fc * 100)))
	var sc := _card("Социальные классы")
	sim._est_init(n)
	for k in Sim.EST_ORDER:
		var e2: Dictionary = n.estates[k]
		var loy := float(e2.loy)
		sc.add_child(UiTheme.row(Sim.ESTATES[k].name, "%.1f%% · верность %+d" % [float(e2.share) * 100.0, int(loy)]))
	sc.add_child(_btn("Сословия подробно", func(): _nav_go("estates")))
	var cc := _card("Народы и веры")
	_share_rows(cc, fs.composition(me, false), false, 4)
	_share_rows(cc, fs.composition(me, true), true, 4)


func _panel_intel() -> void:
	var me := game.player
	var sim := game.sim
	var n: Dictionary = world["nations"][me]
	side_title.text = "Разведка"
	var free := int(n.get("agents", 0))
	var busy: int = sim.agents_busy(me)
	side_body.add_child(UiTheme.tiles([["Шпионов", "%d / %d" % [free + busy, Sim.AGENT_MAX], UiTheme.TEXT, "spy"],
		["На заданиях", str(busy), UiTheme.TEXT, "spy"], ["Известно стран", str(world["nations"].filter(func(m): return m.alive and m.id != me and sim.knows_nation(m.id)).size()), UiTheme.TEXT, "world"]], 3))
	side_body.add_child(_btn("Нанять шпиона · %d мон." % int(Sim.AGENT_COST), func():
		var r := sim.hire_agent(me)
		toast("Шпион нанят." if r.ok else r.why)
		_after_action(), true, free + busy >= Sim.AGENT_MAX or float(n.gold) < Sim.AGENT_COST))
	var oc := _card("Шпионы в работе")
	var ops: Array = world.get("spy_ops", []).filter(func(o): return int(o.get("owner", -1)) == me)
	if ops.is_empty():
		oc.add_child(_note("Шпионы сидят дома. Отправьте их в страну из списка ниже: откроются её города, войско и казна."))
	for o in ops:
		var tgt: int = int(o.get("target", -1))
		if tgt >= 0:
			oc.add_child(UiTheme.row(world["nations"][tgt].base, "ещё %d мес." % (int(o.get("until", 0)) - int(world["turn"]))))
	var lc := _card("Страны в тумане")
	for m in world["nations"]:
		if not m.alive or m.id == me or sim.knows_nation(m.id):
			continue
		var mid: int = m.id
		lc.add_child(_btn("Послать шпиона: %s" % m.base, func():
			var r2 := sim.send_spy(me, mid)
			toast("Шпион отправлен." if r2.ok else r2.why)
			_after_action(), false, free <= 0))


## Экономика с вкладками: сводка, товары, графики и сравнение
func _panel_economy_tabs() -> void:
	side_title.text = "Экономика"
	_court_tabs([["sum", "Сводка", "economy"], ["goods", "Товары", "trade"], ["charts", "Графики", "stats"]], econ_tab, func(k):
		econ_tab = k
		_refresh_panel())
	match econ_tab:
		"goods":
			_econ_goods()
		"charts":
			_econ_charts()
		_:
			_panel_economy()
			side_title.text = "Экономика"


func _econ_goods() -> void:
	var me := game.player
	var n: Dictionary = world["nations"][me]
	var em: Dictionary = n.get("eco_m", {})
	var tm: Dictionary = n.get("trade_m", {})
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 2)
	side_body.add_child(fl)
	for c in [[-1, "Все"], [0, "Сырьё"], [1, "Обработка"], [2, "Изделия"]]:
		var b := Button.new()
		b.text = c[1]
		if int(c[0]) == goods_cat:
			UiTheme.primary(b)
		var ci: int = c[0]
		b.pressed.connect(func():
			goods_cat = ci
			_settings_save()
			_refresh_panel())
		fl.add_child(b)
	var fs2 := HFlowContainer.new()
	fs2.add_theme_constant_override("h_separation", 2)
	side_body.add_child(fs2)
	fs2.add_child(UiTheme.label("Сортировать:", 12, UiTheme.MUTED))
	for s in [["name", "имя"], ["price", "цена"], ["chg", "рост цены"], ["made", "делаем"], ["used", "тратим"], ["stock", "запас"]]:
		var b2 := Button.new()
		b2.text = s[1]
		if s[0] == goods_sort:
			UiTheme.primary(b2)
		var sk: String = s[0]
		b2.pressed.connect(func():
			goods_sort = sk
			_settings_save()
			_refresh_panel())
		fs2.add_child(b2)
	var rows: Array = []
	for g in Buildings.GOODS:
		var G: Dictionary = Buildings.GOODS[g]
		if goods_cat >= 0 and int(G.tier) != goods_cat:
			continue
		var h: Array = world["market"].get(g, {}).get("hist", [])
		var p := game.sim.price(g)
		var old: float = float(h[maxi(0, h.size() - 13)]) if h.size() > 0 else p
		rows.append({"g": g, "name": G.name, "price": p, "chg": (p - old) / maxf(0.01, old),
			"made": float(em.get("made", {}).get(g, 0.0)), "used": float(em.get("used", {}).get(g, 0.0)),
			"stock": float(n.get("stock", {}).get(g, 0.0)), "imp": float(tm.get("bought", {}).get(g, 0.0)), "exp": float(tm.get("sold", {}).get(g, 0.0))})
	match goods_sort:
		"name":
			rows.sort_custom(func(a, b): return String(a.name) < String(b.name))
		_:
			var key: String = goods_sort
			rows.sort_custom(func(a, b): return float(a[key]) > float(b[key]))
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	side_body.add_child(grid)
	for hn in ["Товар", "Цена", "Δ год", "Делаем", "Тратим", "Запас", "Ввоз/вывоз"]:
		grid.add_child(UiTheme.label(hn, 10, UiTheme.MUTED))
	for r in rows:
		var nm := UiTheme.label(String(r.name), 12)
		nm.custom_minimum_size = Vector2(70, 0)
		nm.tooltip_text = "%s. Больше всех делают: %s" % [Buildings.GOODS[r.g].note, _top_makers(String(r.g))]
		nm.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(nm)
		grid.add_child(UiTheme.label("%.2f" % float(r.price), 12))
		grid.add_child(UiTheme.label("%+d%%" % int(round(float(r.chg) * 100)), 12, Color("#ff8a7a") if float(r.chg) > 0.05 else (Color("#7fd38a") if float(r.chg) < -0.05 else UiTheme.TEXT)))
		grid.add_child(UiTheme.label("%.1f" % float(r.made), 12))
		grid.add_child(UiTheme.label("%.1f" % float(r.used), 12))
		grid.add_child(UiTheme.label("%d" % int(r.stock), 12))
		grid.add_child(UiTheme.label("%.1f/%.1f" % [float(r.imp), float(r.exp)], 12))
	side_body.add_child(_note("Объёмы — за месяц. Наведите на товар: где его больше всего делают."))


func _top_makers(g: String) -> String:
	var lst: Array = []
	for m in world["nations"]:
		if m.alive and (m.id == game.player or game.sim.knows_nation(m.id)):
			var v := float(m.get("eco_m", {}).get("made", {}).get(g, 0.0))
			if v > 0:
				lst.append([m.base, v])
	lst.sort_custom(func(a, b): return a[1] > b[1])
	return ", ".join(lst.slice(0, 3).map(func(x): return "%s (%.1f)" % [x[0], x[1]])) if lst.size() > 0 else "никто из известных"


func _econ_charts() -> void:
	var me := game.player
	var sim := game.sim
	var cc := _card("Сравнение периодов")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	cc.add_child(grid)
	for hn in ["", "Сейчас", "Год назад", "5 лет назад"]:
		grid.add_child(UiTheme.label(hn, 11, UiTheme.MUTED))
	for k in [["income", "Доход"], ["upkeep", "Расход"], ["gold", "Казна"], ["export", "Вывоз"], ["import", "Ввоз"], ["pop", "Народ"], ["army", "Войско"], ["power", "Сила хозяйства"]]:
		var h: Array = sim.stat(me, k[0])
		grid.add_child(UiTheme.label(k[1], 13))
		for back in [1, 13, 61]:
			grid.add_child(UiTheme.label(_fmt(float(h[h.size() - back])) if h.size() >= back else "—", 13))
	_panel_stats()
	side_title.text = "Экономика"


## Сводка по области: хозяин, люди, народ, вера, верность, подати, производство, гарнизон, развитие
func _province_summary(pid: int) -> void:
	var p: Dictionary = world["provinces"][pid]
	var o: int = p.owner
	var fs = game.sim.faith
	var c := _card("Сводка")
	c.add_child(UiTheme.row("Хозяин", world["nations"][o].name if o >= 0 else "вольные племена"))
	var ck: String = fs.top_of(fs.region_cul(pid))
	var fk: String = fs.top_of(fs.region_rel(pid))
	c.add_child(UiTheme.row("Народ", "%s (%d%%)" % [fs.cul(int(ck)).get("name", "?"), int(float(fs.region_cul(pid).get(ck, 0.0)) * 100)] if ck != "" else "?"))
	c.add_child(UiTheme.row("Вера", "%s (%d%%)" % [fk, int(float(fs.region_rel(pid).get(fk, 0.0)) * 100)] if fk != "" else "?"))
	if o >= 0:
		var al: float = fs.alien_share(pid)
		var inf: float = fs.infidel_share(pid)
		var loy := "мятеж!" if p.get("revolt") else ("неспокойно" if al + inf > 0.5 else ("терпимо" if al + inf > 0.2 else "верна"))
		c.add_child(UiTheme.row("Верность", loy))
		var v: Dictionary = game.sim.court.region_vassal(pid)
		var share: float = game.sim.court.region_share(v) if not v.is_empty() else 1.0
		var full := float(p.dev) * 14.0 * (1.0 - 0.4 * game.sim.region_ruin(p))
		c.add_child(UiTheme.row("Подати с области", "≈%s в год (короне %d%%)" % [_fmt(full), int(share * 100)]))
		if not v.is_empty():
			c.add_child(UiTheme.row("Держит", game.sim.court.vassal_name(v)))
		var prod: Array = []
		var nb := 0
		for sid in p.subs:
			for b in world["subs"][sid].get("bld", []):
				nb += 1
				if Buildings.DEFS[b].has("make") or Buildings.DEFS[b].has("out"):
					prod.append(Buildings.DEFS[b].name.to_lower())
		c.add_child(UiTheme.row("Производство", ", ".join(prod.slice(0, 4)) if prod.size() > 0 else "мастерских нет"))
		c.add_child(UiTheme.row("Построек", str(nb)))
		c.add_child(UiTheme.row("Состояние", "разорена на %d%%" % int(game.sim.region_ruin(p) * 100) if game.sim.region_ruin(p) > 0.02 else "цела"))
