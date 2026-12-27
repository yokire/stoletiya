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
const TRUCE_MONTHS := 48
const NAP_MONTHS := 120
const BUILDS := {
	"dev": {"name": "Расширить город", "months": 4},
	"fort": {"name": "Стены", "months": 5, "max": 3},
	"farm": {"name": "Фермы", "months": 3, "max": 3},
	"mine": {"name": "Добыча ресурса", "months": 4},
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
## Дороги области: просёлок → тракт → мощёная → царский тракт. Войска идут быстрее,
## сухопутные караваны дешевле (пути пересчитываются раз в год). Стройка идёт месяцами, в занятой области стоит.
const ROADS := [
	{"name": "Просёлок", "speed": 1.0, "cost": 0, "months": 0},
	{"name": "Тракт", "speed": 0.85, "cost": 50, "months": 3},
	{"name": "Мощёная дорога", "speed": 0.7, "cost": 120, "months": 6},
	{"name": "Царский тракт", "speed": 0.55, "cost": 260, "months": 10},
]
const ROAD_HARD := {"mountains": 2.0, "hills": 1.4, "forest": 1.3, "taiga": 1.4, "jungle": 1.6, "swamp": 1.7, "tundra": 1.2}
## Скорость походов по местности: степь быстрая, пески, джунгли, болота и горы медленные
const TERRAIN_SPEED := {"mountains": 1.5, "hills": 1.2, "forest": 1.2, "taiga": 1.25, "tundra": 1.2,
	"desert": 1.4, "jungle": 1.45, "swamp": 1.6, "steppe": 0.8}
const PERSON_F := ["ина", "ея", "ана", "ира", "ета", "ава", "мила", "слава", "ора", "ния"]

var w: Dictionary
var game
var court: Court
var faith: Faith
var war: War
var mobil: Mobil
var occup: Occup
var pirates: Pirates


## Жалованье за тысячу солдат в год: наёмник по контракту и паёк призванного
const MERC_PAY := 5.5
const MOB_RATION := 0.8

func _init(world: Dictionary, g) -> void:
	w = world
	game = g
	_prep_graph()
	court = Court.new(self)
	faith = Faith.new(self)
	war = War.new(self)
	mobil = Mobil.new(self)
	occup = Occup.new(self)
	pirates = Pirates.new(self)


# ---------- Горы и озёра на дорогах ----------

## Горы проходимы, но очень медленно: дорога через хребет вшестеро дольше.
## ИИ через горы не водит, а свои армии обходят хребет, если есть путь в обход.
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
	w["mount_edges"] = {}
	for sb in S:
		var keep: Array = []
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
			keep.append(nb)
			if frac >= 0.45:
				w["mount_edges"][key(sb.id, nb)] = true
				blocked += 1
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


## Тропа через горный хребет
func is_mount_edge(a: int, b: int) -> bool:
	return w.get("mount_edges", {}).has(key(a, b))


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
	_init_market()
	_init_fog()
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
	for n in w["nations"]:
		_est_init(n)
	court.init_all()
	faith.init_all()
	war.init_all()
	mobil.init_all()
	if routes.is_empty():
		refresh_routes()
	pirates.init_all()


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
	return (1.0 + minf(0.3, iron * 0.06) + gear_bonus(id)) * (0.85 + 0.15 * pay) * nb * court.army_mult(id) * faith.army_mult(id)


## Мечи, кони, луки и копья из запаса: чем больше на каждую тысячу воинов, тем сильнее войско
func gear_bonus(id: int) -> float:
	var st: Dictionary = nation(id).get("stock", {})
	if st.is_empty():
		return 0.0
	var men := maxf(1.0, float(strength(id)))
	return 0.15 * minf(1.0, float(st.get("swords", 0)) / men) + 0.1 * minf(1.0, float(st.get("horses", 0)) / men) \
		+ 0.1 * minf(1.0, float(st.get("weapons", 0)) / men)


func unit_cost(id: int) -> float:
	var barr: int = bld_count(id).get("barracks", 0)
	return UNIT_COST * (1.0 if has_res(id, "horses") else 1.25) * (1.0 - minf(0.3, barr * 0.1)) * war.doc_cost(id)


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
	for p in w["provinces"]:
		if p.owner == id:
			var keep := 1.0 - occup.ceded_share(p)
			dev += p.dev * (1.0 - 0.4 * region_ruin(p)) * (0.3 if p.get("revolt") else 1.0) * (0.3 if int(w["subs"][p.city].occ) >= 0 else 1.0) * keep
			pop += int(p.pop * keep)
			army += p.army
			count += 1
			farms += p.get("farm", 0)
	# поселения, полученные по миру в чужих областях: их доля людей и доходов
	for it in occup.foreign_parts(id):
		var fp: Dictionary = w["provinces"][int(it[0])]
		dev += fp.dev * float(it[1]) * (1.0 - 0.4 * region_ruin(fp))
		pop += int(fp.pop * float(it[1]))
	var levy := 0
	for a in w["armies"]:
		if a.owner == id:
			army += a.units
			if int(a.get("levy", -1)) >= 0:
				levy += a.units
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
	# Постройки: доход, налоги, содержание, казармы
	var bc := bld_count(id)
	var b_inc := 0.0
	var b_upk := 0.0
	var tax := 0.0
	for b in bc:
		var D: Dictionary = Buildings.DEFS[b]
		b_inc += (float(D.income) + float(D.get("trade_bonus", 0)) * tr) * bc[b]
		b_upk += float(D.upkeep) * bc[b]
		tax += float(D.get("tax", 0.0)) * bc[b]
	mult *= 1.0 + minf(0.3, tax)
	var em: Dictionary = n.get("eco_m", {})
	var tm: Dictionary = n.get("trade_m", {})
	var priv: Dictionary = n.get("privileges", {})
	# купцы: довольные торгуют бойче, привилегия купцов — пошлины вдвое меньше
	var mer := 1.0 + 0.15 * estate_loy01(n, "merchants")
	var duty_k := 0.5 if priv.has("merchants") else 1.0
	var trd_k = court.trade_mult(id) * faith.trade_mult(id)
	var goods_inc = trd_k * (float(em.get("sales", 0)) * mer + float(tm.get("export", 0)) * mer + float(tm.get("duties", 0)) * duty_k + float(tm.get("tolls", 0)) - float(tm.get("import", 0)) + float(tm.get("div", 0)) + float(tm.get("inv_in", 0)) - float(tm.get("inv_out", 0))) * 12.0
	var wages := float(em.get("wages", 0)) * 12.0 * (1.2 if n.get("privileges", {}).has("artisans") else 1.0) * (1.1 if n.get("privileges", {}).has("workers") else 1.0)
	# Казна: налоги поспевают за ценами только отчасти, а расходы растут вместе с ценами
	var pl := float(n.get("price_lvl", 1.0))
	var tax_k := float(n.get("tax_k", 1.0))
	var army_k := float(n.get("army_k", 1.0))
	var court_k := float(n.get("court_k", 1.0))
	var priv_k := 1.0 - (0.1 if priv.has("peasants") else 0.0) - (0.05 if priv.has("clergy") else 0.0) - (0.08 if priv.has("nobles") else 0.0)
	var taxes := (dev * 14.0 + pop / 1000.0 * 1.2 + farms * 6.0 + trade + mine_inc + b_inc) * mult * tax_k * (0.4 + 0.6 * pl) * priv_k
	# призванные не пашут и не работают: меньше товаров и налогов
	var mob_k: Array = mobil.econ_k(id)
	goods_inc *= float(mob_k[0])
	taxes *= float(mob_k[1])
	if n.get("war_economy", false):
		taxes *= 1.1
	var crown_k = court.tax_mult(id)
	taxes *= crown_k * faith.tax_mult(id)
	var pilgrims := faith.income(id)
	var occ_inc := occup.occ_income(id)
	var income = taxes + goods_inc + pilgrims + occ_inc
	var at_war_now := enemies_of(id).size() > 0
	# три вида войска: наёмники — дорогой контракт; призванные — только паёк, зато бьют по хозяйству;
	# остальные (стража, постоянное войско) — обычное жалованье. Ополчение вассалов — даром.
	var base := maxi(0, army - levy)
	var mercs := mini(int(n.get("mercs", 0)), base)
	var mob_units := mini(int(round(mobil.total_drawn(id))), base - mercs)
	var regular := base - mercs - mob_units
	var wk := (1.3 if at_war_now else 1.0) * army_k * pl * war.upkeep_mult(id)
	var army_upk := (regular * 2.2 + mob_units * MOB_RATION) * wk
	army_upk += mercs * MERC_PAY * pl
	var court_c := dev * 4.0 * court_k * pl
	var debt_pay := 0.0
	for ln in n.get("loans", []):
		debt_pay += float(ln.pay) * 12.0
	var schol := 40.0 * pl if priv.has("scholars") else 0.0
	var subs_y := 0.0
	for sd in n.get("subsidies", []):
		subs_y += float(sd.amount) * 12.0
	var inst_upk = court.upkeep(id) + faith.upkeep(id)
	var upkeep = army_upk + b_upk * pl + wages * pl + court_c + debt_pay + schol + inst_upk
	var barr: int = bc.get("barracks", 0)
	var mp_gain := (dev * 1.2 + barr * 3.0) * (1.3 if n.gov == "tribes" else 1.0) * (1.0 - float(n.get("weary", 0)) * 0.005)
	mp_gain *= court.mp_mult(id) * faith.mp_mult(id)
	mp_gain *= (1.0 + 0.2 * estate_loy01(n, "nobles")) * (1.2 if priv.has("nobles") else 1.0) * (1.0 + 0.1 * estate_loy01(n, "peasants"))
	return {"dev": dev, "pop": pop, "army": army, "provinces": count, "trade": trade * mult, "mines": mine_inc * mult,
		"buildings": b_inc * mult, "b_upkeep": b_upk, "goods": goods_inc, "wages": wages,
		"sales": float(em.get("sales", 0)) * 12.0, "export": float(tm.get("export", 0)) * 12.0,
		"import": float(tm.get("import", 0)) * 12.0, "duties": float(tm.get("duties", 0)) * 12.0,
		"delivery": float(tm.get("delivery", 0)) * 12.0, "tolls": float(tm.get("tolls", 0)) * 12.0,
		"div": float(tm.get("div", 0)) * 12.0, "inv_in": float(tm.get("inv_in", 0)) * 12.0, "inv_out": float(tm.get("inv_out", 0)) * 12.0,
		"toll_paid": float(tm.get("toll_paid", 0)) * 12.0,
		"taxes": taxes, "army_upk": army_upk, "mercs": mercs, "mercs_upk": mercs * MERC_PAY * pl,
		"mob_units": mob_units, "mob_upk": mob_units * MOB_RATION * wk, "reg_units": regular, "reg_upk": regular * 2.2 * wk, "court": court_c, "debt_pay": debt_pay, "b_upk_pl": b_upk * pl,
		"price_lvl": pl, "debt": debt_of(id), "subsidies": subs_y,
		"crown_k": crown_k, "inst_upk": inst_upk, "pilgrims": pilgrims, "faith_k": faith.tax_mult(id), "levy": levy, "trade_k": trd_k,
		"occ_inc": occ_inc, "mob_goods_k": mob_k[0], "mob_tax_k": mob_k[1], "labor_loss": mob_k[2],
		"income": income, "upkeep": upkeep, "net": income - upkeep, "mp_gain": mp_gain, "mp_cap": dev * 8.0 + barr * 10.0}


# ---------- Новости ----------

func add_log(text: String, kind := "info", about: Array = []) -> void:
	if text.length() > 0:
		text = text[0].to_upper() + text.substr(1)
	w["log_total"] = int(w.get("log_total", 0)) + 1
	w["log"].append({"year": game.year, "month": game.month, "text": text, "kind": kind, "about": about})
	if w["log"].size() > 300:
		w["log"] = w["log"].slice(w["log"].size() - 300)


# ---------- Наём и стройки ----------

func recruit(id: int, pid: int, count: int) -> Dictionary:
	# Войско больше не возникает в городе сразу: его собирают мобилизацией (scripts/mobil.gd)
	return mobil.mobilize(id, pid, count)


func _recruit_old(id: int, pid: int, count: int) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var n := nation(id)
	if p.owner != id:
		return {"ok": false, "why": "Это не ваша провинция."}
	var uc := unit_cost(id)
	var can := mini(count, int(floor(n.gold / uc)))
	can = mini(can, int(n.manpower))
	if can <= 0:
		return {"ok": false, "why": "Не хватает монет." if n.gold < uc else "Не хватает людей: подождите новобранцев."}
	n.gold -= can * uc
	n.manpower -= can
	p.army += can
	return {"ok": true, "count": can, "cost": can * uc}


func build_cost(p: Dictionary, kind: String) -> float:
	return roundf(_build_cost0(p, kind) * (float(nation(p.owner).get("price_lvl", 1.0)) * scholars_k(p.owner) if p.owner >= 0 else 1.0))


func _build_cost0(p: Dictionary, kind: String) -> float:
	var stone := 0.75 if p.owner >= 0 and has_res(p.owner, "stone") else 1.0
	match kind:
		"dev":
			return (50.0 + p.dev * 35.0) * stone
		"fort":
			return (80.0 + p.fort * 60.0) * stone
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
	if kind == "dev" and p.dev >= 8:
		return {"ok": false, "why": "Город уже самый большой."}
	if kind == "fort" and p.fort >= 3:
		return {"ok": false, "why": "Стены уже самые крепкие."}
	if kind == "farm" and p.get("farm", 0) >= 3:
		return {"ok": false, "why": "Ферм уже три."}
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
	else:
		p.farm = p.get("farm", 0) + 1
	if p.owner == game.player:
		event.emit("built", {"pid": p.id, "t": t})


# ---------- Войска ----------

func muster(id: int, pid: int, half := false) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	if p.owner != id or p.army <= 0:
		return {"ok": false, "why": "В городе нет войска."}
	var n: int = p.army if not half else maxi(1, p.army / 2)
	p.army -= n
	var a := {"id": w["next_army"], "owner": id, "units": n, "at": p.city, "path": [], "prog": 0.0, "edge": 0.0}
	w["next_army"] += 1
	w["armies"].append(a)
	return {"ok": true, "army": a}


## Войско встаёт в город своей провинции
func disband_into_city(a: Dictionary) -> bool:
	var sb: Dictionary = w["subs"][a.at]
	var p: Dictionary = w["provinces"][sb.region]
	if p.owner != a.owner or sb.kind != "city" or a.path.size() > 0:
		return false
	# в городе стоит только стража столицы; остальное войско стоит в поле или распускается
	if int(nation(a.owner).capital) != int(p.id) or int(p.army) + int(a.units) > mobil.guard_cap(a.owner):
		return false
	p.army += a.units
	w["armies"].erase(a)
	return true


func split(a: Dictionary) -> Dictionary:
	if a.units < 2:
		return {}
	var half: int = a.units / 2
	var r: Dictionary = war.comp(a)
	var rb := {}
	for k in r:
		rb[k] = float(r[k]) * float(half) / float(a.units)
		r[k] = float(r[k]) - float(rb[k])
	a.units -= half
	var b := {"id": w["next_army"], "owner": a.owner, "units": half, "at": a.at, "path": [], "prog": 0.0, "edge": 0.0,
		"regs": rb, "morale": a.morale, "exp": a.exp, "supply": a.supply, "gen": -1, "stance": a.stance, "siege": -1}
	w["next_army"] += 1
	w["armies"].append(b)
	return b


func merge(ids: Array) -> Dictionary:
	var list: Array = []
	for i in ids:
		var a := army_by_id(i)
		if not a.is_empty():
			list.append(a)
	if list.size() < 2:
		return {}
	var main: Dictionary = list[0]
	for a in list.slice(1):
		war.merge_into(main, a)
		main.units += a.units
		w["armies"].erase(a)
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
			war.merge_into(leader, b)
			leader.units += b.units
			w["armies"].erase(b)
		else:
			var r := order_move(b, leader.at)
			if r.ok:
				moving += 1
	return {"ok": true, "leader": leader, "moving": moving}


## Можно ли войску этой страны войти в поселение
func can_enter(owner: int, sid: int) -> bool:
	var sb: Dictionary = w["subs"][sid]
	var o: int = occup.sub_owner(sb)
	return o == owner or o < 0 or allied(owner, o) or at_war(owner, o)


func _sub_dist(a: int, b: int) -> float:
	var A: Dictionary = w["subs"][a]
	var B: Dictionary = w["subs"][b]
	return Vector2(A.x - B.x, A.y - B.y).length()


func edge_hours(a: int, b: int) -> float:
	var hours := maxf(1.0, _sub_dist(a, b) * 0.22)
	if is_lake_edge(a, b):
		# Через озеро: вброд, на плотах, по льду — в пять раз дольше
		return hours * 5.0
	if is_mount_edge(a, b):
		# Через горный хребет: узкие тропы, перевалы — вшестеро дольше
		return hours * 6.0
	var t: String = w["provinces"][w["subs"][b].region].terrain
	var rl := mini(road_of(int(w["subs"][a].region)), road_of(int(w["subs"][b].region)))
	return hours * float(TERRAIN_SPEED.get(t, 1.0)) * float(ROADS[rl].speed)


func road_of(pid: int) -> int:
	return clampi(int(w["provinces"][pid].get("road", 0)), 0, ROADS.size() - 1)


## Можно ли проложить дорогу следующего уровня: цена с поправкой на местность
func road_offer(nid: int, pid: int) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var lvl := road_of(pid)
	if lvl >= ROADS.size() - 1:
		return {"ok": false, "why": "лучше дороги не бывает"}
	var R: Dictionary = ROADS[lvl + 1]
	var cost := int(round(float(R.cost) * float(ROAD_HARD.get(String(p.terrain), 1.0))))
	var res := {"ok": true, "why": "", "to": lvl + 1, "name": R.name, "cost": cost, "months": int(R.months)}
	if int(p.owner) != nid:
		res.ok = false
		res.why = "не ваша область"
	elif p.has("road_build"):
		res.ok = false
		res.why = "уже строится"
	elif int(w["subs"][int(p.city)].occ) >= 0:
		res.ok = false
		res.why = "город занят врагом"
	elif float(nation(nid).gold) < cost:
		res.ok = false
		res.why = "не хватает денег"
	return res


func start_road(nid: int, pid: int) -> Dictionary:
	var o := road_offer(nid, pid)
	if not o.ok:
		return o
	nation(nid).gold = float(nation(nid).gold) - int(o.cost)
	w["provinces"][pid].road_build = {"to": int(o.to), "left": int(o.months)}
	return o


func _road_month() -> void:
	for p in w["provinces"]:
		if not p.has("road_build"):
			continue
		if int(p.owner) < 0:
			p.erase("road_build")
			continue
		if int(w["subs"][int(p.city)].occ) >= 0:
			continue
		var rb: Dictionary = p.road_build
		rb.left = int(rb.left) - 1
		if int(rb.left) > 0:
			continue
		p.road = int(rb.to)
		p.erase("road_build")
		w["road_ver"] = int(w.get("road_ver", 0)) + 1
		_land_dij.clear()
		add_log("В области %s проложили: %s." % [p.name, String(ROADS[int(p.road)].name).to_lower()], "build", [int(p.owner)])
		event.emit("road_built", {"pid": int(p.id), "owner": int(p.owner)})


## Кратчайший путь по поселениям (Дейкстра). Пустой массив — пути нет
func find_path(owner: int, from: int, to: int) -> Array:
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
		# Через чужие враждебные поселения проходим только к цели
		if cur != from and not _passable(owner, cur):
			continue
		for nb in S[cur].nb:
			if done.has(nb) or not can_enter(owner, nb):
				continue
			# Перевал вшестеро дольше дороги: ИИ сам обходит хребет, если есть обход, а нет — идёт через горы
			var nd: float = dist[cur] + edge_hours(cur, nb)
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


func path_hours(path: Array, from: int) -> float:
	var h := 0.0
	var prev := from
	for s in path:
		h += edge_hours(prev, s)
		prev = s
	return h


func order_move(a: Dictionary, dest: int) -> Dictionary:
	a.erase("halt")
	# стояло в своей точке — путь начнётся оттуда
	if a.path.is_empty() and a.has("spot"):
		a.from_spot = a.spot
	a.erase("spot")
	# из боя уходят с потерями
	if int(a.get("battle", -1)) >= 0 and dest != a.at:
		war.withdraw(a)
	var start: int = a.at
	if int(a.get("siege", -1)) >= 0 and dest != a.at:
		a.siege = -1
	# Войско уже в пути между поселениями: новый приказ — с того места, где оно стоит сейчас.
	# Либо идёт дальше к следующему поселению, либо разворачивается назад — что быстрее
	if not a.path.is_empty() and float(a.prog) > 0.0:
		var nxt: int = a.path[0]
		var e: float = maxf(1.0, float(a.edge))
		var done: float = clampf(float(a.prog), 0.0, e)
		var best_cost := INF
		var best_path: Array = []
		var back := false
		# вперёд
		var pf: Array = [] if dest == nxt else find_path(a.owner, nxt, dest)
		if dest == nxt or not pf.is_empty():
			best_cost = (e - done) + (path_hours(pf, nxt) if not pf.is_empty() else 0.0)
			best_path = [nxt] + pf
		# назад
		var pb: Array = [] if dest == start else find_path(a.owner, start, dest)
		if dest == start or not pb.is_empty():
			var cb: float = done + (path_hours(pb, start) if not pb.is_empty() else 0.0)
			if cb < best_cost:
				best_cost = cb
				best_path = [start] + pb
				back = true
		if best_path.is_empty():
			var o2: int = w["provinces"][w["subs"][dest].region].owner
			if o2 >= 0 and o2 != a.owner and not at_war(a.owner, o2) and not allied(a.owner, o2):
				return {"ok": false, "why": "С этой страной нет войны. Сначала объявите войну в «Дипломатии»."}
			return {"ok": false, "why": "Туда не пройти по суше."}
		if back:
			# Разворот на месте: та же дорога, но в обратную сторону
			a.erase("from_spot")
			a.at = nxt
			a.edge = edge_hours(nxt, start)
			a.prog = maxf(0.0, a.edge * (1.0 - done / e))
		a.path = best_path
		return {"ok": true, "hours": best_cost}
	var path := find_path(a.owner, start, dest)
	if path.is_empty():
		var o: int = w["provinces"][w["subs"][dest].region].owner
		if o >= 0 and o != a.owner and not at_war(a.owner, o) and not allied(a.owner, o):
			return {"ok": false, "why": "С этой страной нет войны. Сначала объявите войну в «Дипломатии»."}
		return {"ok": false, "why": "Туда не пройти по суше."}
	a.path = path
	a.prog = 0.0
	a.edge = edge_hours(start, path[0])
	return {"ok": true, "hours": path_hours(path, start)}


func hour() -> void:
	_month_step()
	_route_job_step()
	_move_armies()
	war.battles_hour()
	war.sea_hour()
	pirates.hour()
	if game.hour == 0:
		war.day()
		mobil.day()
	update_vis()
	# Военный ИИ разнесён по часам: одна страна за раз, без рывка в начале месяца.
	# Воюющие страны думают втрое чаще мирных: на войне всё решают дни
	_hour_n += 1
	if _hour_n % 16 == 0:
		var ids: Array = []
		for n in w["nations"]:
			if n.alive and n.id != game.player:
				ids.append(n.id)
				if not enemies_of(n.id).is_empty():
					ids.append(n.id)
					ids.append(n.id)
		if ids.size() > 0:
			_ai_turn = (_ai_turn + 1) % ids.size()
			var who: int = ids[_ai_turn]
			# у мирной страны тот же ход раз в 40+ часов, как раньше
			if not enemies_of(who).is_empty() or _hour_n % 48 == 0:
				_ai_military(who)
				war.ai(who)


var _hour_n := 0
var _ai_turn := 0


func _move_armies() -> void:
	for a in w["armies"].duplicate():
		if a.path.is_empty() or not w["armies"].has(a) or int(a.get("battle", -1)) >= 0:
			continue
		# остановлено приказом «Стой»: стоит там, где застал приказ, хоть посреди дороги
		if a.get("halt", false):
			continue
		a.prog += 1.0
		if a.prog >= a.edge:
			a.erase("from_spot")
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
					a.edge = edge_hours(a.at, a.path[0])
			# Дошли: свои войска в одном месте сливаются в одну армию
			if w["armies"].has(a) and a.path.is_empty() and int(a.get("battle", -1)) < 0:
				for b in w["armies"].duplicate():
					if b != a and b.owner == a.owner and b.at == a.at and b.path.is_empty() and int(b.get("battle", -1)) < 0:
						war.merge_into(a, b)
						a.units += b.units
						w["armies"].erase(b)
						event.emit("merged", {"into": a.id, "from": b.id})


func _arrive(a: Dictionary, sid: int) -> void:
	var sb: Dictionary = w["subs"][sid]
	var p: Dictionary = w["provinces"][sb.region]
	# Идёт бой: войско встаёт на свою сторону
	var ob: Dictionary = war.battle_at(sid)
	if not ob.is_empty():
		if war.join_battle(a, ob):
			return
	# Враг в поле: начинается бой — он длится часами (scripts/war.gd)
	var foes: Array = []
	for f in w["armies"]:
		if f != a and int(f.at) == sid and at_war(a.owner, f.owner) and int(f.get("battle", -1)) < 0:
			foes.append(f)
	if not foes.is_empty():
		war.start_battle(a, foes, p)
		return
	var o: int = occup.sub_owner(sb)
	if o == a.owner or allied(a.owner, o):
		if sb.occ >= 0 and sb.occ != a.owner and at_war(a.owner, sb.occ):
			if sb.kind == "city":
				occup.try_liberate(a, p)
				return
			sb.occ = -1
			changed_sub.emit(sid)
		return
	# свой (или союзный) занятый город: войско просто входит
	if sb.occ >= 0 and (sb.occ == a.owner or allied(a.owner, sb.occ)):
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
			# Занятую деревню грабят, но не стирают с лица земли
			sb.ruin = maxf(float(sb.get("ruin", 0.0)), 0.35)
			occup.hurt(p, {"farms": 0.08, "stores": 0.05})
			changed_sub.emit(sid)
		return
	_assault(a, p)


func _field_battle(a: Dictionary, f: Dictionary, p: Dictionary) -> bool:
	var where: int = a.at
	var td: float = TERRAIN_DEF[p.terrain]
	var bp: Array = war.battle_powers(a, f, String(p.terrain))
	var att := float(a.units) * army_bonus(a.owner) * float(bp[0])
	var def := float(f.units) * (1.0 + td * 0.5) * army_bonus(f.owner) * float(bp[1])
	# На озере (вброд, по льду) нападающий слаб, а проигравший теряет почти всех
	var lake: bool = a.get("via_lake", false)
	if lake:
		att *= 0.6
	var won := att > def
	var ua0: int = a.units
	var uf0: int = f.units
	if won:
		a.units = maxi(1, a.units - int(round(a.units * (def / att) * 0.5)))
		_defeat(f, a.at, lake)
	else:
		f.units = maxi(1, f.units - int(round(f.units * (att / def) * 0.5)))
		a.at = a.get("prev", a.at)
		_defeat(a, a.at, lake)
	# в бою ломают мечи и копья, гибнут кони
	_gear_loss(a.owner, ua0 - int(a.units) if w["armies"].has(a) else ua0)
	_gear_loss(f.owner, uf0 - int(f.units) if w["armies"].has(f) else uf0)
	war.after_battle(a, f, won, bp[2], String(w["subs"][where].name), String(p.terrain))
	occup.hurt(p, {"farms": 0.06, "roads": 0.04})
	var A := nation(a.owner)
	var F := nation(f.owner)
	add_log("Битва у %s%s. Победитель: %s. Проигравший: %s." % [w["subs"][where].name, " на озере" if lake else "", A.name if won else F.name, F.name if won else A.name], "war", [a.owner, f.owner])
	_war_point(a.owner if won else f.owner, f.owner if won else a.owner, 2)
	_strain(f.owner if won else a.owner, a.owner if won else f.owner, p)
	event.emit("battle", {"sub": where, "mine": a.owner == game.player or f.owner == game.player, "won_by": a.owner if won else f.owner})
	return won


func _assault(a: Dictionary, p: Dictionary) -> void:
	var o: int = p.owner
	var def := defense_of(p)
	var att := float(a.units) * army_bonus(a.owner) * (0.6 if a.get("via_lake", false) else 1.0)
	var name_def = nation(o).name if o >= 0 else "вольные племена"
	# Город за стенами: вместо безнадёжного штурма — осада
	if war.try_siege(a, p, att, def):
		return
	if att > def:
		a.units = maxi(1, a.units - int(round(a.units * (def / maxf(att, 1.0)) * 0.5)))
		if o >= 0 and not nation(o).has("rebel_of"):
			# город государства занимают, а не присоединяют: область отойдёт только по миру
			occup.take_city(p.id, a.owner, a)
			return
		capture(p.id, a.owner)
		add_log("%s берёт %s (%s)." % [nation(a.owner).name, p.name, name_def], "war" if o >= 0 else "expand", [a.owner, o])
		if o >= 0:
			_war_point(a.owner, o, 5)
			_strain(o, a.owner, p)
		event.emit("captured", {"pid": p.id, "by": a.owner, "from": o})
	else:
		p.army = maxi(0, p.army - int(round(p.army * (att / maxf(def, 1.0)) * 0.5)))
		a.at = a.get("prev", a.at)
		_defeat(a, a.at, a.get("via_lake", false))
		if o >= 0:
			add_log("%s отбивает атаку на %s (напала %s)." % [name_def, p.name, nation(a.owner).name], "war", [a.owner, o])
			_war_point(o, a.owner, 2)
			_strain(a.owner, o, p)
		event.emit("repelled", {"pid": p.id, "att": a.owner, "def": o})


## Поражение: войско теряет половину и больше (на озере — до 80%) и отходит
## к ближайшему своему поселению. Если отходить некуда или никого не осталось — оно разбито
func _defeat(a: Dictionary, from_sid: int, lake: bool, loss_k := -1.0) -> void:
	var loss := 0.8 if lake else randf_range(0.5, 0.7)
	if loss_k >= 0.0:
		loss = loss_k
	var left := int(floor(a.units * (1.0 - loss)))
	if left < 1:
		w["armies"].erase(a)
		return
	a.units = left
	a.path = []
	a.prog = 0.0
	var home := _nearest_own_sub(a.owner, from_sid)
	if home < 0 or not order_move(a, home).ok:
		if not disband_into_city(a) and home != from_sid:
			w["armies"].erase(a)


func _nearest_own_sub(id: int, from_sid: int) -> int:
	var S: Array = w["subs"]
	var fs: Dictionary = S[from_sid]
	var best := -1
	var best_d := INF
	for p in provinces_of(id):
		for sid in p.subs:
			var sb: Dictionary = S[sid]
			if sid == from_sid or (sb.occ >= 0 and sb.occ != id):
				continue
			var d := Vector2(sb.x - fs.x, sb.y - fs.y).length()
			if d < best_d:
				best_d = d
				best = sid
	return best


## Область переходит к новому хозяину. treaty — по мирному договору: без штурма, грабежа и пожаров
func capture(pid: int, new_owner: int, treaty := false) -> void:
	_bdirty = true
	court._vdirty = true
	var p: Dictionary = w["provinces"][pid]
	var old: int = p.owner
	_deed(new_owner, "conq", p.name)
	# Взятый штурмом город разрушен, вокруг разорены посёлки
	if not treaty:
		for sid0 in p.subs:
			var s0: Dictionary = w["subs"][sid0]
			s0.ruin = maxf(float(s0.get("ruin", 0.0)), 0.8 if s0.kind == "city" else 0.4)
		occup.hurt(p, {"houses": 0.5, "market": 0.4, "stores": 0.5, "castle": 0.5})
	if old >= 0 and new_owner >= 0 and old != new_owner and not treaty:
		_plunder(old, new_owner, p)
	if war.D.get("sieges", {}).has(str(pid)):
		war.end_siege(pid, "")
	p.owner = new_owner
	p.army = 0
	p.build = null
	p.drawn = 0.0
	p.erase("adm")
	p.erase("occ_since")
	p.resist = 0.0
	if not treaty:
		p.dev = maxi(1, p.dev - (1 if p.dev > 2 else 0))
		# При штурме рушится самая крепкая стена; начатые стройки брошены
		var cb: Array = w["subs"][p.city].get("bld", [])
		for wall in ["fortress", "castle", "wall_stone", "wall_wood"]:
			if cb.has(wall):
				cb.erase(wall)
				break
	for sid in p.subs:
		w["subs"][sid].occ = -1
		w["subs"][sid].gar = 0
		w["subs"][sid].cons = null
		w["subs"][sid].own = -1
	occup.mark_ceded()
	_recalc_region(p)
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
	if by >= 0 and not nation(by).is_empty():
		add_log("%s пала. Её земли взяла %s." % [nation(id).name, nation(by).name], "war", [id, by])
	else:
		add_log("%s распалась: её земли разошлись по рукам." % nation(id).name, "war", [id])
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
			w["armies"].erase(a)
	# города, занятые павшей страной, сразу возвращаются хозяевам; её поселения — хозяевам областей;
	# её предложения снимаются
	for sb in w["subs"]:
		if int(sb.get("own", -1)) == id:
			sb.own = -1
	_occupation_cleanup()
	w["pending"] = w["pending"].filter(func(x): return int(x.get("from", -1)) != id)
	event.emit("fallen", {"id": id, "by": by})


## Договоры, союзы и поселения не должны ссылаться на павшие страны
func _fix_dead_links() -> void:
	var dead := {}
	for n in w["nations"]:
		if not n.alive:
			dead[int(n.id)] = true
	if dead.is_empty():
		return
	for d in ["allies", "trades", "naps"]:
		for k in w[d].keys():
			var pr: PackedStringArray = String(k).split("|")
			if dead.has(int(pr[0])) or dead.has(int(pr[1])):
				w[d].erase(k)
	for bi in range(w["blocs"].size() - 1, -1, -1):
		var bl: Dictionary = w["blocs"][bi]
		var before: int = bl.members.size()
		bl.members = bl.members.filter(func(m): return not dead.has(int(m)))
		if bl.members.size() != before:
			_bloc_check(bi)
	for sb in w["subs"]:
		if dead.has(int(sb.get("own", -1))):
			sb.own = -1
			changed_sub.emit(sb.id)


## Страховка после любой передачи земель (мятеж, удел, вольность, объединение): у живой страны
## должна быть хоть одна область, и столица — своя. Иначе страна пала или переносит столицу.
func fix_nations() -> void:
	_fix_dead_links()
	for n in w["nations"]:
		if not n.alive:
			continue
		var own := provinces_of(n.id)
		var cap := int(n.capital)
		if own.is_empty():
			n.alive = false
			var by := int(w["provinces"][cap].owner) if cap >= 0 and cap < w["provinces"].size() else -1
			_on_fall(int(n.id), by)
		elif cap < 0 or cap >= w["provinces"].size() or int(w["provinces"][cap].owner) != int(n.id):
			own.sort_custom(func(x, y): return x.dev > y.dev)
			var old_name: String = String(w["provinces"][cap].name) if cap >= 0 and cap < w["provinces"].size() else "?"
			n.capital = int(own[0].id)
			n.stability = maxf(0.0, float(n.stability) - 10.0)
			add_log("%s лишилась столицы %s и перенесла двор в %s." % [n.name, old_name, own[0].name], "bad", [n.id])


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
	faith.on_war(a, b)
	return {"ok": true}


func _start_war(a: int, b: int) -> void:
	w["wars"][key(a, b)] = {"start": w["turn"]}
	w["trades"].erase(key(a, b))


func make_peace(a: int, b: int, treaty := false) -> void:
	# Мир без договора (ИИ, послы): победитель забирает занятое в пределах очков войны
	if not treaty and at_war(a, b):
		var sc := war_score(a, b)
		if absi(sc) >= 3:
			var wi := a if sc > 0 else b
			var lo := b if sc > 0 else a
			var t: Dictionary = occup.auto_terms(wi, lo)
			if not t.provs.is_empty() or int(t.rep) > 0:
				occup.apply_treaty(wi, lo, t)
				return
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
				sb.gar = 0
				changed_sub.emit(sb.id)
	_occupation_cleanup()
	add_log("%s и %s заключили мир." % [nation(a).name, nation(b).name], "peace", [a, b])
	# у договора своя контрибуция (или её нет — так решили на переговорах); общая пятилетняя — только для мира без договора
	if not treaty:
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
			if months >= 6 and not reachable(a, b) and absi(score) < 4:
				return {"yes": true, "why": "Война за морем никому не даётся: обе стороны рады разойтись."}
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
			# общий враг сближает: на просящего вот-вот нападёт тот, кого они сами боятся
			for x in w["nations"]:
				if x.alive and x.has("war_plan") and int(x.war_plan.t) == a and r >= 20 and (war.rival(b) == x.id or rel(b, x.id) < -20):
					return {"yes": true, "why": "У вас общий враг: %s." % x.base}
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
		# одно предложение от страны за раз, без завала просьбами
		if not w["pending"].any(func(x): return String(x.get("type", "")) == kind and int(x.get("from", -1)) == a):
			w["pending"].append({"type": kind, "from": a})
		return {"ok": true, "pending": true}
	ans = ai_answer(kind, b, a)
	if ans.yes:
		_accept(kind, a, b)
	else:
		add_rel(a, b, -2)
	return {"ok": ans.yes, "why": ans.why}


func _accept(kind: String, a: int, b: int) -> void:
	# ответ мог прийти, когда одной из стран уже нет
	if not nation(a).get("alive", false) or not nation(b).get("alive", false):
		return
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
	if r.type == "faction":
		court.answer_faction(int(r.fid), yes)
		return
	if r.type == "capit":
		if yes and at_war(int(r.from), int(r.to)):
			occup.apply_treaty(int(r.to), int(r.from), r.terms)
		return
	if r.type == "church":
		faith.answer_church(game.player, int(r.org), String(r.kind), yes)
		return
	if r.type == "crusade":
		var co := faith.org(r.org)
		if yes and not co.is_empty() and w["provinces"][int(r.pid)].owner >= 0:
			faith._launch_crusade(co, int(r.pid), game.player)
		elif not co.is_empty():
			co.opin[str(game.player)] = faith.opinion(co, game.player) - 15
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
		if nation(int(m)).get("alive", false) and int(m) != newcomer:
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
	flush_month()
	w["turn"] = int(w["turn"]) + 1
	_spies_month()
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
			p.army += 1
	# Остальное за месяц раскладываем по часам первого дня: так нет рывка-зависания в начале месяца
	_month_q = []
	# казна стран: по четыре страны за час
	var all_ids: Array = []
	for n in w["nations"]:
		if n.alive:
			all_ids.append(int(n.id))
	for i in range(0, all_ids.size(), 4):
		var grp: Array = all_ids.slice(i, i + 4)
		_month_q.append(["казна " + str(grp), func(): _treasury_month(grp)])
	_month_q += [
		["_weary_month(); _mood_month()", func(): _weary_month(); _mood_month()],
		["_estates_month()", func(): _estates_month()],
		["court.month()", func(): court.month()],
		["faith.month()", func(): faith.month()],
		["mobil.month()", func(): mobil.month()],
		["occup.month()", func(): occup.month()],
		["war.naval_month()", func(): war.naval_month()],
		["pirates.month()", func(): pirates.month()],
		["_war_economy_month()", func(): _war_economy_month()],
		["_stats_month()", func(): _stats_month()],
		["_occupation_cleanup(); _repair_month(); _build_month()", func(): fix_nations(); _occupation_cleanup(); _repair_month(); _build_month(); _road_month()],
		["_produce_month(); _market_month()", func(): _produce_month(); _market_month()],
		["_world_news(); _ai_chatter()", func(): _world_news(); _ai_chatter()],
	]
	var ids: Array = []
	for n in w["nations"]:
		if n.alive and n.id != game.player:
			ids.append(n.id)
	ids.shuffle()
	var mo: int = game.month
	# по две страны за час
	for i in range(0, ids.size(), 2):
		var pair: Array = ids.slice(i, i + 2)
		_month_q.append(["ИИ " + str(pair), func():
			for id in pair:
				if not nation(id).alive:
					continue
				if (id + mo) % 2 == 0:
					_ai_economy(id)
				if id % 6 == mo % 6:
					_ai_diplomacy(id)])
	if game.month == 0:
		_month_q.append(["год", func(): _year()])


var _month_q: Array = []


func _treasury_month(ids: Array) -> void:
	for id in ids:
		var n := nation(id)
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
					p.army -= 1
var _prof_on := OS.has_environment("STOLETIYA_PROF")


## Следующий кусок месячного хода (раз в час)
func _month_step() -> void:
	if not _month_q.is_empty():
		var it: Array = _month_q.pop_front()
		var f: Callable = it[1]
		var t0 := Time.get_ticks_usec()
		f.call()
		if _prof_on:
			var dt := Time.get_ticks_usec() - t0
			if dt > 30000:
				printerr("month step %s took %.0f ms" % [it[0], dt / 1000.0])


## Доделать месячный ход сразу (перед сохранением и в проверках)
func flush_month() -> void:
	while not _month_q.is_empty():
		_month_step()


## Разрушенное отстраивают: за год город снова целый. Под врагом ремонта нет
func _repair_month() -> void:
	for sb in w["subs"]:
		var r: float = sb.get("ruin", 0.0)
		if r > 0.0 and sb.occ < 0:
			var o: int = w["provinces"][sb.region].owner
			var k := 1.0
			if o >= 0:
				k = 0.5 + float(nation(o).get("stability", 50.0)) / 100.0
				if not enemies_of(o).is_empty():
					k *= 0.5
			sb.ruin = maxf(0.0, r - 0.06 * k)


## Насколько разорена область: меньше дохода, пока не отстроят
func region_ruin(p: Dictionary) -> float:
	var t := 0.0
	for sid in p.subs:
		t += float(w["subs"][sid].get("ruin", 0.0))
	return maxf(t / maxi(1, p.subs.size()), occup.damage(p))


func _year() -> void:
	war.year()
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
		var o: int = occup.sub_owner(sb)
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
			var single: Array = court.family(n.id).filter(func(c): return c.alive and int(c.spouse) < 0 and court.age(c) >= 17 and court.age(c) <= 45)
			if single.is_empty() or n.id == game.player or String(court.ct(n).get("succ", "")) == "priestly":
				return
			court._ai_find_match(single.pick_random(), false)
			return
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
			var pair = court.player_match(a.id)
			if not pair.is_empty():
				w["pending"].append({"type": "marriage", "from": a.id, "a": int(pair[0].id), "b": int(pair[1].id)})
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
			var ca = court.ch(r.get("a", -1))
			var cb = court.ch(r.get("b", -1))
			if yes and not ca.is_empty() and not cb.is_empty() and ca.alive and cb.alive and int(ca.spouse) < 0 and int(cb.spouse) < 0:
				court.marry(ca, cb)
				me.stability = minf(100, me.stability + 3)
			elif yes:
				add_rel(a.id, me.id, 15)
			else:
				add_rel(a.id, me.id, -10)


# ---------- ИИ стран ----------

func _ai_economy(id: int) -> void:
	var n := nation(id)
	var eco := economy(id)
	# лишнее золото идёт в войско, пока содержание не съедает доход
	var spare := maxf(0.0, float(n.gold) - 600.0)
	var want := mobil.ai_target(id)
	var have := strength(id) + mobil.queued(id)
	if have < want and n.gold > UNIT_COST * 6:
		# ИИ призывает по всей стране, но не больше, чем позволяет казна
		var gap := mini(want - have, int((n.gold - 40) / unit_cost(id)))
		if gap > 0:
			mobil.mobilize_all(id, gap)
	# на войне нанимают наёмников: богатые всегда, остальные — когда враг сильнее
	if enemies_of(id).size() > 0:
		var es := 0
		for e in enemies_of(id):
			es += strength(e.id)
		var behind := es > strength(id) * 1.1
		if (float(n.gold) > 1200 and randf() < 0.25) or (behind and float(n.gold) > 300 and randf() < 0.5):
			var offs: Array = merc_offers(id)
			offs.sort_custom(func(x, y): return float(x.units) / float(x.cost) > float(y.units) / float(y.cost))
			if offs.size() > 0 and float(offs[0].cost) < float(n.gold) * (0.6 if behind else 0.4):
				hire_mercs(id, offs[0])
	# Богатая казна не лежит без дела: несколько строек сразу
	for _k in clampi(int(n.gold / 350.0), 0, 6):
		_ai_build(id)


## Где набирать войско: в городе у границы, откуда ближе к цели; иначе в столице
func _recruit_place(id: int) -> int:
	var war := not enemies_of(id).is_empty()
	var best := -1
	var best_v := -1
	for p in provinces_of(id):
		var v := 0
		for q in p.nb:
			var o: int = w["provinces"][q].owner
			if (o < 0 and not war) or (o >= 0 and at_war(id, o)):
				v += 1
		if v > 0 and v * 10 + p.army > best_v:
			best_v = v * 10 + p.army
			best = p.id
	if best < 0:
		var cap: int = nation(id).capital
		if cap >= 0 and w["provinces"][cap].owner == id:
			best = cap
	return best


func _ai_diplomacy(id: int) -> void:
	var n := nation(id)
	if n.has("rebel_of"):
		return
	# Мир, если тяжело; если до врага не дойти по суше и флот не решает дело; если уже взяли своё
	for e in enemies_of(id):
		var months: int = int(w["turn"]) - int(w["wars"].get(key(id, e.id), {}).get("start", w["turn"]))
		var sc := war_score(id, e.id)
		if float(n.weary) > 50 or sc < -8:
			propose("peace", id, e.id)
		elif months >= 8 and not reachable(id, e.id) and absi(sc) < 4:
			propose("peace", id, e.id)
		elif months >= 6 and sc >= 6 and (float(n.weary) > 30 or float(e.weary) > 40 or months >= 18):
			propose("peace", id, e.id)
	if not enemies_of(id).is_empty():
		return
	var neighbors: Array = w["nations"].filter(func(m): return m.alive and m.id != id and are_neighbors(id, m.id))
	# Сосед стягивает войска к нашей границе: призываем людей и ищем защитника
	for m in neighbors:
		if m.has("war_plan") and int(m.war_plan.t) == id:
			if int(mobil.st(n).level) < 1:
				mobil.set_level(id, 1)
			var best_al := -1
			var best_s := 0
			for o in w["nations"]:
				if not o.alive or o.id == id or o.id == m.id or o.id == game.player or allied(id, o.id) or at_war(id, o.id):
					continue
				if rel(id, o.id) >= 25 and reachable(o.id, m.id) and strength(o.id) > best_s:
					best_s = strength(o.id)
					best_al = o.id
			if best_al >= 0 and randf() < 0.5:
				propose("alliance", id, best_al)
			break
	# Торговля и союзы с друзьями
	for m in neighbors:
		if not trading(id, m.id) and rel(id, m.id) >= 5 and randf() < 0.5:
			propose("trade", id, m.id)
		elif not allied(id, m.id) and rel(id, m.id) >= 55 and randf() < 0.3 and m.id != game.player:
			propose("alliance", id, m.id)
	# Война со слабым соседом
	_ai_econ_diplomacy(n)
	# Богатая казна и сильное войско толкают к войне; соперник — первая цель
	var rich := clampf(float(n.gold) / 2500.0, 0.0, 1.5)
	var rv: int = war.rival(id)
	var conq := strategy_of(id) == "conqueror"
	if randf() < n.aggr * 0.45 * float(STRATEGIES[strategy_of(id)].war) * (1.0 + rich) and float(n.weary) < 25:
		var my := strength(id)
		var best := -1
		var best_v := 0.0
		for m in neighbors:
			var lim := 10 + (15 if conq else 0) + (15 if m.id == rv else 0)
			if not can_declare(id, m.id).ok or rel(id, m.id) > lim:
				continue
			# кто кормит и одевает страну, на того не нападают
			if depends(id, m.id) > 0.18 and randf() < 0.7:
				continue
			var v := war_odds(id, m.id)
			if m.id == rv:
				v *= 1.15
			if v > (1.15 if conq or rich > 0.6 else 1.3) and v > best_v:
				best_v = v
				best = m.id
		if best >= 0 and not n.has("war_plan"):
			# Не сразу: сперва мобилизация и сбор войска у границы, через два месяца — война
			n.war_plan = {"t": best, "at": int(w["turn"]) + 2, "until": int(w["turn"]) + 6}
			if int(mobil.st(n).level) < 1:
				mobil.set_level(id, 1)
			if float(n.gold) > 700:
				var offs: Array = merc_offers(id)
				if offs.size() > 0 and float(offs[0].cost) < float(n.gold) * 0.35:
					hire_mercs(id, offs[0])
			if best == game.player or are_neighbors(game.player, id):
				add_log("Разведка: %s стягивает войска к границе страны %s." % [n.name, nation(best).name], "war", [id, best])
	# Замысел созрел: объявляем, если силы всё ещё на нашей стороне
	if n.has("war_plan"):
		var wp: Dictionary = n.war_plan
		var t: int = int(wp.t)
		if int(w["turn"]) > int(wp.until) or not nation(t).alive or not can_declare(id, t).ok:
			n.erase("war_plan")
		elif int(w["turn"]) >= int(wp.at):
			n.erase("war_plan")
			if war_odds(id, t) > 1.05:
				declare_war(id, t)
				if t == game.player:
					event.emit("toast", {"text": n.name + " объявляет вам войну!"})


func _ai_military(id: int) -> void:
	var enemies := enemies_of(id)
	var targets: Array = []
	if enemies.size() > 0:
		for p in w["provinces"]:
			var occ_by: int = w["subs"][p.city].occ
			if at_war(id, p.owner) and occ_by != id and not (occ_by >= 0 and allied(id, occ_by)):
				targets.append(p)
			elif p.owner == id and occ_by >= 0 and at_war(id, occ_by):
				# свои занятые города — освобождать в первую очередь
				targets.push_front(p)
	else:
		# В мирное время берём соседние вольные земли
		for p in provinces_of(id):
			for q in p.nb:
				var qp: Dictionary = w["provinces"][q]
				if qp.owner < 0 and not targets.has(qp):
					targets.append(qp)
	# Враги рядом: отступаем от превосходящих сил и закрываем свои города
	var foes: Array = w["armies"].filter(func(x): return at_war(id, int(x.owner)))
	var my_b := army_bonus(id)
	for a in armies_of(id).duplicate():
		if not w["armies"].has(a) or int(a.get("siege", -1)) >= 0:
			continue
		# в бою: уходим только если дело совсем плохо
		var bt: Dictionary = war.battle_of(a)
		if not bt.is_empty():
			var my_ch: float = float(bt.chance) if int(bt.ao) == id or allied(id, int(bt.ao)) and int(bt.do) != id else 100.0 - float(bt.chance)
			if my_ch < 15.0 and int(bt.hours) >= 3:
				var home1 := _nearest_own_city(id, a.at)
				if home1 >= 0:
					order_move(a, home1)
			continue
		var here: Dictionary = w["subs"][a.at]
		if occup.sub_owner(here) == id:
			continue
		var near := 0.0
		for f in foes:
			if _sub_dist(int(f.at), int(a.at)) < 26.0:
				near += float(f.units) * army_bonus(int(f.owner))
		if near > float(a.units) * my_b * 1.4:
			var home0 := _nearest_own_city(id, a.at)
			if home0 >= 0 and order_move(a, home0).ok:
				a.retreat = int(w["turn"]) + 1
	if enemies.size() > 0:
		var threatened: Array = []
		for p in provinces_of(id):
			if int(w["subs"][p.city].occ) >= 0:
				continue
			var pressure := 0.0
			for f in foes:
				if _sub_dist(int(f.at), int(p.city)) < 32.0:
					pressure += float(f.units) * army_bonus(int(f.owner))
			if pressure > 0.0:
				var prio := pressure * (3.0 if int(nation(id).capital) == int(p.id) else 1.0)
				threatened.append([prio, p, pressure])
		threatened.sort_custom(func(x, y): return x[0] > y[0])
		for th in threatened.slice(0, 3):
			var tp: Dictionary = th[1]
			var best_a: Dictionary = {}
			var best_d := INF
			for a in armies_of(id):
				if not a.path.is_empty() or int(a.get("siege", -1)) >= 0 or int(a.get("retreat", 0)) >= int(w["turn"]) or int(a.get("battle", -1)) >= 0:
					continue
				if float(a.units) * my_b < float(th[2]) * 0.8:
					continue
				var d := _sub_dist(int(a.at), int(tp.city))
				if d < best_d and d < 90.0:
					best_d = d
					best_a = a
			if not best_a.is_empty() and int(best_a.at) != int(tp.city):
				order_move(best_a, tp.city)
	# Войска в поле: к цели по силам (по настоящей дороге, а не по прямой); кому цель не по силам —
	# идёт к главной армии, а не сидит дома: на войне бьют кулаком, а не растопыренными пальцами
	var main := _main_army(id)
	for a in armies_of(id).duplicate():
		if not a.path.is_empty() or not w["armies"].has(a) or int(a.get("siege", -1)) >= 0 or int(a.get("retreat", 0)) >= int(w["turn"]) or int(a.get("battle", -1)) >= 0:
			continue
		# Две армии в одном месте сливаются
		for b in armies_of(id):
			if b != a and b.at == a.at and b.path.is_empty() and w["armies"].has(b) and int(b.get("battle", -1)) < 0 and int(b.get("siege", -1)) < 0:
				war.merge_into(a, b)
				a.units += b.units
				w["armies"].erase(b)
				if main == b:
					main = a
		var best := _best_target(a.at, targets, a.units, id)
		if best >= 0 and order_move(a, best).ok:
			continue
		if enemies.size() > 0 and not main.is_empty() and main != a and w["armies"].has(main) and _same_land(int(a.at), int(main.at)) \
				and _sub_dist(int(a.at), int(main.at)) > 3.0 and order_move(a, int(main.at)).ok:
			continue
		if disband_into_city(a):
			continue
		var home := _nearest_own_city(id, a.at)
		if home >= 0:
			order_move(a, home)
	# На войне войско из глубины страны тоже идёт в дело: к главной армии или прямо к цели
	if enemies.size() > 0:
		var sent := 0
		for p in provinces_of(id):
			if sent >= 3 or p.army < 3 or int(w["subs"][p.city].occ) >= 0:
				continue
			var keep := maxi(1, p.army / 3)
			var avail: int = p.army - keep
			var dest := _best_target(p.city, targets, avail, id)
			if dest < 0 and not main.is_empty() and w["armies"].has(main) and _same_land(int(p.city), int(main.at)) and int(main.at) != int(p.city):
				dest = int(main.at)
			if dest < 0:
				continue
			var a := {"id": w["next_army"], "owner": id, "units": avail, "at": p.city, "path": [], "prog": 0.0, "edge": 0.0}
			p.army -= avail
			w["next_army"] += 1
			w["armies"].append(a)
			if order_move(a, dest).ok:
				sent += 1
			else:
				disband_into_city(a)
	# Замысел войны: главная армия встаёт в своём городе у границы с будущим врагом
	if enemies.is_empty() and nation(id).has("war_plan"):
		var stage := _staging_city(id, int(nation(id).war_plan.t))
		if stage >= 0:
			for a in armies_of(id):
				if a.path.is_empty() and int(a.at) != stage and int(a.get("siege", -1)) < 0 and _same_land(int(a.at), stage):
					order_move(a, stage)
	if targets.is_empty():
		return
	# Из приграничных городов выводим войско, если его хватит на цель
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
		var best := _best_target(p.city, targets, avail, id)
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
	return (float(p.army) + city_militia(p)) * (1.0 + p.fort * 0.3 + float(TERRAIN_DEF[p.terrain])) * army_bonus(o) * faith.holy_def(p) + (1.0 if o < 0 else 0.0)


## Городское ополчение: горожане сами встают на стены (не войско, не уходит из города)
func city_militia(p: Dictionary) -> float:
	if p.owner < 0:
		return 0.0
	return 0.6 + float(p.fort) * 0.8 + float(p.dev) * 0.25


## Ближайшая цель, которую войско точно возьмёт (с запасом)
func _nearest_target(from_sub: int, targets: Array, units: int, id := -1) -> int:
	var fs: Dictionary = w["subs"][from_sub]
	var att := float(units) * army_bonus(id)
	var best := -1
	var best_d := INF
	for p in targets:
		# за стены можно идти и с меньшей силой: город возьмут осадой
		if att < (defense_of(p) * 0.8 + 1.0 if int(p.fort) >= 1 and p.owner >= 0 else defense_of(p) * 1.25 + 1.0):
			continue
		var c: Dictionary = w["subs"][p.city]
		var d := Vector2(c.x - fs.x, c.y - fs.y).length()
		if d < best_d:
			best_d = d
			best = p.city
	return best


## Цель для войска: среди тех, что ему по силам, — ближайшая по настоящей дороге (горы, озёра, обходы).
## Свои занятые города и вражеская столица ценнее: к ним идут и чуть дальше
func _best_target(from_sub: int, targets: Array, units: int, id := -1) -> int:
	var fs: Dictionary = w["subs"][from_sub]
	var att := float(units) * army_bonus(id)
	var comp := _land_comp()
	var cands: Array = []
	for p in targets:
		if comp[int(p.city)] != comp[from_sub]:
			continue
		if att < (defense_of(p) * 0.8 + 1.0 if int(p.fort) >= 1 and p.owner >= 0 else defense_of(p) * 1.25 + 1.0):
			continue
		var val := 1.0
		if p.owner == id:
			val = 2.2
		elif p.owner >= 0 and int(nation(p.owner).capital) == int(p.id):
			val = 1.6
		elif p.owner < 0:
			val = 0.8
		var c: Dictionary = w["subs"][p.city]
		cands.append([Vector2(c.x - fs.x, c.y - fs.y).length() / val, int(p.city), val])
	if cands.is_empty():
		return -1
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var best := -1
	var best_h := INF
	for c in cands.slice(0, 4):
		var pth := find_path(id, from_sub, int(c[1]))
		if pth.is_empty():
			continue
		var h := path_hours(pth, from_sub) / float(c[2])
		if h < best_h:
			best_h = h
			best = int(c[1])
	return best


## Во сколько раз мы сильнее страны b: её союзники за морем помогают слабо, а если она уже воюет
## с кем-то ещё, её войско делится
func war_odds(a: int, b: int) -> float:
	var their := float(strength(b))
	for al in allies_of(b):
		if al.id != a:
			their += float(strength(al.id)) * (1.0 if reachable(a, al.id) else 0.35)
	var busy := 0
	for e in enemies_of(b):
		if e.id != a:
			busy += 1
	their /= 1.0 + 0.4 * busy
	var mine := float(strength(a))
	for al in allies_of(a):
		if reachable(al.id, b):
			mine += float(strength(al.id)) * 0.5
	return mine / maxf(1.0, their)


## Свой город у границы, ближайший к столице будущего врага: там собирают войско
func _staging_city(id: int, foe: int) -> int:
	var fc: Dictionary = w["subs"][int(w["provinces"][int(nation(foe).capital)].city)]
	var best := -1
	var best_d := INF
	for p in provinces_of(id):
		if int(w["subs"][p.city].occ) >= 0:
			continue
		var border := false
		for q in p.nb:
			if int(w["provinces"][q].owner) == foe:
				border = true
				break
		if not border:
			continue
		var c: Dictionary = w["subs"][p.city]
		var d := Vector2(c.x - fc.x, c.y - fc.y).length()
		if d < best_d:
			best_d = d
			best = int(p.city)
	return best


## Главная армия страны: самая большая из тех, что не заняты осадой
func _main_army(id: int) -> Dictionary:
	var best: Dictionary = {}
	for a in armies_of(id):
		if int(a.get("siege", -1)) >= 0:
			continue
		if best.is_empty() or int(a.units) > int(best.units):
			best = a
	return best


func _same_land(a: int, b: int) -> bool:
	var comp := _land_comp()
	return comp[a] == comp[b]


## Можно ли вообще дойти до врага по суше (иначе война только на море)
func reachable(a: int, b: int) -> bool:
	var comp := _land_comp()
	var mine := {}
	for p in provinces_of(a):
		mine[comp[int(p.city)]] = true
	for p in provinces_of(b):
		if mine.has(comp[int(p.city)]):
			return true
	return false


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
	# дороги: богатые и мирные мостят пути к главным городам
	if not war and randf() < 0.08:
		var best: Dictionary = {}
		for pr in own:
			if road_of(int(pr.id)) < 3 and not pr.has("road_build") and (best.is_empty() or int(pr.dev) - road_of(int(pr.id)) * 2 > int(best.dev) - road_of(int(best.id)) * 2):
				best = pr
		if not best.is_empty():
			var ro := road_offer(id, int(best.id))
			if ro.ok and float(n.gold) > int(ro.cost) + 150:
				start_road(id, int(best.id))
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
	if routes.is_empty():
		refresh_routes()
	elif game.month == 0 and _route_job.is_empty():
		# раз в год пути пересчитываются понемногу каждый час, а не одним рывком
		_start_route_job()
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

## Новые свойства областей (мобилизация, оккупация, восстановление) — отдельно от старого формата
const PEXT_KEYS := ["drawn", "adm", "resist", "occ_since", "rebuild", "dmg", "ceded", "ceded_t"]


func _save_pext() -> Dictionary:
	var out := {}
	for p in w["provinces"]:
		var e := {}
		for k in PEXT_KEYS:
			if p.has(k) and p[k] != null:
				e[k] = p[k]
		if not e.is_empty():
			out[str(p.id)] = e
	return out


func _load_pext(d: Dictionary) -> void:
	for k in d:
		var pid := int(k)
		if pid < 0 or pid >= w["provinces"].size():
			continue
		var p: Dictionary = w["provinces"][pid]
		for kk in d[k]:
			p[kk] = d[k][kk]


func to_save() -> Dictionary:
	flush_month()
	var nations: Array = []
	for n in w["nations"]:
		var c: Dictionary = n.duplicate(true)
		c.color = (n.color as Color).to_html(false)
		nations.append(c)
	var provs: Array = []
	for p in w["provinces"]:
		provs.append([p.owner, p.army, p.dev, p.fort, p.get("farm", 0), p.pop, p.get("build"), p.get("mine", 0)])
	var occ: Array = []
	var ruins: Array = []
	var subown: Array = []
	for sb in w["subs"]:
		if sb.occ >= 0:
			occ.append([sb.id, sb.occ, int(sb.get("gar", 0))])
		if float(sb.get("ruin", 0.0)) > 0.0:
			ruins.append([sb.id, snappedf(float(sb.ruin), 0.01)])
		if int(sb.get("own", -1)) >= 0:
			subown.append([sb.id, int(sb.own)])
	return {
		"v": 1, "seed": w["seed"], "size": w["size"], "player": game.player,
		"date": [game.year, game.month, game.day, game.hour],
		"nations": nations, "provinces": provs, "occ": occ, "armies": w["armies"], "next_army": w["next_army"],
		"rel": w["rel"], "wars": w["wars"], "allies": w["allies"], "naps": w["naps"], "truces": w["truces"],
		"trades": w["trades"], "pending": w["pending"], "log": w["log"], "log_total": w["log_total"], "turn": w["turn"],
		"explored": Array(w["explored"]), "known": Array(w["known"]), "spy_ops": w["spy_ops"], "tut": w.get("tut", {}),
		"blocs": w.get("blocs", []), "ruins": ruins, "bld": _save_bld(),
		"market": w.get("market", {}), "prices": w.get("prices", {}), "embargo": w.get("embargo", {}),
		"unions": w.get("unions", []), "shocks": w.get("shocks", []),
		"revolts": w["provinces"].filter(func(p): return p.get("revolt")).map(func(p): return [p.id, p.revolt]),
		"investments": w.get("investments", []),
		"court": court.to_save(),
		"faith": faith.to_save(),
		"war": war.to_save(),
		"mobil_v": int(w.get("mobil_v", 0)),
		"pext": _save_pext(),
		"subown": subown,
		"pirates": w.get("pirates", {}),
	}


func apply_save(s: Dictionary) -> void:
	for i in s.nations.size():
		var n: Dictionary = s.nations[i]
		n.color = Color(n.color)
		n.id = int(n.id)
		n.capital = int(n.capital)
		if i < w["nations"].size():
			w["nations"][i] = n
		else:
			w["nations"].append(n)
	for i in s.provinces.size():
		var p: Dictionary = w["provinces"][i]
		var d: Array = s.provinces[i]
		p.owner = int(d[0])
		p.army = int(d[1])
		p.dev = int(d[2])
		p.fort = int(d[3])
		p.farm = int(d[4])
		p.pop = int(d[5])
		p.build = d[6]
		p.mine = int(d[7]) if d.size() > 7 else 0
	for sb in w["subs"]:
		sb.occ = -1
	var ns: int = w["subs"].size()
	for o in s.occ:
		if int(o[0]) < ns:
			w["subs"][int(o[0])].occ = int(o[1])
			w["subs"][int(o[0])].gar = int(o[2]) if o.size() > 2 else 1
	for sb in w["subs"]:
		sb.ruin = 0.0
	for r in s.get("ruins", []):
		if int(r[0]) < ns:
			w["subs"][int(r[0])].ruin = float(r[1])
	var arm: Array = []
	for a in s.armies:
		a.id = int(a.id)
		a.owner = int(a.owner)
		a.units = int(a.units)
		a.at = int(a.at)
		if a.has("prev"):
			a.prev = int(a.prev)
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
	if s.has("tut") and typeof(s.tut) == TYPE_DICTIONARY and not s.tut.is_empty():
		w["tut"] = {"step": int(s.tut.get("step", 0)), "skip": bool(s.tut.get("skip", false)), "tier": int(s.tut.get("tier", 3))}
		if s.tut.has("course"):
			w["tut"].course = String(s.tut.course)
			w["tut"].target = int(s.tut.get("target", -1))
			w["tut"].start_provs = int(s.tut.get("start_provs", 999))
	routes.clear()
	w["investments"] = []
	for iv in s.get("investments", []):
		w["investments"].append({"inv": int(iv.inv), "host": int(iv.host), "sub": int(iv.sub), "bld": String(iv.bld), "since": int(iv.since)})
	for p in w["provinces"]:
		p.revolt = null
	for rv in s.get("revolts", []):
		if int(rv[0]) < w["provinces"].size():
			var r2: Dictionary = rv[1]
			r2.units = int(r2.units)
			r2.months = int(r2.months)
			w["provinces"][int(rv[0])].revolt = r2
	_init_market()
	if s.has("prices"):
		for g in s.prices:
			if Buildings.GOODS.has(g):
				w["prices"][g] = float(s.prices[g])
		for g in s.get("market", {}):
			if Buildings.GOODS.has(g):
				w["market"][g] = s.market[g]
		w["embargo"] = s.get("embargo", {})
		var un: Array = []
		for u in s.get("unions", []):
			var mem: Array = []
			for m in u.members:
				mem.append(int(m))
			un.append({"name": u.name, "members": mem, "since": int(u.get("since", 0))})
		w["unions"] = un
		w["shocks"] = s.get("shocks", [])
	var blocs: Array = []
	for b in s.get("blocs", []):
		var mem: Array = []
		for m in b.members:
			mem.append(int(m))
		blocs.append({"name": b.name, "members": mem, "since": int(b.since)})
	w["blocs"] = blocs
	for n in w["nations"]:
		if not n.has("stock"):
			n.stock = _new_stock()
	if s.has("bld"):
		for sb in w["subs"]:
			sb.bld = []
			sb.cons = null
		for e in s.bld:
			if int(e[0]) >= w["subs"].size():
				continue
			var sb: Dictionary = w["subs"][int(e[0])]
			var list: Array = []
			for b in e[1]:
				if Buildings.DEFS.has(str(b)):
					list.append(str(b))
			sb.bld = list
			if e.size() > 2 and e[2]:
				var c: Dictionary = e[2]
				sb.cons = {"id": str(c.id), "left": int(c.left), "total": int(c.total)}
		for p in w["provinces"]:
			_recalc_region(p)
	else:
		_migrate_buildings(false)
	for n in w["nations"]:
		_est_init(n)
	court.apply_save(s.get("court", {}))
	faith.apply_save(s.get("faith", {}))
	war.apply_save(s.get("war", {}))
	w["mobil_v"] = int(s.get("mobil_v", 0))
	_load_pext(s.get("pext", {}))
	if s.has("pirates") and typeof(s.pirates) == TYPE_DICTIONARY and not s.pirates.is_empty():
		w["pirates"] = s.pirates
		for f in w["pirates"].get("fleets", []):
			f.id = int(f.id)
			f.ships = int(f.ships)
			f.months = int(f.months)
	else:
		pirates.init_all()
	for sb in w["subs"]:
		sb.own = -1
	for so in s.get("subown", []):
		if int(so[0]) < w["subs"].size():
			w["subs"][int(so[0])].own = int(so[1])
	occup.mark_ceded()
	mobil.apply_save()
	_bdirty = true


# ---------- Торговые пути ----------
## Товар едет от столицы продавца к столице покупателя самым дешёвым путём: караваном по суше,
## баржами по рекам или кораблями по морю. Морской путь идёт от порта до порта; портом служит
## поселение у моря с пристанью, верфью или торговым портом (у торгового порта дешевле), или
## столица на берегу. Узкие проливы держит ближняя к ним страна: чужим она берёт за проход 5%,
## а во время войны с ней пролив закрыт. Доставка дорожает с расстоянием, склады и караван-сараи
## её удешевляют. Покупатель скорее берёт товар у ближнего продавца.

const STRAIT_TOLL := 0.05
const ROUTE_MAX := 0.75          # дороже этого везти невыгодно: торговли нет
const HARBOR_BLD := ["trade_port", "shipyard", "war_port", "fishery"]

var _rt_ready := false
var _sea_R := 4
var _sea_W := 0
var _sea_H := 0
var _sea := PackedByteArray()
var _strait_of := PackedInt32Array()
var straits: Array = []              # {id, name, x, y, region}
var _sea_bfs := {}                   # клетка → [dist, prev]
var _land_dij := {}                  # поселение → [dist, prev, river]
var routes := {}                     # key(a, b) → путь
var route_flow := {}                 # key(a, b) → сколько монет товара прошло за месяц
var routes_ver := 0


func _route_prep() -> void:
	if _rt_ready or not w.has("prov_of"):
		return
	_rt_ready = true
	var W: int = w["W"]
	var H: int = w["H"]
	var po: PackedInt32Array = w["prov_of"]
	var lk: PackedInt32Array = w.get("lake_id", PackedInt32Array())
	_sea_R = maxi(3, int(W / 220))
	var R := _sea_R
	_sea_W = int(ceil(W / float(R)))
	_sea_H = int(ceil(H / float(R)))
	_sea.resize(_sea_W * _sea_H)
	for cy in _sea_H:
		for cx in _sea_W:
			var k := 0
			for o in [Vector2i(R / 2, R / 2), Vector2i(0, 0), Vector2i(R - 1, 0), Vector2i(0, R - 1), Vector2i(R - 1, R - 1)]:
				var x := mini(W - 1, cx * R + o.x)
				var y := mini(H - 1, cy * R + o.y)
				var i := y * W + x
				if po[i] < 0 and (lk.is_empty() or lk[i] < 0):
					k += 1
			_sea[cy * _sea_W + cx] = 1 if k >= 2 else 0
	# Узкие места: вода, где суша близко с двух сторон по одной линии
	_strait_of.resize(_sea_W * _sea_H)
	_strait_of.fill(-1)
	var narrow := PackedByteArray()
	narrow.resize(_sea_W * _sea_H)
	var K := 3
	for cy in _sea_H:
		for cx in _sea_W:
			if _sea[cy * _sea_W + cx] == 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				if _land_within(cx, cy, d, K) and _land_within(cx, cy, -d, K):
					narrow[cy * _sea_W + cx] = 1
					break
	# Проливы — связные кусочки узкой воды; у каждого есть хозяин — ближняя область
	straits = []
	for i in narrow.size():
		if narrow[i] == 0 or _strait_of[i] >= 0:
			continue
		var sid := straits.size()
		var stack: Array = [i]
		_strait_of[i] = sid
		var sx := 0.0
		var sy := 0.0
		var cnt := 0
		while stack.size() > 0:
			var c: int = stack.pop_back()
			var cx := c % _sea_W
			var cy := c / _sea_W
			sx += cx
			sy += cy
			cnt += 1
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx: int = cx + dx
					var ny: int = cy + dy
					if nx < 0 or ny < 0 or nx >= _sea_W or ny >= _sea_H:
						continue
					var j := ny * _sea_W + nx
					if narrow[j] == 1 and _strait_of[j] < 0:
						_strait_of[j] = sid
						stack.append(j)
		var px := (sx / cnt + 0.5) * R
		var py := (sy / cnt + 0.5) * R
		var reg := _nearest_land_region(px, py)
		var nm := "Пролив" if reg < 0 else "Пролив у " + str(w["provinces"][reg].name)
		straits.append({"id": sid, "name": nm, "x": px, "y": py, "region": reg, "size": cnt})
	# Реки: поселения на реке возят товар баржами
	var so: PackedInt32Array = w.get("sub_of", PackedInt32Array())
	for sb in w["subs"]:
		sb.river = false
	if not so.is_empty():
		for r in w.get("rivers", []):
			var pts: PackedVector2Array = r.pts
			for v in pts:
				for o in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
					var x := int(v.x + o.x)
					var y := int(v.y + o.y)
					if x < 0 or y < 0 or x >= W or y >= H:
						continue
					var s2 := so[y * W + x]
					if s2 >= 0:
						w["subs"][s2].river = true


func _land_within(cx: int, cy: int, d: Vector2i, K: int) -> bool:
	for t in range(1, K + 1):
		var x := cx + d.x * t
		var y := cy + d.y * t
		if x < 0 or y < 0 or x >= _sea_W or y >= _sea_H:
			return false
		if _sea[y * _sea_W + x] == 0:
			return true
	return false


func _nearest_land_region(px: float, py: float) -> int:
	var best := -1
	var bd := INF
	for p in w["provinces"]:
		var d := Vector2(p.x - px, p.y - py).length_squared()
		if d < bd:
			bd = d
			best = p.id
	return best


func strait_owner(st: Dictionary) -> int:
	if int(st.region) < 0:
		return -1
	return int(w["provinces"][st.region].owner)


## Ближняя к поселению клетка моря на крупной сетке
func _sea_cell(sid: int) -> int:
	var sb: Dictionary = w["subs"][sid]
	var cx := int(sb.x / _sea_R)
	var cy := int(sb.y / _sea_R)
	var best := -1
	var bd := 99
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var x := cx + dx
			var y := cy + dy
			if x < 0 or y < 0 or x >= _sea_W or y >= _sea_H:
				continue
			if _sea[y * _sea_W + x] == 1 and absi(dx) + absi(dy) < bd:
				bd = absi(dx) + absi(dy)
				best = y * _sea_W + x
	return best


func _sea_from(cell: int) -> Array:
	if _sea_bfs.has(cell):
		return _sea_bfs[cell]
	var n := _sea_W * _sea_H
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	dist[cell] = 0
	var q := PackedInt32Array([cell])
	var qi := 0
	while qi < q.size():
		var c := q[qi]
		qi += 1
		var cx := c % _sea_W
		var cy := c / _sea_W
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var x: int = cx + d.x
			var y: int = cy + d.y
			if x < 0 or y < 0 or x >= _sea_W or y >= _sea_H:
				continue
			var j := y * _sea_W + x
			if _sea[j] == 1 and dist[j] < 0:
				dist[j] = dist[c] + 1
				prev[j] = c
				q.append(j)
	var res := [dist, prev]
	_sea_bfs[cell] = res
	return res


## Дейкстра по поселениям от одного: часы пути и сколько из них по реке
func _land_from(src: int) -> Array:
	if _land_dij.has(src):
		return _land_dij[src]
	var S: Array = w["subs"]
	var dist := {src: 0.0}
	var riv := {src: 0.0}
	var prev := {}
	var done := {}
	var hk: Array = [0.0]
	var hv: Array = [src]
	while hv.size() > 0:
		var cur: int = hv[0]
		_heap_pop(hk, hv)
		if done.has(cur):
			continue
		done[cur] = true
		for nb in S[cur].nb:
			if done.has(nb):
				continue
			var e := edge_hours(cur, nb)
			var on_r: bool = S[cur].get("river", false) and S[nb].get("river", false)
			if on_r:
				e *= 0.45
			var nd: float = dist[cur] + e
			if not dist.has(nb) or nd < dist[nb]:
				dist[nb] = nd
				riv[nb] = float(riv[cur]) + (e if on_r else 0.0)
				prev[nb] = cur
				_heap_push(hk, hv, nd, nb)
	var res := [dist, prev, riv]
	_land_dij[src] = res
	return res


func trade_hub(id: int) -> int:
	var n := nation(id)
	if n.capital < 0 or n.capital >= w["provinces"].size():
		return -1
	var p: Dictionary = w["provinces"][n.capital]
	if p.owner != id:
		var own := provinces_of(id)
		if own.is_empty():
			return -1
		p = own[0]
	return int(p.city)


## Порт страны: торговый порт, иначе верфь, военный порт или пристань, иначе столица у моря
func trade_port(id: int) -> int:
	var best := -1
	var best_v := -1.0
	var hub := trade_hub(id)
	for p in provinces_of(id):
		for sid in p.subs:
			var sb: Dictionary = w["subs"][sid]
			if not sb.get("coast", false) or sb.occ >= 0:
				continue
			var b: Array = sb.get("bld", [])
			var v := -1.0
			if b.has("trade_port"):
				v = 3.0
			elif b.has("shipyard") or b.has("war_port"):
				v = 2.0
			elif b.has("fishery") or sid == hub:
				v = 1.0
			elif sb.kind == "city":
				# без пристани: лодки грузят с берега, дороже
				v = 0.3
			if v < 0:
				continue
			if hub >= 0:
				v -= _sub_dist(sid, hub) * 0.001
			if v > best_v:
				best_v = v
				best = sid
	return best


func _bld_any(id: int, bid: String) -> bool:
	return bld_count(id).get(bid, 0) > 0


## Сколько стоит доставка от a к b, доля цены, и сам путь
func _make_route(a: int, b: int) -> Dictionary:
	var ha := trade_hub(a)
	var hb := trade_hub(b)
	if ha < 0 or hb < 0:
		return {}
	var land_k := 1.0
	for x in [a, b]:
		if _bld_any(x, "caravanserai"):
			land_k -= 0.15
		if _bld_any(x, "warehouse"):
			land_k -= 0.1
	var best := {}
	# по суше и рекам
	var L := _land_from(ha)
	if L[0].has(hb):
		var hrs: float = L[0][hb]
		var rv: float = L[2][hb]
		var pts := PackedVector2Array()
		var c := hb
		while c != ha and L[1].has(c):
			pts.append(Vector2(w["subs"][c].x, w["subs"][c].y))
			c = L[1][c]
		pts.append(Vector2(w["subs"][ha].x, w["subs"][ha].y))
		pts.reverse()
		var mode := "river" if rv > hrs * 0.35 else "land"
		best = {"a": a, "b": b, "mode": mode, "hours": hrs, "cost": hrs * 0.004 * land_k, "pts": pts, "straits": []}
	# по морю
	var pa := trade_port(a)
	var pb := trade_port(b)
	if pa >= 0 and pb >= 0:
		var ca := _sea_cell(pa)
		var cb := _sea_cell(pb)
		if ca >= 0 and cb >= 0:
			var B := _sea_from(ca)
			var steps: int = B[0][cb]
			if steps >= 0:
				var sea_k := 1.0
				for x in [[a, pa], [b, pb]]:
					var pb2: Array = w["subs"][x[1]].get("bld", [])
					if pb2.has("trade_port"):
						sea_k -= 0.15
					elif not (pb2.has("shipyard") or pb2.has("war_port") or pb2.has("fishery")) and x[1] != trade_hub(x[0]):
						sea_k += 0.3
					if _bld_any(x[0], "warehouse"):
						sea_k -= 0.1
				var hrs := steps * _sea_R * 0.22 * 0.3 + 8.0
				# до порта своей страны и от порта — по суше
				var la: Dictionary = _land_from(ha)[0]
				var lb: Dictionary = _land_from(hb)[0]
				var inland := float(la.get(pa, 30.0)) + float(lb.get(pb, 30.0))
				if _sea_pirates():
					sea_k *= 1.3
				var cost := (hrs * 0.004 + 0.03) * sea_k + inland * 0.004 * land_k
				var sts := {}
				var pts2 := PackedVector2Array()
				var c2 := cb
				while c2 >= 0:
					pts2.append(Vector2((c2 % _sea_W + 0.5) * _sea_R, (c2 / _sea_W + 0.5) * _sea_R))
					if _strait_of[c2] >= 0:
						sts[_strait_of[c2]] = true
					if c2 == ca:
						break
					c2 = B[1][c2]
				pts2.reverse()
				var sp: Dictionary = w["subs"][pa]
				var sq: Dictionary = w["subs"][pb]
				pts2.insert(0, Vector2(sp.x, sp.y))
				pts2.append(Vector2(sq.x, sq.y))
				# пролив под врагом закрыт; чужой пролив берёт плату
				var closed := false
				var tolls: Array = []
				for st_id in sts:
					var ow := strait_owner(straits[st_id])
					if ow < 0 or ow == a or ow == b:
						continue
					if at_war(ow, a) or at_war(ow, b) or embargoed(ow, a) or embargoed(ow, b):
						closed = true
					elif not (trading(ow, b) or same_union(ow, b) or allied(ow, b)):
						tolls.append([st_id, ow])
				if not closed:
					var tc := cost + STRAIT_TOLL * tolls.size()
					if best.is_empty() or tc < float(best.cost) + float(best.get("toll", 0.0)):
						best = {"a": a, "b": b, "mode": "sea", "hours": hrs + inland, "cost": cost, "pts": _thin(pts2, 3),
							"straits": sts.keys(), "tolls": tolls, "toll": STRAIT_TOLL * tolls.size(), "ports": [pa, pb]}
	if best.is_empty():
		return {}
	best.cost = clampf(float(best.cost), 0.02, 1.5)
	return best


func _thin(pts: PackedVector2Array, k: int) -> PackedVector2Array:
	if pts.size() <= 4:
		return pts
	var out := PackedVector2Array()
	for i in pts.size():
		if i % k == 0 or i == pts.size() - 1:
			out.append(pts[i])
	return out


func _sea_pirates() -> bool:
	for sh in w.get("shocks", []):
		if sh.g == "ships":
			return true
	return false


## Пути пересчитывают раз в год (и после загрузки): порты, склады и войны меняются
func refresh_routes() -> void:
	_route_prep()
	_land_dij.clear()
	routes.clear()
	routes_ver += 1
	var alive: Array = w["nations"].filter(func(x): return x.alive)
	for i in alive.size():
		for j in range(i + 1, alive.size()):
			var a: int = alive[i].id
			var b: int = alive[j].id
			var r := _make_route(a, b)
			if not r.is_empty():
				routes[key(a, b)] = r


var _route_job: Dictionary = {}


func _start_route_job() -> void:
	_route_prep()
	_land_dij.clear()
	var alive: Array = w["nations"].filter(func(x): return x.alive)
	var pairs: Array = []
	for i in alive.size():
		for j in range(i + 1, alive.size()):
			pairs.append([int(alive[i].id), int(alive[j].id)])
	_route_job = {"pairs": pairs, "i": 0, "new": {}}


## Несколько пар стран за час, не дольше нескольких миллисекунд; в конце — новые пути разом
func _route_job_step() -> void:
	if _route_job.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var pairs: Array = _route_job.pairs
	var nw: Dictionary = _route_job.new
	while int(_route_job.i) < pairs.size() and Time.get_ticks_usec() - t0 < 6000:
		var pr: Array = pairs[int(_route_job.i)]
		_route_job.i = int(_route_job.i) + 1
		if nation(pr[0]).alive and nation(pr[1]).alive:
			var r := _make_route(pr[0], pr[1])
			if not r.is_empty():
				nw[key(pr[0], pr[1])] = r
	if int(_route_job.i) >= pairs.size():
		routes = nw
		routes_ver += 1
		_route_job = {}


## Доставка от продавца к покупателю: [доля цены, плата за проливы] или [] — не довезти
func route_cost(seller: int, buyer: int) -> Array:
	var r: Dictionary = routes.get(key(seller, buyer), {})
	if r.is_empty():
		return []
	if r.mode == "sea" and (blockaded(seller) or blockaded(buyer)):
		return []
	var c := float(r.cost) * (0.7 if has_company(seller, buyer) or has_company(buyer, seller) else 1.0)
	# путь под пиратами: купцы платят за охрану и теряют грузы
	if r.mode == "sea" and pirates and pirates.raided(key(seller, buyer)):
		c += 0.3
	if c + float(r.get("toll", 0.0)) > ROUTE_MAX:
		return []
	return [c, float(r.get("toll", 0.0))]


func route_of(a: int, b: int) -> Dictionary:
	return routes.get(key(a, b), {})


const ROUTE_MODE := {"land": "караваном", "river": "по реке", "sea": "морем"}



# ---------- Казна: монета, цены, займы, бюджет ----------
## У каждой страны своя монета. Пока в ней полное серебро, цены растут медленно (около 1-2% в год).
## Порча монеты (меньше серебра) сразу даёт казне денег, но цены начинают расти быстрее: дороже
## войско, постройки, мастера, а налоги поспевают за ценами только отчасти, и народ злится.
## Перечеканка возвращает полное серебро за плату.
## Займы дают банкирские дома и богатые страны. Ставка зависит от доверия: долга, порядка в стране
## и прошлых отказов платить. Платят каждый месяц пять лет. Если казна ушла в долг, а займы не
## по силам — банкротство: долги списаны, но доверия нет десять лет, порядок и настроение падают,
## часть войска разбегается, монету портят.
## Бюджет: налоги, жалованье войску, двор и чиновники — у каждого свои плюсы и минусы.

const BANKERS := [
	{"id": -2, "name": "Банкирский дом Медзари", "base": 0.07},
	{"id": -3, "name": "Ломбардская компания", "base": 0.08},
	{"id": -4, "name": "Дом аль-Фарук", "base": 0.09},
]
const LOAN_MONTHS := 60
const COIN_MIN := 0.4
const BUDGET := {
	"tax_k": {"name": "Налоги", "min": 0.6, "max": 1.4, "step": 0.1,
		"up": "больше денег, народ злится", "down": "народ доволен, денег меньше"},
	"army_k": {"name": "Жалованье войску", "min": 0.6, "max": 1.3, "step": 0.1,
		"up": "воины бьются лучше, дороже", "down": "дешевле, но воины бегут и бьются хуже"},
	"court_k": {"name": "Двор и чиновники", "min": 0.5, "max": 1.5, "step": 0.25,
		"up": "порядок растёт, дороже", "down": "дешевле, порядок падает"},
}


func debt_of(id: int) -> float:
	var t := 0.0
	for ln in nation(id).get("loans", []):
		t += loan_left(ln)
	return t


## Сколько ещё должны по займу (без будущих процентов)
func loan_left(ln: Dictionary) -> float:
	var r := float(ln.rate) / 12.0
	var m := int(ln.left)
	if m <= 0:
		return 0.0
	if r <= 0.0:
		return float(ln.pay) * m
	return float(ln.pay) * (1.0 - pow(1.0 + r, -m)) / r


func _annuity(amount: float, rate: float, months: int) -> float:
	var r := rate / 12.0
	if r <= 0.0:
		return amount / months
	return amount * r / (1.0 - pow(1.0 + r, -months))


## Доверие заимодавцев: 0..100
func credit_score(id: int) -> float:
	var n := nation(id)
	var inc := maxf(100.0, float(_income_quick(id)))
	var sc := 70.0 - debt_of(id) / inc * 35.0 + (float(n.stability) - 50.0) * 0.4
	sc -= int(n.get("defaults", 0)) * 15.0 + int(n.get("nationalized", 0)) * 5.0
	if int(w["turn"]) - int(n.get("last_default", -9999)) < 120:
		sc -= 60.0
	if not enemies_of(id).is_empty():
		sc -= 10.0
	return clampf(sc, 0.0, 100.0)


func credit_grade(id: int) -> String:
	var sc := credit_score(id)
	if sc >= 80:
		return "A"
	if sc >= 60:
		return "B"
	if sc >= 40:
		return "C"
	if sc >= 20:
		return "D"
	return "—"


func _income_quick(id: int) -> float:
	var n := nation(id)
	return float(n.get("last_income", 300.0))


## Кто даст в долг и под какой процент. Страны дают дешевле банкиров, если дружны
func loan_offers(id: int) -> Array:
	var out: Array = []
	var sc := credit_score(id)
	if sc < 20:
		return out
	var risk := (100.0 - sc) * 0.0018
	var room := maxf(0.0, _income_quick(id) * 1.5 - debt_of(id))
	if room < 50:
		return out
	for b in BANKERS:
		out.append({"lender": b.id, "name": b.name, "rate": snappedf(float(b.base) + risk, 0.005), "max": room})
	for m in w["nations"]:
		if not m.alive or m.id == id or float(m.gold) < 2000 or rel(id, m.id) < 10 or at_war(id, m.id):
			continue
		var r := 0.06 + risk - rel(id, m.id) * 0.0003
		out.append({"lender": m.id, "name": m.name, "rate": snappedf(maxf(0.03, r), 0.005), "max": minf(room, float(m.gold) * 0.4)})
	# свои богатые купцы дают в долг королю, если довольны
	var nn := nation(id)
	_est_init(nn)
	if estate_loy01(nn, "merchants") > 0.15 and float(nn.estates.merchants.share) > 0.03:
		out.append({"lender": -6, "name": "Купечество страны", "rate": snappedf(maxf(0.03, 0.045 + risk * 0.6), 0.005), "max": room * 0.6})
	out.sort_custom(func(a, b): return float(a.rate) < float(b.rate))
	return out


func take_loan(id: int, offer: Dictionary, amount: float) -> bool:
	var n := nation(id)
	amount = minf(amount, float(offer.max))
	if amount < 10:
		return false
	if int(offer.lender) >= 0:
		var L := nation(int(offer.lender))
		if float(L.gold) < amount:
			return false
		L.gold = float(L.gold) - amount
		add_rel(id, int(offer.lender), 5)
	var ln := {"lender": int(offer.lender), "name": offer.name, "amount": amount, "rate": float(offer.rate),
		"left": LOAN_MONTHS, "pay": _annuity(amount, float(offer.rate), LOAN_MONTHS), "since": int(w["turn"])}
	if not n.has("loans"):
		n.loans = []
	n.loans.append(ln)
	n.gold = float(n.gold) + amount
	add_log("Казна страны %s заняла %d монет у %s под %d%% годовых." % [n.name, int(amount), offer.name, int(round(float(offer.rate) * 100))], "info", [id])
	return true


func repay_loan(id: int, idx: int) -> bool:
	var n := nation(id)
	var lns: Array = n.get("loans", [])
	if idx < 0 or idx >= lns.size():
		return false
	var ln: Dictionary = lns[idx]
	var left := loan_left(ln)
	if float(n.gold) < left:
		return false
	n.gold = float(n.gold) - left
	if int(ln.lender) >= 0 and nation(int(ln.lender)).alive:
		nation(int(ln.lender)).gold = float(nation(int(ln.lender)).gold) + left
		add_rel(id, int(ln.lender), 3)
	lns.remove_at(idx)
	return true


func coin_of(id: int) -> float:
	return float(nation(id).get("coin", 1.0))


## Сколько даст порча монеты на 10%
func debase_gain(id: int) -> float:
	return maxf(120.0, _income_quick(id) * 0.3)


func debase(id: int) -> bool:
	var n := nation(id)
	if coin_of(id) <= COIN_MIN + 0.001:
		return false
	var g := debase_gain(id)
	n.coin = snappedf(coin_of(id) - 0.1, 0.01)
	n.gold = float(n.gold) + g
	n.stability = maxf(0, float(n.stability) - 3)
	add_log("%s испортила монету: серебра в ней теперь %d%%. Казна получила %d монет, цены поползут вверх." % [n.name, int(round(float(n.coin) * 100)), int(g)], "bad" if id == game.player else "info", [id])
	return true


func recoin_cost(id: int) -> float:
	return (1.0 - coin_of(id)) * 10.0 * 160.0 * float(nation(id).get("price_lvl", 1.0))


func recoin(id: int) -> bool:
	var n := nation(id)
	var c := recoin_cost(id)
	if coin_of(id) >= 0.999 or float(n.gold) < c:
		return false
	n.gold = float(n.gold) - c
	n.coin = 1.0
	n.stability = minf(100, float(n.stability) + 4)
	add_log("%s перечеканила монету: снова полное серебро." % n.name, "good", [id])
	return true


func set_budget(id: int, k: String, v: float) -> void:
	var B: Dictionary = BUDGET[k]
	nation(id)[k] = clampf(snappedf(v, 0.05), float(B.min), float(B.max))


## Рост цен за последний год, доля
func infl_year(id: int) -> float:
	var h: Array = nation(id).get("pl_hist", [])
	if h.size() < 2:
		return 0.0
	var a := float(h[maxi(0, h.size() - 13)])
	return float(h[h.size() - 1]) / maxf(0.01, a) - 1.0


func _finance_month(n: Dictionary, eco: Dictionary) -> void:
	n.last_income = float(eco.income)
	# цены
	var pl := float(n.get("price_lvl", 1.0))
	var coin := coin_of(n.id)
	var rate := 0.0012 + (1.0 - coin) * 0.04
	if not enemies_of(n.id).is_empty():
		rate += 0.0012
	if float(n.gold) > maxf(2000.0, float(eco.income) * 4.0):
		rate += 0.0008
	if coin >= 0.999 and pl > 1.0:
		rate -= 0.0004
	pl = clampf(pl * (1.0 + rate), 0.5, 20.0)
	n.price_lvl = pl
	var h: Array = n.get("pl_hist", [])
	h.append(snappedf(pl, 0.001))
	while h.size() > HIST:
		h.pop_front()
	n.pl_hist = h
	# двор и чиновники держат порядок
	var ck := float(n.get("court_k", 1.0))
	n.stability = clampf(float(n.stability) + (ck - 1.0) * 0.3, 0, 100)
	# недоплаченные воины бегут
	var ak := float(n.get("army_k", 1.0))
	if ak < 0.95:
		for a in armies_of(n.id):
			if a.units > 2 and randf() < (1.0 - ak) * 0.25:
				a.units -= 1
	# субсидии союзникам
	var subs: Array = n.get("subsidies", [])
	for i in range(subs.size() - 1, -1, -1):
		var sd: Dictionary = subs[i]
		var to := int(sd.to)
		if not nation(to).alive or at_war(n.id, to):
			subs.remove_at(i)
			continue
		n.gold = float(n.gold) - float(sd.amount)
		nation(to).gold = float(nation(to).gold) + float(sd.amount)
		if int(sd.left) % 3 == 0:
			add_rel(n.id, to, 1)
		sd.left = int(sd.left) - 1
		if int(sd.left) <= 0:
			subs.remove_at(i)
	# займы
	var lns: Array = n.get("loans", [])
	for i in range(lns.size() - 1, -1, -1):
		var ln: Dictionary = lns[i]
		if int(ln.lender) >= 0 and nation(int(ln.lender)).alive:
			var L := nation(int(ln.lender))
			L.gold = float(L.gold) + float(ln.pay)
		ln.left = int(ln.left) - 1
		if int(ln.left) <= 0:
			lns.remove_at(i)
			add_log("%s расплатилась с займом у %s." % [n.name, ln.name], "good", [n.id])
	# банкротство: казна глубоко в долгу, а платить по займам нечем
	if float(n.gold) < -maxf(150.0, float(eco.income) * 0.15) and lns.size() > 0:
		_bankrupt(n)
	# ИИ: следит за казной
	if n.id != game.player:
		_ai_finance(n, eco)
		_ai_estates(n)


func _bankrupt(n: Dictionary) -> void:
	var lns: Array = n.get("loans", [])
	var debt := debt_of(n.id)
	for ln in lns:
		if int(ln.lender) >= 0:
			add_rel(n.id, int(ln.lender), -40)
	n.loans = []
	n.defaults = int(n.get("defaults", 0)) + 1
	n.last_default = int(w["turn"])
	n.gold = 0.0
	n.stability = maxf(0, float(n.stability) - 20)
	n.mood = maxf(-100, float(n.get("mood", 0)) - 15)
	n.coin = maxf(COIN_MIN, coin_of(n.id) - 0.15)
	for a in armies_of(n.id):
		a.units = maxi(1, int(a.units * 0.8))
	add_log("%s объявила себя банкротом и отказалась платить %d монет долга. Заимодавцы в ярости, войско разбегается, монету портят." % [n.name, int(debt)], "bad", [n.id])
	if n.id == game.player:
		event.emit("toast", {"text": "Банкротство! Долги списаны, но в долг вам не дадут десять лет."})


func _ai_finance(n: Dictionary, eco: Dictionary) -> void:
	if int(w["turn"]) % 3 != n.id % 3:
		return
	var war := not enemies_of(n.id).is_empty()
	# бюджет по обстановке
	n.army_k = 1.1 if war else 1.0
	if float(n.gold) < 0:
		n.tax_k = minf(1.3, float(n.get("tax_k", 1.0)) + 0.1)
		n.court_k = 0.75
	elif float(n.gold) > 1500:
		# казна ломится: меньше податей, больше на двор и порядок
		n.tax_k = maxf(0.8 if float(n.gold) > 3000 else 0.9, float(n.get("tax_k", 1.0)) - 0.1)
		n.court_k = 1.25
	# нужда: занять или испортить монету
	if float(n.gold) < 100 and (war or float(eco.net) < 0):
		var offers := loan_offers(n.id)
		if offers.size() > 0 and randf() < 0.6:
			take_loan(n.id, offers[0], minf(float(offers[0].max), maxf(300.0, -float(eco.net))))
		elif coin_of(n.id) > 0.6 and randf() < 0.3:
			debase(n.id)
	# богатые гасят долги и перечеканивают
	var lns: Array = n.get("loans", [])
	if lns.size() > 0 and float(n.gold) > loan_left(lns[0]) + 800:
		repay_loan(n.id, 0)
	if coin_of(n.id) < 0.999 and float(n.gold) > recoin_cost(n.id) + 1000:
		recoin(n.id)



# ---------- Сословия ----------
## Народ делится на сословия: крестьяне, ремесленники, купцы, духовенство, знать и учёные. Доля
## каждого зависит от хозяйства страны (больше мастерских — больше ремесленников, больше торговли —
## больше купцов), а сила — от доли и богатства. У каждого свои нужды; от них растёт или падает
## верность. Верные сословия помогают: крестьяне плодятся и идут в войско, ремесленники работают
## лучше, купцы бойчее торгуют, духовенство держит порядок, знать ведёт войско, учёные удешевляют
## стройки. Обиженные вредят, а в гневе поднимают мятеж в одной из областей: она почти не платит
## налогов, а через восемь месяцев отпадёт, если мятеж не подавить войском или уступками.

const ESTATES := {
	"peasants": {"name": "Крестьяне", "icon": "est_peasants", "weight": 0.4,
		"good": "плодятся быстрее, больше новобранцев", "priv": "Вольности общин", "priv_cost": "налоги −10%", "priv_gain": "людей прибавляется быстрее"},
	"artisans": {"name": "Ремесленники", "icon": "est_artisans", "weight": 1.6,
		"good": "мастерские дают больше", "priv": "Цеховые права", "priv_cost": "зарплаты мастеров +20%", "priv_gain": "мастерские +5%"},
	"merchants": {"name": "Купцы", "icon": "est_merchants", "weight": 4.0,
		"good": "продажи и вывоз выше", "priv": "Купеческие вольности", "priv_cost": "пошлины в казну вдвое меньше", "priv_gain": "купцы довольны"},
	"clergy": {"name": "Духовенство", "icon": "est_clergy", "weight": 5.0,
		"good": "порядок крепче, народ спокойнее", "priv": "Десятина", "priv_cost": "налоги −5%", "priv_gain": "порядок растёт"},
	"nobles": {"name": "Знать", "icon": "est_nobles", "weight": 8.0,
		"good": "войско сильнее, больше новобранцев", "priv": "Права дворянства", "priv_cost": "налоги −8%", "priv_gain": "новобранцы +20%, войско +5%"},
	"scholars": {"name": "Учёные", "icon": "est_scholars", "weight": 5.0,
		"good": "стройки дешевле", "priv": "Вольности университетов", "priv_cost": "40 монет в год", "priv_gain": "учёные довольны"},
	"workers": {"name": "Наёмные работники", "icon": "people", "weight": 0.9,
		"good": "мастерские и рудники работают без перебоев", "priv": "Право на артели", "priv_cost": "зарплаты +10%", "priv_gain": "работники довольны"},
}
const EST_ORDER := ["peasants", "workers", "artisans", "merchants", "clergy", "nobles", "scholars"]
## Чего хочет каждое сословие
const EST_WANTS := {
	"peasants": "земли, хлеба и низких податей; ненавидят крепостное право и войну",
	"workers": "работы в мастерских и на рудниках, хлеба и честной платы",
	"artisans": "мастерских, инструментов, прав для гильдий",
	"merchants": "низких пошлин, мира, торговых союзов и городских вольностей",
	"clergy": "почёта вере, монастырей и порядка",
	"nobles": "слабой короны, войны и привилегий",
	"scholars": "университетов, мира и полной казны",
}
const REVOLT_MONTHS := 8


func _est_init(n: Dictionary) -> void:
	if not n.has("estates"):
		n.estates = {}
	var e: Dictionary = n.estates
	for k in EST_ORDER:
		if not e.has(k):
			e[k] = {"share": 0.0, "loy": randf_range(-5, 20), "power": 0.0}


func estate_loy01(n: Dictionary, k: String) -> float:
	var e: Dictionary = n.get("estates", {})
	if not e.has(k):
		return 0.0
	return clampf(float(e[k].loy) / 100.0, -1.0, 1.0)


func scholars_k(id: int) -> float:
	var n := nation(id)
	var u := int(bld_count(id).get("university", 0))
	var k := 1.0 - 0.1 * maxf(0.0, estate_loy01(n, "scholars")) * minf(1.0, u * 0.5 + 0.3)
	if n.get("privileges", {}).has("scholars"):
		k -= 0.05
	return k


## Доли сословий в народе
func _est_shares(n: Dictionary) -> Dictionary:
	var bc := bld_count(n.id)
	var em: Dictionary = n.get("eco_m", {})
	var tm: Dictionary = n.get("trade_m", {})
	var pop := maxf(1.0, float(em.get("pop", 1.0)))
	var inc := maxf(50.0, float(n.get("last_income", 300.0)) / 12.0)
	var sh := {}
	sh["artisans"] = clampf(0.03 + float(em.get("workers", 0)) / pop * 2.2, 0.03, 0.22)
	var mines_n := 0
	for r in mines_of(n.id):
		mines_n += int(mines_of(n.id)[r])
	sh["workers"] = clampf(0.01 + float(em.get("workers", 0)) / pop * 2.2 + mines_n * 0.004, 0.01, 0.15)
	sh["merchants"] = clampf(0.01 + (float(tm.get("export", 0)) + float(tm.get("import", 0))) / inc * 0.04 + int(bc.get("market", 0)) * 0.003 + int(bc.get("guild", 0)) * 0.01 + int(bc.get("trade_port", 0)) * 0.006, 0.01, 0.15)
	sh["clergy"] = clampf(0.015 + int(bc.get("monastery", 0)) * 0.005 + (0.03 if n.gov == "theocracy" else 0.0), 0.01, 0.08)
	sh["nobles"] = clampf(0.015 + (int(bc.get("castle", 0)) + int(bc.get("fortress", 0))) * 0.003 + (0.015 if n.gov == "monarchy" else 0.0), 0.01, 0.06)
	sh["scholars"] = clampf(0.002 + int(bc.get("university", 0)) * 0.006 + int(bc.get("townhall", 0)) * 0.001, 0.001, 0.04)
	var rest := 1.0
	for k in sh:
		rest -= float(sh[k])
	sh["peasants"] = maxf(0.3, rest)
	return sh


## К чему тянется верность сословия и почему: [итог, [[причина, число], ...]]
func estate_target(id: int, k: String) -> Array:
	var n := nation(id)
	var parts: Array = []
	var bc := bld_count(id)
	var em: Dictionary = n.get("eco_m", {})
	var cov: Dictionary = em.get("cover", {})
	var tk := float(n.get("tax_k", 1.0))
	var iy := infl_year(id)
	var wars := enemies_of(id).size()
	match k:
		"peasants":
			parts.append(["Обычная жизнь", 10])
			var fc := float(cov.get("food", 1.0))
			if fc < 0.95:
				parts.append(["Голод", roundf((fc - 1.0) * 80.0)])
			if absf(tk - 1.0) > 0.01:
				parts.append(["Налоги", roundf((1.0 - tk) * 80.0)])
			if float(n.get("weary", 0)) > 10:
				parts.append(["Война разоряет деревни", -roundf(float(n.weary) * 0.4)])
		"artisans":
			parts.append(["Обычная жизнь", 5])
			var wk := int(em.get("workers", 0))
			if wk > 0:
				parts.append(["Есть работа в мастерских", mini(20, wk / 60)])
			else:
				parts.append(["Нет мастерских", -10])
			var tc := float(cov.get("tools", 0.0))
			parts.append(["Инструменты", roundf((tc - 0.5) * 20.0)])
			var gch := 0
			var gban := 0
			for gk2 in GUILDS:
				var stt := guild_status(n, gk2)
				if stt == "charter":
					gch += 1
				elif stt == "banned":
					gban += 1
			if gch > 0:
				parts.append(["Грамоты гильдиям", mini(15, gch * 5)])
			if gban > 0:
				parts.append(["Запрет гильдий", -10 * gban])
			if absf(tk - 1.0) > 0.01:
				parts.append(["Налоги", roundf((1.0 - tk) * 40.0)])
		"merchants":
			var tm: Dictionary = n.get("trade_m", {})
			var vol := float(tm.get("export", 0)) + float(tm.get("import", 0))
			parts.append(["Обороты торговли", mini(30, int(vol / 6.0))])
			var tf := tariff_of(id)
			if tf > 0.15:
				parts.append(["Высокие пошлины", -roundf((tf - 0.15) * 80.0)])
			var emb := 0
			for m in w["nations"]:
				if m.alive and m.id != id and embargoed(id, m.id):
					emb += 1
			if emb > 0:
				parts.append(["Эмбарго", -8 * emb])
			if wars > 0:
				parts.append(["Война мешает торговле", -10 * wars])
			if n.get("war_economy", false):
				parts.append(["Военное хозяйство", -10])
			if not n.get("blockade", []).is_empty():
				parts.append(["Морская блокада", -15])
			if union_of(id) >= 0:
				parts.append(["Торговый союз", 10])
			var cps: Array = n.get("companies", [])
			if cps.size() > 0:
				parts.append(["Торговые компании (%d)" % cps.size(), mini(20, cps.size() * 7)])
			if int(n.get("nationalized", 0)) > 0 and int(w["turn"]) - int(n.get("nat_turn", -999)) < 60:
				parts.append(["Отобрали чужие мастерские", -15])
			var cn := coin_of(id)
			if cn < 0.999:
				parts.append(["Порченая монета", -roundf((1.0 - cn) * 100.0)])
		"clergy":
			parts.append(["Обычная жизнь", 10])
			if n.gov == "theocracy":
				parts.append(["Священная власть", 20])
			var mo := int(bc.get("monastery", 0))
			if mo > 0:
				parts.append(["Монастыри (%d)" % mo, mini(20, mo * 4)])
			parts.append(["Порядок в стране", roundf((float(n.stability) - 50.0) * 0.3)])
		"nobles":
			parts.append(["Обычная жизнь", 10])
			if n.get("war_economy", false):
				parts.append(["Военное хозяйство", 10])
			if n.gov == "monarchy":
				parts.append(["Королевская милость", 15])
			elif n.gov == "republic":
				parts.append(["Власть у горожан", -10])
			var ak := float(n.get("army_k", 1.0))
			if absf(ak - 1.0) > 0.01:
				parts.append(["Жалованье войску", roundf((ak - 1.0) * 60.0)])
			var ck := float(n.get("court_k", 1.0))
			if absf(ck - 1.0) > 0.01:
				parts.append(["Двор", roundf((ck - 1.0) * 30.0)])
			if absf(tk - 1.0) > 0.01:
				parts.append(["Налоги", roundf((1.0 - tk) * 30.0)])
		"workers":
			parts.append(["Обычная жизнь", 5])
			var wk2 := int(em.get("workers", 0))
			if wk2 > 0:
				parts.append(["Есть работа", mini(18, wk2 / 70)])
			else:
				parts.append(["Работы нет", -12])
			var fc2 := float(cov.get("food", 1.0))
			if fc2 < 0.95:
				parts.append(["Дорогой хлеб", roundf((fc2 - 1.0) * 70.0)])
			if absf(tk - 1.0) > 0.01:
				parts.append(["Налоги", roundf((1.0 - tk) * 30.0)])
			if n.get("war_economy", false):
				parts.append(["Работа на войну", 5])
		"scholars":
			var un := int(bc.get("university", 0))
			if un > 0:
				parts.append(["Университеты (%d)" % un, mini(30, un * 10)])
			else:
				parts.append(["Негде учить", -5])
			parts.append(["Порядок в стране", roundf((float(n.stability) - 50.0) * 0.3)])
			if float(n.gold) > 1000:
				parts.append(["Казна полна", 10])
			if wars > 0:
				parts.append(["Война", -8 * wars])
	if iy > 0.05 and k != "clergy":
		parts.append(["Растут цены", -roundf(minf(30.0, iy * 120.0))])
	if n.get("privileges", {}).has(k):
		parts.append(["Привилегия", 30])
	parts.append_array(court.estate_parts(id, k))
	parts.append_array(faith.estate_parts(id, k))
	var sweet := float(n.get("est_bonus", {}).get(k, 0.0))
	if absf(sweet) >= 1.0:
		parts.append(["Подарки и обиды", roundf(sweet)])
	var t := 0.0
	for pt in parts:
		t += float(pt[1])
	return [clampf(t, -100, 100), parts]


func _estates_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		_est_init(n)
		var sh := _est_shares(n)
		var tot_pow := 0.0
		for k in EST_ORDER:
			var e: Dictionary = n.estates[k]
			e.share = snappedf(lerpf(float(e.share) if float(e.share) > 0 else float(sh[k]), float(sh[k]), 0.2), 0.0001)
			e.power = float(e.share) * float(ESTATES[k].weight)
			tot_pow += float(e.power)
			var tg: float = estate_target(n.id, k)[0]
			e.loy = clampf(float(e.loy) + (tg - float(e.loy)) * 0.08 + randf_range(-0.6, 0.6), -100, 100)
		for k in EST_ORDER:
			n.estates[k].power = snappedf(float(n.estates[k].power) / maxf(0.0001, tot_pow) * 100.0, 0.1)
		# подарки и обиды забываются
		var eb: Dictionary = n.get("est_bonus", {})
		for k in eb.keys():
			eb[k] = float(eb[k]) * 0.95
			if absf(float(eb[k])) < 0.5:
				eb.erase(k)
		# духовенство и знать держат порядок, учёные изредка открывают новое
		n.stability = clampf(float(n.stability) + estate_loy01(n, "clergy") * 0.4 + estate_loy01(n, "nobles") * 0.25 + (0.2 if n.get("privileges", {}).has("clergy") else 0.0), 0, 100)
		if estate_loy01(n, "scholars") > 0.4 and int(bld_count(n.id).get("university", 0)) > 0 and randf() < 0.02:
			_discovery(n)
		# стачка
		var strk := "artisans" if estate_loy01(n, "artisans") < -0.6 else ("workers" if estate_loy01(n, "workers") < -0.6 else "")
		if strk != "" and int(n.get("strike", 0)) == 0 and randf() < 0.1:
			n.strike = 2
			add_log("%s: %s бросили работу. Два месяца мастерские почти стоят." % [n.name, ESTATES[strk].name.to_lower()], "bad", [n.id])
			if n.id == game.player:
				event.emit("toast", {"text": "Стачка ремесленников: мастерские почти стоят."})
		_revolts_month(n)


func _discovery(n: Dictionary) -> void:
	var opts := [
		["учёные придумали новый плуг: зерна больше", "grain", 30.0],
		["учёные улучшили водяное колесо: муки больше", "flour", 20.0],
		["учёные нашли новый сплав: железа больше", "iron", 15.0],
		["учёные составили новые карты: корабли ходят смелее", "ships", 2.0],
	]
	var o: Array = opts.pick_random()
	n.stock[o[1]] = float(n.stock.get(o[1], 0)) + float(o[2])
	n.stability = minf(100, float(n.stability) + 2)
	add_log("%s: %s." % [n.name, o[0]], "good", [n.id])


func _revolts_month(n: Dictionary) -> void:
	var own := provinces_of(n.id)
	# идущие мятежи
	for p in own:
		var rv = p.get("revolt")
		if not rv:
			continue
		rv.months = int(rv.months) + 1
		n.stability = maxf(0, float(n.stability) - 0.5)
		# своё войско в области подавляет мятеж
		var force := float(p.army)
		var best: Dictionary = {}
		for a in armies_of(n.id):
			if w["subs"][a.at].region == p.id and a.path.is_empty():
				force += float(a.units)
				if best.is_empty() or a.units > best.units:
					best = a
		if force >= float(rv.units):
			var loss := maxi(1, int(float(rv.units) * 0.4))
			if not best.is_empty():
				best.units = maxi(1, int(best.units) - loss)
			else:
				p.army = maxi(0, int(p.army) - loss)
			_bump_estate(n, String(rv.estate), -15.0)
			_bump_estate(n, "nobles", 5.0)
			p.revolt = null
			add_log("%s подавила мятеж (%s) в области %s." % [n.name, ESTATES[rv.estate].name.to_lower(), p.name], "war", [n.id])
			continue
		# ИИ: уступает, если есть деньги, или стягивает силы
		if n.id != game.player:
			if float(n.gold) > revolt_cost(n, p) + 300 and randf() < 0.4:
				concede_revolt(n.id, p.id)
				continue
			if randf() < 0.25:
				for a in armies_of(n.id):
					if a.units >= int(rv.units) and a.path.is_empty():
						var ok := order_move(a, p.city)
						if ok.get("ok", false):
							break
		if int(rv.months) >= REVOLT_MONTHS:
			_break_away(n, p, rv)
	# новые мятежи
	for k in EST_ORDER:
		var loy := float(n.estates[k].loy)
		if loy > -45:
			continue
		var ch := (-loy - 40.0) / 100.0 * 0.2 * clampf(float(n.estates[k].power) / 15.0, 0.5, 1.5)
		if randf() > ch:
			continue
		var cand: Array = own.filter(func(q): return q.id != n.capital and not q.get("revolt"))
		if cand.is_empty():
			continue
		var p: Dictionary = cand.pick_random()
		if k in ["artisans", "merchants", "scholars"]:
			cand.sort_custom(func(a, b): return a.dev > b.dev)
			p = cand[0]
		var units := maxi(2, int(round(p.dev * 1.5 + float(n.estates[k].power) / 8.0)))
		p.revolt = {"estate": k, "units": units, "months": 0, "leader": court._rebel_name(n)}
		_bump_estate(n, k, 20.0)
		add_log("%s: %s подняли мятеж в области %s! Мятежников %d тыс." % [n.name, ESTATES[k].name.to_lower(), p.name, units], "bad", [n.id])
		if n.id == game.player:
			event.emit("toast", {"text": "Мятеж в области %s: %s. Пошлите войско или уступите." % [p.name, ESTATES[k].name.to_lower()]})
		break


func _bump_estate(n: Dictionary, k: String, v: float) -> void:
	if not n.has("est_bonus"):
		n.est_bonus = {}
	n.est_bonus[k] = clampf(float(n.est_bonus.get(k, 0.0)) + v, -60, 60)
	_est_init(n)
	n.estates[k].loy = clampf(float(n.estates[k].loy) + v * 0.5, -100, 100)


func _break_away(n: Dictionary, p: Dictionary, rv: Dictionary) -> void:
	# крупная область становится своей страной: купцы — республикой, духовенство — теократией
	if int(p.dev) >= 3 and court._alive_count() < Court.NATION_CAP:
		var k: String = rv.estate
		var gov: String = {"merchants": "republic", "artisans": "republic", "scholars": "republic", "workers": "republic", "clergy": "theocracy", "nobles": "monarchy"}.get(k, "tribes")
		var lead = court.new_char(n, false, game.year - randi_range(28, 50), court.new_dyn(n), String(rv.get("leader", court._rebel_name(n))).split(" ")[0])
		p.revolt = null
		var nn = court.spawn_nation(n.id, [p.id], lead, gov, "мятеж")
		if not nn.is_empty():
			p.army = int(rv.units)
			n.stability = maxf(0, float(n.stability) - 10)
			n.estates[k].loy = 0.0
			add_rel(n.id, nn.id, -30)
			add_log("Мятежники отложились: область %s больше не подчиняется стране %s. Вождь мятежа %s провозгласил страну %s." % [p.name, n.name, lead.name, nn.name], "bad", [n.id, nn.id])
			if n.id == game.player:
				event.emit("toast", {"text": "Область %s отложилась: теперь это страна %s." % [p.name, nn.name]})
			return
	_bdirty = true
	p.owner = -1
	p.army = int(rv.units)
	p.build = null
	p.revolt = null
	for sid in p.subs:
		w["subs"][sid].occ = -1
		w["subs"][sid].cons = null
	_recalc_region(p)
	changed_owner.emit(p.id)
	n.stability = maxf(0, float(n.stability) - 10)
	n.estates[rv.estate].loy = 0.0
	add_log("Мятежники отложились: область %s больше не подчиняется стране %s и стала вольной землёй." % [p.name, n.name], "bad", [n.id])
	fix_nations()
	if n.id == game.player:
		event.emit("toast", {"text": "Область %s отложилась и стала вольной землёй." % p.name})


func revolt_cost(n: Dictionary, p: Dictionary) -> float:
	return roundf(float(p.revolt.units) * 45.0 * float(n.get("price_lvl", 1.0)))


func concede_revolt(id: int, pid: int) -> bool:
	var n := nation(id)
	var p: Dictionary = w["provinces"][pid]
	if not p.get("revolt"):
		return false
	var c := revolt_cost(n, p)
	if float(n.gold) < c:
		return false
	n.gold = float(n.gold) - c
	var k: String = p.revolt.estate
	_bump_estate(n, k, 35.0)
	p.revolt = null
	add_log("%s уступила мятежникам в области %s: %s получили своё." % [n.name, p.name, ESTATES[k].name.to_lower()], "info", [id])
	return true


func appease_cost(id: int, k: String) -> float:
	var n := nation(id)
	_est_init(n)
	return roundf((60.0 + float(n.estates[k].power) * 12.0) * float(n.get("price_lvl", 1.0)))


func appease(id: int, k: String) -> bool:
	var n := nation(id)
	var c := appease_cost(id, k)
	if float(n.gold) < c:
		return false
	n.gold = float(n.gold) - c
	_bump_estate(n, k, 20.0)
	return true


## Прижать: отобрать часть богатств. Казне деньги, сословию обида, крестьяне злорадствуют
func squeeze_gain(id: int, k: String) -> float:
	var n := nation(id)
	_est_init(n)
	return roundf((40.0 + float(n.estates[k].power) * 10.0) * float(n.get("price_lvl", 1.0)))


func squeeze(id: int, k: String) -> void:
	var n := nation(id)
	n.gold = float(n.gold) + squeeze_gain(id, k)
	_bump_estate(n, k, -30.0)
	if k != "peasants":
		_bump_estate(n, "peasants", 5.0)
	n.stability = maxf(0, float(n.stability) - 2)


func toggle_privilege(id: int, k: String) -> void:
	var n := nation(id)
	if not n.has("privileges"):
		n.privileges = {}
	if n.privileges.has(k):
		n.privileges.erase(k)
		_bump_estate(n, k, -25.0)
		add_log("%s отняла у сословия «%s» привилегию «%s»." % [n.name, ESTATES[k].name, ESTATES[k].priv], "info", [id])
	else:
		n.privileges[k] = int(w["turn"])
		add_log("%s даровала сословию «%s» привилегию «%s»." % [n.name, ESTATES[k].name, ESTATES[k].priv], "info", [id])


func _ai_estates(n: Dictionary) -> void:
	if n.id == game.player or int(w["turn"]) % 4 != n.id % 4:
		return
	_est_init(n)
	# гильдии: грамота, когда ремесленники ворчат; вольность, когда они и так довольны
	var al := float(n.estates.artisans.loy)
	for g in GUILDS:
		var st := guild_status(n, g)
		if st == "free" and al < -5 and randf() < 0.2:
			set_guild(n.id, g, "charter")
		elif st == "charter" and al > 50 and randf() < 0.05:
			set_guild(n.id, g, "free")
	for k in EST_ORDER:
		var loy := float(n.estates[k].loy)
		if loy < -35:
			if not n.get("privileges", {}).has(k) and randf() < 0.3:
				toggle_privilege(n.id, k)
			elif float(n.gold) > appease_cost(n.id, k) + 500 and randf() < 0.4:
				appease(n.id, k)
		elif loy > 60 and n.get("privileges", {}).has(k) and randf() < 0.1:
			toggle_privilege(n.id, k)



# ---------- Гильдии, торговые компании, вложения ----------
## Гильдия собирается сама, когда в стране две мастерские одного ремесла. Вольная гильдия даёт
## +5% выпуска. Грамота: +15% выпуска и товар дороже на 10% внутри страны, ремесленники
## довольны, но новые мастерские этого ремесла дороже на четверть (гильдия не пускает чужаков).
## Запрет: выпуск −5%, мастерские дешевле на 10%, ремесленники злятся.
## Торговая компания торгует с одной страной (или за морем): доставка туда дешевле на 30%,
## 4% оборота — прибыль, её делят казна (по своей доле) и купцы. Без торговли год — разорится.
## Вложения: богатая страна ставит мастерскую в чужой стране и забирает половину прибыли.
## Хозяйке земли — работа, товар и продажи. Мастерскую можно отобрать, но друзья обидятся.

const GUILDS := {
	"weavers": {"name": "Гильдия ткачей", "blds": ["weaver", "tailor"], "goods": ["cloth", "clothes"], "icon": "cloth"},
	"smiths": {"name": "Гильдия кузнецов", "blds": ["smelter", "smithy", "toolsmith", "armory"], "goods": ["iron", "swords", "tools", "weapons"], "icon": "swords"},
	"bakers": {"name": "Гильдия пекарей", "blds": ["mill", "bakery"], "goods": ["flour", "bread"], "icon": "bread"},
	"vintners": {"name": "Гильдия виноделов", "blds": ["vineyard", "winery"], "goods": ["grapes", "wine"], "icon": "wine"},
	"joiners": {"name": "Гильдия плотников", "blds": ["sawmill", "carpenter", "shipyard"], "goods": ["planks", "ships"], "icon": "planks"},
	"tanners": {"name": "Гильдия кожевников", "blds": ["hunt", "tannery"], "goods": ["hides", "leather"], "icon": "leather"},
}
const GUILD_STATUS := {"free": "вольная", "charter": "с грамотой", "banned": "запрещена"}
const COMPANY_COST := 600.0


func guild_of_bld(bid: String) -> String:
	for g in GUILDS:
		if bid in GUILDS[g].blds:
			return g
	return ""


func guild_size(id: int, g: String) -> int:
	var bc := bld_count(id)
	var k := 0
	for b in GUILDS[g].blds:
		k += int(bc.get(b, 0))
	return k


## "" — гильдии нет (меньше двух мастерских), иначе вольная, с грамотой или запрещена
func guild_status(n: Dictionary, g: String) -> String:
	if guild_size(n.id, g) < 2:
		return ""
	return String(n.get("guilds", {}).get(g, "free"))


func set_guild(id: int, g: String, st: String) -> void:
	var n := nation(id)
	if not n.has("guilds"):
		n.guilds = {}
	var old := String(n.guilds.get(g, "free"))
	n.guilds[g] = st
	if st == "banned" and old != "banned":
		_bump_estate(n, "artisans", -15.0)
	elif st == "charter" and old != "charter":
		_bump_estate(n, "artisans", 8.0)
	_bdirty = true


func guild_mult(n: Dictionary, bid: String) -> float:
	var g := guild_of_bld(bid)
	if g == "":
		return 1.0
	match guild_status(n, g):
		"free":
			return 1.05
		"charter":
			return 1.15
		"banned":
			return 0.95
	return 1.0


func guild_cost_k(n: Dictionary, bid: String) -> float:
	var g := guild_of_bld(bid)
	if g == "":
		return 1.0
	match guild_status(n, g):
		"charter":
			return 1.25
		"banned":
			return 0.9
	return 1.0


func _good_chartered(n: Dictionary, good: String) -> bool:
	for g in GUILDS:
		if good in GUILDS[g].goods and guild_status(n, g) == "charter":
			return true
	return false


# --- компании ---

func has_company(owner: int, target: int) -> bool:
	if owner < 0:
		return false
	for c in nation(owner).get("companies", []):
		if int(c.target) == target:
			return true
	return false


func company_name(owner: int, target: int) -> String:
	if target < 0:
		return "Заморская компания"
	return "Компания торговли со страной %s" % nation(target).base


func company_cost(id: int) -> float:
	return roundf(COMPANY_COST * float(nation(id).get("price_lvl", 1.0)))


## Куда можно основать компанию: страны, с которыми есть путь, и заморье (нужен порт)
func company_targets(id: int) -> Array:
	var out: Array = []
	if not has_company(id, -1) and trade_port(id) >= 0:
		out.append(-1)
	for m in w["nations"]:
		if m.alive and m.id != id and not has_company(id, m.id) and can_trade(id, m.id) and not route_of(id, m.id).is_empty():
			out.append(m.id)
	return out


func found_company(id: int, target: int) -> bool:
	var n := nation(id)
	var c := company_cost(id)
	if float(n.gold) < c or has_company(id, target):
		return false
	n.gold = float(n.gold) - c
	if not n.has("companies"):
		n.companies = []
	n.companies.append({"target": target, "name": company_name(id, target), "share": 0.6, "capital": c,
		"since": int(w["turn"]), "profit": 0.0, "idle": 0, "hist": []})
	_bump_estate(n, "merchants", 10.0)
	add_log("%s основала «%s»: казна вложила %d монет, купцы — остальное." % [n.name, company_name(id, target), int(c)], "good", [id])
	return true


func company_value(c: Dictionary) -> float:
	return float(c.capital) * (1.0 + float(c.profit) * 12.0 / maxf(1.0, float(c.capital)))


## Продать или выкупить десятую часть доли казны
func trade_shares(id: int, idx: int, sell: bool) -> bool:
	var n := nation(id)
	var cs: Array = n.get("companies", [])
	if idx < 0 or idx >= cs.size():
		return false
	var c: Dictionary = cs[idx]
	var v := company_value(c) * 0.1
	if sell:
		if float(c.share) < 0.1:
			return false
		c.share = snappedf(float(c.share) - 0.1, 0.01)
		n.gold = float(n.gold) + v
	else:
		if float(c.share) > 0.91 or float(n.gold) < v * 1.1:
			return false
		c.share = snappedf(float(c.share) + 0.1, 0.01)
		n.gold = float(n.gold) - v * 1.1
	return true


func _companies_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var cs: Array = n.get("companies", [])
		for i in range(cs.size() - 1, -1, -1):
			var c: Dictionary = cs[i]
			var t := int(c.target)
			var flow := 0.0
			if t < 0:
				flow = float(n.trade_m.get("ext", 0.0))
			elif nation(t).alive:
				flow = float(route_flow.get(key(n.id, t), 0.0))
			var pr := flow * 0.04
			c.profit = snappedf(pr, 0.01)
			var h: Array = c.get("hist", [])
			h.append(c.profit)
			while h.size() > 24:
				h.pop_front()
			c.hist = h
			n.trade_m.div = float(n.trade_m.get("div", 0.0)) + pr * float(c.share)
			if pr > 0.05:
				c.idle = 0
				if randf() < 0.1:
					_bump_estate(n, "merchants", 1.0)
			else:
				c.idle = int(c.idle) + 1
				if int(c.idle) >= 12:
					cs.remove_at(i)
					_bump_estate(n, "merchants", -10.0)
					add_log("%s: «%s» разорилась — целый год не было торговли." % [n.name, c.name], "bad", [n.id])
		if n.id != game.player and cs.size() < 2 and float(n.gold) > company_cost(n.id) + 800 and randf() < 0.06:
			var best := -2
			var bv := 0.0
			for t2 in company_targets(n.id):
				var f2 := float(n.trade_m.get("ext", 0.0)) if t2 < 0 else float(route_flow.get(key(n.id, t2), 0.0))
				if f2 > bv:
					bv = f2
					best = t2
			if best > -2 and bv > 5.0:
				found_company(n.id, best)


# --- вложения ---

## Что поставит инвестор в стране host: самая выгодная мастерская, на которую у хозяйки есть сырьё
func invest_plan(investor: int, host: int) -> Dictionary:
	var H := nation(host)
	var pr: Dictionary = w.get("prices", {})
	var cands: Array = []
	for bid in Buildings.DEFS:
		var D: Dictionary = Buildings.DEFS[bid]
		if D.get("make", {}).is_empty() or bid == "extract":
			continue
		if not _ai_inputs_ok(H, bid):
			continue
		cands.append([float(Buildings.econ(bid, pr).profit), bid])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for cd in cands.slice(0, 6):
		if float(cd[0]) <= 0.2:
			break
		for p in provinces_of(host):
			for sid in [p.city] + p.subs:
				if can_build_b(host, sid, cd[1]).ok or _can_place(host, sid, cd[1]):
					var cost := build_cost_b(w["subs"][sid], cd[1]) * 1.2
					return {"sub": sid, "bld": cd[1], "cost": roundf(cost), "profit": float(cd[0])}
	return {}


## Место под мастерскую есть, даже если у хозяйки нет денег
func _can_place(host: int, sid: int, bid: String) -> bool:
	var sb: Dictionary = w["subs"][sid]
	var D: Dictionary = Buildings.DEFS[bid]
	var p: Dictionary = w["provinces"][sb.region]
	if p.owner != host or sb.occ >= 0 or sb.get("cons"):
		return false
	var b: Array = sb.get("bld", [])
	if b.size() >= Buildings.slots(sb) or b.has(bid):
		return false
	if D.where == "city" and sb.kind != "city":
		return false
	var need: Dictionary = D.get("need", {})
	if need.get("coast", false) and not sb.get("coast", false):
		return false
	if need.has("terrain") or need.get("res", false) or need.has("has") or need.get("lake", false):
		return false
	return true


func _place_investment(investor: int, host: int, sid: int, bid: String) -> void:
	var sb: Dictionary = w["subs"][sid]
	if not sb.has("bld"):
		sb.bld = []
	if sb.bld.has(bid) or w["provinces"][sb.region].owner != host:
		return
	sb.bld.append(bid)
	_bdirty = true
	if not w.has("investments"):
		w["investments"] = []
	w["investments"].append({"inv": investor, "host": host, "sub": sid, "bld": bid, "since": int(w["turn"])})
	add_rel(investor, host, 5)
	add_log("Купцы страны %s построили мастерскую «%s» в городе %s (%s). Половина прибыли уходит им." % [nation(investor).name, Buildings.DEFS[bid].name, sb.name, nation(host).name], "info", [investor, host])
	changed_owner.emit(sb.region)


## Игрок или ИИ вкладывает в чужую страну: платит за стройку, получает половину прибыли
func invest_abroad(investor: int, host: int) -> bool:
	var pl := invest_plan(investor, host)
	if pl.is_empty():
		return false
	var n := nation(investor)
	if float(n.gold) < float(pl.cost):
		return false
	n.gold = float(n.gold) - float(pl.cost)
	_place_investment(investor, host, int(pl.sub), String(pl.bld))
	return true


func investments_of(id: int, as_host: bool) -> Array:
	return w.get("investments", []).filter(func(iv): return int(iv.host if as_host else iv.inv) == id)


func nationalize(host: int, iv: Dictionary) -> void:
	w["investments"].erase(iv)
	var n := nation(host)
	add_rel(host, int(iv.inv), -40)
	n.nationalized = int(n.get("nationalized", 0)) + 1
	n.nat_turn = int(w["turn"])
	_bump_estate(n, "merchants", -15.0)
	add_log("%s отобрала мастерскую «%s», построенную купцами страны %s." % [n.name, Buildings.DEFS[iv.bld].name, nation(int(iv.inv)).name], "dip", [host, int(iv.inv)])


func invest_share(iv: Dictionary) -> float:
	return maxf(0.0, float(Buildings.econ(String(iv.bld), w.get("prices", {})).profit)) * 0.5


func _investments_month() -> void:
	var ivs: Array = w.get("investments", [])
	for i in range(ivs.size() - 1, -1, -1):
		var iv: Dictionary = ivs[i]
		var sb: Dictionary = w["subs"][int(iv.sub)]
		var host := int(iv.host)
		var inv := int(iv.inv)
		if not nation(inv).alive or w["provinces"][sb.region].owner != host or not sb.get("bld", []).has(iv.bld):
			ivs.remove_at(i)
			continue
		if at_war(inv, host) or embargoed(inv, host):
			continue
		var pay := invest_share(iv)
		nation(host).trade_m.inv_out = float(nation(host).trade_m.get("inv_out", 0.0)) + pay
		nation(inv).trade_m.inv_in = float(nation(inv).trade_m.get("inv_in", 0.0)) + pay
	# новые вложения ИИ
	if int(w["turn"]) % 3 != 0:
		return
	for n in w["nations"]:
		if not n.alive or n.id == game.player or float(n.gold) < 2500 or randf() > 0.15 * float(STRATEGIES[strategy_of(n.id)].invest):
			continue
		var hosts: Array = w["nations"].filter(func(m): return m.alive and m.id != n.id and rel(n.id, m.id) >= 25 and not at_war(n.id, m.id))
		if hosts.is_empty():
			continue
		var h: Dictionary = hosts.pick_random()
		var pl := invest_plan(n.id, h.id)
		if pl.is_empty() or float(n.gold) < float(pl.cost) + 1500:
			continue
		if h.id == game.player:
			var dup := false
			for r in w["pending"]:
				if r.type == "invest":
					dup = true
			if not dup:
				n.gold = float(n.gold) - float(pl.cost)
				w["pending"].append({"type": "invest", "from": n.id, "sub": pl.sub, "bld": pl.bld, "cost": pl.cost})
		else:
			invest_abroad(n.id, h.id)
	# ИИ отбирает мастерские у врагов
	for iv in ivs.duplicate():
		var host2 := int(iv.host)
		if host2 != game.player and rel(host2, int(iv.inv)) <= -50 and randf() < 0.1:
			nationalize(host2, iv)



# ---------- Дипломатия через хозяйство и замыслы ИИ ----------
## Каждая страна ИИ живёт по замыслу: торговец, завоеватель, мастеровой, ростовщик или затворник.
## Замысел задаёт пошлины, что строить, как часто воевать, вкладываться и давать в долг; раз в
## несколько лет его меняют по обстановке. Торговля связывает страны: кто покупает у соседа треть
## ввоза, тот на него не нападает, а сосед может давить на него — требовать денег и снятия пошлин
## под угрозой эмбарго. Торговая война — особая пошлина против одной страны. Субсидия — деньги
## союзнику каждый месяц, отношения растут. Можно дать в долг другой стране.

const STRATEGIES := {
	"merchant": {"name": "Торговец", "desc": "низкие пошлины, торговые компании и союзы, войн избегает",
		"tariff": 0.05, "war": 0.5, "invest": 1.0, "lend": 0.5, "build": ["market", "trade_port", "warehouse", "caravanserai", "guild", "shipyard"]},
	"conqueror": {"name": "Завоеватель", "desc": "копит войско и оружие, давит на соседей",
		"tariff": 0.15, "war": 1.8, "invest": 0.3, "lend": 0.2, "build": ["barracks", "armory", "smithy", "stud", "wall_wood", "war_port", "shipyard"]},
	"industrial": {"name": "Мастеровой", "desc": "строит мастерские, защищает своих мастеров пошлинами",
		"tariff": 0.25, "war": 0.8, "invest": 0.7, "lend": 0.3, "build": ["weaver", "tailor", "smelter", "toolsmith", "carpenter", "mill", "bakery"]},
	"banker": {"name": "Ростовщик", "desc": "копит золото, даёт в долг и вкладывается в чужие мастерские",
		"tariff": 0.1, "war": 0.6, "invest": 2.0, "lend": 1.5, "build": ["bank", "treasury", "guild", "market"]},
	"isolation": {"name": "Затворник", "desc": "высокие пошлины, живёт своим, не любит чужих купцов",
		"tariff": 0.35, "war": 0.9, "invest": 0.2, "lend": 0.1, "build": ["farm", "pasture", "mill", "weaver", "monastery"]},
}


func strategy_of(id: int) -> String:
	var s := String(nation(id).get("strategy", ""))
	return s if STRATEGIES.has(s) else "merchant"


func _pick_strategy(n: Dictionary) -> void:
	var tm: Dictionary = n.get("trade_m", {})
	var vol := float(tm.get("export", 0)) + float(tm.get("import", 0))
	var inc := maxf(1.0, float(n.get("last_income", 300.0)) / 12.0)
	var sc := {
		"merchant": vol / inc * 2.0 + partners_of(n.id).size() * 0.4 + (1.0 if trade_port(n.id) >= 0 else 0.0),
		"conqueror": float(n.get("aggr", 0.5)) * 3.0 + float(strength(n.id)) / maxf(1.0, float(n.get("last_income", 300.0))) * 2.0,
		"industrial": float(n.get("eco_m", {}).get("workers", 0)) / 300.0 + (1.0 if n.gov == "monarchy" else 0.0),
		"banker": float(n.gold) / 1500.0 + (1.5 if n.gov == "republic" else 0.0),
		"isolation": float(n.get("caution", 0.5)) * 2.0 + (1.5 if partners_of(n.id).size() == 0 else 0.0),
	}
	var best := "merchant"
	var bv := -1.0
	for k in sc:
		var v := float(sc[k]) * randf_range(0.7, 1.3)
		if v > bv:
			bv = v
			best = k
	if String(n.get("strategy", "")) != best:
		if n.has("strategy"):
			add_log("%s меняет замысел: теперь %s." % [n.name, STRATEGIES[best].name.to_lower()], "dip", [n.id])
		n.strategy = best


## Какую долю торговли страна a ведёт со страной b (сглажено по месяцам)
func depends(a: int, b: int) -> float:
	return float(nation(a).get("dep", {}).get(str(b), 0.0))


func _dependency_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var pt: Dictionary = n.get("trade_m", {}).get("partners", {})
		var tot := 0.0
		for k in pt:
			tot += float(pt[k])
		var ext := float(n.get("trade_m", {}).get("ext", 0.0))
		tot += ext
		var dp: Dictionary = n.get("dep", {})
		var keys := {}
		for k in dp:
			keys[str(k)] = true
		for k in pt:
			keys[str(k)] = true
		for k in keys:
			var share := float(pt.get(int(k), pt.get(k, 0.0))) / tot if tot > 0 else 0.0
			var v := lerpf(float(dp.get(k, 0.0)), share, 0.15)
			if v < 0.005:
				dp.erase(k)
			else:
				dp[k] = snappedf(v, 0.001)
		n.dep = dp
	# крепкие связи сближают страны
	if int(w["turn"]) % 3 == 0:
		for a in w["nations"]:
			for k in a.get("dep", {}):
				var b := int(k)
				if a.id < b and nation(b).alive and depends(a.id, b) > 0.2 and depends(b, a.id) > 0.2:
					add_rel(a.id, b, 1)


func trade_war(a: int, b: int) -> bool:
	return nation(a).get("tariff_vs", {}).has(str(b))


func set_trade_war(a: int, b: int, on: bool) -> void:
	var n := nation(a)
	if not n.has("tariff_vs"):
		n.tariff_vs = {}
	if on:
		n.tariff_vs[str(b)] = 0.25
		add_rel(a, b, -15)
		_bump_estate(n, "merchants", -5.0)
		add_log("%s начала торговую войну со страной %s: особая пошлина 25%% на её товары." % [n.name, nation(b).name], "dip", [a, b])
	else:
		n.tariff_vs.erase(str(b))
		add_rel(a, b, 5)
		add_log("%s закончила торговую войну со страной %s." % [n.name, nation(b).name], "dip", [a, b])


func subsidy_of(a: int, b: int) -> Dictionary:
	for sd in nation(a).get("subsidies", []):
		if int(sd.to) == b:
			return sd
	return {}


func start_subsidy(a: int, b: int, amount: float, months := 24) -> bool:
	var n := nation(a)
	if not subsidy_of(a, b).is_empty() or at_war(a, b):
		return false
	if not n.has("subsidies"):
		n.subsidies = []
	n.subsidies.append({"to": b, "amount": amount, "left": months})
	add_rel(a, b, 5)
	add_log("%s платит стране %s субсидию: %d монет в месяц." % [n.name, nation(b).name, int(amount)], "dip", [a, b])
	return true


func stop_subsidy(a: int, b: int) -> void:
	var sd := subsidy_of(a, b)
	if not sd.is_empty():
		nation(a).subsidies.erase(sd)
		add_rel(a, b, -5)


## Дать в долг другой стране: возьмёт, если ей нужны деньги и она доверяет
func lend_rate(lender: int, borrower: int) -> float:
	return snappedf(0.06 + (100.0 - credit_score(borrower)) * 0.0015 - rel(lender, borrower) * 0.0002, 0.005)


func lend_to(lender: int, borrower: int, amount: float) -> Dictionary:
	var L := nation(lender)
	var B := nation(borrower)
	if float(L.gold) < amount:
		return {"ok": false, "why": "Не хватает монет."}
	if credit_score(borrower) < 20:
		return {"ok": false, "why": "Им уже никто не даёт в долг: слишком много долгов или недавнее банкротство."}
	var need := float(B.gold) < 800 or not enemies_of(borrower).is_empty() or float(economy(borrower).net) < 0
	if borrower != game.player and (not need or rel(lender, borrower) < -10):
		return {"ok": false, "why": "%s сейчас не нуждается в займе." % B.name}
	var ok := take_loan(borrower, {"lender": lender, "name": L.name, "rate": lend_rate(lender, borrower), "max": amount}, amount)
	return {"ok": ok, "why": "" if ok else "Займ не состоялся."}


## Давление: требуем денег и снятия пошлин у того, кто от нас зависит
func pressure_ok(a: int, b: int) -> Dictionary:
	if depends(b, a) < 0.18:
		return {"ok": false, "why": "%s ведёт с вами меньше пятой части торговли: давить нечем." % nation(b).name}
	if int(w["turn"]) - int(nation(a).get("pressed", {}).get(str(b), -999)) < 60:
		return {"ok": false, "why": "Вы уже давили на эту страну недавно."}
	if at_war(a, b):
		return {"ok": false, "why": "Между вами война."}
	return {"ok": true}


func econ_pressure(a: int, b: int) -> Dictionary:
	var chk := pressure_ok(a, b)
	if not chk.ok:
		return chk
	var A := nation(a)
	var B := nation(b)
	if not A.has("pressed"):
		A.pressed = {}
	A.pressed[str(b)] = int(w["turn"])
	var amount := roundf(maxf(80.0, float(B.gold) * 0.15))
	var will := depends(b, a) * 120.0 + float(strength(a)) / maxf(1.0, float(strength(b))) * 15.0 - rel(a, b) * -0.2
	if will > 45.0 + randf() * 30.0:
		B.gold = float(B.gold) - amount
		A.gold = float(A.gold) + amount
		if not B.has("exempt"):
			B.exempt = {}
		B.exempt[str(a)] = true
		add_rel(a, b, -10)
		add_log("%s уступила давлению страны %s: заплатила %d монет и сняла пошлины с её купцов." % [B.name, A.name, int(amount)], "dip", [a, b])
		return {"ok": true, "yield": true, "amount": amount}
	add_rel(a, b, -20)
	add_log("%s отвергла требования страны %s." % [B.name, A.name], "dip", [a, b])
	return {"ok": true, "yield": false}


func _ai_econ_diplomacy(n: Dictionary) -> void:
	var stg := strategy_of(n.id)
	# ответ на торговую войну — своей торговой войной
	for m in w["nations"]:
		if m.alive and m.id != n.id and trade_war(m.id, n.id) and not trade_war(n.id, m.id) and randf() < 0.5:
			set_trade_war(n.id, m.id, true)
			return
	# мир налаживается — торговую войну заканчивают
	for k in n.get("tariff_vs", {}).keys():
		if rel(n.id, int(k)) > 0 and randf() < 0.3:
			set_trade_war(n.id, int(k), false)
			return
	# мастеровой и затворник ведут торговые войны с недругами
	if stg in ["industrial", "isolation"]:
		for m in w["nations"]:
			if m.alive and m.id != n.id and rel(n.id, m.id) <= -40 and not trade_war(n.id, m.id) and randf() < 0.2:
				set_trade_war(n.id, m.id, true)
				return
	# торговец и ростовщик платят субсидии союзникам на войне
	if stg in ["merchant", "banker"] and float(n.gold) > 1500:
		for al in allies_of(n.id):
			if not enemies_of(al.id).is_empty() and subsidy_of(n.id, al.id).is_empty() and randf() < 0.3:
				start_subsidy(n.id, al.id, roundf(float(n.gold) * 0.01), 12)
				return
	# ростовщик даёт в долг тем, кто в нужде
	if randf() < 0.15 * float(STRATEGIES[stg].lend) and float(n.gold) > 2500:
		for m in w["nations"]:
			if m.alive and m.id != n.id and m.id != game.player and rel(n.id, m.id) >= 0 and float(m.gold) < 300 and credit_score(m.id) >= 30:
				lend_to(n.id, m.id, 600.0)
				return
	# завоеватель и торговец давят на зависимых
	if stg in ["conqueror", "merchant"] and randf() < 0.15:
		for m in w["nations"]:
			if not m.alive or m.id == n.id or not pressure_ok(n.id, m.id).ok or rel(n.id, m.id) > 30:
				continue
			if m.id == game.player:
				var dup := false
				for r in w["pending"]:
					if r.type == "econ_demand":
						dup = true
				if not dup:
					if not n.has("pressed"):
						n.pressed = {}
					n.pressed[str(m.id)] = int(w["turn"])
					w["pending"].append({"type": "econ_demand", "from": n.id, "amount": roundf(maxf(80.0, float(m.gold) * 0.12))})
			else:
				econ_pressure(n.id, m.id)
			return


## Хозяйственная сила страны: доход и стоимость сделанного за год
func econ_power(id: int) -> float:
	var n := nation(id)
	var made: Dictionary = n.get("eco_m", {}).get("made", {})
	var v := 0.0
	for g in made:
		v += float(made[g]) * price(g)
	return float(n.get("last_income", 0.0)) + v * 12.0



# ---------- Летопись в числах ----------
## Каждый месяц страны записывают главные числа; хранится десять лет. По ним рисуют графики.
const STATS_KEEP := 120
const STATS_KEYS := ["income", "upkeep", "gold", "pop", "army", "export", "import", "price", "mood", "power", "stab"]


func _stats_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var eco := economy(n.id)
		var tm: Dictionary = n.get("trade_m", {})
		var v := {"income": eco.income, "upkeep": eco.upkeep, "gold": float(n.gold), "pop": float(eco.pop) * 100.0 / 1000000.0,
			"army": float(strength(n.id)), "export": float(tm.get("export", 0)) * 12.0, "import": float(tm.get("import", 0)) * 12.0,
			"price": float(n.get("price_lvl", 1.0)), "mood": float(n.get("mood", 0)), "power": econ_power(n.id), "stab": float(n.stability)}
		if not n.has("stats"):
			n.stats = {}
		for k in STATS_KEYS:
			var h: Array = n.stats.get(k, [])
			h.append(snappedf(float(v[k]), 0.01))
			while h.size() > STATS_KEEP:
				h.pop_front()
			n.stats[k] = h


func stat(id: int, k: String) -> Array:
	return nation(id).get("stats", {}).get(k, [])



# ---------- Война и хозяйство ----------
## Война стоит денег и товаров. Войско в поле ест зерно; без зерна воины слабеют и бегут.
## В боях ломается оружие и гибнут кони — их надо делать или покупать (на войне казна докупает
## их на рынке сама). Сильный флот запирает врага: у страны под блокадой закрыты морские пути и
## заморские купцы. Взятый город отдаёт победителю часть казны и запасов. Военное хозяйство
## переводит мастерские на оружие: кузни и оружейные +50%, ткачи, портные, винодельни и пекарни
## −30%, налоги +10%, но народ и купцы недовольны, а знать рада. Наёмники не требуют новобранцев,
## но стоят вдвое дороже и в содержании; без денег уходят. Побеждённый платит контрибуцию.

var _last_peace_score := 0

const MERC_NAMES := ["Белая рота", "Чёрные копья", "Вольные стрелки", "Железные сапоги", "Рота Серого Волка",
	"Сыны пустыни", "Степные всадники", "Морские псы", "Красные плащи", "Братство Секиры"]


func navy(id: int) -> float:
	var bc := bld_count(id)
	return float(nation(id).get("stock", {}).get("ships", 0)) + int(bc.get("war_port", 0)) * 5.0 + int(bc.get("shipyard", 0)) * 2.0 + int(bc.get("trade_port", 0)) * 1.0


## Страна под морской блокадой: кто-то из врагов вдвое сильнее на море
func blockaded(id: int) -> bool:
	if id < 0:
		return false
	return not nation(id).get("blockade", []).is_empty()


func _gear_loss(id: int, lost: int) -> void:
	if id < 0 or lost <= 0:
		return
	var st: Dictionary = nation(id).get("stock", {})
	for g in ["swords", "weapons", "horses"]:
		st[g] = maxf(0.0, float(st.get(g, 0)) - lost * 0.4)


func _plunder(loser: int, winner: int, p: Dictionary) -> void:
	var L := nation(loser)
	var W := nation(winner)
	var tot := 0.0
	for q in provinces_of(loser):
		tot += float(q.dev)
	var share := clampf(float(p.dev) / maxf(1.0, tot), 0.02, 0.3)
	var g := maxf(0.0, float(L.gold)) * share
	L.gold = float(L.gold) - g
	W.gold = float(W.gold) + g
	var goods := 0.0
	var ls: Dictionary = L.get("stock", {})
	var ws: Dictionary = W.get("stock", {})
	for k in ls:
		var q := float(ls[k]) * share * 0.6
		ls[k] = float(ls[k]) - q
		ws[k] = float(ws.get(k, 0)) + q
		goods += q * price(k)
	if g + goods > 20:
		add_log("Войска страны %s взяли город %s и вывезли добычу: %d монет и товаров на %d." % [W.name, p.name, int(g), int(goods)], "war", [winner, loser])


func _reparations(a: int, b: int) -> void:
	var sc := _last_peace_score
	if absi(sc) < 8:
		return
	var winner := a if sc > 0 else b
	var loser := b if sc > 0 else a
	var amt := roundf(maxf(5.0, float(nation(loser).get("last_income", 200.0)) * 0.15 / 12.0))
	var L := nation(loser)
	if not L.has("reparations"):
		L.reparations = []
	L.reparations.append({"to": winner, "amount": amt, "left": 60})
	add_log("%s платит стране %s контрибуцию: %d монет в месяц пять лет." % [L.name, nation(winner).name, int(amt)], "war", [winner, loser])


func toggle_war_economy(id: int) -> void:
	var n := nation(id)
	n.war_economy = not n.get("war_economy", false)
	add_log("%s %s." % [n.name, "переводит мастерские на оружие" if n.war_economy else "возвращает мастерские к мирной работе"], "info", [id])


func merc_offers(id: int) -> Array:
	var n := nation(id)
	var seed := int(w["turn"]) / 6 + id * 7
	var out: Array = []
	for i in 3:
		var k := (seed + i * 3) % MERC_NAMES.size()
		var units := 4 + (seed * (i + 3)) % 9
		out.append({"name": MERC_NAMES[k], "units": units, "cost": roundf(units * unit_cost(id) * 2.0 * float(n.get("price_lvl", 1.0)))})
	return out


func hire_mercs(id: int, offer: Dictionary) -> Dictionary:
	var n := nation(id)
	if float(n.gold) < float(offer.cost):
		return {"ok": false, "why": "Не хватает монет."}
	var p: Dictionary = w["provinces"][n.capital]
	if p.owner != id:
		var own := provinces_of(id)
		if own.is_empty():
			return {"ok": false, "why": "Нет городов."}
		p = own[0]
	n.gold = float(n.gold) - float(offer.cost)
	var ma := {"id": w["next_army"], "owner": id, "units": int(offer.units), "at": p.city, "path": [], "prog": 0.0, "edge": 0.0, "merc": true, "exp": 40.0}
	w["next_army"] += 1
	w["armies"].append(ma)
	war.comp(ma)
	n.mercs = int(n.get("mercs", 0)) + int(offer.units)
	if not n.has("merc_hired"):
		n.merc_hired = []
	n.merc_hired.append(offer.name)
	add_log("%s наняла «%s»: %d тыс. наёмников в городе %s." % [n.name, offer.name, int(offer.units), w["subs"][p.city].name], "war", [id])
	return {"ok": true}


func dismiss_mercs(id: int) -> void:
	var n := nation(id)
	var m := int(n.get("mercs", 0))
	_remove_units(id, m)
	n.mercs = 0
	n.merc_hired = []
	add_log("%s распустила наёмников." % n.name, "info", [id])


## Убрать воинов: сначала из гарнизонов, потом из войск в поле
func _remove_units(id: int, k: int) -> void:
	for p in provinces_of(id):
		if k <= 0:
			return
		var d := mini(k, int(p.army))
		p.army -= d
		k -= d
	for a in armies_of(id):
		if k <= 0:
			return
		var d2 := mini(k, int(a.units) - 1)
		a.units -= d2
		k -= d2


func war_supply_months(id: int) -> float:
	var n := nation(id)
	var need := float(strength(id)) * 0.04 + _field_units(id) * 0.02
	if need <= 0:
		return 99.0
	return float(n.get("stock", {}).get("grain", 0)) / need


func _field_units(id: int) -> int:
	var k := 0
	for a in armies_of(id):
		k += int(a.units)
	return k


func _war_economy_month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var enemies := enemies_of(n.id)
		# блокада: враг вдвое сильнее на море и у него не меньше 5 кораблей; страну без выхода к морю не запереть
		var bl: Array = []
		var my_navy := navy(n.id)
		var by_sea := not enemies.is_empty() and trade_port(n.id) >= 0
		for e in (enemies if by_sea else []):
			var en := navy(e.id)
			if en >= 5.0 and en >= my_navy * 2.0:
				bl.append(e.id)
		var was := blockaded(n.id)
		n.blockade = bl
		# морские победы: запереть гавани врага — очки войны, держать блокаду — ещё очки
		for e in bl:
			if not was:
				_war_point(int(e), n.id, 4)
			elif int(w["turn"]) % 3 == 0:
				_war_point(int(e), n.id, 1)
		if bl.size() > 0 and not was:
			add_log("%s: флот страны %s запер её гавани. Морская торговля закрыта." % [n.name, nation(bl[0]).name], "war", [n.id, bl[0]])
			if n.id == game.player:
				event.emit("toast", {"text": "Морская блокада: ваши гавани заперты, заморской торговли нет."})
		# войско в поле ест зерно сверх обычного
		var fu := _field_units(n.id)
		if fu > 0 and not enemies.is_empty():
			var st: Dictionary = n.stock
			var need := fu * 0.02
			var eat := minf(need, float(st.get("grain", 0)))
			st.grain = float(st.get("grain", 0)) - eat
			if eat < need * 0.6:
				n.hungry_army = true
				for a in armies_of(n.id):
					if a.units > 2 and randf() < 0.5:
						a.units -= maxi(1, int(a.units * 0.03))
			else:
				n.hungry_army = false
		else:
			n.hungry_army = false
		# наёмники: без денег уходят, без войны через полгода расходятся
		var m := int(n.get("mercs", 0))
		if m > 0:
			m = mini(m, strength(n.id))
			n.mercs = m
			if float(n.gold) < 0:
				_remove_units(n.id, m)
				n.mercs = 0
				n.merc_hired = []
				add_log("%s не заплатила наёмникам: они ушли, разграбив окрестности." % n.name, "bad", [n.id])
				n.stability = maxf(0, float(n.stability) - 5)
			elif enemies.is_empty():
				n.merc_idle = int(n.get("merc_idle", 0)) + 1
				if int(n.merc_idle) >= 6 and n.id != game.player:
					dismiss_mercs(n.id)
			else:
				n.merc_idle = 0
		# контрибуции
		var rp: Array = n.get("reparations", [])
		for i in range(rp.size() - 1, -1, -1):
			var r: Dictionary = rp[i]
			var to := int(r.to)
			if not nation(to).alive or at_war(n.id, to):
				rp.remove_at(i)
				continue
			n.gold = float(n.gold) - float(r.amount)
			nation(to).gold = float(nation(to).gold) + float(r.amount)
			r.left = int(r.left) - 1
			if int(r.left) <= 0:
				rp.remove_at(i)
		# ИИ: военное хозяйство и наёмники
		if n.id != game.player:
			var strong_enemy := false
			for e in enemies:
				if strength(e.id) > strength(n.id) * 0.8:
					strong_enemy = true
			if strong_enemy and not n.get("war_economy", false) and randf() < 0.3:
				toggle_war_economy(n.id)
			elif enemies.is_empty() and n.get("war_economy", false) and randf() < 0.3:
				toggle_war_economy(n.id)
			if strong_enemy and float(n.manpower) < 3 and float(n.gold) > 1200 and randf() < 0.15:
				var offs := merc_offers(n.id)
				hire_mercs(n.id, offs[0])
