class_name Sim
extends RefCounted
## Правила игры: экономика, наём и стройки, войска и бои, дипломатия, ИИ стран, новости.
## Всё состояние лежит в словаре мира, чтобы его было просто сохранять.

signal changed_owner(pid: int)
signal changed_sub(sid: int)
signal event(kind: String, data: Dictionary)
signal vis_changed(regions: Array)

const AGENT_COST := 30.0
const AGENT_MAX := 4
const SPY_MONTHS := 12
const UNKNOWN := -2

const UNIT_COST := 12.0          # монет за отряд (1000 воинов)
const GIFT := 60.0
const TRUCE_MONTHS := 120
const NAP_MONTHS := 120
const BUILDS := {
	"dev": {"name": "Расширить город", "months": 4},
	"fort": {"name": "Стены", "months": 5, "max": 3},
	"farm": {"name": "Фермы", "months": 3, "max": 3},
	"mine": {"name": "Добыча ресурса", "months": 4},
	"castle": {"name": "Замок", "months": 8, "upkeep": 12, "note": "крепче стены, большие запасы на осаду, склад снабжения, гарнизон растёт сам"},
	"tower": {"name": "Сторожевая башня", "months": 2, "upkeep": 2, "note": "видно на две области вокруг"},
	"border": {"name": "Пограничная застава", "months": 4, "upkeep": 5, "note": "ваши войска в этой области бьются на 15% сильнее"},
	"smithy": {"name": "Оружейная мастерская", "months": 4, "upkeep": 4, "note": "мечники, арбалетчики, тяжёлые войска и рыцари дешевле на 15%"},
	"barracks": {"name": "Казармы", "months": 3, "upkeep": 3, "note": "новобранцев на треть больше"},
}
## Ресурсы: стратегические (войско и стройки), ценные (монеты и довольство) и еда
const RESOURCES := {
	"iron": {"name": "Железная руда", "mine": "Железный рудник", "kind": "strategic", "income": 30, "cost": 80, "note": "войско сильнее на 6% за рудник (до 30%)"},
	"horses": {"name": "Лошади", "mine": "Конные пастбища", "kind": "strategic", "income": 20, "cost": 70, "note": "без лошадей наём дороже на четверть"},
	"wood": {"name": "Лес", "mine": "Лесопилка", "kind": "strategic", "income": 20, "cost": 50, "note": "стройки идут на месяц быстрее"},
	"stone": {"name": "Камень", "mine": "Каменоломня", "kind": "strategic", "income": 20, "cost": 60, "note": "город и стены дешевле на четверть"},
	"gold": {"name": "Золото", "mine": "Золотой прииск", "kind": "luxury", "income": 70, "cost": 140, "note": "большой доход"},
	"silver": {"name": "Серебро", "mine": "Серебряный рудник", "kind": "luxury", "income": 50, "cost": 110, "note": "доход"},
	"diamond": {"name": "Алмазы", "mine": "Алмазные копи", "kind": "luxury", "income": 130, "cost": 220, "note": "очень большой доход"},
	"salt": {"name": "Соль", "mine": "Солеварня", "kind": "luxury", "income": 40, "cost": 70, "note": "доход, народ доволен"},
	"spices": {"name": "Пряности", "mine": "Плантации пряностей", "kind": "luxury", "income": 80, "cost": 140, "note": "большой доход, народ доволен"},
	"silk": {"name": "Шёлк", "mine": "Шелковичные сады", "kind": "luxury", "income": 90, "cost": 160, "note": "большой доход, народ доволен"},
	"wine": {"name": "Вино", "mine": "Виноградники", "kind": "luxury", "income": 40, "cost": 80, "note": "доход, народ доволен"},
	"furs": {"name": "Меха", "mine": "Охотничьи угодья", "kind": "luxury", "income": 40, "cost": 70, "note": "доход, народ доволен"},
	"fish": {"name": "Рыба", "mine": "Рыбацкая деревня", "kind": "food", "income": 20, "cost": 40, "note": "народ растёт быстрее"},
}
const PERSON_A := ["Ар", "Бо", "Ве", "Да", "Ел", "За", "Ил", "Ка", "Ле", "Ми", "Но", "Ор", "Ра", "Се", "Та",
	"Ул", "Фе", "Эр", "Яр", "Ви", "Го", "Лу", "Ти", "Мо"]
const PERSON_B := ["вин", "дар", "мир", "слав", "рон", "лен", "тан", "гор", "мар", "вет", "рис", "дем",
	"сан", "нор", "вид", "лан", "рет", "мон"]
const TERRAIN_DEF := {"plains": 0.0, "forest": 0.15, "hills": 0.3, "mountains": 0.6, "desert": 0.05,
	"steppe": 0.0, "tundra": 0.1, "taiga": 0.15, "jungle": 0.25, "swamp": 0.3}
## Скорость походов по местности: степь быстрая, пески, джунгли, болота и горы медленные
const TERRAIN_SPEED := {"mountains": 1.5, "hills": 1.2, "forest": 1.2, "taiga": 1.25, "tundra": 1.2,
	"desert": 1.4, "jungle": 1.45, "swamp": 1.6, "steppe": 0.8}
const PERSON_F := ["ина", "ея", "ана", "ира", "ета", "ава", "мила", "слава", "ора", "ния"]

var w: Dictionary
var game


func _init(world: Dictionary, g) -> void:
	w = world
	game = g
	_prep_graph()


# ---------- Горы и озёра на дорогах ----------

## Горы непроходимы: дорога между поселениями, которая идёт через хребет, закрыта.
## Через озеро можно перейти вброд и по льду, но очень медленно, а бой там — почти гибель.
var lake_edges := {}


func _prep_graph() -> void:
	if w.get("graph_ready", false) or not w.has("biome"):
		return
	w["graph_ready"] = true
	var W: int = w["W"]
	var H: int = w["H"]
	var N := W * H
	var biome: PackedByteArray = w["biome"]
	var po: PackedInt32Array = w["prov_of"]
	var so: PackedInt32Array = w["sub_of"]
	var S: Array = w["subs"]
	var mount := WorldPresetGen.ORDER.find("mountains")
	var blocked := 0
	for sb in S:
		var keep: Array = []
		var worst := -1
		var worst_f := 2.0
		for nb in sb.nb:
			var t: Dictionary = S[nb]
			var hits := 0
			var n := 10
			for k in n:
				var f := (k + 0.5) / n
				var x := int(round(lerpf(sb.x, t.x, f)))
				var y := int(round(lerpf(sb.y, t.y, f)))
				var i := y * W + x
				if i >= 0 and i < N and po[i] >= 0 and biome[i] == mount:
					hits += 1
			var frac := float(hits) / n
			if frac < 0.45:
				keep.append(nb)
			elif frac < worst_f:
				worst_f = frac
				worst = nb
		# Поселение не остаётся совсем отрезанным: хоть одна тропа есть
		if keep.is_empty() and worst >= 0:
			keep.append(worst)
		blocked += sb.nb.size() - keep.size()
		sb.nb = keep
	# Дороги должны быть в обе стороны
	for sb in S:
		for nb in sb.nb.duplicate():
			if not S[nb].nb.has(sb.id):
				S[nb].nb.append(sb.id)
	# Озёра: вода, до которой нельзя доплыть с края карты
	var water := PackedByteArray()
	water.resize(N)
	var stack: Array = []
	for i in N:
		if po[i] < 0:
			var x := i % W
			var y := i / W
			if x == 0 or y == 0 or x == W - 1 or y == H - 1:
				water[i] = 1
				stack.append(i)
	while stack.size() > 0:
		var i: int = stack.pop_back()
		var x := i % W
		for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if j >= 0 and j < N and po[j] < 0 and water[j] == 0:
				water[j] = 1
				stack.append(j)
	var lake_id := PackedInt32Array()
	lake_id.resize(N)
	lake_id.fill(-1)
	var shores: Array = []
	for i in N:
		if po[i] >= 0 or water[i] == 1 or lake_id[i] >= 0:
			continue
		var lid := shores.size()
		var shore := {}
		lake_id[i] = lid
		stack = [i]
		while stack.size() > 0:
			var c: int = stack.pop_back()
			var cx := c % W
			for j in [c - 1 if cx > 0 else -1, c + 1 if cx < W - 1 else -1, c - W, c + W]:
				if j < 0 or j >= N:
					continue
				if po[j] < 0 and water[j] == 0 and lake_id[j] < 0:
					lake_id[j] = lid
					stack.append(j)
				elif po[j] >= 0 and so[j] >= 0:
					shore[so[j]] = true
		shores.append(shore.keys())
	w["lake_id"] = lake_id
	var made := 0
	for lid in shores.size():
		var list: Array = shores[lid]
		for a in list:
			var A: Dictionary = S[a]
			var cand: Array = []
			for b in list:
				if b == a or A.nb.has(b):
					continue
				var B: Dictionary = S[b]
				# Только если путь и правда идёт по воде
				var mx := int(round((A.x + B.x) / 2.0))
				var my := int(round((A.y + B.y) / 2.0))
				if lake_id[my * W + mx] != lid:
					continue
				cand.append([Vector2(B.x - A.x, B.y - A.y).length(), b])
			cand.sort_custom(func(u, v): return u[0] < v[0])
			for c in cand.slice(0, 2):
				var b: int = c[1]
				if c[0] > 40.0:
					continue
				A.nb.append(b)
				if not S[b].nb.has(a):
					S[b].nb.append(a)
				lake_edges[key(a, b)] = true
				made += 1
	w["lake_edges"] = lake_edges
	# Поселения у моря и у озера: там можно строить порты, пристани и мосты
	for sb in S:
		sb.coast = false
		sb.lake_shore = false
	for i in N:
		if po[i] < 0:
			continue
		var x := i % W
		for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if j >= 0 and j < N and po[j] < 0 and water[j] == 1 and so[i] >= 0:
				S[so[i]].coast = true
	for k in lake_edges:
		var ab: PackedStringArray = k.split("-")
		for v in ab:
			if v.is_valid_int() and int(v) < S.size():
				S[int(v)].lake_shore = true
	_comp_cache = PackedInt32Array()


func is_lake_edge(a: int, b: int) -> bool:
	if not w.get("lake_edges", {}).has(key(a, b)):
		return false
	# Мост на любом берегу — переправа как обычная дорога
	return not (w["subs"][a].get("bld", []).has("bridge") or w["subs"][b].get("bld", []).has("bridge"))


# ---------- Новая партия ----------

func init_state() -> void:
	w["armies"] = []
	w["next_army"] = 1
	w["rel"] = {}
	w["wars"] = {}
	w["allies"] = {}
	w["naps"] = {}
	w["truces"] = {}
	w["trades"] = {}
	w["pending"] = []
	w["log"] = []
	w["log_total"] = 0
	w["turn"] = 0
	w["spy_ops"] = []
	w["generals"] = []
	w["next_gen"] = 1
	w["mercs"] = []
	w["next_merc"] = 1
	w["vassals"] = []
	w["next_vassal"] = 1
	w["sieges"] = {}
	w["reports"] = []
	_init_fog()
	# Гарнизоны: ополчение и копейщики, у столиц ещё лучники
	for p in w["provinces"]:
		var n0: int = p.army
		var regs := {"militia": n0 - n0 / 3, "spearmen": n0 / 3}
		if p.owner >= 0 and w["nations"][p.owner].capital == p.id:
			regs = {"militia": n0 / 3, "spearmen": n0 / 3, "archers": n0 - 2 * (n0 / 3)}
		p.regs = {}
		Military.add(p.regs, regs)
		Military.recount_p(p)
		p.food = float(food_max(p))
	for n in w["nations"]:
		Military.make_general(self, n.id, 1)
	_make_vassals()
	_refresh_mercs()
	for n in w["nations"]:
		n.manpower = 20.0
		n.weary = 0.0
		n.aggr = randf_range(0.2, 0.9)
		n.caution = randf_range(0.2, 0.9)
		if n.has("start_ruler"):
			var sr: Dictionary = n.start_ruler
			var since: int = game.year - randi_range(1, mini(12, int(sr.age) - 16))
			var lp: Array = n.get("lore", {}).get("past", [])
			if lp.size() > 0 and int(lp[lp.size() - 1].to) <= game.year:
				since = int(lp[lp.size() - 1].to)
			n.ruler = {"name": sr.name, "female": sr.female, "born": game.year - int(sr.age),
				"since": since, "deeds": _no_deeds()}
		else:
			n.ruler = make_ruler(n, 20, 50)
		if not n.has("lore"):
			n.lore = _make_lore(n)
		n.agents = 1
		n.stock = _new_stock()
	_migrate_buildings(true)
	# Соседи настороженнее
	for a in w["nations"]:
		for b in w["nations"]:
			if a.id < b.id:
				var r := randi_range(-15, 25)
				if are_neighbors(a.id, b.id):
					r -= 10
				if a.gov == b.gov:
					r += 10
				w["rel"][key(a.id, b.id)] = r
	# Союзы в начале игры («Мира Столетий»)
	w["blocs"] = []
	for b in w.get("start_blocs", []):
		var mem: Array = b.members.duplicate()
		w["blocs"].append({"name": b.name, "members": mem, "since": b.since})
		for i in mem.size():
			for j in range(i + 1, mem.size()):
				w["allies"][key(mem[i], mem[j])] = true
				w["rel"][key(mem[i], mem[j])] = maxi(rel(mem[i], mem[j]), 60)


## Имена правителей по народам: [мужские, женские]
const NAMES := {
	"west": [["Альберт", "Генрих", "Ричард", "Эдмунд", "Людвиг", "Филипп", "Карл", "Роберт", "Марко", "Паоло", "Лоренцо", "Джулиано", "Клемент", "Бенедикт"], ["Изабелла", "Матильда", "Элеонора", "Бланка", "Элена", "Беатриче", "Агнесса"]],
	"tsar": [["Ярослав", "Святослав", "Мстислав", "Всеволод", "Изяслав", "Борис", "Глеб", "Владимир", "Ярополк", "Ростислав", "Афанасий", "Пимен"], ["Ольга", "Анна", "Ярослава", "Евпраксия", "Мария", "Марфа"]],
	"north": [["Олаф", "Харальд", "Эйрик", "Свен", "Кнут", "Бьёрн", "Рагнвальд", "Торгрим"], ["Сигрид", "Астрид", "Ингрид", "Тора", "Гуннхильд"]],
	"highland": [["Дункан", "Малкольм", "Кеннет", "Бран", "Эван", "Дунхал", "Фергус"], ["Морна", "Эйлин", "Шона", "Мойра"]],
	"steppe": [["Тэмур", "Есун", "Бату", "Хулагу", "Кайду", "Мунке", "Иргэн", "Тогрул"], ["Алтынай", "Хутулун", "Боракчин", "Сорхахтани"]],
	"sultan": [["Мансур", "Харун", "Ибрагим", "Юсуф", "Салим", "Мурад", "Карим", "Хасан", "Тарик"], ["Зейнаб", "Лейла", "Фатима", "Айше", "Сафия"]],
	"priest_south": [["Менхет", "Анхор", "Хафра", "Сенеб", "Пахери", "Иунит"], ["Нефер-Ка", "Хатшет", "Мерит", "Тия"]],
	"ashur": [["Саргон", "Ашур-Дан", "Набу", "Тиглат", "Хаммур", "Шамаш"], ["Нефрет", "Шамира", "Иштар", "Нинсун"]],
	"jungle": [["Ойо", "Кваме", "Нгози", "Обинна", "Эзе", "Аде", "Одуйя"], ["Амара", "Нката", "Адаэзе", "Чиома"]],
}
const ORD_M := ["", " Второй", " Третий", " Четвёртый", " Пятый", " Шестой", " Седьмой"]
const ORD_F := ["", " Вторая", " Третья", " Четвёртая", " Пятая", " Шестая", " Седьмая"]


func make_ruler(n: Dictionary, age_min: int, age_max: int) -> Dictionary:
	var female := randf() < 0.25
	var base: String
	var pool: Array = NAMES.get(n.get("culture", ""), [])
	if pool.size() > 0:
		var list: Array = pool[1 if female else 0]
		base = list[randi() % list.size()]
		# Сколько раз это имя уже было у правителей страны: «Второй», «Третий»
		var used := 0
		var all: Array = n.get("lore", {}).get("past", []).duplicate()
		if n.has("ruler"):
			all.append(n.ruler)
		for pr in all:
			var nm: String = pr.name
			if nm == base or nm.begins_with(base + " "):
				used += 1
		var ords: Array = ORD_F if female else ORD_M
		base += ords[mini(used, ords.size() - 1)]
	else:
		base = PERSON_A[randi() % PERSON_A.size()] + (PERSON_F[randi() % PERSON_F.size()] if female else PERSON_B[randi() % PERSON_B.size()])
	return {"name": base, "female": female, "born": game.year - randi_range(age_min, age_max), "since": game.year, "deeds": _no_deeds()}


func _no_deeds() -> Dictionary:
	return {"conq": [], "wars": [], "built": 0, "peace": 0, "allies": []}


## Титул правителя: зависит от строя, названия страны и того, мужчина это или женщина
static func ruler_title(n: Dictionary, r: Dictionary = {}) -> String:
	if r.is_empty():
		r = n.get("ruler", {})
	var f: bool = r.get("female", false)
	var nm: String = n.get("name", "")
	match n.gov:
		"monarchy":
			if nm.begins_with("Княжество"):
				return "Княгиня" if f else "Князь"
			if nm.begins_with("Ярлство"):
				return "Ярл"
			if nm.begins_with("Султанат"):
				return "Султанша" if f else "Султан"
			if nm.contains("царство") or nm.begins_with("Царство"):
				return "Царица" if f else "Царь"
			return "Королева" if f else "Король"
		"republic":
			return "Консул"
		"tribes":
			if nm.begins_with("Орда"):
				return "Ханша" if f else "Хан"
			return "Вождь"
		"theocracy":
			return "Верховная жрица" if f else "Первосвященник"
	return "Правитель"


## История для стран случайного мира: год основания и пара прежних правителей
func _make_lore(n: Dictionary) -> Dictionary:
	var founded: int = game.year - randi_range(90, 420)
	var descs := {
		"monarchy": "Старое королевство. Его короли передают трон по наследству и держат знать в узде.",
		"republic": "Вольная земля купцов. Ею правит совет богатых родов, а консула выбирают на несколько лет.",
		"tribes": "Союз племён и родов. Вождя выбирают на совете, а воины ценят силу больше золота.",
		"theocracy": "Земля храмов. Правит первосвященник, а законы пишут жрецы.",
	}
	var deeds := ["Основал страну и первую столицу.", "Отбил набег соседей.", "Построил дороги и мосты.",
		"Взял соседние долины.", "Пережил голодные годы и смуту.", "Заключил первые торговые договоры."]
	var past: Array = []
	var y := founded
	for i in 3:
		var len := randi_range(14, 38)
		var female := randf() < 0.25
		var nm: String = PERSON_A[randi() % PERSON_A.size()] + (PERSON_F[randi() % PERSON_F.size()] if female else PERSON_B[randi() % PERSON_B.size()])
		past.append({"name": nm, "female": female, "from": y, "to": y + len, "text": deeds[0] if i == 0 else deeds[randi_range(1, deeds.size() - 1)]})
		y += len + randi_range(10, 60)
		if y > game.year - 20:
			break
	return {"founded": founded, "desc": descs.get(n.gov, ""), "past": past}


## Что сделал правитель за своё правление, одной строкой
func deeds_text(r: Dictionary) -> String:
	var d: Dictionary = r.get("deeds", {})
	var parts: Array = []
	var conq: Array = d.get("conq", [])
	if conq.size() > 0:
		var shown := conq.slice(0, 5)
		parts.append("Взял области: " + ", ".join(shown) + (" и ещё %d" % (conq.size() - 5) if conq.size() > 5 else "") + ".")
	var wars: Array = d.get("wars", [])
	if wars.size() > 0:
		parts.append("Воевал с: " + ", ".join(wars) + ".")
	var al: Array = d.get("allies", [])
	if al.size() > 0:
		parts.append("Вступил в союзы: " + ", ".join(al) + ".")
	if int(d.get("built", 0)) > 0:
		parts.append("Построек: %d." % int(d.built))
	if int(d.get("peace", 0)) > 0:
		parts.append("Заключил мир %d %s." % [int(d.peace), plural(int(d.peace), "раз", "раза", "раз")])
	if parts.is_empty():
		return "Правил тихо, без войн и больших строек."
	return " ".join(parts)


func _deed(id: int, kind: String, value) -> void:
	if id < 0 or not nation(id).has("ruler"):
		return
	var d: Dictionary = nation(id).ruler.get("deeds", {})
	if d.is_empty():
		d = _no_deeds()
		nation(id).ruler.deeds = d
	match kind:
		"built", "peace":
			d[kind] = int(d.get(kind, 0)) + 1
		_:
			var arr: Array = d.get(kind, [])
			if not arr.has(value):
				arr.append(value)
			d[kind] = arr


static func plural(n: int, one: String, few: String, many: String) -> String:
	var a := absi(n) % 100
	var b := a % 10
	if a > 10 and a < 20:
		return many
	if b == 1:
		return one
	if b >= 2 and b <= 4:
		return few
	return many


static func person() -> String:
	return PERSON_A[randi() % PERSON_A.size()] + PERSON_B[randi() % PERSON_B.size()]


# ---------- Туман войны ----------

func _init_fog() -> void:
	var n: int = w["provinces"].size()
	var vis := PackedByteArray()
	vis.resize(n)
	var exp := PackedByteArray()
	exp.resize(n)
	var known := PackedInt32Array()
	known.resize(n)
	known.fill(UNKNOWN)
	w["vis"] = vis
	w["explored"] = exp
	w["known"] = known


func fog_on() -> bool:
	return game.player >= 0 and game.player < w["nations"].size()


## Видно: свои земли и соседние с ними, земли союзников, места, где стоят свои войска, и рядом с ними
func update_vis() -> void:
	if not fog_on():
		return
	var me: int = game.player
	var P: Array = w["provinces"]
	var nv := PackedByteArray()
	nv.resize(P.size())
	for p in P:
		if p.owner == me or (p.owner >= 0 and allied(me, p.owner)):
			nv[p.id] = 1
			if p.owner == me:
				for q in p.nb:
					nv[q] = 1
	for a in w["armies"]:
		if a.owner == me:
			var r: int = w["subs"][a.at].region
			nv[r] = 1
			for q in P[r].nb:
				nv[q] = 1
	# Сторожевые башни видят на две области вокруг
	for p in P:
		if p.owner == me and p.get("tower", 0) > 0:
			for q in p.nb:
				for q2 in P[q].nb:
					nv[q2] = 1
	var changed: Array = []
	var vis: PackedByteArray = w["vis"]
	var exp: PackedByteArray = w["explored"]
	var known: PackedInt32Array = w["known"]
	for p in P:
		var i: int = p.id
		var was_vis := vis[i]
		var was_known := known[i]
		if nv[i] == 1:
			exp[i] = 1
			known[i] = p.owner
		if nv[i] != was_vis or known[i] != was_known:
			changed.append(i)
	w["vis"] = nv
	w["explored"] = exp
	w["known"] = known
	if changed.size() > 0:
		vis_changed.emit(changed)


func region_visible(pid: int) -> bool:
	return not fog_on() or w["vis"][pid] == 1


func region_explored(pid: int) -> bool:
	return not fog_on() or w["explored"][pid] == 1


## Владелец области, каким его знает игрок: в тумане — последний увиденный
func shown_owner(pid: int) -> int:
	var p: Dictionary = w["provinces"][pid]
	if not fog_on() or w["vis"][pid] == 1:
		return p.owner
	return w["known"][pid] if w["explored"][pid] == 1 else UNKNOWN


func spied_targets(me: int) -> Array:
	var out: Array = []
	for op in w["spy_ops"]:
		if int(op.owner) == me and int(op.until) > int(w["turn"]):
			out.append(int(op.target))
	return out


## Города, которые открыли шпионы: видно только сами города и их войско
func spied_city(pid: int) -> bool:
	if not fog_on():
		return false
	var o: int = w["provinces"][pid].owner
	return o >= 0 and spied_targets(game.player).has(o)


## Знает ли игрок дела страны: соседи, союзники и те, где есть шпионы
func knows_nation(id: int) -> bool:
	if not fog_on() or id == game.player or allied(game.player, id):
		return true
	if spied_targets(game.player).has(id):
		return true
	for p in w["provinces"]:
		if p.owner == id and w["vis"][p.id] == 1:
			return true
	return false


# ---------- Шпионы ----------

func agents_busy(id: int) -> int:
	var k := 0
	for op in w["spy_ops"]:
		if int(op.owner) == id and int(op.until) > int(w["turn"]):
			k += 1
	return k


func hire_agent(id: int) -> Dictionary:
	var n := nation(id)
	if int(n.get("agents", 0)) + agents_busy(id) >= AGENT_MAX:
		return {"ok": false, "why": "Больше %d шпионов держать нельзя." % AGENT_MAX}
	if n.gold < AGENT_COST:
		return {"ok": false, "why": "Не хватает монет."}
	n.gold -= AGENT_COST
	n.agents = int(n.get("agents", 0)) + 1
	return {"ok": true}


func send_spy(id: int, target: int) -> Dictionary:
	var n := nation(id)
	if int(n.get("agents", 0)) <= 0:
		return {"ok": false, "why": "Свободных шпионов нет. Наймите нового в разделе «Страна»."}
	if spied_targets(id).has(target):
		return {"ok": false, "why": "Наш шпион уже там."}
	n.agents = int(n.agents) - 1
	w["spy_ops"].append({"owner": id, "target": target, "until": int(w["turn"]) + SPY_MONTHS})
	return {"ok": true}


func _spies_month() -> void:
	var keep: Array = []
	for op in w["spy_ops"]:
		if int(op.until) > int(w["turn"]) and nation(int(op.target)).get("alive", false):
			keep.append(op)
		else:
			var n := nation(int(op.owner))
			if not n.is_empty():
				n.agents = int(n.get("agents", 0)) + 1
			if int(op.owner) == game.player:
				event.emit("toast", {"text": "Шпион вернулся из страны %s." % nation(int(op.target)).get("name", "")})
	w["spy_ops"] = keep


# ---------- Справки ----------

func key(a: int, b: int) -> String:
	return "%d|%d" % [mini(a, b), maxi(a, b)]


func nation(id: int) -> Dictionary:
	return w["nations"][id] if id >= 0 and id < w["nations"].size() else {}


func rel(a: int, b: int) -> int:
	if a == b:
		return 100
	return int(w["rel"].get(key(a, b), 0))


func add_rel(a: int, b: int, d: int) -> void:
	if a < 0 or b < 0 or a == b:
		return
	w["rel"][key(a, b)] = clampi(rel(a, b) + d, -100, 100)


func at_war(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and w["wars"].has(key(a, b))


func allied(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and w["allies"].has(key(a, b))


func trading(a: int, b: int) -> bool:
	return w["trades"].has(key(a, b))


func nap_left(a: int, b: int) -> int:
	return maxi(0, int(w["naps"].get(key(a, b), 0)) - int(w["turn"]))


func truce_left(a: int, b: int) -> int:
	return maxi(0, int(w["truces"].get(key(a, b), 0)) - int(w["turn"]))


func enemies_of(id: int) -> Array:
	return w["nations"].filter(func(n): return n.alive and at_war(id, n.id))


func allies_of(id: int) -> Array:
	return w["nations"].filter(func(n): return n.alive and allied(id, n.id))


func partners_of(id: int) -> Array:
	return w["nations"].filter(func(n): return n.alive and n.id != id and trading(id, n.id))


func provinces_of(id: int) -> Array:
	return w["provinces"].filter(func(p): return p.owner == id)


func are_neighbors(a: int, b: int) -> bool:
	for p in w["provinces"]:
		if p.owner == a:
			for q in p.nb:
				if w["provinces"][q].owner == b:
					return true
	return false


func armies_of(id: int) -> Array:
	return w["armies"].filter(func(a): return a.owner == id)


func army_by_id(aid: int) -> Dictionary:
	for a in w["armies"]:
		if a.id == aid:
			return a
	return {}


## Свои рудники по ресурсам
func mines_of(id: int) -> Dictionary:
	var m := {}
	for p in w["provinces"]:
		if p.owner == id and p.get("mine", 0) > 0 and p.get("res", "") != "":
			m[p.res] = int(m.get(p.res, 0)) + 1
	return m


## Есть ли доступ к ресурсу: свой рудник или торговый договор со страной, где его добывают
func has_res(id: int, r: String) -> bool:
	if id < 0:
		return false
	if mines_of(id).has(r):
		return true
	for m in partners_of(id):
		if mines_of(m.id).has(r):
			return true
	return false


func army_bonus(id: int) -> float:
	if id < 0:
		return 1.0
	var iron: int = mines_of(id).get("iron", 0)
	if iron == 0 and has_res(id, "iron"):
		iron = 1
	# жалованье: недоплаченные воины бьются хуже, щедро оплаченные — лучше
	var pay := float(nation(id).get("army_k", 1.0))
	var nb := 1.0 + 0.08 * estate_loy01(nation(id), "nobles") + (0.05 if nation(id).get("privileges", {}).has("nobles") else 0.0)
	return (1.0 + minf(0.3, iron * 0.06) + gear_bonus(id)) * (0.85 + 0.15 * pay) * nb


## Мечи, кони, луки и копья из запаса: чем больше на каждую тысячу воинов, тем сильнее войско
func gear_bonus(id: int) -> float:
	var st: Dictionary = nation(id).get("stock", {})
	if st.is_empty():
		return 0.0
	var men := maxf(1.0, float(strength(id)))
	return 0.15 * minf(1.0, float(st.get("swords", 0)) / men) + 0.1 * minf(1.0, float(st.get("horses", 0)) / men) \
		+ 0.1 * minf(1.0, float(st.get("weapons", 0)) / men)


func strength(id: int) -> int:
	var s := 0
	for p in w["provinces"]:
		if p.owner == id:
			s += p.army
	for a in w["armies"]:
		if a.owner == id:
			s += a.units
	return s


func economy(id: int) -> Dictionary:
	var dev := 0.0
	var pop := 0
	var army := 0
	var count := 0
	var farms := 0
	var base_inc := 0.0
	var troops := 0.0
	var forts := 0.0
	var barracks := 0
	for p in w["provinces"]:
		if p.owner == id:
			dev += p.dev * (1.0 - 0.4 * region_ruin(p)) * (0.3 if p.get("revolt") else 1.0)
			pop += p.pop
			army += p.army
			count += 1
			farms += p.get("farm", 0)
			base_inc += (p.dev * 14.0 + p.pop / 1000.0 * 1.2) * vassal_share(p.id)
			for k in p.get("regs", {}):
				troops += float(p.regs[k]) * float(Military.UNITS[k]["upkeep"]) * 0.6
			for b in ["castle", "tower", "border", "smithy", "barracks"]:
				if p.get(b, 0) > 0:
					forts += float(BUILDS[b]["upkeep"])
			forts += int(p.fort) * 2.0
			barracks += 1 if p.get("barracks", 0) > 0 else 0
	for a in w["armies"]:
		if a.owner == id:
			army += a.units
			# Наёмникам платят по договору, вассалы содержат войско сами
			if int(a.get("merc", -1)) < 0 and int(a.get("levy", -1)) < 0:
				for k in a.regs:
					troops += float(a.regs[k]) * float(Military.UNITS[k]["upkeep"])
	var n := nation(id)
	if n.is_empty():
		return {}
	var mult := 1.0
	if n.gov == "republic":
		mult *= 1.15
	mult *= 0.7 + float(n.stability) * 0.006
	var mood := float(n.get("mood", 20))
	if mood < -50:
		mult *= 0.8
	elif mood > 50:
		mult *= 1.1
	mult *= 1.0 - float(n.get("weary", 0)) * 0.004
	var tr := partners_of(id).size()
	if tr == 0:
		mult *= 0.85
	var trade := tr * (8.0 + dev * 0.4)
	var mine_inc := 0.0
	var mm := mines_of(id)
	for r in mm:
		mine_inc += float(RESOURCES[r]["income"]) * mm[r]
	var income := (base_inc + farms * 6.0 + trade + mine_inc) * mult
	var at_war_now := enemies_of(id).size() > 0
	var upkeep := troops * (1.3 if at_war_now else 1.0)
	var merc_fee := 0.0
	for m in w.get("mercs", []):
		if int(m.employer) == id:
			merc_fee += float(m.monthly) * 12.0
	var mp_gain := dev * 1.2 * (1.3 if n.gov == "tribes" else 1.0) * (1.0 - float(n.get("weary", 0)) * 0.005) * (1.0 + mini(barracks, 3) * 0.12)
	return {"dev": dev, "pop": pop, "army": army, "provinces": count, "trade": trade * mult, "mines": mine_inc * mult,
		"income": income, "upkeep": upkeep, "forts": forts, "mercs": merc_fee, "net": income - upkeep - forts - merc_fee, "mp_gain": mp_gain, "mp_cap": dev * 8.0}


# ---------- Новости ----------

func add_log(text: String, kind := "info", about: Array = []) -> void:
	if text.length() > 0:
		text = text[0].to_upper() + text.substr(1)
	w["log_total"] = int(w.get("log_total", 0)) + 1
	w["log"].append({"year": game.year, "month": game.month, "text": text, "kind": kind, "about": about})
	if w["log"].size() > 300:
		w["log"] = w["log"].slice(w["log"].size() - 300)


# ---------- Наём и стройки ----------

func recruit(id: int, pid: int, count: int, kind := "militia") -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var n := nation(id)
	if p.owner != id:
		return {"ok": false, "why": "Это не ваша провинция."}
	var can_k := can_recruit(id, kind)
	if not can_k.ok:
		return can_k
	var uc := unit_cost(id, kind)
	var can := mini(count, int(floor(n.gold / uc)))
	can = mini(can, int(n.manpower))
	if can <= 0:
		return {"ok": false, "why": "Не хватает монет." if n.gold < uc else "Не хватает людей: подождите новобранцев."}
	n.gold -= can * uc
	n.manpower -= can
	if not p.has("regs"):
		p.regs = {}
	Military.add(p.regs, {kind: can})
	Military.recount_p(p)
	return {"ok": true, "count": can, "cost": can * uc}


## Можно ли нанимать этот вид войск: нужны железо и лошади
func can_recruit(id: int, kind: String) -> Dictionary:
	var u: Dictionary = Military.UNITS[kind]
	for r in u.req:
		if not has_res(id, r):
			return {"ok": false, "why": "Для «%s» нужен ресурс: %s (свой рудник или торговый договор)." % [u.name, RESOURCES[r]["name"].to_lower()]}
	return {"ok": true}


func unit_cost(id: int, kind := "militia") -> float:
	var c: float = Military.UNITS[kind]["cost"]
	var smithy := 0
	for p in w["provinces"]:
		if p.owner == id and p.get("smithy", 0) > 0:
			smithy += 1
	if "iron" in Military.UNITS[kind]["req"] and smithy > 0:
		c *= 1.0 - minf(0.3, smithy * 0.15)
	if Military.UNITS[kind]["cls"] == "cav" and smithy == 0 and not has_res(id, "horses"):
		c *= 1.25
	return c


func build_cost(p: Dictionary, kind: String) -> float:
	return roundf(_build_cost0(p, kind) * (float(nation(p.owner).get("price_lvl", 1.0)) * scholars_k(p.owner) if p.owner >= 0 else 1.0))


func _build_cost0(p: Dictionary, kind: String) -> float:
	var stone := 0.75 if p.owner >= 0 and has_res(p.owner, "stone") else 1.0
	match kind:
		"dev":
			return (50.0 + p.dev * 35.0) * stone
		"fort":
			return (80.0 + p.fort * 60.0) * stone
		"castle":
			return 260.0 * stone
		"tower":
			return 60.0 * stone
		"border":
			return 110.0 * stone
		"smithy":
			return 120.0
		"barracks":
			return 90.0
		"mine":
			return float(RESOURCES[p.res]["cost"]) if p.get("res", "") != "" else 0.0
		_:
			return 40.0 + p.get("farm", 0) * 30.0


func build_months(p: Dictionary, kind: String) -> int:
	var m: int = BUILDS[kind]["months"]
	if p.owner >= 0 and has_res(p.owner, "wood"):
		m = maxi(2, m - 1)
	return m


func can_build(id: int, p: Dictionary, kind: String) -> Dictionary:
	if p.owner != id:
		return {"ok": false, "why": "Это не ваша провинция."}
	if p.get("build"):
		return {"ok": false, "why": "Здесь уже идёт стройка."}
	if w["sieges"].has(str(p.id)):
		return {"ok": false, "why": "Город в осаде."}
	if kind == "dev" and p.dev >= 8:
		return {"ok": false, "why": "Город уже самый большой."}
	if kind == "fort" and p.fort >= 3:
		return {"ok": false, "why": "Стены уже самые крепкие."}
	if kind == "farm" and p.get("farm", 0) >= 3:
		return {"ok": false, "why": "Ферм уже три."}
	if kind in ["castle", "tower", "border", "smithy", "barracks"] and p.get(kind, 0) > 0:
		return {"ok": false, "why": "Это уже построено."}
	if kind == "castle" and p.fort < 1:
		return {"ok": false, "why": "Сначала постройте городские стены."}
	if kind == "mine" and (p.get("res", "") == "" or p.get("mine", 0) > 0):
		return {"ok": false, "why": "Здесь нечего добывать." if p.get("res", "") == "" else "Добыча уже идёт."}
	if nation(id).gold < build_cost(p, kind):
		return {"ok": false, "why": "Не хватает монет."}
	return {"ok": true}


func start_build(id: int, pid: int, kind: String) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var c := can_build(id, p, kind)
	if not c.ok:
		return c
	nation(id).gold -= build_cost(p, kind)
	var months := build_months(p, kind)
	p.build = {"t": kind, "left": months, "total": months}
	return {"ok": true}


func _finish_build(p: Dictionary) -> void:
	_deed(p.owner, "built", 0)
	var t: String = p.build.t
	p.build = null
	if t == "dev":
		p.dev += 1
	elif t == "fort":
		p.fort += 1
	elif t == "mine":
		p.mine = 1
	elif t == "farm":
		p.farm = p.get("farm", 0) + 1
	else:
		p[t] = 1
	if p.owner == game.player:
		event.emit("built", {"pid": p.id, "t": t})


## Запасы еды в крепости (в днях осады)
func food_max(p: Dictionary) -> int:
	return 40 + int(p.fort) * 45 + int(p.get("castle", 0)) * 90 + int(p.get("farm", 0)) * 10


# ---------- Полководцы ----------

func general_by_id(gid: int) -> Dictionary:
	if gid < 0:
		return {}
	for g in w["generals"]:
		if int(g.id) == gid:
			return g
	return {}


func generals_of(id: int) -> Array:
	return w["generals"].filter(func(g): return int(g.owner) == id)


func gen_cost(id: int) -> float:
	var k: int = generals_of(id).size()
	return float(Military.GEN_COST[mini(k, Military.GEN_COST.size() - 1)]) * (1.0 + maxf(0, k - 2) * 0.5)


func hire_general(id: int) -> Dictionary:
	if generals_of(id).size() >= Military.GEN_MAX:
		return {"ok": false, "why": "Больше %d полководцев держать нельзя." % Military.GEN_MAX}
	var c := gen_cost(id)
	if nation(id).gold < c:
		return {"ok": false, "why": "Не хватает монет."}
	nation(id).gold -= c
	var g := Military.make_general(self, id)
	return {"ok": true, "gen": g}


func assign_general(a: Dictionary, gid: int) -> void:
	for x in w["armies"]:
		if int(x.gen) == gid:
			x.gen = -1
	if int(a.gen) >= 0:
		var old := general_by_id(int(a.gen))
		if not old.is_empty():
			old.army = -1
	a.gen = gid
	var g := general_by_id(gid)
	if not g.is_empty():
		g.army = a.id


func kill_general(g: Dictionary) -> void:
	for x in w["armies"]:
		if int(x.gen) == int(g.id):
			x.gen = -1
	w["generals"].erase(g)
	if int(g.owner) == game.player:
		event.emit("toast", {"text": "Погиб полководец %s." % g.name})


# ---------- Войска ----------

func remove_army(a: Dictionary) -> void:
	if int(a.gen) >= 0:
		var g := general_by_id(int(a.gen))
		if not g.is_empty():
			g.army = -1
	if int(a.get("siege", -1)) >= 0:
		end_siege(int(a.siege), "")
	w["armies"].erase(a)


## Куда отступить после боя: ближайшее своё или союзное поселение
func retreat_spot(a: Dictionary) -> int:
	var best := -1
	var best_d := INF
	for nb in w["subs"][a.at].nb:
		var o: int = w["provinces"][w["subs"][nb].region].owner
		var enemy_here := false
		for f in w["armies"]:
			if f.at == nb and at_war(a.owner, f.owner):
				enemy_here = true
		if enemy_here:
			continue
		var score := _sub_dist(a.at, nb)
		if o == a.owner or allied(a.owner, o):
			score *= 0.3
		elif not can_enter(a.owner, nb):
			continue
		if score < best_d:
			best_d = score
			best = nb
	return best


func muster(id: int, pid: int, half := false) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	if p.owner != id or p.army <= 0:
		return {"ok": false, "why": "В городе нет войска."}
	if w["sieges"].has(str(pid)):
		return {"ok": false, "why": "Город в осаде: гарнизон не может выйти."}
	var n: int = p.army if not half else maxi(1, p.army / 2)
	var regs := Military.take(p.regs, n)
	Military.recount_p(p)
	var a := Military.new_army(self, id, regs, p.city)
	return {"ok": true, "army": a}


## Войско встаёт в город своей провинции
func disband_into_city(a: Dictionary) -> bool:
	var sb: Dictionary = w["subs"][a.at]
	var p: Dictionary = w["provinces"][sb.region]
	if p.owner != a.owner or sb.kind != "city" or a.path.size() > 0 or int(a.merc) >= 0 or int(a.levy) >= 0:
		return false
	if not p.has("regs"):
		p.regs = {}
	Military.add(p.regs, a.regs)
	Military.recount_p(p)
	remove_army(a)
	return true


func split(a: Dictionary, kind := "") -> Dictionary:
	if a.units < 2:
		return {}
	var part: Dictionary
	if kind != "":
		var n: int = a.regs.get(kind, 0)
		if n <= 0 or n >= a.units:
			return {}
		part = {kind: n}
		a.regs.erase(kind)
	else:
		part = Military.take(a.regs, a.units / 2)
	Military.recount(a)
	var b := Military.new_army(self, a.owner, part, a.at)
	b.morale = a.morale
	b.supply = a.supply
	b.exp = a.exp
	b.stance = a.stance
	return b


## Передать отряды одного вида из армии a в армию b (стоят в одном месте)
func transfer(a: Dictionary, b: Dictionary, kind: String, n: int) -> Dictionary:
	if a.at != b.at:
		return {"ok": false, "why": "Армии должны стоять в одном месте."}
	n = mini(n, int(a.regs.get(kind, 0)))
	if n <= 0:
		return {"ok": false, "why": "Нечего передавать."}
	a.regs[kind] = int(a.regs[kind]) - n
	if a.regs[kind] <= 0:
		a.regs.erase(kind)
	Military.add(b.regs, {kind: n})
	Military.recount(a)
	Military.recount(b)
	if a.units <= 0:
		remove_army(a)
	return {"ok": true}


func _absorb(main: Dictionary, b: Dictionary) -> void:
	var tot := float(main.units + b.units)
	if tot > 0:
		main.morale = (float(main.morale) * main.units + float(b.morale) * b.units) / tot
		main.supply = (float(main.supply) * main.units + float(b.supply) * b.units) / tot
		main.exp = (float(main.exp) * main.units + float(b.exp) * b.units) / tot
	Military.add(main.regs, b.regs)
	Military.recount(main)
	if int(main.gen) < 0 and int(b.gen) >= 0:
		main.gen = b.gen
		var g := general_by_id(int(b.gen))
		if not g.is_empty():
			g.army = main.id
	b.gen = -1
	remove_army(b)


func merge(ids: Array) -> Dictionary:
	var list: Array = []
	for i in ids:
		var a := army_by_id(i)
		if not a.is_empty() and int(a.merc) < 0 and int(a.levy) < 0:
			list.append(a)
	if list.size() < 2:
		return {}
	var main: Dictionary = list[0]
	for a in list.slice(1):
		_absorb(main, a)
	return main


## Собрать выбранные войска в одну армию: остальные идут к самой большой и сливаются с ней
func gather(ids: Array) -> Dictionary:
	var list: Array = []
	for i in ids:
		var a := army_by_id(i)
		if not a.is_empty():
			list.append(a)
	if list.size() < 2:
		return {"ok": false, "why": "Выберите хотя бы две армии."}
	list.sort_custom(func(x, y): return x.units > y.units)
	var leader: Dictionary = list[0]
	leader.path = []
	var moving := 0
	for b in list.slice(1):
		if b.at == leader.at:
			if int(b.merc) < 0 and int(b.levy) < 0:
				_absorb(leader, b)
		else:
			var r := order_move(b, leader.at)
			if r.ok:
				b.join = leader.id
				moving += 1
	return {"ok": true, "leader": leader, "moving": moving}


func set_stance(a: Dictionary, st: String) -> void:
	a.stance = st
	if st == "hold" or st == "defensive":
		a.path = []


## Можно ли войску этой страны войти в поселение
func can_enter(owner: int, sid: int) -> bool:
	var sb: Dictionary = w["subs"][sid]
	var o: int = w["provinces"][sb.region].owner
	return o == owner or o < 0 or allied(owner, o) or at_war(owner, o)


func _sub_dist(a: int, b: int) -> float:
	var A: Dictionary = w["subs"][a]
	var B: Dictionary = w["subs"][b]
	return Vector2(A.x - B.x, A.y - B.y).length()


## Время перехода: расстояние, рельеф, время года и самые медленные войска армии
func edge_hours(a: int, b: int, regs: Dictionary = {}) -> float:
	var hours := maxf(1.0, _sub_dist(a, b) * 0.22)
	if is_lake_edge(a, b):
		# Через озеро: вброд, на плотах, по льду — в пять раз дольше
		return hours * 5.0
	var t: String = w["provinces"][w["subs"][b].region].terrain
	if t == "mountains":
		hours *= 1.5
	elif t == "hills" or t == "forest":
		hours *= 1.2
	if game.month == 11 or game.month <= 1:
		hours *= 1.3
	elif game.month >= 2 and game.month <= 3:
		hours *= 1.15
	# Свои земли: дороги лучше
	var o: int = w["provinces"][w["subs"][b].region].owner
	if o >= 0 and o == w["provinces"][w["subs"][a].region].owner:
		hours *= 0.85
	if not regs.is_empty():
		hours *= Military.speed_mult(regs)
	return hours


## Кратчайший путь по поселениям (Дейкстра). Пустой массив — пути нет
func find_path(owner: int, from: int, to: int, regs: Dictionary = {}) -> Array:
	if from == to:
		return []
	if not can_enter(owner, to):
		return []
	# Разные куски суши (другой материк или остров) — пешком не дойти, сразу отказ
	var comp := _land_comp()
	if comp[from] != comp[to]:
		return []
	# A* с двоичной кучей: быстро даже на большой карте
	var S: Array = w["subs"]
	var T: Dictionary = S[to]
	var dist := {from: 0.0}
	var prev := {}
	var done := {}
	var heap_k: Array = [0.0]
	var heap_v: Array = [from]
	while heap_v.size() > 0:
		var cur: int = heap_v[0]
		_heap_pop(heap_k, heap_v)
		if done.has(cur):
			continue
		done[cur] = true
		if cur == to:
			break
		if cur != from and not _passable(owner, cur):
			continue
		for nb in S[cur].nb:
			if done.has(nb) or not can_enter(owner, nb):
				continue
			var nd: float = dist[cur] + edge_hours(cur, nb, regs)
			if not dist.has(nb) or nd < dist[nb]:
				dist[nb] = nd
				prev[nb] = cur
				var B: Dictionary = S[nb]
				var h := Vector2(B.x - T.x, B.y - T.y).length() * 0.17
				_heap_push(heap_k, heap_v, nd + h, nb)
	if not prev.has(to):
		return []
	var path: Array = [to]
	var c: int = to
	while prev.has(c) and prev[c] != from:
		c = prev[c]
		path.push_front(c)
	return path


func _heap_push(k: Array, v: Array, key: float, val: int) -> void:
	k.append(key)
	v.append(val)
	var i: int = k.size() - 1
	while i > 0:
		var p: int = (i - 1) / 2
		if k[p] <= k[i]:
			break
		var tk = k[p]
		k[p] = k[i]
		k[i] = tk
		var tv = v[p]
		v[p] = v[i]
		v[i] = tv
		i = p


func _heap_pop(k: Array, v: Array) -> void:
	var last: int = k.size() - 1
	k[0] = k[last]
	v[0] = v[last]
	k.resize(last)
	v.resize(last)
	var i := 0
	var n := last
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and k[l] < k[m]:
			m = l
		if r < n and k[r] < k[m]:
			m = r
		if m == i:
			break
		var tk = k[m]
		k[m] = k[i]
		k[i] = tk
		var tv = v[m]
		v[m] = v[i]
		v[i] = tv
		i = m


var _comp_cache := PackedInt32Array()


## Номер куска суши для каждого поселения (по соседству по суше)
func _land_comp() -> PackedInt32Array:
	if _comp_cache.size() == w["subs"].size():
		return _comp_cache
	var S: Array = w["subs"]
	var comp := PackedInt32Array()
	comp.resize(S.size())
	comp.fill(-1)
	var c := 0
	for sb in S:
		if comp[sb.id] >= 0:
			continue
		var stack: Array = [sb.id]
		comp[sb.id] = c
		while stack.size() > 0:
			var q: int = stack.pop_back()
			for nb in S[q].nb:
				if comp[nb] < 0:
					comp[nb] = c
					stack.append(nb)
		c += 1
	_comp_cache = comp
	return comp


## Своё или союзное поселение, либо уже занятое нами: идём не останавливаясь
func _passable(owner: int, sid: int) -> bool:
	var sb: Dictionary = w["subs"][sid]
	var o: int = w["provinces"][sb.region].owner
	if o == owner or allied(owner, o) or sb.occ == owner:
		return true
	# Через вольные и вражеские деревни войско идёт дальше, занимая их по пути; город надо брать
	return sb.kind != "city" and (o < 0 or at_war(owner, o))


func path_hours(path: Array, from: int, regs: Dictionary = {}) -> float:
	var h := 0.0
	var prev := from
	for s in path:
		h += edge_hours(prev, s, regs)
		prev = s
	return h


func order_move(a: Dictionary, dest: int, append := false) -> Dictionary:
	var start: int = a.at
	if append and a.path.size() > 0:
		start = a.path[a.path.size() - 1]
	var path := find_path(a.owner, start, dest, a.regs)
	if path.is_empty():
		var o: int = w["provinces"][w["subs"][dest].region].owner
		if o >= 0 and o != a.owner and not at_war(a.owner, o) and not allied(a.owner, o):
			return {"ok": false, "why": "С этой страной нет войны. Сначала объявите войну в «Дипломатии»."}
		return {"ok": false, "why": "Туда не пройти по суше."}
	if int(a.get("siege", -1)) >= 0:
		end_siege(int(a.siege), "Осада снята: войско ушло.")
	if append and a.path.size() > 0:
		a.path.append_array(path)
	else:
		a.path = path
		a.prog = 0.0
		a.edge = edge_hours(a.at, path[0], a.regs)
	if a.stance == "hold" or a.stance == "defensive":
		a.stance = "cautious"
	a.join = -1
	return {"ok": true, "hours": path_hours(a.path, a.at, a.regs)}


func hour() -> void:
	_move_armies()
	if game.hour == 0:
		_day()
	update_vis()
	# Военный ИИ разнесён по часам: одна страна за раз, без рывка в начале месяца
	_hour_n += 1
	if _hour_n % 40 == 0:
		var ids: Array = []
		for n in w["nations"]:
			if n.alive and n.id != game.player:
				ids.append(n.id)
		if ids.size() > 0:
			_ai_turn = (_ai_turn + 1) % ids.size()
			_ai_military(ids[_ai_turn])


var _hour_n := 0
var _ai_turn := 0


func _move_armies() -> void:
	for a in w["armies"].duplicate():
		if a.path.is_empty() or not w["armies"].has(a):
			continue
		a.prog += 1.0
		if a.prog >= a.edge:
			var nxt: int = a.path.pop_front()
			a.prev = a.at
			a.via_lake = is_lake_edge(a.at, nxt)
			a.at = nxt
			a.prog = 0.0
			_arrive(a, nxt)
			if w["armies"].has(a) and a.path.size() > 0:
				if not can_enter(a.owner, a.path[0]):
					a.path = []
				else:
					a.edge = edge_hours(a.at, a.path[0], a.regs)
			# Дошли: свои войска в одном месте сливаются в одну армию (кроме резерва, наёмников и вассалов)
			if w["armies"].has(a) and a.path.is_empty():
				for b in w["armies"].duplicate():
					if b == a or b.owner != a.owner or b.at != a.at or not b.path.is_empty():
						continue
					var joining: bool = int(a.get("join", -1)) == b.id or int(b.get("join", -1)) == a.id
					if (joining or (not a.reserve and not b.reserve)) and int(a.merc) < 0 and int(b.merc) < 0 and int(a.levy) < 0 and int(b.levy) < 0:
						if b.units > a.units:
							_absorb(b, a)
						else:
							_absorb(a, b)
						event.emit("merged", {})
						break


func _arrive(a: Dictionary, sid: int) -> void:
	var sb: Dictionary = w["subs"][sid]
	var p: Dictionary = w["provinces"][sb.region]
	# Враг в поле: бой (отступающее войско старается уйти)
	for f in w["armies"].duplicate():
		if f == a or f.at != sid or not w["armies"].has(f) or not w["armies"].has(a):
			continue
		if at_war(a.owner, f.owner):
			if f.stance == "retreat" and randf() < 0.6:
				var back := retreat_spot(f)
				if back >= 0:
					Military.lose(f.regs, int(f.units * 0.08))
					Military.recount(f)
					f.at = back
					f.path = []
					continue
			_battle(a, f, p)
			if not w["armies"].has(a) or a.at != sid:
				return
	var o: int = p.owner
	if o == a.owner or allied(a.owner, o):
		if sb.occ >= 0 and sb.occ != a.owner and at_war(a.owner, sb.occ):
			sb.occ = -1
			changed_sub.emit(sid)
		return
	if sb.kind != "city":
		if sb.occ != a.owner:
			# Сторожевой пост встречает врага: тысяча воинов остаётся у деревни
			if sb.get("bld", []).has("outpost") and sb.occ < 0:
				a.units -= 1
				if a.units <= 0:
					w["armies"].erase(a)
					return
			sb.occ = a.owner
			_bdirty = true
			# Занятая деревня разорена: дома горят, потом их отстраивают
			sb.ruin = 1.0
			changed_sub.emit(sid)
		return
	# Город: без стен — штурм сразу, за стенами — осада
	if int(p.fort) > 0 or int(p.get("castle", 0)) > 0:
		start_siege(a, p)
	else:
		_do_assault(a, p, {})


func _battle(a: Dictionary, f: Dictionary, p: Dictionary) -> void:
	var rep := Military.field_battle(self, a, f, p)
	var won_owner: int = rep.winner
	var lost_owner: int = rep.loser
	add_log("Битва у %s. Победитель: %s. Проигравший: %s." % [rep.place, nation(won_owner).name, nation(lost_owner).name], "war", [a.owner, f.owner])
	_war_point(won_owner, lost_owner, 2)
	_strain(lost_owner, won_owner, p)
	_report(rep)
	event.emit("battle", {"sub": a.at, "mine": rep.sides[0].owner == game.player or rep.sides[1].owner == game.player, "won_by": won_owner})


func _report(rep: Dictionary) -> void:
	w["reports"].append(rep)
	if w["reports"].size() > 40:
		w["reports"] = w["reports"].slice(w["reports"].size() - 40)
	if int(rep.sides[0].owner) == game.player or int(rep.sides[1].owner) == game.player:
		event.emit("report", rep)


# ---------- Осады ----------

func start_siege(a: Dictionary, p: Dictionary) -> void:
	var k := str(p.id)
	a.path = []
	if w["sieges"].has(k):
		var s: Dictionary = w["sieges"][k]
		if int(s.owner) == int(a.owner) or allied(int(s.owner), a.owner):
			if not s.armies.has(a.id):
				s.armies.append(a.id)
			a.siege = p.id
		return
	var fm := food_max(p)
	var s2 := {"pid": p.id, "owner": a.owner, "armies": [a.id], "days": 0, "food": float(p.get("food", fm)), "food_max": fm,
		"equip": {"ram": 0, "tower": 0, "catapult": 0, "trebuchet": 0}, "build": ""}
	w["sieges"][k] = s2
	a.siege = p.id
	var name_def: String = nation(p.owner).name if p.owner >= 0 else "вольные племена"
	add_log("%s осаждает %s (%s)." % [nation(a.owner).name, p.name, name_def], "war", [a.owner, p.owner])
	if p.owner == game.player or a.owner == game.player:
		event.emit("toast", {"text": "Началась осада %s." % p.name})


func siege_of(pid: int) -> Dictionary:
	return w["sieges"].get(str(pid), {})


func siege_armies(s: Dictionary) -> Array:
	var out: Array = []
	for aid in s.armies:
		var a := army_by_id(int(aid))
		if not a.is_empty():
			out.append(a)
	return out


func end_siege(pid: int, why: String) -> void:
	var k := str(pid)
	if not w["sieges"].has(k):
		return
	var s: Dictionary = w["sieges"][k]
	for a in siege_armies(s):
		a.siege = -1
	w["provinces"][pid].food = float(s.food)
	w["sieges"].erase(k)
	if why != "" and (int(s.owner) == game.player or w["provinces"][pid].owner == game.player):
		event.emit("toast", {"text": why})


## Строить осадную машину (нужны инженеры, иначе вчетверо медленнее)
func siege_build(pid: int, equip: String) -> Dictionary:
	var s := siege_of(pid)
	if s.is_empty():
		return {"ok": false, "why": "Осады нет."}
	s.build = equip
	return {"ok": true}


func siege_assault(pid: int) -> Dictionary:
	var s := siege_of(pid)
	if s.is_empty():
		return {"ok": false, "why": "Осады нет."}
	var arm := siege_armies(s)
	if arm.is_empty():
		return {"ok": false, "why": "Нет войск у стен."}
	arm.sort_custom(func(x, y): return x.units > y.units)
	var a: Dictionary = arm[0]
	for b in arm.slice(1):
		if b.owner == a.owner and int(b.merc) < 0 and int(b.levy) < 0 and int(a.merc) < 0 and int(a.levy) < 0:
			_absorb(a, b)
	_do_assault(a, w["provinces"][pid], s)
	return {"ok": true}


## Предложить сдаться: гарнизон соглашается, если еда кончается или силы неравны
func siege_offer(pid: int) -> Dictionary:
	var s := siege_of(pid)
	var p: Dictionary = w["provinces"][pid]
	if s.is_empty():
		return {"ok": false, "why": "Осады нет."}
	var besiegers := 0
	for a in siege_armies(s):
		besiegers += a.units
	var food_share := float(s.food) / maxf(1, float(s.food_max))
	var ratio := float(besiegers) / maxf(1, p.army)
	var chance := (1.0 - food_share) * 0.7 + clampf((ratio - 2.0) * 0.1, 0, 0.4)
	if randf() < chance:
		_capitulate(p, s)
		return {"ok": true, "why": "Гарнизон сдался."}
	return {"ok": false, "why": "Комендант отказался сдаваться: еды у них ещё на %d дн." % int(s.food)}


func _capitulate(p: Dictionary, s: Dictionary) -> void:
	var by: int = s.owner
	var o: int = p.owner
	end_siege(p.id, "")
	capture(p.id, by)
	add_log("%s сдаётся после осады. Город взяла %s." % [p.name, nation(by).name], "war" if o >= 0 else "expand", [by, o])
	if o >= 0:
		_war_point(by, o, 5)
	event.emit("captured", {"pid": p.id, "by": by, "from": o})


func _do_assault(a: Dictionary, p: Dictionary, s: Dictionary) -> void:
	var o: int = p.owner
	if not p.has("regs"):
		p.regs = {}
	var rep := Military.assault(self, a, p, s)
	_report(rep)
	var name_def: String = nation(o).name if o >= 0 else "вольные племена"
	if rep.outcome == "captured":
		if not s.is_empty():
			end_siege(p.id, "")
		capture(p.id, a.owner)
		add_log("%s берёт штурмом %s (%s)." % [nation(a.owner).name, p.name, name_def], "war" if o >= 0 else "expand", [a.owner, o])
		if o >= 0:
			_war_point(a.owner, o, 5)
			_strain(o, a.owner, p)
		event.emit("captured", {"pid": p.id, "by": a.owner, "from": o})
	else:
		if a.units <= 0 or a.morale < 15:
			remove_army(a)
		elif s.is_empty():
			var back := retreat_spot(a)
			if back >= 0:
				a.at = back
			else:
				remove_army(a)
		if o >= 0:
			add_log("%s отбивает штурм %s (напала %s)." % [name_def, p.name, nation(a.owner).name], "war", [a.owner, o])
			_war_point(o, a.owner, 2)
			_strain(a.owner, o, p)
		event.emit("repelled", {"pid": p.id, "att": a.owner, "def": o})


func _siege_day() -> void:
	for k in w["sieges"].keys():
		var s: Dictionary = w["sieges"][k]
		var p: Dictionary = w["provinces"][int(s.pid)]
		var arm := siege_armies(s)
		if arm.is_empty() or (p.owner >= 0 and not at_war(int(s.owner), p.owner) and p.owner != -1):
			end_siege(int(s.pid), "Осада %s снята." % p.name)
			continue
		s.days = int(s.days) + 1
		# Блокада: гарнизон ест запасы
		s.food = maxf(0, float(s.food) - (1.0 + p.army * 0.02))
		# Осадные машины
		if String(s.build) != "":
			var eng := 0
			var g_bonus := 0
			for a in arm:
				eng += int(a.regs.get("engineers", 0))
				g_bonus = maxi(g_bonus, Military.gen_skill(general_by_id(int(a.gen)), "siege"))
			var rate := (1.0 if eng > 0 else 0.25) * (1.0 + mini(eng, 5) * 0.2) * (1.0 + g_bonus * 0.25)
			s.equip[s.build] = float(s.equip[s.build]) + rate
			if float(s.equip[s.build]) >= float(Military.SIEGE_EQUIP[s.build]["days"]):
				if int(s.owner) == game.player:
					event.emit("toast", {"text": "%s у стен %s готова." % [Military.SIEGE_EQUIP[s.build]["name"], p.name]})
				s.build = ""
		# Голод: гарнизон сдаётся
		if float(s.food) <= 0:
			if p.army > 0 and randf() < 0.5:
				Military.lose(p.regs, maxi(1, int(p.army * 0.1)))
				Military.recount_p(p)
			if p.army <= 0 or randf() < 0.35:
				_capitulate(p, s)
				continue
		# ИИ решает: штурм, если машины готовы или сил намного больше
		var owner: int = s.owner
		if owner != game.player:
			var ready := 0
			for e in s.equip:
				if float(s.equip[e]) >= float(Military.SIEGE_EQUIP[e]["days"]):
					ready += 1
			var besiegers := 0
			for a in arm:
				besiegers += a.units
			if (ready >= 1 and besiegers > p.army * 1.6) or besiegers > p.army * 4 or (s.days > 20 and randf() < 0.1):
				siege_assault(int(s.pid))
			elif String(s.build) == "":
				for e in ["ram", "catapult", "tower", "trebuchet"]:
					if float(s.equip[e]) < float(Military.SIEGE_EQUIP[e]["days"]):
						s.build = e
						break


# ---------- Снабжение, мораль ----------

func _day() -> void:
	_siege_day()
	var winter = game.month == 11 or game.month <= 1
	for a in w["armies"].duplicate():
		if not w["armies"].has(a):
			continue
		var sb: Dictionary = w["subs"][a.at]
		var p: Dictionary = w["provinces"][sb.region]
		var o: int = p.owner
		var gen := general_by_id(int(a.gen))
		var need := 0.0
		for k in a.regs:
			need += float(a.regs[k]) * float(Military.UNITS[k]["supply"])
		var home: bool = o == a.owner or allied(a.owner, o)
		if home:
			var depot := 14.0 if p.get("castle", 0) > 0 else 9.0
			a.supply = minf(100, float(a.supply) + depot)
			if float(a.supply) > 50 and a.morale < float(_morale_cap(a)):
				a.morale = minf(_morale_cap(a), float(a.morale) + 2.5)
		else:
			# Чужая земля: войско тратит запасы и кормится грабежом
			var drain := (3.0 + need * 0.03) * (1.4 if winter else 1.0) * (1.0 - Military.gen_skill(gen, "supply") * 0.12)
			var forage := 0.0
			if a.stance != "hold":
				forage = minf(drain * 0.6, p.pop / 20000.0)
				p.pop = maxi(200, int(p.pop * 0.996))
				if p.dev > 1 and randf() < 0.004:
					p.dev -= 1
			a.supply = clampf(float(a.supply) - drain + forage, 0, 100)
		if float(a.supply) <= 0:
			var lost := maxi(1, int(a.units * 0.012))
			Military.lose(a.regs, lost)
			Military.recount(a)
			a.morale = maxf(0, float(a.morale) - 3)
			if a.units <= 0:
				remove_army(a)
				continue
		elif float(a.supply) < 25:
			a.morale = maxf(0, float(a.morale) - 1)


func _morale_cap(a: Dictionary) -> float:
	var m := 0.0
	var t := 0
	for k in a.regs:
		m += float(Military.UNITS[k]["morale"]) * a.regs[k]
		t += a.regs[k]
	var base := m / maxf(1, t)
	var g := general_by_id(int(a.gen))
	if not g.is_empty():
		base += 5 + int(g.level) * 3
	return clampf(base + 20, 30, 100)


# ---------- Наёмники ----------

func _merc_company() -> Dictionary:
	var size := randi_range(4, 14)
	var exp := randf_range(20, 80)
	var rep := clampi(int(exp / 20) + randi_range(0, 2), 1, 5)
	var regs := {"mercs": size}
	if randf() < 0.4:
		regs["archers"] = randi_range(1, 4)
	if randf() < 0.3:
		regs["light_cav"] = randi_range(1, 3)
	var tot := Military.total(regs)
	var used: Array = w["mercs"].map(func(m): return m.name)
	var name: String = Military.MERC_NAMES.pick_random()
	for _t in 10:
		if not used.has(name):
			break
		name = Military.MERC_NAMES.pick_random()
	return {"id": w["next_merc"], "name": name, "regs": regs, "units": tot, "exp": exp, "rep": rep,
		"hire": round(tot * (14.0 + rep * 6.0)), "monthly": round(tot * (1.2 + rep * 0.35) * 10) / 10.0,
		"months": randi_range(12, 30), "loyalty": randi_range(40, 80), "employer": -1, "until": 0, "army": -1}


func _refresh_mercs() -> void:
	var free: Array = w["mercs"].filter(func(m): return int(m.employer) < 0)
	while free.size() < 6:
		var m := _merc_company()
		w["next_merc"] = int(w["next_merc"]) + 1
		w["mercs"].append(m)
		free.append(m)


func hire_mercs(id: int, mid: int) -> Dictionary:
	var m: Dictionary = {}
	for x in w["mercs"]:
		if int(x.id) == mid:
			m = x
	if m.is_empty() or int(m.employer) >= 0:
		return {"ok": false, "why": "Эта рота уже служит другим."}
	var n := nation(id)
	if n.gold < float(m.hire):
		return {"ok": false, "why": "Не хватает монет."}
	var cap: int = n.capital
	if cap < 0:
		return {"ok": false, "why": "Нет столицы."}
	n.gold -= float(m.hire)
	m.employer = id
	m.until = int(w["turn"]) + int(m.months)
	var a := Military.new_army(self, id, m.regs.duplicate(), w["provinces"][cap].city)
	a.merc = m.id
	a.exp = m.exp
	a.morale = 85.0
	a.stance = "aggressive"
	m.army = a.id
	add_log("%s нанимает наёмников: «%s» (%d тыс.)." % [n.name, m.name, int(m.units)], "war", [id])
	return {"ok": true, "army": a}


func renew_mercs(mid: int) -> Dictionary:
	for m in w["mercs"]:
		if int(m.id) == mid and int(m.employer) >= 0:
			var n := nation(int(m.employer))
			var cost := float(m.hire) * 0.4
			if n.gold < cost:
				return {"ok": false, "why": "Не хватает монет."}
			n.gold -= cost
			m.until = int(m.until) + 12
			return {"ok": true}
	return {"ok": false, "why": "Нет такого договора."}


func merc_of(a: Dictionary) -> Dictionary:
	if int(a.get("merc", -1)) < 0:
		return {}
	for m in w["mercs"]:
		if int(m.id) == int(a.merc):
			return m
	return {}


func _mercs_month() -> void:
	for m in w["mercs"].duplicate():
		if int(m.employer) < 0:
			continue
		var n := nation(int(m.employer))
		var a := army_by_id(int(m.army))
		if a.is_empty() or not n.get("alive", false):
			# Рота разбита или наниматель пал: остатки уходят на рынок
			m.employer = -1
			m.army = -1
			if a.is_empty():
				w["mercs"].erase(m)
			continue
		if n.gold < 0:
			m.loyalty = int(m.loyalty) - 15
		if int(w["turn"]) >= int(m.until) or int(m.loyalty) <= 0:
			var why := "Договор кончился" if int(m.loyalty) > 0 else "Им не платили"
			m.regs = a.regs.duplicate()
			m.units = a.units
			m.exp = a.exp
			remove_army(a)
			m.employer = -1
			m.army = -1
			add_log("Наёмники «%s» уходят от %s. %s." % [m.name, n.name, why], "war", [n.id])
			if n.id == game.player:
				event.emit("toast", {"text": "Наёмники «%s» ушли: %s." % [m.name, why.to_lower()]})
	if game.month == 0:
		_refresh_mercs()


# ---------- Вассалы ----------

func _make_vassals() -> void:
	for n in w["nations"]:
		var own := provinces_of(n.id).filter(func(p): return p.id != n.capital)
		own.shuffle()
		var k := mini(3, own.size() / 2)
		for i in k:
			var regs_list: Array = [own[i].id]
			if own.size() > k + i:
				regs_list.append(own[k + i].id)
			_add_vassal(n.id, regs_list)


func _add_vassal(liege: int, regions: Array) -> Dictionary:
	var dev := 0
	for pid in regions:
		dev += int(w["provinces"][pid].dev)
	var v := {"id": w["next_vassal"], "liege": liege, "name": Military.VASSAL_TITLES.pick_random() + " " + Sim.person(),
		"regions": regions, "loyalty": randi_range(45, 80), "levy": maxi(3, dev * 2), "service": randi_range(4, 8),
		"ready": 0, "army": -1, "until": 0}
	w["next_vassal"] = int(w["next_vassal"]) + 1
	w["vassals"].append(v)
	return v


func vassals_of(id: int) -> Array:
	return w["vassals"].filter(func(v): return int(v.liege) == id)


func vassal_of_region(pid: int) -> Dictionary:
	for v in w["vassals"]:
		if v.regions.has(pid):
			return v
	return {}


## Созвать вассала на войну: согласие зависит от верности
func call_vassal(id: int, vid: int) -> Dictionary:
	var v: Dictionary = {}
	for x in w["vassals"]:
		if int(x.id) == vid and int(x.liege) == id:
			v = x
	if v.is_empty():
		return {"ok": false, "why": "Нет такого вассала."}
	if int(v.army) >= 0:
		return {"ok": false, "why": "Его войско уже служит вам."}
	if int(v.ready) > int(w["turn"]):
		return {"ok": false, "why": "Он ещё не собрал людей после прошлой службы: %d мес." % (int(v.ready) - int(w["turn"]))}
	var regions: Array = v.regions.filter(func(pid): return w["provinces"][pid].owner == id)
	if regions.is_empty():
		return {"ok": false, "why": "Его земли сейчас не ваши."}
	var chance := 0.35 + float(v.loyalty) / 100.0 * 0.65
	if enemies_of(id).is_empty():
		chance -= 0.25
	v.loyalty = maxi(0, int(v.loyalty) - 6)
	if randf() > chance:
		add_log("%s отказался вести войско сюзерену (%s)." % [v.name, nation(id).name], "bad", [id])
		return {"ok": false, "why": "%s отказался: его верность %d. Подарок или долгий мир её поднимут." % [v.name, int(v.loyalty)]}
	var p0: Dictionary = w["provinces"][regions[0]]
	var n: int = int(v.levy)
	var regs := {"militia": int(n * 0.45), "spearmen": int(n * 0.3), "archers": int(n * 0.15)}
	if has_res(id, "horses") and has_res(id, "iron"):
		regs["knights"] = maxi(1, int(n * 0.1))
	else:
		regs["spearmen"] += maxi(1, int(n * 0.1))
	var a := Military.new_army(self, id, regs, p0.city)
	a.levy = v.id
	a.stance = "cautious"
	v.army = a.id
	v.until = int(w["turn"]) + int(v.service)
	return {"ok": true, "army": a, "why": "%s привёл %d тыс. воинов на %d мес." % [v.name, Military.total(regs), int(v.service)]}


func vassal_gift(id: int, vid: int) -> Dictionary:
	if nation(id).gold < 40:
		return {"ok": false, "why": "Не хватает монет."}
	for v in w["vassals"]:
		if int(v.id) == vid:
			nation(id).gold -= 40
			v.loyalty = mini(100, int(v.loyalty) + 12)
			return {"ok": true}
	return {"ok": false, "why": "Нет такого вассала."}


func release_levy(vid: int) -> void:
	for v in w["vassals"]:
		if int(v.id) == vid and int(v.army) >= 0:
			var a := army_by_id(int(v.army))
			if not a.is_empty():
				remove_army(a)
			v.army = -1
			v.ready = int(w["turn"]) + 6
			v.loyalty = mini(100, int(v.loyalty) + 4)


func vassal_by_id(vid: int) -> Dictionary:
	for v in w["vassals"]:
		if int(v.id) == vid:
			return v
	return {}


func _vassals_month() -> void:
	for v in w["vassals"].duplicate():
		var n := nation(int(v.liege))
		var regions: Array = v.regions.filter(func(pid): return w["provinces"][pid].owner == int(v.liege))
		if regions.is_empty() or not n.get("alive", false):
			if int(v.army) >= 0:
				var a0 := army_by_id(int(v.army))
				if not a0.is_empty():
					remove_army(a0)
			w["vassals"].erase(v)
			continue
		if int(v.army) >= 0:
			var a := army_by_id(int(v.army))
			if a.is_empty():
				v.army = -1
				v.ready = int(w["turn"]) + 12
				v.loyalty = maxi(0, int(v.loyalty) - 8)
			elif int(w["turn"]) >= int(v.until):
				remove_army(a)
				v.army = -1
				v.ready = int(w["turn"]) + 6
				if int(v.liege) == game.player:
					event.emit("toast", {"text": "%s закончил службу и увёл войско домой." % v.name})
		# Верность: мир поднимает, долгая война и усталость опускают
		var d := 1 if enemies_of(int(v.liege)).is_empty() else -1
		if float(n.weary) > 50:
			d -= 1
		if float(n.stability) > 70:
			d += 1
		v.loyalty = clampi(int(v.loyalty) + (d if randf() < 0.5 else 0), 0, 100)
		# ИИ зовёт вассалов на войну
		if int(v.liege) != game.player and int(v.army) < 0 and not enemies_of(int(v.liege)).is_empty() and randf() < 0.3:
			var r := call_vassal(int(v.liege), int(v.id))
			if r.ok:
				_ai_send(r.army)


func _ai_send(a: Dictionary) -> void:
	var targets: Array = []
	for p in w["provinces"]:
		if at_war(a.owner, p.owner):
			targets.append(p)
	var best := _nearest_target(a.at, targets, a.units)
	if best >= 0:
		order_move(a, best)


## Части земель управляют вассалы: они оставляют себе треть дохода
func vassal_share(pid: int) -> float:
	return 0.7 if not vassal_of_region(pid).is_empty() else 1.0


func _generals_month() -> void:
	for g in w["generals"].duplicate():
		var n := nation(int(g.owner))
		if n.is_empty() or not n.alive:
			w["generals"].erase(g)
			continue
		# Без дела и без жалованья верность падает
		var d := 0
		if n.gold < 0:
			d -= 4
		if int(g.army) < 0 and not enemies_of(int(g.owner)).is_empty():
			d -= 1
		if float(n.stability) > 60:
			d += 1
		g.loyalty = clampi(int(g.loyalty) + d, 0, 100)
		if int(g.loyalty) <= 5 and randf() < 0.3:
			add_log("%s: полководец %s покинул службу." % [n.name, g.name], "bad", [n.id])
			if int(g.owner) == game.player:
				event.emit("toast", {"text": "Полководец %s ушёл со службы: его верность упала." % g.name})
			kill_general(g)


# ---------- Цена войны ----------

func _war_point(winner: int, loser: int, pts: int) -> void:
	var k := key(winner, loser)
	if not w["wars"].has(k):
		return
	var war: Dictionary = w["wars"][k]
	war["s%d" % winner] = int(war.get("s%d" % winner, 0)) + pts


## Счёт войны для a против b: больше нуля — a побеждает
func war_score(a: int, b: int) -> int:
	var war: Dictionary = w["wars"].get(key(a, b), {})
	return int(war.get("s%d" % a, 0)) - int(war.get("s%d" % b, 0))


func capture(pid: int, new_owner: int) -> void:
	_bdirty = true
	var p: Dictionary = w["provinces"][pid]
	var old: int = p.owner
	_deed(new_owner, "conq", p.name)
	# Взятый город разрушен, вокруг разорены посёлки
	for sid0 in p.subs:
		var s0: Dictionary = w["subs"][sid0]
		s0.ruin = maxf(float(s0.get("ruin", 0.0)), 1.0 if s0.kind == "city" else 0.6)
	if old >= 0 and new_owner >= 0 and old != new_owner:
		_plunder(old, new_owner, p)
	p.owner = new_owner
	p.regs = {}
	p.army = 0
	p.build = null
	p.dev = maxi(1, p.dev - (1 if p.dev > 2 else 0))
	if p.fort > 0:
		p.fort -= 1
	p.food = float(food_max(p)) * 0.3
	end_siege(pid, "")
	for sid in p.subs:
		w["subs"][sid].occ = -1
	# Захваченная земля вассала уходит от него
	var v := vassal_of_region(pid)
	if not v.is_empty():
		v.regions.erase(pid)
	changed_owner.emit(pid)
	if old >= 0:
		var on := nation(old)
		if on.capital == pid:
			var rest := provinces_of(old)
			if rest.is_empty():
				on.alive = false
				_on_fall(old, new_owner)
			else:
				rest.sort_custom(func(x, y): return x.dev > y.dev)
				on.capital = rest[0].id
				on.stability = maxf(0, on.stability - 15)
		elif provinces_of(old).is_empty():
			on.alive = false
			_on_fall(old, new_owner)


func _on_fall(id: int, by: int) -> void:
	add_log("%s пала. Её земли взяла %s." % [nation(id).name, nation(by).name], "war", [id, by])
	var bi := bloc_of(id)
	if bi >= 0:
		w["blocs"][bi].members.erase(id)
		_bloc_check(bi)
	for k in w["wars"].keys():
		var pr: PackedStringArray = k.split("|")
		if int(pr[0]) == id or int(pr[1]) == id:
			w["wars"].erase(k)
	for d in ["allies", "trades", "naps"]:
		for k in w[d].keys():
			var pr: PackedStringArray = k.split("|")
			if int(pr[0]) == id or int(pr[1]) == id:
				w[d].erase(k)
	for a in w["armies"].duplicate():
		if a.owner == id:
			remove_army(a)
	for g in w["generals"].duplicate():
		if int(g.owner) == id:
			w["generals"].erase(g)
	event.emit("fallen", {"id": id, "by": by})


func _strain(loser: int, winner: int, p: Dictionary) -> void:
	if loser >= 0:
		var L := nation(loser)
		L.weary = minf(100.0, float(L.weary) + 3.0)
	if winner >= 0:
		var W2 := nation(winner)
		W2.weary = minf(100.0, float(W2.weary) + 0.7)
	p.pop = maxi(200, int(p.pop * 0.95))


# ---------- Дипломатия ----------

func can_declare(a: int, b: int) -> Dictionary:
	if at_war(a, b):
		return {"ok": false, "why": "Вы уже воюете."}
	if allied(a, b):
		return {"ok": false, "why": "Это ваш союзник: сначала разорвите союз."}
	if nap_left(a, b) > 0:
		return {"ok": false, "why": "Действует пакт о ненападении ещё %d мес." % nap_left(a, b)}
	if truce_left(a, b) > 0:
		return {"ok": false, "why": "Действует перемирие ещё %d мес." % truce_left(a, b)}
	return {"ok": true}


func declare_war(a: int, b: int) -> Dictionary:
	var c := can_declare(a, b)
	if not c.ok:
		return c
	_start_war(a, b)
	add_rel(a, b, -40)
	_deed(a, "wars", nation(b).base)
	_deed(b, "wars", nation(a).base)
	add_log("Новая война: нападает %s%s. Противник: %s%s." % [nation(a).name, _bloc_tag(a), nation(b).name, _bloc_tag(b)], "war", [a, b])
	# Союзники защитника вступают
	for al in allies_of(b):
		if al.id != a and not at_war(al.id, a) and not allied(al.id, a):
			_start_war(al.id, a)
			_deed(al.id, "wars", nation(a).base)
			var bi := bloc_of(al.id)
			var why := "по союзу «%s»" % w["blocs"][bi].name if bi >= 0 and bi == bloc_of(b) else "как союзник"
			add_log("%s вступает в войну %s. Защищает: %s." % [al.name, why, nation(b).name], "war", [al.id, a])
	# Другие страны недовольны агрессором
	for n in w["nations"]:
		if n.alive and n.id != a and n.id != b:
			add_rel(n.id, a, -5)
	return {"ok": true}


func _start_war(a: int, b: int) -> void:
	w["wars"][key(a, b)] = {"start": w["turn"]}
	w["trades"].erase(key(a, b))


func make_peace(a: int, b: int) -> void:
	_last_peace_score = war_score(a, b)
	w["wars"].erase(key(a, b))
	_deed(a, "peace", 0)
	_deed(b, "peace", 0)
	w["truces"][key(a, b)] = int(w["turn"]) + TRUCE_MONTHS
	for sb in w["subs"]:
		if sb.occ >= 0:
			var o: int = w["provinces"][sb.region].owner
			if (sb.occ == a and o == b) or (sb.occ == b and o == a):
				sb.occ = -1
				changed_sub.emit(sb.id)
	add_log("%s и %s заключили мир." % [nation(a).name, nation(b).name], "peace", [a, b])
	_reparations(a, b)


func peace_price(a: int, b: int) -> float:
	return maxf(50.0, round(economy(b).get("income", 100.0) * 0.5 + strength(b) * 3.0))


## Ответ страны-ИИ b на предложение страны a
func ai_answer(kind: String, b: int, a: int) -> Dictionary:
	var B := nation(b)
	var r := rel(a, b)
	match kind:
		"peace":
			var score := war_score(b, a)
			var months: int = int(w["turn"]) - int(w["wars"].get(key(a, b), {}).get("start", w["turn"]))
			if score < -6:
				return {"yes": true, "why": "Они проигрывают и рады миру."}
			if float(B.weary) > 55:
				return {"yes": true, "why": "Их народ устал от войны."}
			if months > 48 + int(B.aggr * 60):
				return {"yes": true, "why": "Они устали от долгой войны."}
			if score > 6:
				return {"yes": false, "why": "Они побеждают и хотят продолжать."}
			if months < 12:
				return {"yes": false, "why": "Война только началась."}
			return {"yes": randf() < 0.4 + B.caution * 0.3, "why": "Они подумали над миром."}
		"alliance":
			if allies_of(b).size() >= 5:
				return {"yes": false, "why": "У них уже пять союзников."}
			if r >= 45:
				return {"yes": true, "why": "Они доверяют вам."}
			return {"yes": false, "why": "Отношения пока недостаточно тёплые (нужно от +45)."}
		"nap":
			if r >= 5:
				return {"yes": true, "why": "Им тоже нужен покой."}
			return {"yes": false, "why": "Они вам не доверяют."}
		"trade":
			if r >= -5:
				return {"yes": true, "why": "Купцам выгодно."}
			return {"yes": false, "why": "Отношения слишком плохие для торговли."}
	return {"yes": false, "why": ""}


func propose(kind: String, a: int, b: int) -> Dictionary:
	if kind == "peace" and not at_war(a, b):
		return {"ok": false, "why": "Войны нет."}
	if kind != "peace" and at_war(a, b):
		return {"ok": false, "why": "Идёт война: сейчас возможен только мир."}
	var ans: Dictionary
	if b == game.player:
		w["pending"].append({"type": kind, "from": a})
		return {"ok": true, "pending": true}
	ans = ai_answer(kind, b, a)
	if ans.yes:
		_accept(kind, a, b)
	else:
		add_rel(a, b, -2)
	return {"ok": ans.yes, "why": ans.why}


func _accept(kind: String, a: int, b: int) -> void:
	match kind:
		"peace":
			make_peace(a, b)
		"alliance":
			w["allies"][key(a, b)] = true
			add_rel(a, b, 15)
			_bloc_join(a, b)
		"nap":
			w["naps"][key(a, b)] = int(w["turn"]) + NAP_MONTHS
			add_rel(a, b, 5)
			add_log("%s и %s подписали пакт о ненападении." % [nation(a).name, nation(b).name], "dip", [a, b])
		"trade":
			w["trades"][key(a, b)] = true
			add_rel(a, b, 5)
			add_log("%s и %s заключили торговый договор." % [nation(a).name, nation(b).name], "dip", [a, b])


func answer_pending(i: int, yes: bool) -> void:
	var r: Dictionary = w["pending"][i]
	w["pending"].remove_at(i)
	if not nation(r.from).alive:
		return
	if r.type == "econ_demand":
		var from := int(r.from)
		if yes:
			var g := minf(float(r.get("amount", 0)), maxf(0.0, float(nation(game.player).gold)))
			nation(game.player).gold = float(nation(game.player).gold) - g
			nation(from).gold = float(nation(from).gold) + g
			nation(game.player)["exempt"] = nation(game.player).get("exempt", {})
			nation(game.player).exempt[str(from)] = true
			add_rel(from, game.player, 10)
			add_log("Вы уступили стране %s: заплатили %d монет и сняли пошлины с её купцов." % [nation(from).name, int(g)], "dip", [from, game.player])
		else:
			add_rel(from, game.player, -15)
			if randf() < 0.5:
				set_embargo(from, game.player, true)
			else:
				set_trade_war(from, game.player, true)
		return
	if r.type == "invest":
		if yes:
			_place_investment(int(r.from), game.player, int(r.sub), String(r.bld))
		else:
			nation(r.from).gold = float(nation(r.from).gold) + float(r.get("cost", 0.0))
			add_rel(r.from, game.player, -3)
	elif r.type in ["tribute", "marriage"]:
		_answer_special(r, yes)
	elif yes:
		_accept(r.type, r.from, game.player)
	else:
		add_rel(r.from, game.player, -5)


func peace_with_payment(a: int, b: int) -> Dictionary:
	var price := peace_price(a, b)
	if nation(a).gold < price:
		return {"ok": false, "why": "Не хватает монет."}
	nation(a).gold -= price
	nation(b).gold += price
	make_peace(a, b)
	return {"ok": true}


func gift(a: int, b: int) -> Dictionary:
	if nation(a).gold < GIFT:
		return {"ok": false, "why": "Не хватает монет."}
	nation(a).gold -= GIFT
	nation(b).gold += GIFT
	add_rel(a, b, 12)
	return {"ok": true}


func break_alliance(a: int, b: int) -> void:
	w["allies"].erase(key(a, b))
	add_rel(a, b, -30)
	var bi := bloc_of(a)
	if bi >= 0 and bi == bloc_of(b):
		# Разрыв с членом союза — выход из всего союза
		var bl: Dictionary = w["blocs"][bi]
		for m in bl.members:
			if int(m) != a:
				w["allies"].erase(key(a, int(m)))
		bl.members.erase(a)
		add_log("%s выходит из союза «%s» и разрывает союз с: %s." % [nation(a).name, bl.name, nation(b).name], "dip", [a, b])
		_bloc_check(bi)
	else:
		add_log("%s разрывает союз. Бывший союзник: %s." % [nation(a).name, nation(b).name], "dip", [a, b])


# ---------- Союзы с названиями ----------
const BLOC_EMBLEMS := ["Пакт Белой Розы", "Лига Трёх Корон", "Союз Золотого Колоса", "Братство Серебряной Луны",
	"Пакт Железной Чаши", "Союз Синего Сокола", "Лига Красного Льва", "Пакт Морской Звезды",
	"Союз Солнечного Щита", "Братство Чёрной Ладьи", "Лига Старого Дуба", "Пакт Зелёного Знамени"]
const BLOC_SIDES := {"Северн": "север", "Южн": "юг", "Западн": "запад", "Восточн": "восток", "Срединн": "центр"}


func bloc_of(id: int) -> int:
	var blocs: Array = w.get("blocs", [])
	for i in blocs.size():
		if blocs[i].members.has(id):
			return i
	return -1


func bloc_name(id: int) -> String:
	var bi := bloc_of(id)
	return w["blocs"][bi].name if bi >= 0 else ""


func _bloc_tag(id: int) -> String:
	var bn := bloc_name(id)
	return " («%s»)" % bn if bn != "" else ""


func _new_bloc_name(members: Array) -> String:
	var used := {}
	for b in w["blocs"]:
		used[b.name] = true
	var sx := 0.0
	var sy := 0.0
	for m in members:
		var c: Dictionary = w["provinces"][nation(m).capital]
		sx += c.x
		sy += c.y
	var fx: float = sx / members.size() / float(w["W"])
	var fy: float = sy / members.size() / float(w["H"])
	var stem := "Срединн"
	if absf(fx - 0.5) > absf(fy - 0.5):
		stem = "Западн" if fx < 0.5 else "Восточн"
	elif absf(fy - 0.5) > 0.12:
		stem = "Северн" if fy < 0.5 else "Южн"
	var options: Array = [stem + "ая лига", stem + "ый союз", stem + "ое братство", stem + "ая стража"]
	options.shuffle()
	var emb: Array = BLOC_EMBLEMS.duplicate()
	emb.shuffle()
	var pool: Array = options + emb if randf() < 0.5 else emb + options
	for nm in pool:
		if not used.has(nm):
			return nm
	return "Союз %d" % (w["blocs"].size() + 1)


func _bloc_join(a: int, b: int) -> void:
	var ba := bloc_of(a)
	var bb := bloc_of(b)
	if ba < 0 and bb < 0:
		var nm := _new_bloc_name([a, b])
		w["blocs"].append({"name": nm, "members": [a, b], "since": game.year})
		_deed(a, "allies", nm)
		_deed(b, "allies", nm)
		add_log("%s и %s заключили союз и назвали его «%s»." % [nation(a).name, nation(b).name, nm], "dip", [a, b])
		return
	if ba >= 0 and bb >= 0:
		add_log("%s («%s») и %s («%s») заключили союз." % [nation(a).name, w["blocs"][ba].name, nation(b).name, w["blocs"][bb].name], "dip", [a, b])
		return
	var bi := ba if ba >= 0 else bb
	var newcomer := b if ba >= 0 else a
	var bl: Dictionary = w["blocs"][bi]
	# Вступающий не должен воевать с членами союза; иначе только союз двоих
	for m in bl.members:
		if at_war(newcomer, int(m)) or bl.members.size() >= 6:
			add_log("%s и %s заключили союз." % [nation(a).name, nation(b).name], "dip", [a, b])
			return
	for m in bl.members:
		w["allies"][key(newcomer, int(m))] = true
	bl.members.append(newcomer)
	_deed(newcomer, "allies", bl.name)
	add_log("%s вступает в союз «%s». Теперь в нём: %s." % [nation(newcomer).name, bl.name, ", ".join(bl.members.map(func(m): return nation(int(m)).base))], "dip", [newcomer])


func _bloc_check(bi: int) -> void:
	var bl: Dictionary = w["blocs"][bi]
	if bl.members.size() < 2:
		add_log("Союз «%s» распался." % bl.name, "dip", bl.members.duplicate())
		w["blocs"].remove_at(bi)


func end_trade(a: int, b: int) -> void:
	w["trades"].erase(key(a, b))
	add_rel(a, b, -10)


# ---------- Месяц и год ----------

func month() -> void:
	w["turn"] = int(w["turn"]) + 1
	_spies_month()
	_mercs_month()
	_vassals_month()
	_generals_month()
	for n in w["nations"]:
		if not n.alive:
			continue
		var eco := economy(n.id)
		n.gold = float(n.gold) + eco.net / 12.0
		_finance_month(n, eco)
		n.manpower = minf(eco.mp_cap, float(n.manpower) + eco.mp_gain / 12.0)
		if n.gold < 0:
			# Казна пуста: часть воинов уходит
			for p in provinces_of(n.id):
				if p.army > 1 and randf() < 0.3:
					Military.lose(p.regs, 1)
					Military.recount_p(p)
	for p in w["provinces"]:
		if p.get("build"):
			p.build.left -= 1
			if p.build.left <= 0:
				_finish_build(p)
		var cap: int = p.dev * 2600 + p.cells * 6 + p.get("farm", 0) * 1500
		if p.pop < cap:
			var fish: bool = p.owner >= 0 and has_res(p.owner, "fish")
			var fed: float = float(nation(p.owner).get("eco_m", {}).get("cover", {}).get("food", 1.0)) if p.owner >= 0 else 1.0
			var gr := (1.004 if fish else 1.002) + (0.001 if fed >= 1.0 else -0.002 * (1.0 - fed))
			if p.owner >= 0:
				var on2 := nation(p.owner)
				gr += 0.0006 * estate_loy01(on2, "peasants") + (0.0005 if on2.get("privileges", {}).has("peasants") else 0.0)
			p.pop = mini(cap, int(p.pop * gr + 5))
		# Вольные племена понемногу собирают воинов
		if p.owner < 0 and p.army < 1 + p.dev and randf() < 0.08:
			Military.add(p.regs, {"militia": 1})
			Military.recount_p(p)
		# Замок: гарнизон понемногу растёт, запасы пополняются, если нет осады
		if p.owner >= 0 and p.get("castle", 0) > 0 and p.army < 4 + p.dev and randf() < 0.3:
			Military.add(p.regs, {"spearmen": 1})
			Military.recount_p(p)
		if not w["sieges"].has(str(p.id)):
			p.food = minf(float(food_max(p)), float(p.get("food", 0)) + 12.0)
	_weary_month()
	_mood_month()
	_estates_month()
	_war_economy_month()
	_stats_month()
	_occupation_cleanup()
	_repair_month()
	_build_month()
	_produce_month()
	_market_month()
	_world_news()
	_ai_chatter()
	var ids: Array = []
	for n in w["nations"]:
		if n.alive and n.id != game.player:
			ids.append(n.id)
	ids.shuffle()
	for id in ids:
		if not nation(id).alive:
			continue
		if (id + game.month) % 2 == 0:
			_ai_economy(id)
		if id % 12 == game.month:
			_ai_diplomacy(id)
	if game.month == 0:
		_year()


## Разрушенное отстраивают: за год город снова целый. Под врагом ремонта нет
func _repair_month() -> void:
	for sb in w["subs"]:
		var r: float = sb.get("ruin", 0.0)
		if r > 0.0 and sb.occ < 0:
			sb.ruin = maxf(0.0, r - 0.085)


## Насколько разорена область: меньше дохода, пока не отстроят
func region_ruin(p: Dictionary) -> float:
	var t := 0.0
	for sid in p.subs:
		t += float(w["subs"][sid].get("ruin", 0.0))
	return t / maxi(1, p.subs.size())


func _year() -> void:
	for n in w["nations"]:
		if n.alive and n.id != game.player and (not n.has("strategy") or randf() < 0.12):
			_pick_strategy(n)
	for n in w["nations"]:
		if not n.alive:
			continue
		var wars := enemies_of(n.id).size()
		var ds := -mini(2, wars) if wars > 0 else 1
		if n.gov == "monarchy" or n.gov == "theocracy":
			ds += 1
		var count := provinces_of(n.id).size()
		if count > 10:
			ds -= int(ceil((count - 10) / 6.0))
		n.stability = clampf(float(n.stability) + ds, 0, 100)
		# Правители стареют и сменяются
		var age: int = game.year - int(n.ruler.born)
		var chance := 0.006 if age < 45 else (age - 40) * 0.007
		if randf() < chance:
			var old: Dictionary = n.ruler
			n.lore.past.append({"name": old.name, "female": old.get("female", false), "from": int(old.since), "to": game.year,
				"text": deeds_text(old), "title": ruler_title(n, old)})
			n.ruler = make_ruler(n, 16, 40)
			var how: String = ["скончался в преклонных годах", "умер во сне"].pick_random() if age >= 60 else \
				["упал с коня на охоте и разбился", "отравлен на пиру", "утонул при переправе через реку", "погиб от руки заговорщиков", "сгорел от лихорадки за три дня"].pick_random()
			if old.get("female", false):
				how = how.replace("скончался", "скончалась").replace("умер", "умерла").replace("упал", "упала").replace("разбился", "разбилась").replace("отравлен", "отравлена").replace("утонул", "утонула").replace("погиб", "погибла").replace("сгорел", "сгорела")
			add_log("%s: %s %s %s в %d %s. Теперь правит %s %s." % [n.name, ruler_title(n, old).to_lower(), old.name, how, age, plural(age, "год", "года", "лет"), ruler_title(n).to_lower(), n.ruler.name], "ruler", [n.id])
			n.stability = maxf(0, n.stability - 5)
	# Отношения со временем
	for a in w["nations"]:
		for b in w["nations"]:
			if a.id < b.id and a.alive and b.alive:
				if trading(a.id, b.id):
					add_rel(a.id, b.id, 2)
				if allied(a.id, b.id):
					add_rel(a.id, b.id, 3)
				if at_war(a.id, b.id):
					add_rel(a.id, b.id, -4)


func _weary_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var wars := enemies_of(n.id).size()
		var before := float(n.weary)
		var v := before
		if wars > 0:
			var occupied := 0
			for p in provinces_of(n.id):
				var f := _occ_frac(p)
				if f > 0:
					occupied += 1
					p.pop = maxi(200, int(p.pop * (1.0 - 0.025 * f)))
					if f >= 0.5 and p.dev > 1 and randf() < 0.05:
						p.dev -= 1
						add_log("Враг разорил %s (%s): сожжены деревни." % [p.name, n.name], "bad", [n.id])
			v += 1.2 + (wars - 1) * 0.8 + occupied * 0.6
		else:
			v -= 3.0
		v = clampf(v, 0, 100)
		n.weary = v
		if v > 30:
			n.stability = maxf(0, n.stability - v / 80.0)
		if v >= 85:
			for a in armies_of(n.id):
				if a.units > 2 and randf() < 0.3:
					a.units -= maxi(1, int(a.units * 0.02))
		for th in [[40, "Народ устал от войны: доход и новобранцы убывают."], [70, "Страна истощена войной. Пора искать мир."], [85, "Народ требует мира! Воины бегут из войск."]]:
			if before < th[0] and v >= th[0]:
				add_log(n.name + ": " + th[1], "bad", [n.id])
				if n.id == game.player:
					event.emit("toast", {"text": th[1]})


func _occ_frac(p: Dictionary) -> float:
	var k := 0
	for sid in p.subs:
		if w["subs"][sid].occ >= 0:
			k += 1
	return float(k) / maxf(1, p.subs.size())


func mood_target(id: int) -> Dictionary:
	var n := nation(id)
	var parts: Array = [["Обычная жизнь", 20]]
	var t := 20.0
	var wars := enemies_of(id).size()
	if wars > 0:
		parts.append(["Войны", -12 * wars])
		t -= 12 * wars
	if float(n.weary) >= 5:
		var v = -round(float(n.weary) * 0.4)
		parts.append(["Усталость от войны", v])
		t += v
	var lux := 0
	for r in RESOURCES:
		if RESOURCES[r]["kind"] == "luxury" and has_res(id, r):
			lux += 1
	if lux > 0:
		parts.append(["Ценные товары (%d)" % lux, mini(25, lux * 5)])
		t += mini(25, lux * 5)
	var tr := partners_of(id).size()
	if tr > 0:
		parts.append(["Торговля", mini(15, tr * 5)])
		t += mini(15, tr * 5)
	else:
		parts.append(["Нет торговли", -10])
		t -= 10
	var st := roundf((float(n.stability) - 50) / 2)
	if st != 0:
		parts.append(["Порядок", st])
		t += st
	var tav: int = bld_count(id).get("tavern", 0)
	if tav > 0:
		parts.append(["Таверны (%d)" % tav, mini(12, tav * 2)])
		t += mini(12, tav * 2)
	var cov: Dictionary = n.get("eco_m", {}).get("cover", {})
	if not cov.is_empty():
		var fc := float(cov.get("food", 1.0))
		if fc < 0.98:
			var v3 := -roundf(15.0 * (1.0 - fc))
			parts.append(["Не хватает еды (%d%%)" % int(fc * 100), v3])
			t += v3
		var bread := float(n.eco_m.get("used", {}).get("bread", 0)) * 2.0 / maxf(1.0, float(n.eco_m.get("pop", 1)) / 10000.0)
		if bread > 0.1:
			var v4 := roundf(minf(1.0, bread) * 6.0)
			parts.append(["Хлеб на столах", v4])
			t += v4
		var cc := float(cov.get("clothes", 0))
		var v5 := roundf(cc * 8.0 - 2.0)
		if v5 != 0:
			parts.append(["Одежда (%d%% нужды)" % int(cc * 100), v5])
			t += v5
		var wc := float(cov.get("wine", 0))
		if wc > 0.05:
			var v6 := roundf(wc * 6.0)
			parts.append(["Вино", v6])
			t += v6
	elif float(n.get("stock", {}).get("grain", 1)) <= 0:
		parts.append(["Нет зерна", -15])
		t -= 15
	var cl := estate_loy01(n, "clergy")
	if absf(cl) > 0.1:
		var vc := roundf(cl * 10.0)
		parts.append(["Духовенство " + ("за вас" if cl > 0 else "против вас"), vc])
		t += vc
	var rv := 0
	for p in provinces_of(id):
		if p.get("revolt"):
			rv += 1
	if rv > 0:
		parts.append(["Мятежи (%d)" % rv, -6 * rv])
		t -= 6 * rv
	if n.get("war_economy", false):
		parts.append(["Военное хозяйство", -8])
		t -= 8
	if not n.get("blockade", []).is_empty():
		parts.append(["Морская блокада", -6])
		t -= 6
	var tk := float(n.get("tax_k", 1.0))
	if absf(tk - 1.0) > 0.01:
		var vt := roundf(-(tk - 1.0) * 40.0)
		parts.append(["Налоги %d%%" % int(round(tk * 100)), vt])
		t += vt
	var iy := infl_year(id)
	if iy > 0.04:
		var vi := -roundf(minf(30.0, (iy - 0.04) * 120.0))
		parts.append(["Цены растут (%d%% за год)" % int(round(iy * 100)), vi])
		t += vi
	if float(n.get("army_k", 1.0)) < 0.95:
		parts.append(["Воинам недоплачивают", -4])
		t -= 4
	var count := provinces_of(id).size()
	if count > 12:
		var v2 = -round((count - 12) * 1.5)
		parts.append(["Большая страна", v2])
		t += v2
	return {"target": clampf(t, -130, 100), "parts": parts}


func _mood_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var tg: float = mood_target(n.id).target
		n.mood = clampf(float(n.mood) + (tg - float(n.mood)) * 0.12, -100, 100)
		if n.mood < -50:
			n.stability = maxf(0, n.stability - 1)


func _occupation_cleanup() -> void:
	for sb in w["subs"]:
		if sb.occ < 0:
			continue
		var o: int = w["provinces"][sb.region].owner
		var occ_alive: bool = nation(sb.occ).get("alive", false)
		if not occ_alive or o == sb.occ or (o >= 0 and not at_war(sb.occ, o)):
			sb.occ = -1
			changed_sub.emit(sb.id)


# ---------- Новости мира ----------

func _world_news() -> void:
	var alive: Array = w["nations"].filter(func(n): return n.alive)
	if alive.is_empty() or randf() > 0.55:
		return
	var n: Dictionary = alive.pick_random()
	var own := provinces_of(n.id)
	if own.is_empty():
		return
	var p: Dictionary = own.pick_random()
	var text := ""
	var kind := "culture"
	match randi() % 13:
		0:
			n.mood = minf(100, n.mood + 6)
			text = "Талантливый %s %s прибыл в город %s (%s). Горожане в восторге." % [["художник", "скульптор", "поэт", "музыкант", "зодчий"].pick_random(), person(), p.name, n.name]
		1:
			p.dev += 1
			text = "Учёный %s из города %s (%s) придумал новый плуг. Край стал богаче." % [person(), p.name, n.name]
		2:
			n.stability = minf(100, n.stability + 4)
			text = "В городе %s (%s) зодчий %s достроил великий храм." % [p.name, n.name, person()]
		3:
			n.mood = minf(100, n.mood + 4)
			text = "%s: в городе %s прошёл большой турнир. Победил рыцарь %s." % [n.name, p.name, person()]
		4:
			var g := randi_range(30, 70)
			n.gold += g
			text = "Близ города %s (%s) нашли богатую жилу. Казна выросла на %d %s." % [p.name, n.name, g, plural(g, "монету", "монеты", "монет")]
			kind = "economy"
		5:
			n.gold += 25
			text = "В город %s (%s) пришёл большой караван купца %s." % [p.name, n.name, person()]
			kind = "economy"
		6, 7:
			p.pop = maxi(200, int(p.pop * 0.9))
			if p.dev > 1 and randf() < 0.4:
				p.dev -= 1
			text = "Большой пожар в городе %s (%s): сгорели целые улицы." % [p.name, n.name]
			kind = "disaster"
		8:
			p.pop = maxi(200, int(p.pop * 0.82))
			n.mood = maxf(-100, n.mood - 8)
			text = "Моровое поветрие в городе %s (%s): болезнь унесла много жизней." % [p.name, n.name]
			kind = "disaster"
		9:
			n.stability = maxf(0, n.stability - 6)
			text = "%s: в городе %s восстали крестьяне, их вожак — %s." % [n.name, p.name, person()]
			kind = "disaster"
		10:
			var others: Array = alive.filter(func(m): return m.id != n.id and not at_war(m.id, n.id))
			if others.is_empty():
				return
			var m: Dictionary = others.pick_random()
			add_rel(n.id, m.id, 20)
			text = "Свадьба: наследник %s %s женился на принцессе из %s. Страны сблизились." % [n.name, person(), m.name]
			kind = "ruler"
		11:
			var en := enemies_of(n.id)
			if en.is_empty():
				return
			n.mood = minf(100, n.mood + 3)
			text = "%s: воин %s прославился в войне с %s." % [n.name, person(), en.pick_random().name]
			kind = "war"
		_:
			if not p.coastal or bld_count(n.id).has("lighthouse"):
				return
			var lost := mini(int(n.gold), randi_range(15, 40))
			n.gold -= lost
			text = "Пираты напали на побережье у %s (%s) и унесли %d %s." % [p.name, n.name, lost, plural(lost, "монету", "монеты", "монет")]
			kind = "disaster"
	add_log(text, kind, [n.id])
	if n.id == game.player:
		event.emit("toast", {"text": text})


# ---------- Страны говорят друг с другом ----------

const INSULTS := ["трусливым шакалом", "пастухом без стада", "жадным менялой", "королём болот", "соломенным львом",
	"сыном конюха", "хозяином пустой казны", "воином, что не видел меча", "старой лисой", "правителем трёх курятников"]


func _lord(n: Dictionary) -> String:
	return "%s %s (%s)" % [ruler_title(n).to_lower(), n.ruler.name, n.name]


## Глагол в роде правителя: «прислал» или «прислала»
func _v(n: Dictionary, m: String, f: String) -> String:
	return f if n.get("ruler", {}).get("female", false) else m


## Каждый месяц пара разговоров между странами: дары, пиры, обиды, дань, договоры
func _ai_chatter() -> void:
	var alive: Array = w["nations"].filter(func(n): return n.alive and n.has("ruler"))
	if alive.size() < 2:
		return
	var talks := randi_range(1, 3)
	for t in talks:
		var a: Dictionary = alive.pick_random()
		if a.id == game.player:
			continue
		var others: Array = alive.filter(func(m): return m.id != a.id and not at_war(a.id, m.id))
		if others.is_empty():
			continue
		var b: Dictionary = others.pick_random()
		if b.id == game.player:
			if randf() < 0.5:
				_talk_to_player(a, b)
			continue
		var r := rel(a.id, b.id)
		if r >= 20:
			_talk_friendly(a, b)
		elif r <= -10:
			_talk_hostile(a, b)
		elif randf() < 0.55:
			_talk_friendly(a, b)
		else:
			_talk_hostile(a, b)


func _talk_friendly(a: Dictionary, b: Dictionary) -> void:
	var text := ""
	match randi() % 6:
		0:
			if float(a.gold) < 150:
				return
			var g := int(clampf(float(a.gold) * 0.08, 20, 120))
			a.gold -= g
			b.gold += g
			add_rel(a.id, b.id, 12)
			text = "%s %s дары в страну %s: %d %s. Отношения потеплели." % [_lord(a), _v(a, "прислал", "прислала"), b.name, g, plural(g, "монету", "монеты", "монет")]
		1:
			add_rel(a.id, b.id, 8)
			text = "%s и %s обменялись посольствами. Пир в честь гостей длился три дня." % [a.name, b.name]
		2:
			add_rel(a.id, b.id, 6)
			text = "%s %s письмо правителю страны %s: зовёт вместе торговать и не ссориться." % [_lord(a), _v(a, "написал", "написала"), b.name]
		3:
			if trading(a.id, b.id):
				return
			var res := propose("trade", a.id, b.id)
			if not res.ok:
				text = "Страна %s отклонила торговый договор, который предлагала страна %s." % [b.name, a.name]
		4:
			if allied(a.id, b.id) or nap_left(a.id, b.id) > 0:
				return
			var res2 := propose("nap", a.id, b.id)
			if not res2.ok:
				text = "Страна %s не захотела пакта о ненападении со страной %s." % [b.name, a.name]
		_:
			if allied(a.id, b.id) or rel(a.id, b.id) < 40 or allies_of(a.id).size() >= 4:
				return
			var res3 := propose("alliance", a.id, b.id)
			if not res3.ok:
				text = "Страна %s пока не готова к союзу со страной %s." % [b.name, a.name]
	if text != "":
		add_log(text, "dip", [a.id, b.id])


func _talk_hostile(a: Dictionary, b: Dictionary) -> void:
	var text := ""
	match randi() % 5:
		0:
			add_rel(a.id, b.id, -10)
			text = "%s %s правителя страны %s %s." % [_lord(a), _v(a, "назвал", "назвала"), b.name, INSULTS.pick_random()]
		1:
			add_rel(a.id, b.id, -8)
			text = "Посла страны %s с позором выгнали из столицы страны %s." % [a.name, b.name]
		2:
			add_rel(a.id, b.id, -10)
			text = "В стране %s поймали шпиона страны %s. Его отправили домой без ушей." % [b.name, a.name]
		3:
			var shared := provinces_of(a.id).filter(func(p): return p.nb.any(func(q): return w["provinces"][q].owner == b.id))
			if shared.is_empty():
				return
			add_rel(a.id, b.id, -6)
			text = "Спор о границе: %s и %s не поделили пастбища у города %s." % [a.name, b.name, shared.pick_random().name]
		_:
			# Сильный требует дань со слабого соседа
			if not are_neighbors(a.id, b.id) or strength(a.id) < strength(b.id) * 1.4:
				return
			var g := int(clampf(float(b.gold) * 0.2, 25, 150))
			if float(b.gold) >= g and randf() > float(b.get("aggr", 0.5)):
				b.gold -= g
				a.gold += g
				add_rel(a.id, b.id, -6)
				text = "%s %s дань со страны %s. Та заплатила %d %s, лишь бы не было войны." % [_lord(a), _v(a, "потребовал", "потребовала"), b.name, g, plural(g, "монету", "монеты", "монет")]
			else:
				add_rel(a.id, b.id, -18)
				text = "%s %s дань со страны %s и %s гордый отказ. Пахнет войной." % [_lord(a), _v(a, "потребовал", "потребовала"), b.name, _v(a, "получил", "получила")]
	if text != "":
		add_log(text, "dip", [a.id, b.id])


## Иногда страны обращаются к игроку: дары, обиды, сватовство, дань
func _talk_to_player(a: Dictionary, me: Dictionary) -> void:
	var r := rel(a.id, me.id)
	var text := ""
	var roll := randi() % 4
	if r >= 15 and roll < 2:
		if roll == 0 and float(a.gold) > 120:
			var g := int(clampf(float(a.gold) * 0.06, 20, 80))
			a.gold -= g
			me.gold += g
			add_rel(a.id, me.id, 8)
			text = "%s %s вам дары: %d %s." % [_lord(a), _v(a, "прислал", "прислала"), g, plural(g, "монету", "монеты", "монет")]
		elif not w["pending"].any(func(x): return x.from == a.id):
			w["pending"].append({"type": "marriage", "from": a.id})
			return
	elif r <= 0 and roll >= 2:
		if roll == 3 and are_neighbors(a.id, me.id) and strength(a.id) > strength(me.id) * 1.4 \
				and not w["pending"].any(func(x): return x.from == a.id):
			var g := int(clampf(float(me.gold) * 0.2, 30, 200))
			w["pending"].append({"type": "tribute", "from": a.id, "amount": g})
			return
		add_rel(a.id, me.id, -8)
		text = "%s %s вас %s." % [_lord(a), _v(a, "назвал", "назвала"), INSULTS.pick_random()]
	else:
		add_rel(a.id, me.id, 4)
		text = "Послы страны %s приехали к вашему двору с приветом от правителя." % a.name
	if text != "":
		text = text[0].to_upper() + text.substr(1)
		add_log(text, "dip", [a.id, me.id])
		event.emit("toast", {"text": text})


func _answer_special(r: Dictionary, yes: bool) -> void:
	var a := nation(r.from)
	var me := nation(game.player)
	match r.type:
		"tribute":
			if yes:
				var g := mini(int(r.get("amount", 50)), int(me.gold))
				me.gold -= g
				a.gold += g
				add_rel(a.id, me.id, 10)
				add_log("Вы заплатили дань стране %s: %d %s." % [a.name, g, plural(g, "монету", "монеты", "монет")], "dip", [a.id, me.id])
			else:
				add_rel(a.id, me.id, -20)
				add_log("Вы отказали стране %s в дани." % a.name, "dip", [a.id, me.id])
				if randf() < float(a.get("aggr", 0.5)) and can_declare(a.id, me.id).ok:
					declare_war(a.id, me.id)
					event.emit("toast", {"text": a.name + " объявляет вам войну за отказ платить дань!"})
		"marriage":
			if yes:
				add_rel(a.id, me.id, 25)
				me.stability = minf(100, me.stability + 5)
				add_log("Свадьба: ваш дом породнился с правителями страны %s." % a.name, "ruler", [a.id, me.id])
			else:
				add_rel(a.id, me.id, -10)


# ---------- ИИ стран ----------

func _ai_economy(id: int) -> void:
	var n := nation(id)
	var eco := economy(id)
	var want := int(eco.dev * 1.6) + (10 if enemies_of(id).size() > 0 else 0)
	if strength(id) < want and n.gold > 80:
		var cap: int = n.capital
		var p: Dictionary = w["provinces"][cap] if cap >= 0 else {}
		if not p.is_empty() and p.owner == id:
			# ИИ набирает смешанное войско из доступных видов
			var kinds: Array = ["militia", "spearmen", "spearmen", "archers"]
			for k in ["swordsmen", "crossbowmen", "light_cav", "heavy_cav", "knights", "heavy_inf"]:
				if can_recruit(id, k).ok:
					kinds.append(k)
			if enemies_of(id).size() > 0:
				kinds.append("engineers")
			for _i in 3:
				var k: String = kinds.pick_random()
				recruit(id, cap, mini(4, int((n.gold - 40) / unit_cost(id, k))), k)
	# Полководцы и наёмники
	if generals_of(id).size() < 2 and n.gold > 150:
		hire_general(id)
	for g in generals_of(id):
		if int(g.army) < 0:
			var best: Dictionary = {}
			for a in armies_of(id):
				if int(a.gen) < 0 and (best.is_empty() or a.units > best.units):
					best = a
			if not best.is_empty():
				assign_general(best, int(g.id))
	if enemies_of(id).size() > 0 and n.gold > 400 and randf() < 0.25:
		for m in w["mercs"]:
			if int(m.employer) < 0 and float(m.hire) < n.gold * 0.5:
				var r := hire_mercs(id, int(m.id))
				if r.ok:
					_ai_send(r.army)
				break
	if n.gold > 250 and enemies_of(id).is_empty():
		var own := provinces_of(id).filter(func(q): return not q.get("build"))
		if own.size() > 0:
			var p2: Dictionary = own.pick_random()
			var kind: String = ["dev", "dev", "farm", "fort", "mine", "mine", "castle", "smithy", "barracks", "tower"].pick_random()
			if kind == "mine" and (p2.get("res", "") == "" or p2.get("mine", 0) > 0):
				kind = "dev"
			start_build(id, p2.id, kind)


func _ai_diplomacy(id: int) -> void:
	var n := nation(id)
	# Мир, если тяжело
	for e in enemies_of(id):
		if float(n.weary) > 50 or war_score(id, e.id) < -8:
			propose("peace", id, e.id)
	if not enemies_of(id).is_empty():
		return
	var neighbors: Array = w["nations"].filter(func(m): return m.alive and m.id != id and are_neighbors(id, m.id))
	# Торговля и союзы с друзьями
	for m in neighbors:
		if not trading(id, m.id) and rel(id, m.id) >= 5 and randf() < 0.5:
			propose("trade", id, m.id)
		elif not allied(id, m.id) and rel(id, m.id) >= 55 and randf() < 0.3 and m.id != game.player:
			propose("alliance", id, m.id)
	# Война со слабым соседом
	_ai_econ_diplomacy(n)
	if randf() < n.aggr * 0.6 * float(STRATEGIES[strategy_of(id)].war) and float(n.weary) < 20:
		var my := strength(id)
		var best := -1
		var best_v := 0.0
		for m in neighbors:
			if not can_declare(id, m.id).ok or rel(id, m.id) > 10:
				continue
			# кто кормит и одевает страну, на того не нападают
			if depends(id, m.id) > 0.18 and randf() < 0.7:
				continue
			var their := strength(m.id)
			for al in allies_of(m.id):
				their += strength(al.id)
			var v := float(my) / maxf(1.0, float(their))
			if v > 1.35 and v > best_v:
				best_v = v
				best = m.id
		if best >= 0:
			declare_war(id, best)
			if best == game.player:
				event.emit("toast", {"text": n.name + " объявляет вам войну!"})


func _ai_military(id: int) -> void:
	var enemies := enemies_of(id)
	var targets: Array = []
	if enemies.size() > 0:
		for p in w["provinces"]:
			if at_war(id, p.owner):
				targets.append(p)
	else:
		# В мирное время берём соседние вольные земли
		for p in provinces_of(id):
			for q in p.nb:
				var qp: Dictionary = w["provinces"][q]
				if qp.owner < 0 and not targets.has(qp):
					targets.append(qp)
	# Войска в поле: к цели по силам, иначе домой в ближайший свой город
	for a in armies_of(id).duplicate():
		if not a.path.is_empty() or not w["armies"].has(a):
			continue
		# Две армии в одном месте сливаются
		for b in armies_of(id):
			if b != a and b.at == a.at and b.path.is_empty() and w["armies"].has(b):
				a.units += b.units
				w["armies"].erase(b)
		var best := _nearest_target(a.at, targets, a.units, id)
		if best >= 0 and order_move(a, best).ok:
			continue
		if disband_into_city(a):
			continue
		var home := _nearest_own_city(id, a.at)
		if home >= 0:
			order_move(a, home)
	if targets.is_empty():
		return
	# Свободные войска в поле идут к ближайшей цели
	for a in armies_of(id):
		if not a.path.is_empty() or int(a.siege) >= 0 or a.stance == "hold":
			continue
		# Слабое и голодное войско отходит домой
		if a.morale < 30 or a.supply < 15:
			var home: Array = provinces_of(id)
			if home.size() > 0:
				var near := _nearest_target(a.at, home, 0)
				if near >= 0 and near != a.at:
					order_move(a, near)
			continue
		var best := _nearest_target(a.at, targets, a.units)
		if best >= 0:
			order_move(a, best)
		elif not disband_into_city(a):
			# Цели не по силам: возвращаемся в ближайший свой город
			var home2: Array = provinces_of(id)
			var near2 := _nearest_target(a.at, home2, 0)
			if near2 >= 0 and near2 != a.at:
				order_move(a, near2)
	# Из приграничных городов выводим войско
	for p in provinces_of(id):
		if p.army < 2:
			continue
		var border := false
		for q in p.nb:
			var o: int = w["provinces"][q].owner
			if (o < 0 and enemies.is_empty()) or at_war(id, o):
				border = true
				break
		if not border:
			continue
		# Дома оставляем гарнизон: в мир одного воина, в войну треть
		var keep := 1 if enemies.is_empty() else maxi(1, p.army / 3)
		var avail: int = p.army - keep
		if avail < 1:
			continue
		var best := _nearest_target(p.city, targets, avail, id)
		if best < 0:
			continue
		p.army -= avail
		var a := {"id": w["next_army"], "owner": id, "units": avail, "at": p.city, "path": [], "prog": 0.0, "edge": 0.0}
		w["next_army"] += 1
		w["armies"].append(a)
		if not order_move(a, best).ok:
			disband_into_city(a)


## Сколько нужно сил, чтобы взять город провинции
func defense_of(p: Dictionary) -> float:
	var o: int = p.owner
	return float(p.army) * (1.0 + p.fort * 0.3 + float(TERRAIN_DEF[p.terrain])) * army_bonus(o) + (1.0 if o < 0 else 0.0)


## Ближайшая цель, которую войско точно возьмёт (с запасом)
func _nearest_target(from_sub: int, targets: Array, units: int, id := -1) -> int:
	var fs: Dictionary = w["subs"][from_sub]
	var att := float(units) * army_bonus(id)
	var best := -1
	var best_d := INF
	for p in targets:
		if att < defense_of(p) * 1.25 + 1.0:
			continue
		var c: Dictionary = w["subs"][p.city]
		var d := Vector2(c.x - fs.x, c.y - fs.y).length()
		# Слабому войску не по зубам крепкий город
		# За стенами можно взять осадой и голодом: хватит войска чуть больше гарнизона
		var def: float = float(p.army) * (0.8 if int(p.fort) > 0 else 1.0)
		if units > 0 and units <= def * 1.15 + 1:
			continue
		if d < best_d:
			best_d = d
			best = p.city
	return best


func _nearest_own_city(id: int, from_sub: int) -> int:
	var fs: Dictionary = w["subs"][from_sub]
	var best := -1
	var best_d := INF
	for p in provinces_of(id):
		var c: Dictionary = w["subs"][p.city]
		var d := Vector2(c.x - fs.x, c.y - fs.y).length()
		if d < best_d:
			best_d = d
			best = p.city
	return best


# ---------- Постройки (экономика, производство, военное, море) ----------

var _bdirty := true
var _bcache := {}
var _bturn := -1


func _new_stock() -> Dictionary:
	var st := {}
	for g in Buildings.GOODS:
		st[g] = 0.0
	st.grain = 30.0
	st.wood = 10.0
	st.stone = 5.0
	st.bread = 10.0
	return st


## Прежние стены, фермы и добыча становятся постройками; столицы начинают с рынком и мэрией
func _migrate_buildings(fresh: bool) -> void:
	var S: Array = w["subs"]
	for sb in S:
		sb.bld = []
		sb.cons = null
	for p in w["provinces"]:
		var city: Dictionary = S[p.city]
		var walls := ["wall_wood", "wall_stone", "castle", "fortress"]
		for i in mini(int(p.fort), walls.size()):
			city.bld.append(walls[i])
		var others: Array = p.subs.slice(1)
		var farms: int = p.get("farm", 0)
		for i in farms:
			var t: Dictionary = S[others[i % others.size()]] if others.size() > 0 else city
			if not t.bld.has("farm"):
				t.bld.append("farm")
		if p.get("mine", 0) > 0 and p.get("res", "") != "":
			(S[others[0]] if others.size() > 0 else city).bld.append("extract")
		if fresh and p.owner >= 0 and w["nations"][p.owner]["capital"] == p.id:
			for b in ["market", "townhall", "barracks"]:
				if not city.bld.has(b):
					city.bld.append(b)
		_recalc_region(p)
	_bdirty = true


## Стены, фермы и добыча области — из её построек
func _recalc_region(p: Dictionary) -> void:
	var S: Array = w["subs"]
	var fort := 0
	for b in S[p.city].get("bld", []):
		fort += int(Buildings.DEFS[b].get("fort", 0))
	var farms := 0
	var mine := 0
	for sid in p.subs:
		for b in S[sid].get("bld", []):
			if b == "farm" or b == "fishery":
				farms += 1
			elif b == "extract":
				mine = 1
	p.fort = fort
	p.farm = farms
	p.mine = mine


## Сколько каких построек работает у страны (занятые врагом не считаются)
func bld_count(id: int) -> Dictionary:
	if _bdirty or _bturn != int(w.get("turn", 0)):
		_bcache = {}
		for p in w["provinces"]:
			if p.owner < 0:
				continue
			var d: Dictionary = _bcache.get(p.owner, {})
			for sid in p.subs:
				var sb: Dictionary = w["subs"][sid]
				if sb.occ >= 0 and sb.occ != p.owner:
					continue
				for b in sb.get("bld", []):
					d[b] = int(d.get(b, 0)) + 1
			_bcache[p.owner] = d
		_bdirty = false
		_bturn = int(w.get("turn", 0))
	return _bcache.get(id, {})


func build_cost_b(sb: Dictionary, bid: String) -> float:
	var p: Dictionary = w["provinces"][sb.region]
	var D: Dictionary = Buildings.DEFS[bid]
	var c := float(D.cost)
	if bid == "extract":
		c = float(RESOURCES[p.res]["cost"]) if p.get("res", "") != "" else 0.0
	if p.owner >= 0 and has_res(p.owner, "stone") and D.get("fort", 0) > 0:
		c *= 0.75
	if p.owner >= 0:
		c *= float(nation(p.owner).get("price_lvl", 1.0)) * scholars_k(p.owner) * guild_cost_k(nation(p.owner), bid)
	return roundf(c)


func build_months_b(sb: Dictionary, bid: String) -> int:
	var p: Dictionary = w["provinces"][sb.region]
	var m: int = Buildings.DEFS[bid]["months"]
	if p.owner >= 0 and has_res(p.owner, "wood"):
		m = maxi(1, m - 1)
	return m


func can_build_b(id: int, sid: int, bid: String) -> Dictionary:
	var sb: Dictionary = w["subs"][sid]
	var p: Dictionary = w["provinces"][sb.region]
	var D: Dictionary = Buildings.DEFS[bid]
	var n := nation(id)
	if p.owner != id:
		return {"ok": false, "why": "Это не ваша земля."}
	if sb.occ >= 0 and sb.occ != id:
		return {"ok": false, "why": "Поселение занято врагом."}
	if sb.get("cons"):
		return {"ok": false, "why": "Здесь уже идёт стройка."}
	var have: Array = sb.get("bld", [])
	if have.has(bid):
		return {"ok": false, "why": "Уже построено."}
	if have.size() >= Buildings.slots(sb):
		return {"ok": false, "why": "Нет места: в городе до 12 построек, в деревне до 5."}
	if D.where == "city" and sb.kind != "city":
		return {"ok": false, "why": "Только в главном городе области."}
	if D.where == "small" and sb.kind == "city":
		return {"ok": false, "why": "Только в деревне или посёлке."}
	var need: Dictionary = D.get("need", {})
	if need.get("res", false):
		if p.get("res", "") == "":
			return {"ok": false, "why": "В этой области нет ресурса."}
		for s2 in p.subs:
			var o: Dictionary = w["subs"][s2]
			if o.get("bld", []).has("extract") or (o.get("cons") and o.cons.id == "extract"):
				return {"ok": false, "why": "Ресурс области уже добывают."}
	if need.has("terrain") and not (need.terrain as Array).has(p.terrain) and not (need.has("or_res") and p.get("res", "") == need.or_res):
		return {"ok": false, "why": "Не подходит местность."}
	if need.get("coast", false) and not sb.get("coast", false):
		return {"ok": false, "why": "Только у моря."}
	if need.get("lake", false) and not sb.get("lake_shore", false):
		return {"ok": false, "why": "Только у озёрной переправы."}
	if need.has("has") and not have.has(need.has):
		return {"ok": false, "why": "Сначала нужна постройка: %s." % Buildings.DEFS[need.has]["name"]}
	var st: Dictionary = n.get("stock", {})
	for g in D.get("goods", {}):
		if float(st.get(g, 0)) < float(D.goods[g]):
			return {"ok": false, "why": "Не хватает: %s %d." % [Buildings.GOODS[g]["name"].to_lower(), int(D.goods[g])]}
	if n.gold < build_cost_b(sb, bid):
		return {"ok": false, "why": "Не хватает монет."}
	return {"ok": true}


func start_build_b(id: int, sid: int, bid: String) -> Dictionary:
	var c := can_build_b(id, sid, bid)
	if not c.ok:
		return c
	var sb: Dictionary = w["subs"][sid]
	var n := nation(id)
	n.gold -= build_cost_b(sb, bid)
	var D: Dictionary = Buildings.DEFS[bid]
	for g in D.get("goods", {}):
		n.stock[g] = float(n.stock.get(g, 0)) - float(D.goods[g])
	var m := build_months_b(sb, bid)
	sb.cons = {"id": bid, "left": m, "total": m}
	changed_sub.emit(sid)
	return {"ok": true, "months": m}


func _build_month() -> void:
	for sb in w["subs"]:
		var c = sb.get("cons")
		if not c:
			continue
		var p: Dictionary = w["provinces"][sb.region]
		if p.owner < 0 or (sb.occ >= 0 and sb.occ != p.owner):
			continue
		c.left -= 1
		if c.left > 0:
			continue
		var bid: String = c.id
		sb.cons = null
		if not sb.has("bld"):
			sb.bld = []
		sb.bld.append(bid)
		_recalc_region(p)
		_bdirty = true
		_deed(p.owner, "built", 0)
		changed_sub.emit(sb.id)
		if p.owner == game.player:
			event.emit("built_b", {"sid": sb.id, "id": bid})


## Что даёт добыча ресурса области
const EXTRACT_GOODS := {"iron": ["ore", 3.0], "wood": ["wood", 3.0], "stone": ["stone", 3.0], "horses": ["horses", 2.0],
	"fish": ["fish", 3.0], "furs": ["hides", 2.0], "wine": ["grapes", 3.0]}


## Цена товара: обычная цена из справочника (мировой рынок будет её двигать)
func price(g: String) -> float:
	return float(w.get("prices", {}).get(g, Buildings.GOODS[g]["price"]))


## Хозяйство за месяц. Сначала сырьё, потом мастерские по ступеням (мука раньше хлеба),
## каждая берёт сырьё из запаса страны; без сырья мастерская стоит. Инструменты дают +20%.
## Затем народ покупает еду, одежду, вино и инструменты, лишнее купцы увозят за море.
## Выручка, зарплаты и доля покрытых нужд запоминаются в n.eco_m на месяц.
func _produce_month() -> void:
	var S: Array = w["subs"]
	# список работающих построек каждой страны
	var works := {}
	for n in w["nations"]:
		if n.alive:
			works[n.id] = []
			if not n.has("stock"):
				n.stock = _new_stock()
			for g in Buildings.GOODS:
				if not n.stock.has(g):
					n.stock[g] = 0.0
	for p in w["provinces"]:
		if p.owner < 0 or not works.has(p.owner):
			continue
		for sid in p.subs:
			var sb: Dictionary = S[sid]
			if sb.occ >= 0 and sb.occ != p.owner:
				continue
			for b in sb.get("bld", []):
				var D: Dictionary = Buildings.DEFS[b]
				if b == "extract" or D.has("make"):
					works[p.owner].append([b, p])
	for n in w["nations"]:
		if not n.alive:
			continue
		var st: Dictionary = n.stock
		var made := {}
		var used := {}
		var wages := 0.0
		var idle := 0
		var list: Array = works.get(n.id, [])
		# крестьяне сами растят немного зерна в каждой области
		made["grain"] = 0.8 * provinces_of(n.id).size()
		st.grain = float(st.get("grain", 0)) + float(made.grain)
		# инструменты: 0.1 на мастерскую в месяц, если есть — выпуск +20%
		var t_need := 0.1 * list.size()
		var t_cov := minf(1.0, float(st.get("tools", 0)) / t_need) if t_need > 0 else 0.0
		st.tools = float(st.get("tools", 0)) - t_need * t_cov
		used["tools"] = t_need * t_cov
		var mult := (1.0 + 0.2 * t_cov) * (1.0 + 0.15 * estate_loy01(n, "artisans")) * (1.05 if n.get("privileges", {}).has("artisans") else 1.0)
		mult *= 1.0 + 0.03 * mini(3, int(bld_count(n.id).get("university", 0)))
		if int(n.get("strike", 0)) > 0:
			mult *= 0.2
			n.strike = int(n.strike) - 1
		for tier in 3:
			for wk in list:
				var b: String = wk[0]
				var p: Dictionary = wk[1]
				var D: Dictionary = Buildings.DEFS[b]
				var make: Dictionary = D.get("make", {})
				if b == "extract":
					make = {}
					if EXTRACT_GOODS.has(p.get("res", "")):
						var eg: Array = EXTRACT_GOODS[p.res]
						make = {eg[0]: eg[1]}
				if make.is_empty():
					continue
				# мастерская работает на ступени своего товара: сырьё → полуфабрикат → готовый товар
				var t := 0
				for g in make:
					t = maxi(t, int(Buildings.GOODS[g]["tier"]))
				if t != tier:
					continue
				wages += float(D.get("workers", 0)) * Buildings.WAGE
				var use: Dictionary = D.get("use", {})
				var k := 1.0
				for u in use:
					k = minf(k, float(st.get(u, 0)) / float(use[u]))
				if k <= 0.0:
					idle += 1
					continue
				for u in use:
					st[u] = float(st[u]) - float(use[u]) * k
					used[u] = float(used.get(u, 0)) + float(use[u]) * k
				var gk := guild_mult(n, b)
				if n.get("war_economy", false):
					if b in ["smithy", "armory", "stud", "smelter"]:
						gk *= 1.5
					elif b in ["tailor", "winery", "bakery", "weaver", "vineyard"]:
						gk *= 0.7
				for g in make:
					var q := float(make[g]) * k * mult * gk
					st[g] = float(st.get(g, 0)) + q
					made[g] = float(made.get(g, 0)) + q
		# Войско ест: 1 зерно в месяц на 25 тысяч воинов
		var army_eat := float(strength(n.id)) * 0.04
		var eat := minf(army_eat, float(st.grain))
		st.grain = float(st.grain) - eat
		used["grain"] = float(used.get("grain", 0)) + eat
		# Народ покупает: еду (хлеб сытнее вдвое, потом рыба, потом зерно), одежду, вино, инструменты
		var pop := 0.0
		for p in provinces_of(n.id):
			pop += float(p.pop)
		var sales := 0.0
		var food_need := pop / 10000.0
		var food := 0.0
		var reserve := army_eat * 3.0
		for f in [["bread", 2.0], ["fish", 1.0], ["grain", 1.0]]:
			var left := food_need - food
			if left <= 0:
				break
			var avail := float(st.get(f[0], 0))
			if f[0] == "grain":
				avail = maxf(0.0, avail - reserve)
			var q := minf(avail, left / f[1])
			st[f[0]] = float(st[f[0]]) - q
			used[f[0]] = float(used.get(f[0], 0)) + q
			food += q * f[1]
			sales += q * price(f[0])
		var cover := {"food": food / food_need if food_need > 0 else 1.0}
		var bread_share := 0.0
		for need in [["clothes", pop / 25000.0], ["wine", pop / 30000.0], ["tools", pop / 60000.0]]:
			var g: String = need[0]
			var q := minf(float(st.get(g, 0)), float(need[1]))
			st[g] = float(st[g]) - q
			used[g] = float(used.get(g, 0)) + q
			sales += q * price(g) * (1.1 if _good_chartered(n, g) else 1.0)
			cover[g] = q / float(need[1]) if float(need[1]) > 0 else 1.0
		# Чего не хватило: народу (по нуждам) и мастерским (по сырью) — это купят на мировом рынке
		var short := {}
		var fneed := food_need - food
		if fneed > 0.05:
			short["bread"] = fneed / 2.0 * 0.5
			short["grain"] = fneed * 0.5
		for need in [["clothes", pop / 25000.0], ["wine", pop / 30000.0], ["tools", pop / 60000.0 + t_need]]:
			var miss: float = float(need[1]) * (1.0 - float(cover.get(need[0], 1.0)))
			if need[0] == "tools":
				miss = maxf(0.0, float(need[1]) - float(used.get("tools", 0)))
			if miss > 0.05:
				short[need[0]] = float(short.get(need[0], 0)) + miss
		for wk in list:
			var use2: Dictionary = Buildings.DEFS[wk[0]].get("use", {})
			for u in use2:
				var lack := float(use2[u]) - float(st.get(u, 0))
				if lack > 0:
					short[u] = float(short.get(u, 0)) + lack
		if float(st.grain) < army_eat * 3.0:
			short["grain"] = float(short.get("grain", 0)) + army_eat * 3.0 - float(st.grain)
		# на войне казна докупает оружие и коней для войска
		if not enemies_of(n.id).is_empty():
			var men := float(strength(n.id))
			for gg in ["swords", "weapons", "horses"]:
				var lack2 := men * 0.6 - float(st.get(gg, 0))
				if lack2 > 0:
					short[gg] = float(short.get(gg, 0)) + minf(15.0, lack2 * 0.2)
		var exp_v := 0.0
		var exported := {}
		# еда портится, на складе — почти нет
		var keep_k := 0.995 if _bld_any(n.id, "warehouse") else 0.98
		var cap := _store_cap(n)
		for g in st:
			if g in ["grain", "bread", "fish", "flour"]:
				st[g] = float(st[g]) * keep_k
			st[g] = clampf(float(st[g]), 0.0, cap)
		n.last_gain = made
		n.eco_m = {"sales": sales, "export": exp_v, "wages": wages, "made": made, "used": used, "exported": exported,
			"cover": cover, "workers": _workers_of(list), "idle": idle, "pop": pop, "tools": t_cov, "short": short}
		var order: int = bld_count(n.id).get("townhall", 0)
		if order > 0:
			n.stability = minf(100, float(n.stability) + order * 0.1)


func _workers_of(list: Array) -> int:
	var k := 0
	for wk in list:
		k += int(Buildings.DEFS[wk[0]].get("workers", 0))
	return k


## ИИ строит: в войну стены и казармы, в мир — доход и производство
func _ai_build(id: int) -> void:
	var n := nation(id)
	var war := not enemies_of(id).is_empty()
	var own := provinces_of(id)
	if own.is_empty():
		return
	if not war and randf() < 0.25:
		var p0: Dictionary = own.pick_random()
		if not p0.get("build") and p0.dev < 8 and n.gold > build_cost(p0, "dev") + 60:
			start_build(id, p0.id, "dev")
			return
	var prefs: Array = ["wall_wood", "barracks", "wall_stone", "smithy", "castle", "stud", "farm"] if war else \
		["market", "farm", "extract", "mill", "bakery", "pasture", "weaver", "tavern", "sawmill", "carpenter", "mine", "smelter", "toolsmith", "quarry", "fishery", "tailor", "tannery", "hunt", "vineyard", "winery", "smithy", "warehouse", "treasury", "townhall", "trade_port", "caravanserai", "stud", "guild", "bank", "wall_wood", "armory", "shipyard", "lighthouse", "barracks"]
	# в мир купцы смотрят на рынок: ставят мастерскую, чей товар сейчас дороже всего окупается
	var hot := "" if war else _ai_hot_workshop(n)
	var sfav: Array = STRATEGIES[strategy_of(id)].build
	if hot == "" and not war and randf() < 0.35:
		hot = sfav.pick_random()
	if hot == "" and not war:
		hot = _ai_trade_build(n)
	for _try in 8:
		var p: Dictionary = own.pick_random()
		var sid: int = p.subs.pick_random() if randf() < 0.5 else p.city
		var bid: String = prefs[mini(prefs.size() - 1, int(pow(randf(), 1.6) * prefs.size()))]
		if hot != "" and _try < 4:
			bid = hot
		if not _ai_inputs_ok(n, bid):
			continue
		if can_build_b(id, sid, bid).ok and n.gold > build_cost_b(w["subs"][sid], bid) + 60:
			start_build_b(id, sid, bid)
			return


## Доставка дорогая — ИИ ставит торговый порт, склад или караван-сарай
func _ai_trade_build(n: Dictionary) -> String:
	if randf() > 0.3:
		return ""
	var tm: Dictionary = n.get("trade_m", {})
	var deliv := float(tm.get("delivery", 0.0))
	if deliv < 3.0:
		return ""
	var bc := bld_count(n.id)
	var sea := 0
	var land := 0
	for rk in routes:
		var r: Dictionary = routes[rk]
		if r.a == n.id or r.b == n.id:
			if r.mode == "sea":
				sea += 1
			else:
				land += 1
	if not bc.has("warehouse"):
		return "warehouse"
	if sea >= land and not bc.has("trade_port"):
		return "trade_port"
	if land > sea and not bc.has("caravanserai"):
		return "caravanserai"
	return ""


## Самая выгодная по нынешним ценам мастерская, чей товар на рынке в нехватке (цена выше обычной)
func _ai_hot_workshop(n: Dictionary) -> String:
	if randf() > 0.45:
		return ""
	var best := ""
	var best_v := 0.0
	var pr: Dictionary = w.get("prices", {})
	for bid in Buildings.DEFS:
		var D: Dictionary = Buildings.DEFS[bid]
		var make: Dictionary = D.get("make", {})
		if make.is_empty():
			continue
		var hot := false
		for g in make:
			if float(pr.get(g, Buildings.GOODS[g]["price"])) > float(Buildings.GOODS[g]["price"]) * 1.15:
				hot = true
		if not hot or not _ai_inputs_ok(n, bid):
			continue
		var e := Buildings.econ(bid, pr)
		var v := float(e.profit) / maxf(1.0, float(D.get("cost", 100)) / 100.0)
		if v > best_v:
			best_v = v
			best = bid
	return best


# ---------- Мировой рынок ----------
## Один рынок на весь мир. Страны выставляют излишки и покупают то, чего не хватило народу
## и мастерским. Цена каждого товара идёт вверх, когда спрос больше предложения, и вниз, когда
## товара много; понемногу тянется к обычной цене. Заморские купцы немного продают и покупают
## всегда, поэтому рынок не пустеет. Войны, неурожаи и другие события сдвигают спрос и предложение.
## Пошлину платит продавец в казну страны-покупателя. Между торговыми партнёрами и в торговом
## союзе пошлин нет. Эмбарго и война закрывают торговлю между странами.

const TARIFF_MAX := 0.4
const HIST := 36


func _init_market() -> void:
	if not w.has("prices") or w["prices"].is_empty():
		w["prices"] = {}
	if not w.has("market"):
		w["market"] = {}
	for g in Buildings.GOODS:
		if not w["prices"].has(g):
			w["prices"][g] = float(Buildings.GOODS[g]["price"])
		if not w["market"].has(g):
			w["market"][g] = {"s": 0.0, "d": 0.0, "traded": 0.0, "hist": [float(Buildings.GOODS[g]["price"])]}
	if not w.has("embargo"):
		w["embargo"] = {}
	if not w.has("unions"):
		w["unions"] = []
	if not w.has("shocks"):
		w["shocks"] = []


func tariff_of(id: int) -> float:
	return float(nation(id).get("tariff", 0.1))


func set_tariff(id: int, t: float) -> void:
	nation(id).tariff = clampf(t, 0.0, TARIFF_MAX)


func embargoed(a: int, b: int) -> bool:
	return w.get("embargo", {}).has(key(a, b))


func set_embargo(a: int, b: int, on: bool) -> void:
	if on:
		w["embargo"][key(a, b)] = true
		end_trade(a, b)
		add_rel(a, b, -25)
		add_log("%s объявила эмбарго стране %s: торговля между ними закрыта." % [nation(a).name, nation(b).name], "dip", [a, b])
	else:
		w["embargo"].erase(key(a, b))
		add_log("%s сняла эмбарго со страны %s." % [nation(a).name, nation(b).name], "dip", [a, b])


func union_of(id: int) -> int:
	var un: Array = w.get("unions", [])
	for i in un.size():
		if un[i].members.has(id):
			return i
	return -1


func same_union(a: int, b: int) -> bool:
	var u := union_of(a)
	return u >= 0 and u == union_of(b)


const UNION_NAMES := ["Ганза Срединного моря", "Союз караванных путей", "Лига вольных гаваней", "Северная торговая лига",
	"Союз Шёлка и Соли", "Купеческий союз Запада", "Союз Янтарного берега", "Лига Пряностей"]


## Торговый союз: без пошлин внутри, свои товары союзникам в первую очередь
func join_union(a: int, b: int) -> void:
	var ua := union_of(a)
	var ub := union_of(b)
	if ua >= 0 and ua == ub:
		return
	if ua < 0 and ub < 0:
		var used: Array = w["unions"].map(func(u): return u.name)
		var nm := "Торговый союз %d" % (w["unions"].size() + 1)
		for c in UNION_NAMES:
			if not used.has(c):
				nm = c
				break
		w["unions"].append({"name": nm, "members": [a, b], "since": game.year})
		add_log("%s и %s основали торговый союз «%s»." % [nation(a).name, nation(b).name, nm], "dip", [a, b])
	elif ua >= 0 and ub < 0:
		w["unions"][ua].members.append(b)
		add_log("%s вступила в торговый союз «%s»." % [nation(b).name, w["unions"][ua].name], "dip", [a, b])
	elif ub >= 0 and ua < 0:
		w["unions"][ub].members.append(a)
		add_log("%s вступила в торговый союз «%s»." % [nation(a).name, w["unions"][ub].name], "dip", [a, b])
	add_rel(a, b, 10)


## Позвать страну в свой торговый союз (или создать союз вдвоём)
func invite_union(a: int, b: int) -> Dictionary:
	if same_union(a, b):
		return {"ok": false, "why": "Вы уже в одном торговом союзе."}
	if not can_trade(a, b):
		return {"ok": false, "why": "С ними нельзя торговать: война или эмбарго."}
	if union_of(b) >= 0 and union_of(a) >= 0:
		return {"ok": false, "why": "Они уже в другом торговом союзе."}
	var need := 25 if trading(a, b) else 45
	if rel(a, b) < need:
		return {"ok": false, "why": "Они отказались: нужны отношения от %+d (сейчас %+d)." % [need, rel(a, b)]}
	join_union(a, b)
	return {"ok": true}


func leave_union(id: int) -> void:
	var u := union_of(id)
	if u < 0:
		return
	var un: Dictionary = w["unions"][u]
	un.members.erase(id)
	add_log("%s вышла из торгового союза «%s»." % [nation(id).name, un.name], "dip", [id])
	if un.members.size() < 2:
		w["unions"].remove_at(u)


## Можно ли торговать напрямую: не война и не эмбарго
func can_trade(a: int, b: int) -> bool:
	return a != b and not at_war(a, b) and not embargoed(a, b)


## Пошлина, которую платит продавец seller, продавая в страну buyer
func duty_rate(seller: int, buyer: int) -> float:
	if seller < 0 or buyer < 0:
		return 0.0
	var extra := float(nation(buyer).get("tariff_vs", {}).get(str(seller), 0.0))
	if nation(buyer).get("exempt", {}).has(str(seller)):
		return extra
	if trading(seller, buyer) or same_union(seller, buyer):
		return extra
	return tariff_of(buyer) + extra


## Запрет игрока (или ИИ) на ввоз или вывоз товара: "" — можно, "no_export", "no_import"
func trade_rule(id: int, g: String) -> String:
	return str(nation(id).get("trade_rules", {}).get(g, ""))


func set_trade_rule(id: int, g: String, r: String) -> void:
	var n := nation(id)
	if not n.has("trade_rules"):
		n.trade_rules = {}
	if r == "":
		n.trade_rules.erase(g)
	else:
		n.trade_rules[g] = r


## Сколько товара страна держит про запас и не продаёт
## Сколько товара каждого вида может лежать в стране: со складом вдвое больше
func _store_cap(n: Dictionary) -> float:
	return 999.0 if _bld_any(n.id, "warehouse") else 500.0


func keep_of(n: Dictionary, g: String) -> float:
	var keep := 25.0
	if g in ["clothes", "wine", "bread", "fish", "tools", "cloth", "leather", "flour"]:
		keep = 10.0
	elif g in ["grain", "wood", "stone", "iron", "planks"]:
		keep = 60.0
	elif g in ["swords", "weapons", "horses"]:
		keep = 40.0
	elif g == "ships":
		keep = 5.0 if enemies_of(n.id).is_empty() else 40.0
	var short: Dictionary = n.get("eco_m", {}).get("short", {})
	return keep + float(short.get(g, 0)) * 3.0


## Сдвиги спроса и предложения от событий: [товар, множитель спроса, множитель предложения, месяцев, текст]
func _shock_mult(g: String) -> Vector2:
	var v := Vector2.ONE
	for sh in w.get("shocks", []):
		if sh.g == g:
			v.x *= float(sh.d)
			v.y *= float(sh.s)
	return v


const SHOCKS := [
	["grain", 1.5, 0.6, "Неурожай: зерна мало, цены на хлеб растут."],
	["grain", 0.8, 1.5, "Обильный урожай: зерно дешевеет."],
	["wool", 1.3, 0.6, "Мор овец: шерсть и сукно дорожают."],
	["horses", 1.4, 0.6, "Конский падёж: кони в цене."],
	["ore", 0.8, 1.6, "Найдена богатая жила: руда дешевеет."],
	["wine", 1.5, 0.7, "Виноградники побил град: вино дорожает."],
	["fish", 1.3, 0.6, "Шторма: рыбаки сидят на берегу."],
	["cloth", 1.6, 1.0, "Мода на сукно: купцы скупают ткани."],
	["ships", 1.6, 1.0, "Пираты топят корабли: корабли в цене."],
	["tools", 1.4, 1.0, "Большая стройка храмов: инструменты в цене."],
]


func _market_shocks() -> void:
	var keep: Array = []
	for sh in w["shocks"]:
		sh.left = int(sh.left) - 1
		if int(sh.left) > 0:
			keep.append(sh)
	w["shocks"] = keep
	if randf() < 0.08 and keep.size() < 3:
		var e: Array = SHOCKS.pick_random()
		w["shocks"].append({"g": e[0], "d": e[1], "s": e[2], "left": randi_range(6, 14), "text": e[3]})
		add_log("Рынок: " + str(e[3]), "economy", [])


func _market_month() -> void:
	_init_market()
	_market_shocks()
	var alive: Array = w["nations"].filter(func(x): return x.alive)
	# войны: армии скупают оружие, коней и зерно
	var war_n := 0
	for n in alive:
		if not enemies_of(n.id).is_empty():
			war_n += 1
	var war_k := 1.0 + 0.05 * war_n
	if routes.is_empty() or game.month == 0:
		refresh_routes()
	route_flow.clear()
	for n in alive:
		n.trade_m = {"export": 0.0, "import": 0.0, "duties": 0.0, "sold": {}, "bought": {}, "partners": {},
			"delivery": 0.0, "tolls": 0.0, "toll_paid": 0.0}
	var mk: Dictionary = w["market"]
	for g in Buildings.GOODS:
		var p := price(g)
		var base := float(Buildings.GOODS[g]["price"])
		var sm := _shock_mult(g)
		var wk := war_k if g in ["swords", "weapons", "horses", "grain"] else 1.0
		# продавцы и покупатели
		var sellers: Array = []
		var buyers: Array = []
		var S := 0.0
		var D := 0.0
		for n in alive:
			var st: Dictionary = n.get("stock", {})
			var rule := trade_rule(n.id, g)
			var extra := float(st.get(g, 0)) - keep_of(n, g)
			if extra > 0.5 and rule != "no_export":
				# дороже продают охотнее; со складом выставляют больше
				var cap := 30.0 if _bld_any(n.id, "warehouse") else 20.0
				var q := minf(extra * 0.5, cap) * clampf(p / base, 0.5, 1.5) * sm.y
				sellers.append([n, q, q])
				S += q
			var want := float(n.get("eco_m", {}).get("short", {}).get(g, 0)) * wk * sm.x
			if want > 0.2 and rule != "no_import":
				# казна тратит на ввоз не больше пятой части денег в месяц
				var afford := maxf(0.0, float(n.gold) * 0.2) / maxf(0.1, p)
				var q2 := minf(minf(want, afford), 30.0) * clampf(base / p, 0.5, 1.5)
				if q2 > 0.2:
					buyers.append([n, q2])
					D += q2
		# заморские купцы: продают дорого, покупают дёшево
		# заморских купцов больше, когда в мире больше стран
		var ext_k := 3.0 + alive.size() * 0.5
		var ext_s := ext_k * clampf(p / base, 0.3, 2.5) * sm.y
		var ext_d := ext_k * 0.8 * clampf(base / p, 0.3, 2.5) * sm.x * wk
		var S_all := S + ext_s
		var D_all := D + ext_d
		var traded := minf(S_all, D_all)
		var fill_b := traded / D_all if D_all > 0 else 0.0
		var fill_s := traded / S_all if S_all > 0 else 0.0
		# сделки: покупатель берёт у продавцов по их доле, ближних (дешёвая доставка) охотнее;
		# у заморских купцов доставка всегда около десятой части цены
		for b in buyers:
			var bn: Dictionary = b[0]
			var got := float(b[1]) * fill_b
			if got <= 0:
				continue
			var offer: Array = []
			var ext_w := 0.0 if blockaded(bn.id) else ext_s / 1.21
			var wsum := ext_w
			for sl in sellers:
				var sn: Dictionary = sl[0]
				if sn.id == bn.id or not can_trade(sn.id, bn.id) or float(sl[2]) <= 0.001:
					continue
				var rc := route_cost(sn.id, bn.id)
				if rc.is_empty():
					continue
				var wt := float(sl[1]) / pow(1.0 + float(rc[0]) + float(rc[1]), 2.0)
				offer.append([sl, rc, wt])
				wsum += wt
			var paid := 0.0
			var duty := 0.0
			var taken := 0.0
			var deliv := 0.0
			for of in offer:
				var sl: Array = of[0]
				var sn: Dictionary = sl[0]
				var q := minf(got * float(of[2]) / wsum, float(sl[2]))
				if q <= 0.001:
					continue
				sl[2] = float(sl[2]) - q
				var v := q * p
				var dr := duty_rate(sn.id, bn.id)
				var rc: Array = of[1]
				sn.stock[g] = maxf(0.0, float(sn.stock.get(g, 0)) - q)
				sn.trade_m.export = float(sn.trade_m.export) + v * (1.0 - dr)
				sn.trade_m.sold[g] = float(sn.trade_m.sold.get(g, 0)) + q
				sn.trade_m.partners[bn.id] = float(sn.trade_m.partners.get(bn.id, 0)) + v
				bn.trade_m.partners[sn.id] = float(bn.trade_m.partners.get(sn.id, 0)) + v
				var kk := key(sn.id, bn.id)
				route_flow[kk] = float(route_flow.get(kk, 0.0)) + v
				# доставку и проход проливами оплачивает покупатель
				var dv := v * float(rc[0])
				deliv += dv
				if float(rc[1]) > 0:
					var rt: Dictionary = routes.get(kk, {})
					for tl in rt.get("tolls", []):
						var ow: Dictionary = nation(int(tl[1]))
						var tv := v * STRAIT_TOLL
						ow.trade_m.tolls = float(ow.trade_m.get("tolls", 0.0)) + tv
						bn.trade_m.toll_paid = float(bn.trade_m.get("toll_paid", 0.0)) + tv
						paid += tv
				paid += v + dv
				duty += v * dr
				taken += q
				# пошлины злят продавца
				if dr > 0.15 and randf() < 0.05:
					add_rel(sn.id, bn.id, -1)
			# доля заморских купцов; своя заморская компания везёт дешевле
			var qx := got * ext_w / wsum if wsum > 0 else 0.0
			var mk_up := 0.02 if has_company(bn.id, -1) else 0.1
			paid += qx * p * (1.0 + mk_up)
			deliv += qx * p * mk_up
			taken += qx
			bn.trade_m.ext = float(bn.trade_m.get("ext", 0.0)) + qx * p
			bn.stock[g] = minf(_store_cap(bn), float(bn.stock.get(g, 0)) + taken)
			bn.trade_m.import = float(bn.trade_m.import) + paid
			bn.trade_m.duties = float(bn.trade_m.duties) + duty
			bn.trade_m.delivery = float(bn.trade_m.delivery) + deliv
			bn.trade_m.bought[g] = float(bn.trade_m.bought.get(g, 0)) + taken
		# заморские купцы скупают у продавцов свою долю
		for sl in sellers:
			var sn2: Dictionary = sl[0]
			var qy := minf(float(sl[2]), float(sl[1]) * fill_s * ext_d / D_all) if D_all > 0 and not blockaded(sn2.id) else 0.0
			if qy <= 0.001:
				continue
			sn2.stock[g] = maxf(0.0, float(sn2.stock.get(g, 0)) - qy)
			sn2.trade_m.export = float(sn2.trade_m.export) + qy * p * (0.97 if has_company(sn2.id, -1) else 0.9)
			sn2.trade_m.ext = float(sn2.trade_m.get("ext", 0.0)) + qy * p
			sn2.trade_m.sold[g] = float(sn2.trade_m.sold.get(g, 0)) + qy
		# новая цена
		var ex := (D_all - S_all) / (D_all + S_all + 1.0)
		var np := p * (1.0 + 0.12 * ex)
		np += (base - np) * 0.03
		np = clampf(np, base * 0.35, base * 3.5)
		w["prices"][g] = snappedf(np, 0.01)
		var m: Dictionary = mk[g]
		m.s = S_all
		m.d = D_all
		m.traded = traded
		var h: Array = m.get("hist", [])
		h.append(snappedf(np, 0.01))
		while h.size() > HIST:
			h.pop_front()
		m.hist = h
	_companies_month()
	_investments_month()
	_dependency_month()
	_ai_market()


## ИИ: пошлины по нраву, торговые союзы с друзьями, эмбарго врагам
func _ai_market() -> void:
	if int(w["turn"]) % 6 != 0:
		return
	for n in w["nations"]:
		if not n.alive or n.id == game.player:
			continue
		var stg: Dictionary = STRATEGIES[strategy_of(n.id)]
		n.tariff = clampf(lerpf(float(n.get("tariff", 0.1)), float(stg.tariff), 0.3), 0.0, TARIFF_MAX)
		# торговый союз с близким торговым партнёром
		if union_of(n.id) < 0 or randf() < 0.3:
			for m in partners_of(n.id):
				if m.id != game.player and rel(n.id, m.id) >= 40 and not same_union(n.id, m.id) and randf() < 0.25:
					if union_of(n.id) < 0 or union_of(m.id) < 0:
						join_union(n.id, m.id)
						break
		# эмбарго давнему врагу
		for m in w["nations"]:
			if m.alive and m.id != n.id and rel(n.id, m.id) <= -70 and not embargoed(n.id, m.id) and randf() < 0.1:
				set_embargo(n.id, m.id, true)
				break


## ИИ ставит мастерскую, только если ей есть из чего работать: сырьё приходит или лежит в запасе
func _ai_inputs_ok(n: Dictionary, bid: String) -> bool:
	var use: Dictionary = Buildings.DEFS[bid].get("use", {})
	if use.is_empty():
		return true
	var em: Dictionary = n.get("eco_m", {})
	var made: Dictionary = em.get("made", {})
	var used: Dictionary = em.get("used", {})
	var st: Dictionary = n.get("stock", {})
	for u in use:
		var spare := float(made.get(u, 0)) - float(used.get(u, 0))
		if spare < float(use[u]) * 0.8 and float(st.get(u, 0)) < float(use[u]) * 12.0:
			return false
	return true


func _save_bld() -> Array:
	var out: Array = []
	for sb in w["subs"]:
		var b: Array = sb.get("bld", [])
		if b.size() > 0 or sb.get("cons"):
			out.append([sb.id, b, sb.get("cons")])
	return out


# ---------- Сохранение ----------

func to_save() -> Dictionary:
	var nations: Array = []
	for n in w["nations"]:
		var c: Dictionary = n.duplicate(true)
		c.color = (n.color as Color).to_html(false)
		nations.append(c)
	var provs: Array = []
	for p in w["provinces"]:
		provs.append({"o": p.owner, "regs": p.get("regs", {}), "dev": p.dev, "fort": p.fort, "farm": p.get("farm", 0), "pop": p.pop,
			"build": p.get("build"), "mine": p.get("mine", 0), "castle": p.get("castle", 0), "tower": p.get("tower", 0),
			"border": p.get("border", 0), "smithy": p.get("smithy", 0), "barracks": p.get("barracks", 0), "food": p.get("food", 0)})
	var occ: Array = []
	var ruins: Array = []
	for sb in w["subs"]:
		if sb.occ >= 0:
			occ.append([sb.id, sb.occ])
		if float(sb.get("ruin", 0.0)) > 0.0:
			ruins.append([sb.id, snappedf(float(sb.ruin), 0.01)])
	return {
		"v": 1, "seed": w["seed"], "size": w["size"], "player": game.player,
		"date": [game.year, game.month, game.day, game.hour],
		"nations": nations, "provinces": provs, "occ": occ, "armies": w["armies"], "next_army": w["next_army"],
		"rel": w["rel"], "wars": w["wars"], "allies": w["allies"], "naps": w["naps"], "truces": w["truces"],
		"trades": w["trades"], "pending": w["pending"], "log": w["log"], "log_total": w["log_total"], "turn": w["turn"],
		"explored": Array(w["explored"]), "known": Array(w["known"]), "spy_ops": w["spy_ops"],
		"generals": w["generals"], "next_gen": w["next_gen"], "mercs": w["mercs"], "next_merc": w["next_merc"],
		"vassals": w["vassals"], "next_vassal": w["next_vassal"], "sieges": w["sieges"], "reports": w["reports"],
	}


func apply_save(s: Dictionary) -> void:
	for i in s.nations.size():
		var n: Dictionary = s.nations[i]
		n.color = Color(n.color)
		n.id = int(n.id)
		n.capital = int(n.capital)
		w["nations"][i] = n
	for i in s.provinces.size():
		var p: Dictionary = w["provinces"][i]
		var d = s.provinces[i]
		if typeof(d) == TYPE_ARRAY:
			p.owner = int(d[0])
			p.regs = {"militia": int(d[1])}
			p.dev = int(d[2])
			p.fort = int(d[3])
			p.farm = int(d[4])
			p.pop = int(d[5])
			p.build = d[6]
			p.mine = int(d[7]) if d.size() > 7 else 0
		else:
			p.owner = int(d.o)
			var regs := {}
			for k in d.regs:
				regs[k] = int(d.regs[k])
			p.regs = regs
			for k in ["dev", "fort", "farm", "pop", "mine", "castle", "tower", "border", "smithy", "barracks"]:
				p[k] = int(d.get(k, 0))
			p.build = d.build
			p.food = float(d.get("food", 0))
		Military.recount_p(p)
	for sb in w["subs"]:
		sb.occ = -1
	var ns: int = w["subs"].size()
	for o in s.occ:
		if int(o[0]) < ns:
			w["subs"][int(o[0])].occ = int(o[1])
	for sb in w["subs"]:
		sb.ruin = 0.0
	for r in s.get("ruins", []):
		if int(r[0]) < ns:
			w["subs"][int(r[0])].ruin = float(r[1])
	var arm: Array = []
	for a in s.armies:
		a.id = int(a.id)
		a.owner = int(a.owner)
		a.at = int(a.at)
		var regs := {}
		for k in a.get("regs", {"militia": a.units}):
			regs[k] = int(a.get("regs", {"militia": a.units})[k])
		a.regs = regs
		Military.recount(a)
		for k in ["gen", "merc", "levy", "siege", "join"]:
			a[k] = int(a.get(k, -1))
		for k in ["morale", "supply", "exp"]:
			a[k] = float(a.get(k, 80.0 if k != "exp" else 0.0))
		if not a.has("stance"):
			a.stance = "cautious"
		a.reserve = bool(a.get("reserve", false))
		var path: Array = []
		for x in a.path:
			path.append(int(x))
		a.path = path
		# Сохранение со старой картой: войско с чужим номером поселения не грузим
		if a.at >= ns or path.any(func(v): return v >= ns):
			continue
		arm.append(a)
	w["armies"] = arm
	for k in ["next_army", "rel", "wars", "allies", "naps", "truces", "trades", "pending", "log", "log_total", "turn"]:
		w[k] = s[k]
	for r in w["pending"]:
		r.from = int(r.from)
	_init_fog()
	if s.has("explored"):
		var exp := PackedByteArray()
		for v in s.explored:
			exp.append(int(v))
		var known := PackedInt32Array()
		for v in s.known:
			known.append(int(v))
		if exp.size() == w["provinces"].size():
			w["explored"] = exp
			w["known"] = known
	w["spy_ops"] = s.get("spy_ops", [])
	for k in ["generals", "mercs", "vassals", "reports"]:
		if s.has(k):
			w[k] = s[k]
	for k in ["next_gen", "next_merc", "next_vassal"]:
		if s.has(k):
			w[k] = int(s[k])
	if s.has("sieges"):
		w["sieges"] = s.sieges
	for g in w["generals"]:
		for k in ["id", "owner", "level", "army", "loyalty", "prestige", "wins", "losses"]:
			g[k] = int(g.get(k, 0))
		for k in g.skills:
			g.skills[k] = int(g.skills[k])
	for m in w["mercs"]:
		for k in ["id", "employer", "until", "army", "units", "months", "loyalty", "rep"]:
			m[k] = int(m.get(k, 0))
	for v in w["vassals"]:
		for k in ["id", "liege", "loyalty", "levy", "service", "ready", "army", "until"]:
			v[k] = int(v.get(k, 0))
		v.regions = v.regions.map(func(x): return int(x))
	for k in w["sieges"]:
		var sg: Dictionary = w["sieges"][k]
		sg.pid = int(sg.pid)
		sg.owner = int(sg.owner)
		sg.armies = sg.armies.map(func(x): return int(x))
