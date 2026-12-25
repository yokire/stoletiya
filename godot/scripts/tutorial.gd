class_name Tutorial
extends PanelContainer
## Обучение на первые годы: карточка внизу экрана с подсказкой и кнопками.
## Шаг ждёт действия игрока (открыть окно, начать стройку, пустить время) или нажатия «Дальше».
## Состояние хранится в мире (w["tut"]) и сохраняется вместе с игрой.

## Шаги обучения. wait: "" — кнопка «Дальше»; "panel:x" — открыть окно x;
## "own_province" — открыть свою область; "build" — начать стройку; "unpause" — пустить время.
## nav — какой раздел левого меню подсветить
const STEPS := [
	{"title": "Добро пожаловать", "wait": "",
		"text": "Ваша страна: {nation}. Цель простая: чтобы страна пережила столетия, богатела и росла.\nВремя стоит на паузе, пока вы не пустите его сами. Обучение займёт пару минут, его можно пропустить."},
	{"title": "Главное наверху", "wait": "",
		"text": "Верхняя полоса показывает самое важное: казну, сколько она прибавляет за год, народ, войско и порядок.\nНаведите мышь на любую цифру: появится объяснение, из чего она сложилась. Красная цифра за год значит, что расход больше дохода."},
	{"title": "Ваша земля", "wait": "own_province",
		"text": "Нажмите на свою столицу на карте. Ваши области обведены вашим цветом.\nВ окне области видно, что в ней растёт и добывается, там же строят и нанимают войско."},
	{"title": "Первая стройка", "wait": "build",
		"text": "Постройте что-нибудь в своём городе: ферму, рынок или мастерскую. Каждая постройка показывает цену и что она даёт.\nПостройки — главный способ поднять доход. Если денег мало, начните с фермы или рынка."},
	{"title": "Откуда деньги", "wait": "panel:economy", "nav": "economy",
		"text": "Откройте «Экономику» в левом меню.\nТам видно, что производит страна, чего не хватает народу и что приносит прибыль."},
	{"title": "Почему так", "wait": "panel:overview", "nav": "overview",
		"text": "Откройте «Обзор государства». Сверху там карточка «Почему так»: откуда приходят деньги, на что уходят и что радует или сердит народ.\nЕсли что-то пошло не так, смотрите сначала туда."},
	{"title": "Войско", "wait": "panel:army", "nav": "army",
		"text": "Откройте «Армию». Войско нанимают в окне своей области, потом выводят в поле.\nЧтобы послать армию, нажмите на неё, а потом на место на карте. Войско стоит денег, поэтому в мирное время много не держите."},
	{"title": "Соседи", "wait": "panel:diplomacy", "nav": "diplomacy",
		"text": "Откройте «Дипломатию». Здесь союзы, торговые договоры, мир и война.\nТорговые договоры с соседями поднимают доход и настроение народа. Войну лучше начинать, когда казна полна."},
	{"title": "Пустите время", "wait": "unpause",
		"text": "Нажмите кнопку пуска внизу слева или пробел. Кнопки 1×, 2×, 3× рядом меняют скорость.\nПервые годы спокойно стройтесь и торгуйте: большие войны лучше начинать позже."},
	{"title": "Дальше сами", "wait": "",
		"text": "Сложные разделы откроются сами по ходу игры: через год — Торговля и Казна, через два — Сословия и Гильдии, через три — Религия и остальное. О каждом новом разделе будет короткая подсказка.\nВсе разделы сразу можно открыть в Настройках: кнопка с шестерёнкой справа вверху. Там же можно пройти обучение заново."},
]

## Отдельное обучение из главного меню: от первой стройки до захвата соседа.
## Новые ожидания: "mobilize" — начать сбор, "ready" — войско собралось, "target" — открыть страну-цель,
## "war" — объявить ей войну, "march" — послать армию, "fight" — первые очки войны, "occupy" — занять город,
## "peace_land" — получить землю по миру
const COURSE := [
	{"title": "Обучение: первая война", "wait": "",
		"text": "Вы правите страной {nation}. Цель обучения — взять землю у соседа: страны {target}.\nДелайте шаги по порядку. Время стоит, пока вы его не пустите."},
	{"title": "Главное наверху", "wait": "",
		"text": "Сверху казна, доход за год, народ, войско и порядок. Наведите мышь на цифру — появится объяснение.\nЗначок войска показывает, сколько в строю и сколько можно призвать."},
	{"title": "Ваша столица", "wait": "own_province",
		"text": "Нажмите на свою столицу на карте. В окне области видно, что она даёт и что в ней можно построить."},
	{"title": "Первая стройка", "wait": "build",
		"text": "Постройте ферму, рынок или мастерскую. Постройки — главный способ поднять доход."},
	{"title": "Армия", "wait": "panel:army", "nav": "army",
		"text": "Откройте «Армию» в левом меню. Сверху две цифры: сколько в строю и сколько можно призвать."},
	{"title": "Мобилизация", "wait": "panel:mobil",
		"text": "В окне армии нажмите карточку «Мобилизация». Призванные стоят дёшево, но пока служат — хозяйство слабеет."},
	{"title": "Призовите войско", "wait": "mobilize",
		"text": "Нажмите «10 тыс.» в карточке «Призвать». Люди пойдут из всех областей в столицу."},
	{"title": "Пустите время", "wait": "ready",
		"text": "Нажмите 1× внизу слева или пробел. Дождитесь, пока сбор закончится и войско встанет в столице."},
	{"title": "Цель", "wait": "target",
		"text": "Нажмите на землю страны {target} на карте или найдите её в «Дипломатии». Откроется окно страны."},
	{"title": "Объявите войну", "wait": "war",
		"text": "В окне страны {target} откройте вкладку «Война» и нажмите «Объявить войну». Сначала поставьте время на паузу пробелом."},
	{"title": "В поход", "wait": "march",
		"text": "Нажмите на свою армию, потом на город страны {target}. Армия пойдёт туда. Двойной щелчок выбирает все отряды в одном месте."},
	{"title": "Битва", "wait": "fight",
		"text": "Когда армии встретятся, начнётся битва. Полоса над ней показывает шансы. Проигрываете — нажмите «Отступить» в окне армии."},
	{"title": "Возьмите город", "wait": "occupy",
		"text": "Встаньте армией у вражеского города. Начнётся осада — полоса покажет, когда город падёт."},
	{"title": "Мир с землёй", "wait": "peace_land",
		"text": "В окне страны {target} нажмите «Переговоры: выбрать условия», отметьте занятую область и нажмите «Предложить мир». Занятые вами земли стоят дешевле."},
	{"title": "Готово", "wait": "",
		"text": "Вы взяли землю у соседа. Дальше играйте сами: стройтесь, торгуйте и не держите армию дольше нужного — хозяйство это помнит."},
]

## Разделы левого меню по ступеням: 0 — с начала, 1 — через год, 2 — через два, 3 — через три года
const TIER := {
	"overview": 0, "economy": 0, "provinces": 0, "build": 0, "army": 0, "diplomacy": 0, "news": 0, "notifs": 0,
	"settings": 0, "menu": 0,
	"market": 1, "finance": 1, "journal": 1, "mobil": 1, "fleet": 1,
	"estates": 2, "guilds": 2, "vassals": 2, "dynasty": 2, "politics": 2, "stats": 2,
	"religion": 3, "culture": 3, "population": 3, "tech": 3, "intel": 3, "chronicle": 3, "realm": 3,
}
## Что сказать, когда открывается ступень
const TIER_INFO := {
	1: ["Открыты Торговля, Казна и Журнал",
		"Торговля: цены на товары, пошлины и торговые пути. Продавайте то, чего у вас много.\nКазна: бюджет, займы и монета. Займ выручит в трудный год, но его надо отдавать.\nЖурнал: запасы товаров страны. Ещё открылись Мобилизация и Флот."],
	2: ["Открыты Сословия и Гильдии",
		"Сословия: крестьяне, ремесленники, купцы, духовенство, знать и учёные. Довольные сословия дают больше дохода и войска, недовольные бунтуют.\nГильдии ускоряют ремесло. Ещё открылись Вассалы, Династия, Внутренняя политика и Графики."],
	3: ["Открыты все разделы",
		"Религия, Культура, Население, Технологии, Разведка и Хроника.\nОни нужны для долгой игры: вера и учёба делают страну крепче, а разведка показывает, что задумали соседи."],
}

var main: Node
var title_l: Label
var text_l: Label
var step_l: Label
var next_b: Button
var skip_b: Button
var wait_l: Label
var _builds0 := -1
var _info_tier := -1     # показываем подсказку о новой ступени, а не шаг обучения
var _t := 0.0
var _pulse := 0.0


func setup(m: Node) -> Tutorial:
	main = m
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -420
	offset_right = 240
	offset_bottom = -58
	offset_top = -58
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_theme_stylebox_override("panel", UiTheme.panel_skin())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	title_l = UiTheme.label("", 18, Color("#ffd84a"))
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title_l)
	step_l = UiTheme.label("", 13, UiTheme.MUTED)
	h.add_child(step_l)
	text_l = UiTheme.label("", 15, UiTheme.TEXT)
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD
	text_l.custom_minimum_size = Vector2(600, 0)
	v.add_child(text_l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	wait_l = UiTheme.label("", 13, Color("#9fd3ff"))
	wait_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wait_l.autowrap_mode = TextServer.AUTOWRAP_WORD
	row.add_child(wait_l)
	skip_b = Button.new()
	skip_b.text = "Пропустить обучение"
	skip_b.pressed.connect(skip)
	row.add_child(skip_b)
	next_b = Button.new()
	next_b.text = "Дальше"
	UiTheme.primary(next_b)
	next_b.pressed.connect(_on_next)
	row.add_child(next_b)
	visible = false
	return self


func _state() -> Dictionary:
	var w: Dictionary = main.world
	if not w.has("tut") or typeof(w["tut"]) != TYPE_DICTIONARY:
		# Старое сохранение: обучения не было, все разделы открыты
		w["tut"] = {"step": STEPS.size(), "skip": true, "tier": 3}
	var st: Dictionary = w["tut"]
	# сохранение из прошлой версии может не знать новых полей
	if not st.has("tier"):
		st["tier"] = 3
	if not st.has("step"):
		st["step"] = STEPS.size()
	if not st.has("skip"):
		st["skip"] = true
	return st


## Новая кампания: обучение с первого шага, сложные разделы закрыты
static func fresh() -> Dictionary:
	return {"step": 0, "skip": false, "tier": 0}


## Шаги текущего обучения: обычные или «первая война» из главного меню
func steps() -> Array:
	return COURSE if String(_state().get("course", "")) == "war" else STEPS


## Обучение «первая война»: страна-цель — самый слабый сосед
static func war_course(sim, me: int) -> Dictionary:
	var best := -1
	var bs := INF
	for n in sim.w["nations"]:
		if not n.alive or int(n.id) == me or not sim.are_neighbors(me, int(n.id)):
			continue
		var st := float(sim.strength(int(n.id)))
		if st < bs:
			bs = st
			best = int(n.id)
	return {"step": 0, "skip": false, "tier": 3, "course": "war", "target": best, "start_provs": sim.provinces_of(me).size()}


func active() -> bool:
	var s := _state()
	return not bool(s.skip) and int(s.step) < steps().size()


func restart() -> void:
	var s := _state()
	s.step = 0
	s.skip = false
	_info_tier = -1
	show_step()


func skip() -> void:
	if _info_tier >= 0:
		_info_tier = -1
		visible = false
		show_step()
		return
	var s := _state()
	s.skip = true
	visible = false
	_unpulse()
	main.toast("Обучение пропущено. Пройти его заново можно в Настройках (шестерёнка справа вверху).")


func _on_next() -> void:
	if _info_tier >= 0:
		_info_tier = -1
		visible = false
		show_step()
		return
	var s := _state()
	s.step = int(s.step) + 1
	show_step()


func _builds() -> int:
	var me: int = main.game.player
	var c := 0
	for p in main.game.sim.provinces_of(me):
		if p.get("build"):
			c += 1
		for sid in p.subs:
			var sb: Dictionary = main.world["subs"][sid]
			if sb.get("cons"):
				c += 1
			c += sb.get("bld", []).size()
	return c


func show_step() -> void:
	_unpulse()
	if _info_tier >= 0:
		return
	if not active():
		visible = false
		return
	var s := _state()
	var st: Dictionary = steps()[int(s.step)]
	title_l.text = st.title
	var nm: String = main.world["nations"][main.game.player]["name"]
	var tg := int(s.get("target", -1))
	var tn: String = main.world["nations"][tg]["name"] if tg >= 0 else "соседа"
	text_l.text = String(st.text).replace("{nation}", nm).replace("{target}", tn)
	step_l.text = "Обучение · %d из %d" % [int(s.step) + 1, steps().size()]
	var wt: String = st.wait
	# шаг «Объявите войну»: окно страны-цели сразу на вкладке «Война», где эта кнопка
	if wt == "war" and tg >= 0:
		main.nation_tab[tg] = "war"
		if main.side.visible and main.panel == "nation" and int(main.panel_arg) == tg:
			main._refresh_panel()
			# кнопка внизу вкладки — прокрутить окно к ней
			var sc: ScrollContainer = main.side_scroll
			main.get_tree().create_timer(0.2).timeout.connect(func(): sc.scroll_vertical = 100000)
	next_b.visible = true
	next_b.text = "Начать играть" if int(s.step) == steps().size() - 1 else ("Дальше" if wt == "" else "Позже")
	skip_b.visible = true
	skip_b.text = "Пропустить обучение"
	wait_l.text = "" if wt == "" else "Сделайте это, и обучение пойдёт дальше. «Позже» — перейти к следующему шагу."
	if wt == "build":
		_builds0 = _builds()
	visible = true


## Подсказка о новой ступени разделов (показывается и без обучения)
func show_tier(t: int) -> void:
	if not TIER_INFO.has(t):
		return
	_unpulse()
	_info_tier = t
	title_l.text = TIER_INFO[t][0]
	text_l.text = TIER_INFO[t][1]
	step_l.text = "Новое в меню"
	next_b.visible = true
	next_b.text = "Понятно"
	skip_b.visible = false
	wait_l.text = ""
	visible = true


func _done(wt: String) -> bool:
	if wt.begins_with("panel:"):
		return main.side.visible and main.panel == wt.substr(6)
	match wt:
		"own_province":
			if not main.side.visible or main.panel != "province" or int(main.panel_arg) < 0:
				return false
			return int(main.world["provinces"][int(main.panel_arg)].owner) == int(main.game.player)
		"build":
			return _builds() > _builds0
		"unpause":
			return not main.game.paused
	var sim = main.game.sim
	var me: int = main.game.player
	var tg := int(_state().get("target", -1))
	match wt:
		"mobilize":
			return not sim.mobil.st(main.world["nations"][me]).queue.is_empty()
		"ready":
			return sim.mobil.st(main.world["nations"][me]).queue.is_empty() and not main.game.paused
		"target":
			# щелчок по земле цели открывает окно области — сразу ведём в окно страны, как обещает подсказка
			if main.side.visible and main.panel == "province" and int(main.panel_arg) >= 0 and tg >= 0 and int(main.world["provinces"][int(main.panel_arg)].owner) == tg:
				main._open_panel("nation", tg, true)
				return true
			return main.side.visible and main.panel == "nation" and int(main.panel_arg) == tg
		"war":
			return tg >= 0 and sim.at_war(me, tg)
		"march":
			return sim.armies_of(me).any(func(a): return not a.path.is_empty())
		"fight":
			return tg >= 0 and sim.war_score(me, tg) > 0
		"occupy":
			return sim.provinces_of(tg).any(func(p): return sim.occup.occupied_by(p) == me) if tg >= 0 else false
		"peace_land":
			return sim.provinces_of(me).size() > int(_state().get("start_provs", 999))
	return false


func _unpulse() -> void:
	if main == null:
		return
	for k in main.nav_btns:
		(main.nav_btns[k] as Button).self_modulate = Color.WHITE


func _process(delta: float) -> void:
	if main == null or main.mode != "play" or not visible or _info_tier >= 0:
		return
	if not active():
		visible = false
		_unpulse()
		return
	var s := _state()
	var st: Dictionary = steps()[int(s.step)]
	# подсветка нужного раздела меню
	_pulse += delta
	var nk: String = st.get("nav", "")
	if nk != "" and main.nav_btns.has(nk):
		var k := 0.5 + 0.5 * sin(_pulse * 6.0)
		(main.nav_btns[nk] as Button).self_modulate = Color(1, 1, 1).lerp(Color(1.6, 1.4, 0.5), k)
	_t += delta
	if _t < 0.25:
		return
	_t = 0.0
	var wt: String = st.wait
	if wt != "" and _done(wt):
		s.step = int(s.step) + 1
		show_step()
