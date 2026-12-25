class_name Court
extends RefCounted
## Династии, феодалы и внутренняя политика.
## Люди: правитель, его семья, родня за границей, вассалы, советники. Они стареют, болеют, женятся,
## рожают детей и умирают. Престол переходит по закону наследования страны; малолетний наследник
## правит через регента; спорный престол рождает претендентов, коалиции и гражданские войны.
## Феодалы: король, герцоги, графы и бароны. У каждого вассала свои земли, доход, войско, верность,
## нрав и договор с сюзереном: доля налогов и служба войском. Недовольные вассалы сбиваются в
## клики и требуют уступок, а при отказе поднимают войну. Внутренняя политика: власть короны,
## законы, налоги с сословий, королевский совет и учреждения. Всё связано с хозяйством, войском
## и дипломатией: вассалы платят королю и дают войско, смута бьёт по торговле и разоряет земли,
## браки роднят дома и дают права на чужие престолы, а угасший род может объединить две державы.
## Все данные лежат в w["court"] и в n.ct каждой страны, чтобы их было просто сохранять.

const ADULT := 16
const CHAR_CAP := 1400
const NATION_CAP := 48

const TRAITS := {
	"brave": {"name": "Храбрый", "mil": 2, "note": "воины его уважают"},
	"craven": {"name": "Трусливый", "mil": -2, "note": "в бою колеблется"},
	"wise": {"name": "Мудрый", "adm": 2, "dip": 1, "note": "дела ведёт толково"},
	"greedy": {"name": "Жадный", "loy": -5, "note": "знать не любит его скупость"},
	"generous": {"name": "Щедрый", "loy": 5, "note": "знать любит его щедрость"},
	"cruel": {"name": "Жестокий", "loy": -6, "fear": 1, "note": "его боятся, мятежей меньше"},
	"just": {"name": "Справедливый", "loy": 5, "adm": 1, "note": "суд его честен, порядок крепче"},
	"ambitious": {"name": "Честолюбивый", "plot": 1, "note": "метит выше, чем стоит"},
	"pious": {"name": "Набожный", "faith": 1, "note": "духовенство его чтит"},
	"sickly": {"name": "Хворый", "health": -1, "note": "часто болеет"},
	"strong": {"name": "Крепкий", "health": 1, "mil": 1, "note": "здоров как бык"},
	"cunning": {"name": "Хитрый", "dip": 2, "note": "искусен в интригах"},
	"lazy": {"name": "Ленивый", "adm": -2, "note": "дела запускает"},
	"humble": {"name": "Скромный", "plot": -1, "note": "не ищет власти"},
	"charming": {"name": "Обаятельный", "dip": 2, "loy": 3, "note": "умеет нравиться"},
}

## Законы наследования
const SUCC := {
	"sons": {"name": "Старший сын", "note": "Трон получает старший сын, потом братья правителя, потом ближайшая родня."},
	"eldest": {"name": "Старший ребёнок", "note": "Трон получает старший из детей, сын или дочь."},
	"elective": {"name": "Выбор знати", "note": "Вассалы выбирают нового правителя из родни и сильнейших герцогов."},
	"partition": {"name": "Раздел между сыновьями", "note": "Старший сын получает столицу, младшие — свои уделы. Держава дробится."},
	"seniority": {"name": "Старший в роду", "note": "Лествичное право: трон получает старший по возрасту в династии, часто брат, а не сын."},
	"kurultai": {"name": "Курултай", "note": "Совет родов выбирает сильнейшего воина правящего рода."},
	"priestly": {"name": "Выбор жрецов", "note": "Жрецы выбирают достойнейшего из своих. Первосвященник не женится, династии сменяются."},
	"consul": {"name": "Выборы консула", "note": "Знатные дома выбирают консула на шесть лет."},
}
const SUCC_BY_GOV := {
	"monarchy": ["sons", "eldest", "elective", "partition", "seniority"],
	"tribes": ["kurultai", "elective", "partition", "seniority"],
	"theocracy": ["priestly"],
	"republic": ["consul"],
}

## Ранги вассалов по строю и народу: [герцог, граф, барон]
const RANKS := {
	"monarchy": [["Герцог", "Герцогиня"], ["Граф", "Графиня"], ["Барон", "Баронесса"]],
	"tsar": [["Удельный князь", "Удельная княгиня"], ["Боярин", "Боярыня"], ["Дворянин", "Дворянка"]],
	"north": [["Ярл", "Ярл"], ["Херсир", "Херсир"], ["Хольд", "Хольд"]],
	"sultan": [["Эмир", "Эмира"], ["Бей", "Бейгим"], ["Ага", "Ага"]],
	"tribes": [["Вождь рода", "Вождь рода"], ["Старейшина", "Старейшина"], ["Батыр", "Батыр"]],
	"theocracy": [["Архиепископ", "Аббатиса"], ["Епископ", "Настоятельница"], ["Настоятель", "Настоятельница"]],
	"republic": [["Патриций", "Патрицианка"], ["Сенатор", "Сенатор"], ["Старшина", "Старшина"]],
}
const RANK_NAMES := ["герцоги", "графы", "бароны"]

## Нрав вассала: чего он хочет
const INTERESTS := {
	"power": {"name": "Власть", "note": "не терпит сильной короны"},
	"wealth": {"name": "Богатство", "note": "злится на высокие подати"},
	"war": {"name": "Слава", "note": "любит войну, скучает в мире"},
	"faith": {"name": "Вера", "note": "чтит набожных правителей"},
	"peace": {"name": "Покой", "note": "не любит войн"},
}

## Вассальные договоры: доля податей сюзерену и служба войском
const CONTRACTS := {
	"common": {"name": "Обычный", "tax": 0.3, "levy": 0.35, "note": "треть податей и треть войска"},
	"service": {"name": "Служилый", "tax": 0.15, "levy": 0.7, "note": "мало податей, зато служит войском"},
	"rent": {"name": "Денежный", "tax": 0.5, "levy": 0.1, "note": "платит деньгами, войско почти не даёт"},
	"free": {"name": "Вольный", "tax": 0.1, "levy": 0.15, "note": "почти независим, зато верен"},
}

## Привилегии вассалам
const VPRIVS := {
	"mint": {"name": "Право чеканки", "loy": 15, "note": "подати сюзерену −10%"},
	"court": {"name": "Право суда", "loy": 10, "note": "власть короны слабеет"},
	"exempt": {"name": "Освобождение от службы", "loy": 12, "note": "войско не даёт"},
	"heredity": {"name": "Наследственный лен", "loy": 10, "note": "земли без спора переходят его наследнику"},
}

## Королевский совет
const SEATS := {
	"treasurer": {"name": "Казначей", "skill": "adm", "note": "подати и доход"},
	"marshal": {"name": "Главнокомандующий", "skill": "mil", "note": "сила войска и новобранцы"},
	"chancellor": {"name": "Дипломатический советник", "skill": "dip", "note": "отношения со странами, браки"},
	"justice": {"name": "Главный судья", "skill": "adm", "note": "порядок, меньше мятежей"},
	"steward": {"name": "Управляющий королевскими землями", "skill": "adm", "note": "доход домена, больше земель в домене"},
	"chaplain": {"name": "Религиозный советник", "skill": "dip", "note": "духовенство и вера"},
}
const SEAT_ORDER := ["treasurer", "marshal", "chancellor", "justice", "steward", "chaplain"]

## Государственные учреждения
const INST := {
	"treasury": {"name": "Казначейство", "cost": 300.0, "upkeep": 24.0, "note": "подати +5%"},
	"royal_court": {"name": "Королевский суд", "cost": 250.0, "upkeep": 18.0, "note": "вассалы верней, мятежей меньше"},
	"chancery": {"name": "Канцелярия", "cost": 200.0, "upkeep": 15.0, "note": "отношения растут, браки охотнее"},
	"standing_army": {"name": "Постоянное войско", "cost": 400.0, "upkeep": 40.0, "note": "войско +6%, знать ворчит"},
	"census": {"name": "Перепись и кадастр", "cost": 220.0, "upkeep": 12.0, "note": "подати с вассалов +5%"},
}

const AUTH_NAMES := ["Слабая", "Ограниченная", "Обычная", "Сильная", "Самодержавная"]

## Законы с выбором вкл./выкл.
const LAWS := {
	"serfdom": {"name": "Крепостное право", "on": "крестьяне прикреплены к земле: новобранцев +15%, знать довольна, крестьяне злы", "off": "крестьяне свободны"},
	"charters": {"name": "Городские хартии", "on": "города сами судят и торгуют: купцы и ремесленники довольны, торговля +5%, подати −4%", "off": "города под властью короны"},
	"tolerance": {"name": "Веротерпимость", "on": "иноверцы спокойны, духовенство ворчит", "off": "единая вера: духовенство довольно, иноверцы бунтуют"},
	"noble_limit": {"name": "Ограничение знати", "on": "дружины вассалов меньше на треть, знать недовольна", "off": "знать держит сколько хочет воинов"},
}

## Налог с сословия: −1 низкий, 0 обычный, +1 высокий. Вес — доля в податях
const EST_TAXW := {"peasants": 0.08, "artisans": 0.03, "merchants": 0.04, "clergy": 0.02, "nobles": 0.03, "scholars": 0.005, "workers": 0.02}

## Вера по народам
const FAITHS := {
	"west": "Солнечный Завет", "highland": "Древние рощи", "north": "Северные боги", "tsar": "Белая церковь",
	"steppe": "Вечное Небо", "sultan": "Учение Звезды", "priest_south": "Храмы Солнца", "ashur": "Огни Ашура",
	"jungle": "Духи предков",
}

const ROOTS := ["Валь", "Гер", "Мор", "Лан", "Тор", "Брен", "Ал", "Кор", "Рив", "Сал", "Дорн", "Мар", "Ост", "Хаг",
	"Вел", "Рад", "Тур", "Сел", "Беор", "Кас", "Ним", "Орс", "Флав", "Гис", "Ден", "Хорв", "Лей", "Арн", "Вис", "Тал"]
const SURNAME := {
	"west": ["мон", "ьер", "ар", "енгард", "иньи", "валь"], "highland": ["-ах", "ах", "ин"],
	"north": ["сон", "унг", "гард"], "tsar": ["ский", "ов", "ин", "ичев"], "steppe": ["-хан", "ид", "тай"],
	"sultan": ["-ади", "ид", "ани"], "priest_south": ["хет", "ра", "мес"], "ashur": ["-адад", "идду", "ур"],
	"jungle": ["ве", "ла", "ну"],
}
const ILLS := ["лихорадка", "оспа", "грудная хворь", "чёрный кашель", "болотная лихорадка", "кровавый понос", "горячка"]

var sim
var w: Dictionary
var game
var C: Dictionary
var _vcache := {}           # область → вассал, который ею владеет
var _vdirty := true:
	set(v):
		_vdirty = v
		if v:
			_ver += 1
var _ver := 0
var _mcache := {}           # страна → [ход, версия, подати, войско, новобранцы]


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


# ---------- Справки ----------

func ch(id) -> Dictionary:
	if id == null:
		return {}
	return C.get("chars", {}).get(str(int(id)), {})


func age(c: Dictionary) -> int:
	if c.is_empty():
		return 0
	var end: int = int(c.died) if not c.alive else game.year
	return end - int(c.born)


func dyn(id) -> Dictionary:
	return C.get("dyns", {}).get(str(int(id)), {})


func surname(c: Dictionary) -> String:
	return String(dyn(c.get("dyn", -1)).get("name", ""))


func full_name(c: Dictionary) -> String:
	if c.is_empty():
		return "никто"
	var s := surname(c)
	if s == "" or String(c.name).contains(s):
		return String(c.name)
	return "%s %s" % [c.name, s]


func ct(n: Dictionary) -> Dictionary:
	if not n.has("ct"):
		n.ct = {}
	return n.ct


func ruler_of(nid: int) -> Dictionary:
	if nid < 0 or nid >= w["nations"].size():
		return {}
	return ch(ct(w["nations"][nid]).get("ruler", -1))


func vassal(id) -> Dictionary:
	return C.get("vassals", {}).get(str(int(id)), {})


func vassals_of(nid: int) -> Array:
	var out: Array = []
	for k in C.get("vassals", {}):
		var v: Dictionary = C.vassals[k]
		if int(v.nat) == nid:
			out.append(v)
	return out


func sub_vassals(vid: int) -> Array:
	var out: Array = []
	for k in C.vassals:
		if int(C.vassals[k].liege) == vid:
			out.append(C.vassals[k])
	return out


func rank_title(v: Dictionary) -> String:
	var n: Dictionary = w["nations"][int(v.nat)]
	var key: String = n.gov
	if n.gov == "monarchy":
		var cul: String = n.get("culture", "")
		if RANKS.has(cul):
			key = cul
	var c := ch(v.cid)
	var r: Array = RANKS[key][int(v.rank)]
	return r[1] if c.get("female", false) else r[0]


func vassal_name(v: Dictionary) -> String:
	var where := ""
	if int(v.rank) == 2 and int(v.get("sub", -1)) >= 0:
		where = w["subs"][int(v.sub)].name
	elif v.regs.size() > 0:
		where = w["provinces"][int(v.regs[0])].name
	return "%s %s" % [rank_title(v), where]


## Кто держит область: вассал верхнего уровня (герцог или граф прямо под королём). Пусто — домен короны
func region_vassal(pid: int) -> Dictionary:
	if _vdirty:
		_vcache.clear()
		for k in C.get("vassals", {}):
			var v: Dictionary = C.vassals[k]
			for r in v.regs:
				_vcache[int(r)] = int(v.id)
		_vdirty = false
	if not _vcache.has(pid):
		return {}
	var v2 := vassal(_vcache[pid])
	if v2.is_empty() or int(v2.nat) != int(w["provinces"][pid].owner):
		return {}
	return v2


func top_of(v: Dictionary) -> Dictionary:
	var cur := v
	var guard := 0
	while int(cur.liege) >= 0 and guard < 4:
		var up := vassal(cur.liege)
		if up.is_empty():
			break
		cur = up
		guard += 1
	return cur


func demesne(nid: int) -> Array:
	return sim.provinces_of(nid).filter(func(p): return region_vassal(p.id).is_empty())


func demesne_limit(nid: int) -> int:
	var n: Dictionary = w["nations"][nid]
	var lim := 3 + int(ct(n).get("auth", 2))
	if council_skill(nid, "steward") >= 12.0:
		lim += 1
	return lim


func kids_of(c: Dictionary, alive_only := true) -> Array:
	var out: Array = []
	for k in c.get("kids", []):
		var kc := ch(k)
		if not kc.is_empty() and (kc.alive or not alive_only):
			out.append(kc)
	out.sort_custom(func(a, b): return int(a.born) < int(b.born))
	return out


func siblings(c: Dictionary) -> Array:
	var out: Array = []
	for pid in [c.get("father", -1), c.get("mother", -1)]:
		var p := ch(pid)
		if p.is_empty():
			continue
		for k in kids_of(p):
			if int(k.id) != int(c.id) and not out.any(func(x): return int(x.id) == int(k.id)):
				out.append(k)
	out.sort_custom(func(a, b): return int(a.born) < int(b.born))
	return out


## Родство: сколько шагов по семье от a до b (0 — сам, 99 — не родня)
func kin_degree(a: int, b: int, limit := 4) -> int:
	if a == b:
		return 0
	var seen := {a: 0}
	var q: Array = [a]
	while not q.is_empty():
		var x: int = q.pop_front()
		var d: int = seen[x]
		if d >= limit:
			continue
		var c := ch(x)
		var nb: Array = []
		for k in ["father", "mother"]:
			if int(c.get(k, -1)) >= 0:
				nb.append(int(c[k]))
		for k in c.get("kids", []):
			nb.append(int(k))
		for y in nb:
			if not seen.has(y):
				seen[y] = d + 1
				if y == b:
					return d + 1
				q.append(y)
	return 99


func kin_word(c: Dictionary, of: Dictionary) -> String:
	if c.is_empty() or of.is_empty():
		return ""
	var f: bool = c.get("female", false)
	var cid := int(c.id)
	if int(of.get("spouse", -1)) == cid:
		return "супруга" if f else "супруг"
	if int(of.get("father", -1)) == cid:
		return "отец"
	if int(of.get("mother", -1)) == cid:
		return "мать"
	if of.get("kids", []).has(cid) or of.get("kids", []).has(float(cid)):
		return "дочь" if f else "сын"
	if siblings(of).any(func(x): return int(x.id) == cid):
		return "сестра" if f else "брат"
	for k in kids_of(of):
		if k.get("kids", []).has(cid) or k.get("kids", []).has(float(cid)):
			return "внучка" if f else "внук"
	for s in siblings(of):
		if s.get("kids", []).has(cid) or s.get("kids", []).has(float(cid)):
			return "племянница" if f else "племянник"
	var p := ch(of.get("father", -1))
	if not p.is_empty() and siblings(p).any(func(x): return int(x.id) == cid):
		return "тётя" if f else "дядя"
	var d := kin_degree(cid, int(of.id), 5)
	if d < 99:
		return "родственница" if f else "родственник"
	return ""


func skill(c: Dictionary, k: String) -> int:
	var v := int(c.get(k, 5))
	for t in c.get("traits", []):
		v += int(TRAITS.get(t, {}).get(k, 0))
	return clampi(v, 0, 25)


func has_trait(c: Dictionary, t: String) -> bool:
	return c.get("traits", []).has(t)


func trait_sum(c: Dictionary, k: String) -> int:
	var v := 0
	for t in c.get("traits", []):
		v += int(TRAITS.get(t, {}).get(k, 0))
	return v


func in_crisis(nid: int) -> bool:
	var n: Dictionary = w["nations"][nid]
	var t: Dictionary = ct(n)
	return int(t.get("regent", -1)) >= 0 or float(t.get("legit", 70)) < 35 or civil_war_of(nid) >= 0


func civil_war_of(nid: int) -> int:
	for cw in C.get("civil", []):
		if int(cw.parent) == nid and w["nations"][int(cw.rebel)].alive:
			return int(cw.rebel)
	return -1


func faith_of_region(pid: int) -> String:
	var rf: Array = C.get("rf", [])
	return String(rf[pid]) if pid < rf.size() else ""


func faith_of(nid: int) -> String:
	if nid < 0:
		return ""
	return String(w["nations"][nid].get("faith", ""))


# ---------- Люди ----------

func _culture(n: Dictionary) -> String:
	var cu: String = n.get("culture", "")
	if cu == "":
		cu = "steppe" if n.gov == "tribes" else "west"
	return cu


func _given(n: Dictionary, female: bool) -> String:
	var pool: Array = sim.NAMES.get(_culture(n), [])
	if pool.size() > 0:
		var list: Array = pool[1 if female else 0]
		return list[randi() % list.size()]
	return sim.PERSON_A[randi() % sim.PERSON_A.size()] + (sim.PERSON_F[randi() % sim.PERSON_F.size()] if female else sim.PERSON_B[randi() % sim.PERSON_B.size()])


func new_dyn(n: Dictionary, fixed := "") -> int:
	var id := int(C.next_d)
	C.next_d = id + 1
	var nm := fixed
	if nm == "":
		var cu := _culture(n)
		var ends: Array = SURNAME.get(cu, SURNAME.west)
		for _t in 6:
			nm = ROOTS[randi() % ROOTS.size()] + String(ends[randi() % ends.size()])
			if cu == "highland":
				nm = "Мак-" + ROOTS[randi() % ROOTS.size()] + "ах"
			elif cu == "sultan" and randf() < 0.5:
				nm = "аль-" + ROOTS[randi() % ROOTS.size()] + "и"
			if not C.dyns.values().any(func(d): return d.name == nm):
				break
	C.dyns[str(id)] = {"id": id, "name": nm, "nat": int(n.id), "founded": game.year, "prestige": 0}
	return id


func new_char(n: Dictionary, female: bool, born: int, dyn_id: int, name := "") -> Dictionary:
	var id := int(C.next_c)
	C.next_c = id + 1
	var c := {"id": id, "name": name if name != "" else _given(n, female), "female": female, "born": born,
		"dyn": dyn_id, "father": -1, "mother": -1, "spouse": -1, "kids": [], "nat": int(n.id), "origin": int(n.id),
		"alive": true, "died": 0, "cause": "", "traits": [], "adm": randi_range(2, 12), "dip": randi_range(2, 12),
		"mil": randi_range(2, 12), "health": randi_range(70, 100), "bio": [], "loy": randi_range(10, 40), "role": ""}
	var tk: Array = TRAITS.keys()
	tk.shuffle()
	for t in tk:
		if c.traits.size() >= (1 if randf() < 0.55 else 2):
			break
		if (t == "brave" and c.traits.has("craven")) or (t == "craven" and c.traits.has("brave")) \
				or (t == "greedy" and c.traits.has("generous")) or (t == "generous" and c.traits.has("greedy")) \
				or (t == "sickly" and c.traits.has("strong")) or (t == "strong" and c.traits.has("sickly")) \
				or (t == "ambitious" and c.traits.has("humble")) or (t == "humble" and c.traits.has("ambitious")):
			continue
		c.traits.append(t)
	C.chars[str(id)] = c
	return c


func bio(c: Dictionary, text: String, year := -1) -> void:
	if c.is_empty():
		return
	c.bio.append([game.year if year < 0 else year, text])
	if c.bio.size() > 14:
		c.bio.remove_at(1)


func _link_child(child: Dictionary, father: Dictionary, mother: Dictionary) -> void:
	if not father.is_empty():
		child.father = int(father.id)
		father.kids.append(int(child.id))
	if not mother.is_empty():
		child.mother = int(mother.id)
		mother.kids.append(int(child.id))


func marry(a: Dictionary, b: Dictionary, quiet := false) -> void:
	if a.is_empty() or b.is_empty():
		return
	a.spouse = int(b.id)
	b.spouse = int(a.id)
	# супруг переезжает ко двору: к правителю, иначе жена к мужу
	var ra := _rules(a)
	var rb := _rules(b)
	var from_nat := -1
	if rb and not ra:
		from_nat = int(a.nat)
		a.nat = b.nat
	elif ra and not rb:
		from_nat = int(b.nat)
		b.nat = a.nat
	elif b.female:
		from_nat = int(b.nat)
		b.nat = a.nat
	else:
		from_nat = int(a.nat)
		a.nat = b.nat
	bio(a, "вступил%s в брак: %s" % ["а" if a.female else "", full_name(b)])
	bio(b, "вступил%s в брак: %s" % ["а" if b.female else "", full_name(a)])
	var na := int(a.nat)
	if from_nat >= 0 and from_nat != na and not quiet:
		sim.add_rel(from_nat, na, 15)
		var kk: String = sim.key(from_nat, na)
		C.ties[kk] = game.year
		var n1: Dictionary = w["nations"][from_nat]
		var n2: Dictionary = w["nations"][na]
		sim.add_log("Свадьба: %s (%s) и %s (%s). Дома породнились." % [full_name(a), w["nations"][int(a.origin)].base, full_name(b), w["nations"][int(b.origin)].base], "ruler", [from_nat, na])
		# брак тянет за собой союз и торговлю
		if not sim.at_war(from_nat, na):
			if not sim.trading(from_nat, na) and randf() < 0.5 and not sim.embargoed(from_nat, na):
				sim._accept("trade", from_nat, na)
			if not sim.allied(from_nat, na) and sim.rel(from_nat, na) >= 45 and randf() < 0.35 and from_nat != game.player and na != game.player:
				sim._accept("alliance", from_nat, na)
		n1.stability = minf(100, float(n1.stability) + 2)
		n2.stability = minf(100, float(n2.stability) + 2)


func _rules(c: Dictionary) -> bool:
	var nid := int(c.get("nat", -1))
	return nid >= 0 and int(ct(w["nations"][nid]).get("ruler", -1)) == int(c.id)


func kill(c: Dictionary, cause: String) -> void:
	if c.is_empty() or not c.alive:
		return
	c.alive = false
	c.died = game.year
	c.cause = cause
	bio(c, cause)
	var sp := ch(c.spouse)
	if not sp.is_empty():
		sp.spouse = -1
		bio(sp, "овдовел%s" % ["а" if sp.female else ""])
	var nid := int(c.nat)
	if nid < 0 or nid >= w["nations"].size():
		return
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	if int(t.get("ruler", -1)) == int(c.id) and n.alive:
		_on_ruler_death(n, c, cause)
	# советник или вассал
	for s in t.get("council", {}).keys():
		if int(t.council[s]) == int(c.id):
			t.council.erase(s)
	for v in vassals_of(nid):
		if int(v.cid) == int(c.id):
			_vassal_inherit(v)
	if int(t.get("regent", -1)) == int(c.id):
		_pick_regent(n)


# ---------- Начало партии ----------

func init_all() -> void:
	C = {"chars": {}, "dyns": {}, "vassals": {}, "factions": [], "civil": [], "claim_wars": {}, "asks": [],
		"ties": {}, "next_c": 1, "next_d": 1, "next_v": 1, "next_f": 1, "rf": []}
	w["court"] = C
	for p in w["provinces"]:
		C.rf.append("")
	for n in w["nations"]:
		_init_nation(n)
	for p in w["provinces"]:
		if p.owner >= 0:
			C.rf[p.id] = faith_of(p.owner)
	# браки между дворами в начале
	for n in w["nations"]:
		var r := ruler_of(n.id)
		for k in kids_of(r):
			if age(k) >= 18 and int(k.spouse) < 0 and randf() < 0.5:
				_ai_find_match(k, true)
	_vdirty = true


func _init_nation(n: Dictionary) -> void:
	var t := ct(n)
	if not n.has("faith"):
		n.faith = FAITHS.get(_culture(n), "Солнечный Завет")
	var laws_by: Array = SUCC_BY_GOV.get(n.gov, ["sons"])
	var succ: String = laws_by[0]
	var cu := _culture(n)
	if n.gov == "monarchy":
		succ = {"tsar": "seniority", "north": "elective", "sultan": "seniority"}.get(cu, "sons")
	t.succ = succ
	t.auth = 2 if n.gov != "tribes" else 1
	t.legit = 75.0
	t.regent = -1
	t.laws = {"serfdom": n.gov == "monarchy" and cu in ["tsar", "west"], "charters": n.gov == "republic", "tolerance": false, "noble_limit": false}
	t.est_tax = {}
	t.council = {}
	t.inst = []
	t.tyranny = 0.0
	t.cw_until = 0
	t.auth_turn = -999
	t.succ_turn = -999
	# правящий дом и семья правителя
	var r0: Dictionary = n.ruler
	var dname := ""
	if n.gov == "republic":
		var parts: PackedStringArray = String(r0.name).split(" ")
		if parts.size() > 1:
			dname = parts[parts.size() - 1]
	var d := new_dyn(n, dname)
	C.dyns[str(d)].royal = true
	var rc := new_char(n, r0.get("female", false), int(r0.born), d, String(r0.name))
	rc.role = "ruler"
	rc.adm = randi_range(6, 14)
	rc.dip = randi_range(6, 14)
	rc.mil = randi_range(6, 14)
	bio(rc, "родил%s в правящем доме %s" % ["ась" if rc.female else "ся", C.dyns[str(d)].name], int(rc.born))
	bio(rc, "взошёл на престол" if not rc.female else "взошла на престол", int(r0.since))
	t.ruler = int(rc.id)
	r0.cid = int(rc.id)
	var gov_celibate: bool = n.gov == "theocracy"
	# родители (уже умерли или стары)
	var fa := new_char(n, false, int(rc.born) - randi_range(20, 35), d)
	var mo := new_char(n, true, int(rc.born) - randi_range(18, 30), new_dyn(n))
	_link_child(rc, fa, mo)
	fa.spouse = int(mo.id)
	mo.spouse = int(fa.id)
	kill(fa, "умер, оставив трон")
	fa.died = int(r0.since)
	if age(mo) > 62 or randf() < 0.5:
		kill(mo, "умерла")
		mo.died = maxi(int(r0.since), game.year - randi_range(0, 15))
	# братья и сёстры
	for _i in randi_range(0, 3):
		var sb := new_char(n, randf() < 0.5, int(rc.born) + randi_range(-6, 9), d)
		_link_child(sb, fa, mo)
		if age(sb) < 0:
			sb.born = int(rc.born) + 2
		if age(sb) > 70 and randf() < 0.7:
			kill(sb, "умер%s" % ["ла" if sb.female else ""])
	if gov_celibate:
		return
	# супруг и дети
	var a := age(rc)
	if a >= 18:
		var sp := new_char(n, not rc.female, int(rc.born) + randi_range(-3, 8), new_dyn(n))
		sp.spouse = int(rc.id)
		rc.spouse = int(sp.id)
		sp.role = "consort"
		var nk := clampi(int((a - 18) / 4.0), 0, 5)
		nk = randi_range(maxi(0, nk - 2), nk)
		var father: Dictionary = sp if rc.female else rc
		var mother: Dictionary = rc if rc.female else sp
		for i in nk:
			var by := int(mother.born) + 18 + i * randi_range(2, 4)
			if by > game.year:
				break
			var k := new_char(n, randf() < 0.48, by, d)
			_link_child(k, father, mother)
			bio(k, "родил%s при дворе" % ["ась" if k.female else "ся"], by)
	# вассалы
	_make_vassals(n)
	_fill_council(n)
	t.heir = heir_of(n)


## Феодальная лестница страны: домен у короля, остальное — герцогства и графства, кое-где бароны
func _make_vassals(n: Dictionary) -> void:
	var own: Array = sim.provinces_of(n.id)
	if own.size() < 3:
		return
	var cap: Dictionary = w["provinces"][n.capital]
	own.sort_custom(func(a, b): return Vector2(a.x - cap.x, a.y - cap.y).length() < Vector2(b.x - cap.x, b.y - cap.y).length())
	var keep := mini(demesne_limit(n.id), maxi(2, int(ceil(own.size() * 0.4))))
	var rest: Array = own.slice(keep)
	var taken := {}
	for p in rest:
		if taken.has(p.id):
			continue
		# герцогство: эта область и соседние свободные (до 3)
		var group: Array = [p]
		taken[p.id] = true
		for q in p.nb:
			var qq: Dictionary = w["provinces"][q]
			if group.size() >= randi_range(2, 4):
				break
			if qq.owner == n.id and not taken.has(q) and rest.has(qq):
				group.append(qq)
				taken[q] = true
		var duke := _add_vassal(n, 0 if group.size() >= 2 else 1, -1, [group[0].id])
		for i in range(1, group.size()):
			_add_vassal(n, 1, int(duke.id), [group[i].id])
	# бароны: в крупных областях один поселок держит барон
	for k in C.vassals.keys():
		var v: Dictionary = C.vassals[k]
		if int(v.nat) != int(n.id) or int(v.rank) == 2:
			continue
		var p2: Dictionary = w["provinces"][int(v.regs[0])]
		if p2.subs.size() >= 5 and randf() < 0.55:
			var cand: Array = p2.subs.filter(func(s): return s != p2.city)
			if cand.size() > 0:
				var bv := _add_vassal(n, 2, int(v.id), [])
				bv.sub = int(cand.pick_random())


func _add_vassal(n: Dictionary, rank: int, liege: int, regs: Array) -> Dictionary:
	var id := int(C.next_v)
	C.next_v = id + 1
	var d := new_dyn(n)
	var c := new_char(n, randf() < 0.12, game.year - randi_range(22, 60), d)
	c.role = "vassal"
	var ik: Array = INTERESTS.keys()
	var con := "common"
	if n.gov == "tribes":
		con = "service"
	elif n.gov == "republic":
		con = "rent"
	var v := {"id": id, "nat": int(n.id), "cid": int(c.id), "rank": rank, "liege": liege, "regs": regs, "sub": -1,
		"tax": float(CONTRACTS[con].tax), "levy": float(CONTRACTS[con].levy), "contract": con, "loy": randf_range(10, 45),
		"privs": [], "interest": ik[randi() % ik.size()], "gold": randf_range(30, 120), "troops": 1.0, "since": int(w["turn"]),
		"refused": -999, "army": -1, "ask_turn": int(w["turn"]) + randi_range(6, 40), "op": _grudge()}
	v.troops = _troop_cap(v) * randf_range(0.5, 0.9)
	C.vassals[str(id)] = v
	bio(c, "получил%s лен: %s" % ["а" if c.female else "", vassal_name(v)])
	_vdirty = true
	return v


func _grudge() -> int:
	return int(round(randfn(0.0, 14.0)))


func _troop_cap(v: Dictionary) -> float:
	var t := 0.0
	for r in v.regs:
		t += float(w["provinces"][int(r)].dev) * 1.0 + 1.0
	if int(v.rank) == 2:
		t = 1.5
	var n: Dictionary = w["nations"][int(v.nat)]
	if ct(n).get("laws", {}).get("noble_limit", false):
		t *= 0.67
	return maxf(0.5, t)


# ---------- Месяц ----------

func month() -> void:
	if C.is_empty():
		return
	var chars: Array = C.chars.values()
	for c in chars:
		if c.alive:
			_health_month(c)
	for n in w["nations"]:
		if not n.alive:
			continue
		var t := ct(n)
		if int(t.get("ruler", -1)) < 0 or not ch(t.get("ruler", -1)).get("alive", false):
			_on_ruler_death(n, ch(t.get("ruler", -1)), "")
		_nation_month(n)
	_vassals_month()
	_factions_month()
	_civil_month()
	_claims_month()
	if game.month == 0:
		_year()


func _health_month(c: Dictionary) -> void:
	var a := age(c)
	var yp := 0.02 if a < 5 else (0.004 if a < 16 else (0.006 if a < 40 else (0.012 if a < 50 else (0.03 if a < 60 else (0.07 if a < 70 else (0.15 if a < 80 else 0.3))))))
	yp *= 2.0 - float(c.health) / 100.0
	var hs := trait_sum(c, "health")
	if hs < 0:
		yp *= 1.6
	elif hs > 0:
		yp *= 0.6
	if randf() < yp / 12.0:
		var cause: String
		if a < 5:
			cause = "умер%s во младенчестве" % ["ла" if c.female else ""]
		elif a >= 65:
			cause = ["скончался в преклонных годах", "умер во сне", "тихо отошёл в старости"].pick_random()
		elif float(c.health) < 50:
			cause = "умер от болезни (%s)" % String(c.get("ill", ILLS.pick_random()))
		else:
			cause = ["упал с коня на охоте и разбился", "отравлен на пиру", "утонул при переправе", "погиб от руки заговорщиков",
				"сгорел от лихорадки за три дня", "умер от раны, полученной в стычке"].pick_random()
		if c.female:
			cause = cause.replace("скончался", "скончалась").replace("умер ", "умерла ").replace("отошёл", "отошла").replace("упал", "упала").replace("разбился", "разбилась").replace("отравлен", "отравлена").replace("утонул", "утонула").replace("погиб", "погибла").replace("сгорел", "сгорела")
		kill(c, cause)
		return
	# болезни
	var ip := (0.004 if a < 40 else 0.01) * (1.6 if hs < 0 else 1.0)
	if randf() < ip:
		c.ill = ILLS.pick_random()
		c.health = maxf(5.0, float(c.health) - randf_range(25, 45))
		bio(c, "тяжело заболел%s: %s" % ["а" if c.female else "", c.ill])
	elif float(c.health) < 100 - maxf(0, a - 45) * 1.2:
		c.health = minf(100.0, float(c.health) + 2.5)
		if c.has("ill") and float(c.health) > 70:
			c.erase("ill")


func _nation_month(n: Dictionary) -> void:
	var t := ct(n)
	var r := ch(t.ruler)
	if (int(w["turn"]) + int(n.id)) % 4 == 0:
		t.heir = heir_of(n)
	# законность понемногу крепнет у взрослого правителя
	var lg := float(t.get("legit", 70))
	t.legit = clampf(lg + (0.4 if int(t.regent) < 0 else -0.3), 0, 100)
	t.tyranny = maxf(0.0, float(t.get("tyranny", 0)) - 0.4)
	# порядок: судья, законность, регентство
	var js := council_skill(n.id, "justice")
	n.stability = clampf(float(n.stability) + (js - 6.0) * 0.03 + (float(t.legit) - 50.0) * 0.004 - (0.25 if int(t.regent) >= 0 else 0.0), 0, 100)
	# дипломатический советник понемногу улучшает отношения
	var cs := council_skill(n.id, "chancellor") + (4.0 if t.inst.has("chancery") else 0.0)
	if cs > 8 and randf() < 0.06 + cs * 0.004:
		var others: Array = w["nations"].filter(func(m): return m.alive and m.id != n.id and not sim.at_war(n.id, m.id))
		if others.size() > 0:
			sim.add_rel(n.id, others.pick_random().id, 1)
	# религиозный советник — духовенство
	var cp := council_skill(n.id, "chaplain")
	if cp > 0 and n.has("est_bonus"):
		n.est_bonus["clergy"] = clampf(float(n.est_bonus.get("clergy", 0.0)) + (cp - 6.0) * 0.05 + (0.15 if has_trait(r, "pious") else 0.0), -60, 60)
	# регентство: регент может взять власть
	if int(t.regent) >= 0:
		var heir := r
		if age(heir) >= ADULT:
			_end_regency(n)
		else:
			var rg := ch(t.regent)
			if not rg.is_empty() and int(rg.dyn) == int(heir.dyn) and has_trait(rg, "ambitious") and float(t.legit) < 55 and randf() < 0.004:
				_usurp(n, rg, "регент сверг малолетнего правителя")
	# республика: выборы консула раз в шесть лет
	if String(t.succ) == "consul" and game.month == 3 and game.year >= int(t.get("elect_at", game.year + 6)):
		_consul_election(n)
	# смута бьёт по хозяйству
	if civil_war_of(n.id) >= 0:
		n.stability = maxf(0.0, float(n.stability) - 0.4)
		for p in sim.provinces_of(n.id):
			if randf() < 0.05:
				var sb: Dictionary = w["subs"][p.subs.pick_random()]
				sb.ruin = minf(1.0, float(sb.get("ruin", 0.0)) + 0.2)
				p.pop = maxi(200, int(p.pop * 0.99))
	# ИИ двора
	if n.id != game.player and (int(w["turn"]) + n.id) % 3 == 0:
		_ai_court(n)


func _year() -> void:
	# рождения: только в правящих семьях и у держателей ленов
	var close := {}
	for n in w["nations"]:
		if n.alive:
			for fc in family(n.id):
				close[int(fc.id)] = true
	for v in C.vassals.values():
		close[int(v.cid)] = true
	for c in C.chars.values():
		if not c.alive or not c.female or int(c.spouse) < 0:
			continue
		var a := age(c)
		if a < 16 or a > 44:
			continue
		var hb := ch(c.spouse)
		if hb.is_empty() or not hb.alive:
			continue
		if not close.has(int(c.id)) and not close.has(int(hb.id)):
			continue
		var nk: int = c.kids.size()
		if nk >= 7:
			continue
		var p := 0.38 * (1.0 - nk / 8.0) * (0.5 if a > 38 else 1.0)
		if C.chars.size() > CHAR_CAP:
			p *= 0.3
		if randf() < p:
			var nid := int(c.nat)
			var n: Dictionary = w["nations"][nid]
			var d := int(hb.dyn)
			if _rules(c):
				d = int(c.dyn)
			var k := new_char(n, randf() < 0.49, game.year, d)
			_link_child(k, hb, c)
			bio(k, "родил%s" % ["ась" if k.female else "ся"])
			bio(c, "родила %s: %s" % ["дочь" if k.female else "сына", k.name])
			if _rules(c) or _rules(hb):
				if nid == game.player:
					sim.event.emit("toast", {"text": "При дворе радость: родил%s %s %s." % ["ась" if k.female else "ся", "принцесса" if k.female else "принц", k.name]})
	# умершие давно и без живой родни уходят из памяти
	if C.chars.size() > 500:
		for k in C.chars.keys():
			var c2: Dictionary = C.chars[k]
			if c2.alive or game.year - int(c2.died) < 25:
				continue
			var needed := false
			for kk in c2.kids:
				var kc := ch(kk)
				if not kc.is_empty() and kc.alive:
					needed = true
					break
			if not needed:
				C.chars.erase(k)
	# ссоры и примирения: у знати свои счёты с троном
	const WHY := ["из-за охотничьих угодий", "из-за места за пиршественным столом", "из-за невыплаченного долга короны",
		"из-за судебного спора с соседом", "из-за дерзкого слова при дворе", "из-за брака, которому король не дал согласия"]
	for v in C.vassals.values():
		if randf() < 0.07:
			v.op = int(v.get("op", 0)) - randi_range(10, 22)
			var vn: Dictionary = w["nations"][int(v.nat)]
			if int(v.nat) == game.player or randf() < 0.15:
				sim.add_log("%s: %s поссорился с правителем %s." % [vn.name, vassal_name(v), WHY.pick_random()], "info", [int(v.nat)])
		elif int(v.get("op", 0)) < 0 and randf() < 0.15:
			v.op = mini(0, int(v.op) + randi_range(5, 12))
	# престиж династий
	for n in w["nations"]:
		if not n.alive:
			continue
		var r := ruler_of(n.id)
		var dy := dyn(r.get("dyn", -1))
		if not dy.is_empty():
			dy.prestige = int(dy.get("prestige", 0)) + 1 + sim.provinces_of(n.id).size() / 5
		# наследник на виду: заранее назначен по закону
		ct(n).heir = heir_of(n)
	# ИИ ищет пары
	for n in w["nations"]:
		if not n.alive or n.id == game.player:
			continue
		for c in family(n.id):
			if c.alive and int(c.spouse) < 0 and age(c) >= 17 and age(c) <= 48 and String(ct(n).succ) != "priestly" and randf() < 0.45:
				_ai_find_match(c, false)


## Семья правителя: он сам, супруг, дети, внуки, братья и сёстры, живые родители
func family(nid: int) -> Array:
	var r := ruler_of(nid)
	if r.is_empty():
		return []
	var out: Array = [r]
	var add := func(c):
		if not c.is_empty() and c.alive and not out.any(func(x): return int(x.id) == int(c.id)):
			out.append(c)
	add.call(ch(r.spouse))
	for k in kids_of(r):
		add.call(k)
		for g in kids_of(k):
			add.call(g)
	for s in siblings(r):
		add.call(s)
		for nk in kids_of(s):
			if int(nk.nat) == nid:
				add.call(nk)
	add.call(ch(r.father))
	add.call(ch(r.mother))
	return out


# ---------- Наследование ----------

func _sorted(arr: Array, male_first := false) -> Array:
	var a := arr.filter(func(c): return c.alive)
	a.sort_custom(func(x, y):
		if male_first and x.female != y.female:
			return not x.female
		return int(x.born) < int(y.born))
	return a


## Кто наследует престол по закону страны (номер человека или −1)
func heir_of(n: Dictionary, dead: Dictionary = {}) -> int:
	var t := ct(n)
	var r: Dictionary = dead if not dead.is_empty() else ch(t.ruler)
	if r.is_empty():
		return -1
	var law := String(t.succ)
	var rid := int(r.id)
	match law:
		"priestly":
			return -2
		"consul":
			return -3
		"sons", "partition":
			var sons := _sorted(kids_of(r)).filter(func(c): return not c.female)
			if sons.size() > 0:
				return int(sons[0].id)
			var bros := _sorted(siblings(r)).filter(func(c): return not c.female)
			if bros.size() > 0:
				return int(bros[0].id)
			var ks := _sorted(kids_of(r))
			if ks.size() > 0:
				return int(ks[0].id)
		"eldest":
			var ks2 := _sorted(kids_of(r))
			if ks2.size() > 0:
				return int(ks2[0].id)
			for k in kids_of(r, false):
				var gk := _sorted(kids_of(k))
				if gk.size() > 0:
					return int(gk[0].id)
			var sb := _sorted(siblings(r))
			if sb.size() > 0:
				return int(sb[0].id)
		"seniority", "kurultai":
			var dyn_m: Array = C.chars.values().filter(func(c): return c.alive and int(c.dyn) == int(r.dyn) and int(c.id) != rid and int(c.nat) == int(n.id) and age(c) >= ADULT)
			if law == "seniority":
				dyn_m.sort_custom(func(x, y):
					if x.female != y.female:
						return not x.female
					return int(x.born) < int(y.born))
			else:
				dyn_m.sort_custom(func(x, y): return skill(x, "mil") + skill(x, "adm") > skill(y, "mil") + skill(y, "adm"))
			if dyn_m.size() > 0:
				return int(dyn_m[0].id)
			var ks3 := _sorted(kids_of(r), true)
			if ks3.size() > 0:
				return int(ks3[0].id)
		"elective":
			var cands := elect_candidates(n, r)
			if cands.size() > 0:
				return int(cands[0][0].id)
	return _nearest_kin(r)


## Ближайшая живая родня по крови
func _nearest_kin(r: Dictionary) -> int:
	var best := -1
	var bd := 99
	for c in C.chars.values():
		if not c.alive or int(c.id) == int(r.id) or age(c) < 1:
			continue
		if int(c.dyn) != int(r.dyn) and kin_degree(int(c.id), int(r.id), 2) > 2:
			continue
		var d := kin_degree(int(c.id), int(r.id), 5)
		if d < bd or (d == bd and best >= 0 and int(c.born) < int(ch(best).born)):
			bd = d
			best = int(c.id)
	return best


## Выборы знати: кандидаты с голосами [[человек, голоса], ...], лучший первым
func elect_candidates(n: Dictionary, r: Dictionary) -> Array:
	var cands: Array = []
	for c in _sorted(kids_of(r)) + _sorted(siblings(r)):
		if age(c) >= ADULT and int(c.nat) == int(n.id):
			cands.append(c)
	var vs := vassals_of(n.id).filter(func(v): return int(v.rank) == 0)
	vs.sort_custom(func(a, b): return float(a.troops) > float(b.troops))
	for v in vs.slice(0, 2):
		var vc := ch(v.cid)
		if not vc.is_empty() and vc.alive and age(vc) >= ADULT:
			cands.append(vc)
	if cands.is_empty():
		for c in _sorted(kids_of(r)):
			cands.append(c)
	var out: Array = []
	for c in cands:
		var votes := 0.0
		for v in vassals_of(n.id):
			var sc := 0.0
			var best_sc := -999.0
			var best_id := -1
			for c2 in cands:
				sc = skill(c2, "adm") + skill(c2, "mil") + skill(c2, "dip") + trait_sum(c2, "loy") * 0.5
				if int(c2.id) == int(v.cid):
					sc += 25.0
				if int(c2.dyn) == int(r.dyn):
					sc += 4.0
				sc += randf_range(0, 3)
				if sc > best_sc:
					best_sc = sc
					best_id = int(c2.id)
			if best_id == int(c.id):
				votes += 1.0 + float(v.troops)
		out.append([c, snappedf(votes, 0.1)])
	out.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	return out


## Линия наследования для показа: до 6 человек
func succession_line(n: Dictionary) -> Array:
	var t := ct(n)
	var r := ch(t.ruler)
	var out: Array = []
	match String(t.succ):
		"sons", "partition":
			out = _sorted(kids_of(r)).filter(func(c): return not c.female) + _sorted(siblings(r)).filter(func(c): return not c.female) + _sorted(kids_of(r)).filter(func(c): return c.female)
		"eldest":
			out = _sorted(kids_of(r)) + _sorted(siblings(r))
		"seniority", "kurultai":
			var h := ch(heir_of(n))
			if not h.is_empty():
				out.append(h)
			for c in _sorted(siblings(r)) + _sorted(kids_of(r)):
				if not out.any(func(x): return int(x.id) == int(c.id)):
					out.append(c)
		"elective":
			for e in elect_candidates(n, r):
				out.append(e[0])
	return out.slice(0, 6)


func _on_ruler_death(n: Dictionary, dead: Dictionary, cause: String) -> void:
	var t := ct(n)
	var old: Dictionary = n.ruler
	var a := age(dead) if not dead.is_empty() else 0
	n.lore.past.append({"name": old.name, "female": old.get("female", false), "from": int(old.since), "to": game.year,
		"text": sim.deeds_text(old), "title": sim.ruler_title(n, old)})
	var title_old: String = sim.ruler_title(n, old).to_lower()
	var law := String(t.succ)
	var hid := heir_of(n, dead)
	var heir: Dictionary = {}
	var legit := 80.0
	var how := ""
	if hid == -2:
		heir = _new_priest(n)
		legit = 70.0
		how = "Жрецы избрали нового первосвященника."
	elif hid == -3:
		heir = _elect_consul(n)
		legit = 70.0
		how = "Знатные дома избрали нового консула."
	else:
		heir = ch(hid)
	if heir.is_empty():
		# род угас: трон берёт сильнейший вассал или новый дом
		var vs := vassals_of(n.id)
		vs.sort_custom(func(x, y): return float(x.troops) > float(y.troops))
		if vs.size() > 0 and ch(vs[0].cid).get("alive", false):
			heir = ch(vs[0].cid)
			_remove_vassal(vs[0], true)
			how = "Правящий род угас. Трон занял %s, сильнейший из знати: к власти пришла новая династия." % full_name(heir)
		else:
			heir = new_char(n, false, game.year - randi_range(25, 45), new_dyn(n))
			how = "Правящий род угас. Знать посадила на трон %s: к власти пришла новая династия." % full_name(heir)
		legit = 40.0
	# наследник правит другой страной: личная уния
	var other := int(heir.nat)
	if other != int(n.id) and other >= 0 and _rules(heir) and w["nations"][other].alive:
		var big: Dictionary = w["nations"][other]
		sim.add_log("%s: %s %s %s. Наследник — %s, правитель страны %s. Две державы объединились под одной короной." % [n.name, title_old, old.name, cause if cause != "" else "умер", full_name(heir), big.name], "ruler", [n.id, other])
		if int(n.id) == game.player:
			merge_into(int(n.id), other, "уния")   # держава игрока поглощает вторую
			_crown(n, heir, 50.0)
		else:
			merge_into(other, int(n.id), "уния")
		return
	if other != int(n.id):
		heir.nat = int(n.id)
		if int(heir.dyn) != int(dead.get("dyn", -2)):
			legit = minf(legit, 50.0)
			how = "%s приходит из страны %s: на трон садится чужая ветвь." % [full_name(heir), w["nations"][maxi(0, other)].base] if other >= 0 else how
	if law in ["sons", "eldest", "partition"] and int(heir.father) != int(dead.get("id", -2)) and int(heir.mother) != int(dead.get("id", -2)):
		legit = minf(legit, 60.0)
	_crown(n, heir, legit)
	var line := "%s: %s %s %s в %d %s. Теперь правит %s %s." % [n.name, title_old, old.name, cause if cause != "" else "умер", a, sim.plural(a, "год", "года", "лет"), sim.ruler_title(n).to_lower(), n.ruler.name]
	if how != "":
		line += " " + how
	sim.add_log(line, "ruler", [n.id])
	sim.faith.chron_add("Смерть правителя", line, int(n.id))
	if int(n.id) == game.player:
		sim.event.emit("toast", {"text": "Умер правитель. Теперь правит %s." % full_name(heir)})
	n.stability = maxf(0, float(n.stability) - 5)
	# раздел: младшим сыновьям — уделы
	if law == "partition":
		_partition(n, dead)
	# малолетний наследник — регентство
	if age(heir) < ADULT:
		_pick_regent(n)
	_crisis(n, dead)


func _crown(n: Dictionary, heir: Dictionary, legit: float) -> void:
	_ver += 1
	var t := ct(n)
	# тронное имя: «Второй», «Третий»
	var base := String(heir.name)
	if String(t.succ) != "consul" and not base.contains(" "):
		var used := 0
		for pr in n.lore.past:
			var nm: String = pr.name
			if nm == base or nm.begins_with(base + " "):
				used += 1
		var ords: Array = sim.ORD_F if heir.female else sim.ORD_M
		base += ords[mini(used, ords.size() - 1)]
		heir.name = base
	t.ruler = int(heir.id)
	t.legit = legit
	heir.role = "ruler"
	heir.nat = int(n.id)
	n.ruler = {"name": heir.name, "female": heir.female, "born": int(heir.born), "since": game.year, "deeds": sim._no_deeds(), "cid": int(heir.id)}
	bio(heir, "взошл%s на престол: %s" % ["а" if heir.female else "", n.name])
	# новый правитель не может быть своим советником и вассалом
	for s in t.council.keys():
		if int(t.council[s]) == int(heir.id):
			t.council.erase(s)
	for v in vassals_of(n.id):
		if int(v.cid) == int(heir.id):
			_remove_vassal(v, true)
	# вассалы смотрят на нового правителя
	for v in vassals_of(n.id):
		v.op = _grudge()
		v.loy = clampf(float(v.loy) + trait_sum(heir, "loy") + (legit - 60.0) * 0.15, -100, 100)
	t.heir = heir_of(n)
	_vdirty = true


func _pick_regent(n: Dictionary) -> void:
	_ver += 1
	var t := ct(n)
	var r := ch(t.ruler)
	var cands: Array = []
	var mo := ch(r.get("mother", -1))
	if not mo.is_empty() and mo.alive and int(mo.nat) == int(n.id):
		cands.append(mo)
	for c in _sorted(siblings(ch(r.get("father", -1)))):
		if age(c) >= ADULT and int(c.nat) == int(n.id):
			cands.append(c)
	for s in SEAT_ORDER:
		var cc := ch(t.council.get(s, -1))
		if not cc.is_empty() and cc.alive:
			cands.append(cc)
	cands = cands.filter(func(c): return c.alive and int(c.id) != int(r.id))
	if cands.is_empty():
		var cc2 := new_char(n, false, game.year - randi_range(35, 55), new_dyn(n))
		cc2.role = "courtier"
		cands.append(cc2)
	var rg: Dictionary = cands[0]
	t.regent = int(rg.id)
	t.legit = minf(float(t.legit), 55.0)
	bio(rg, "стал%s регентом при %s" % ["а" if rg.female else "", r.name])
	sim.add_log("%s: правитель %s ещё мал. Регентом стал%s %s." % [n.name, r.name, "а" if rg.female else "", full_name(rg)], "ruler", [n.id])
	n.stability = maxf(0, float(n.stability) - 6)


func _end_regency(n: Dictionary) -> void:
	_ver += 1
	var t := ct(n)
	var r := ch(t.ruler)
	t.regent = -1
	t.legit = maxf(float(t.legit), 65.0)
	bio(r, "достиг%s совершеннолетия и правит сам%s" % ["ла" if r.female else "", "а" if r.female else ""])
	sim.add_log("%s: %s %s вырос%s и правит без регента." % [n.name, sim.ruler_title(n).to_lower(), r.name, "ла" if r.female else ""], "ruler", [n.id])


func _usurp(n: Dictionary, who: Dictionary, why: String) -> void:
	var t := ct(n)
	var old := ch(t.ruler)
	n.lore.past.append({"name": n.ruler.name, "female": n.ruler.get("female", false), "from": int(n.ruler.since), "to": game.year,
		"text": "Свергнут: %s." % why, "title": sim.ruler_title(n, n.ruler)})
	if not old.is_empty():
		old.role = "deposed"
		bio(old, "свергнут%s: %s" % ["а" if old.female else "", why])
		if age(old) < ADULT and randf() < 0.5:
			kill(old, "сгинул%s в заточении" % ["а" if old.female else ""])
	t.regent = -1
	_crown(n, who, 30.0)
	sim.add_log("%s: переворот! %s (%s). Теперь правит %s." % [n.name, why[0].to_upper() + why.substr(1), old.get("name", ""), full_name(who)], "bad", [n.id])
	n.stability = maxf(0, float(n.stability) - 12)
	if int(n.id) == game.player:
		sim.event.emit("toast", {"text": "Переворот: власть взял %s." % full_name(who)})


func _new_priest(n: Dictionary) -> Dictionary:
	var t := ct(n)
	var cp := ch(t.council.get("chaplain", -1))
	if not cp.is_empty() and cp.alive and int(cp.spouse) < 0 and age(cp) >= 25:
		return cp
	var c := new_char(n, randf() < 0.15, game.year - randi_range(40, 60), new_dyn(n))
	c.traits = ["pious"] + ([] if randf() < 0.5 else ["wise"])
	return c


func _elect_consul(n: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var bs := -999.0
	for v in vassals_of(n.id):
		var c := ch(v.cid)
		if c.is_empty() or not c.alive or age(c) < 25:
			continue
		var sc := float(v.gold) * 0.02 + skill(c, "adm") + skill(c, "dip") + randf_range(0, 6)
		if sc > bs:
			bs = sc
			best = c
	if best.is_empty():
		best = new_char(n, randf() < 0.15, game.year - randi_range(35, 55), new_dyn(n))
	else:
		for v in vassals_of(n.id):
			if int(v.cid) == int(best.id):
				# дом остаётся знатным, лен переходит наследнику
				_vassal_inherit(v, true)
	var given: String = String(best.name).split(" ")[0]
	best.name = given + " " + surname(best) if surname(best) != "" and not String(best.name).contains(" ") else best.name
	ct(n).elect_at = game.year + 6
	return best


func _consul_election(n: Dictionary) -> void:
	var t := ct(n)
	var old := ch(t.ruler)
	var nc := _elect_consul(n)
	if int(nc.id) == int(old.get("id", -1)):
		return
	n.lore.past.append({"name": n.ruler.name, "female": n.ruler.get("female", false), "from": int(n.ruler.since), "to": game.year,
		"text": sim.deeds_text(n.ruler), "title": sim.ruler_title(n, n.ruler)})
	if not old.is_empty():
		old.role = "former"
		bio(old, "сложил%s полномочия консула" % ["а" if old.female else ""])
	_crown(n, nc, 70.0)
	sim.add_log("%s: прошли выборы. Новый консул — %s." % [n.name, full_name(nc)], "ruler", [n.id])


## Раздел: младшие сыновья получают уделы, которые становятся отдельными странами
func _partition(n: Dictionary, dead: Dictionary) -> void:
	var sons := _sorted(kids_of(dead)).filter(func(c): return not c.female and int(c.id) != int(ct(n).ruler))
	var own: Array = sim.provinces_of(n.id)
	if sons.is_empty() or own.size() < 6 or _alive_count() >= NATION_CAP:
		return
	var share := maxi(2, own.size() / (sons.size() + 1))
	var cap: Dictionary = w["provinces"][n.capital]
	own.sort_custom(func(a, b): return Vector2(a.x - cap.x, a.y - cap.y).length() > Vector2(b.x - cap.x, b.y - cap.y).length())
	var idx := 0
	for s in sons.slice(0, 2):
		var part: Array = []
		var seed_p: Dictionary = own[idx] if idx < own.size() else {}
		if seed_p.is_empty() or seed_p.id == n.capital:
			break
		# связный кусок от дальней области
		var front: Array = [seed_p]
		var got := {}
		while not front.is_empty() and part.size() < share:
			var p: Dictionary = front.pop_front()
			if got.has(p.id) or p.owner != n.id or p.id == n.capital:
				continue
			got[p.id] = true
			part.append(p.id)
			for q in p.nb:
				front.append(w["provinces"][q])
		idx += part.size()
		own = own.filter(func(p): return not got.has(p.id))
		if part.size() < 2:
			continue
		var nn := spawn_nation(int(n.id), part, s, n.gov, "удел")
		if nn.is_empty():
			continue
		sim.add_rel(int(n.id), int(nn.id), 50)
		w["naps"][sim.key(int(n.id), int(nn.id))] = int(w["turn"]) + 120
		sim.add_log("%s: по закону о разделе %s получил удел — так возникла страна %s." % [n.name, full_name(s), nn.name], "ruler", [n.id, nn.id])


## Спорный престол: претенденты сбивают вокруг себя знать
func _crisis(n: Dictionary, dead: Dictionary) -> void:
	var t := ct(n)
	var heir := ch(t.ruler)
	if float(t.legit) >= 65 and int(t.regent) < 0:
		return
	var best: Dictionary = {}
	var bs := 0.0
	for cl in claimants(int(n.id)):
		var c: Dictionary = cl[0]
		if int(c.nat) != int(n.id) or age(c) < ADULT:
			continue
		var sc := float(cl[1]) + (8.0 if has_trait(c, "ambitious") else 0.0) - (8.0 if has_trait(c, "humble") else 0.0) + skill(c, "mil") * 0.3
		if sc > bs:
			bs = sc
			best = c
	if best.is_empty() or bs < 10:
		return
	_new_faction(n, "throne", best, "%s оспаривает престол у %s" % [full_name(best), heir.name])


## Кто может претендовать на трон страны: [[человек, сила права 0..30, почему], ...]
func claimants(nid: int) -> Array:
	var n: Dictionary = w["nations"][nid]
	var r := ruler_of(nid)
	if r.is_empty():
		return []
	var out: Array = []
	var seen := {int(r.id): true}
	var heir_id := int(ct(n).get("heir", -1))
	var dead_father := ch(r.get("father", -1))
	# братья правителя, его дяди, свергнутые
	for s in siblings(r):
		if s.alive and not seen.has(int(s.id)):
			seen[int(s.id)] = true
			out.append([s, 14.0 if not s.female else 9.0, "%s правителя" % kin_word(s, r)])
	if not dead_father.is_empty():
		for u in siblings(dead_father):
			if u.alive and not seen.has(int(u.id)):
				seen[int(u.id)] = true
				var strong := 18.0 if String(ct(n).succ) == "seniority" else 10.0
				out.append([u, strong if not u.female else strong - 5, "%s правителя" % kin_word(u, r)])
	for c in C.chars.values():
		if not c.alive or seen.has(int(c.id)):
			continue
		if String(c.get("role", "")) == "deposed" and int(c.get("origin", -1)) == nid:
			seen[int(c.id)] = true
			out.append([c, 20.0, "свергнутый правитель"])
	# родня за границей: дети и внуки сестёр и дочерей
	for k in kids_of(r):
		if int(k.nat) != nid and k.alive and not seen.has(int(k.id)):
			seen[int(k.id)] = true
			out.append([k, 16.0, "%s правителя, живёт в стране %s" % [kin_word(k, r), w["nations"][int(k.nat)].base]])
		for g in kids_of(k):
			if int(g.nat) != nid and not seen.has(int(g.id)):
				seen[int(g.id)] = true
				out.append([g, 11.0, "%s правителя, живёт в стране %s" % [kin_word(g, r), w["nations"][int(g.nat)].base]])
	for s in siblings(r):
		for nk in kids_of(s):
			if int(nk.nat) != nid and not seen.has(int(nk.id)):
				seen[int(nk.id)] = true
				out.append([nk, 9.0, "%s правителя, живёт в стране %s" % [kin_word(nk, r), w["nations"][int(nk.nat)].base]])
	out = out.filter(func(x): return int(x[0].id) != heir_id or int(x[0].nat) != nid)
	out.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	return out.slice(0, 8)


## На какие престолы у человека есть права: [[страна, почему], ...]
func claims_of(c: Dictionary) -> Array:
	var out: Array = []
	for n in w["nations"]:
		if not n.alive or int(n.id) == int(c.nat) and _rules(c):
			continue
		for cl in claimants(int(n.id)):
			if int(cl[0].id) == int(c.id):
				out.append([n, cl[2]])
	return out


# ---------- Вассалы ----------

## К какой верности тянется вассал и почему
func vassal_target(v: Dictionary) -> Array:
	var n: Dictionary = w["nations"][int(v.nat)]
	var t := ct(n)
	var r := ch(t.ruler)
	var parts: Array = [["Присяга", 8]]
	var c := ch(v.cid)
	var op := int(v.get("op", 0))
	if op != 0:
		parts.append(["Личное отношение к правителю", op])
	if has_trait(c, "ambitious"):
		parts.append(["Честолюбие", -10])
	var tr := float(v.troops)
	if tr > 3.0:
		parts.append(["Сильная дружина: метит выше", -int((tr - 3.0) * 3.0)])
	if v.regs.size() > 0 and faith_of_region(int(v.regs[0])) != faith_of(int(n.id)) and faith_of_region(int(v.regs[0])) != "":
		parts.append(["Иная вера", -10])
	if int(c.get("dyn", -1)) == int(r.get("dyn", -2)):
		parts.append(["Родня правителя", 15])
	var rl := trait_sum(r, "loy")
	if rl != 0:
		parts.append(["Нрав правителя", rl])
	parts.append(["Обходительность правителя", int((skill(r, "dip") - 8) * 0.8)])
	var ctax: float = CONTRACTS[v.contract].tax
	var tax_d := float(v.tax) - ctax
	if absf(tax_d) > 0.01:
		parts.append(["Подати сверх договора" if tax_d > 0 else "Подати ниже договора", int(-tax_d * (160 if v.interest == "wealth" else 100))])
	var auth := int(t.get("auth", 2))
	if auth != 2:
		parts.append(["Власть короны", -(auth - 2) * (9 if v.interest == "power" else 5)])
	if v.privs.size() > 0:
		var pl := 0
		for pk in v.privs:
			pl += int(VPRIVS[pk].loy)
		parts.append(["Привилегии", pl])
	if int(t.regent) >= 0:
		parts.append(["Малолетний правитель", -10])
	var lg := float(t.get("legit", 70))
	if lg < 60:
		parts.append(["Сомнительные права на трон", int((lg - 60) * 0.5)])
	var ty := float(t.get("tyranny", 0))
	if ty > 1:
		parts.append(["Тирания: отнятые титулы", -int(ty)])
	var wars: int = sim.enemies_of(int(n.id)).size()
	if v.interest == "war":
		parts.append(["Война — слава" if wars > 0 else "Скука долгого мира", 10 if wars > 0 else -6])
	elif v.interest == "peace" and wars > 0:
		parts.append(["Война разоряет его земли", -12])
	elif v.interest == "faith":
		parts.append(["Набожный правитель" if has_trait(r, "pious") else "Правитель не набожен", 10 if has_trait(r, "pious") else -4])
	if t.inst.has("royal_court"):
		parts.append(["Королевский суд", 5])
	var wy := float(n.get("weary", 0))
	if wy > 15:
		parts.append(["Война изматывает знать", -int(wy * 0.3)])
	if float(n.gold) < 0:
		parts.append(["Казна пуста", -10])
	if t.laws.get("noble_limit", false):
		parts.append(["Ограничение знати", -8])
	if int(w["turn"]) - int(v.get("asked_no", -999)) < 24:
		parts.append(["Отказ в просьбе", -10])
	if int(v.get("gift", 0)) > 0:
		parts.append(["Подарки", int(v.gift)])
	var tot := 0.0
	for p in parts:
		tot += float(p[1])
	return [clampf(tot, -100, 100), parts]


func _vassals_month() -> void:
	for k in C.vassals.keys():
		var v: Dictionary = C.vassals.get(k, {})
		if v.is_empty():
			continue
		var n: Dictionary = w["nations"][int(v.nat)]
		if not n.alive:
			C.vassals.erase(k)
			continue
		# земли, ушедшие к другим, теряются
		v.regs = v.regs.filter(func(r): return int(w["provinces"][int(r)].owner) == int(v.nat))
		if int(v.rank) < 2 and v.regs.is_empty():
			_remove_vassal(v, false)
			continue
		var tg: float = vassal_target(v)[0]
		v.loy = clampf(float(v.loy) + (tg - float(v.loy)) * 0.06 + randf_range(-0.5, 0.5), -100, 100)
		if int(v.get("gift", 0)) > 0:
			v.gift = maxi(0, int(v.gift) - 1)
		# доход вассала: его доля податей с земель
		var inc := 0.0
		for r in v.regs:
			inc += float(w["provinces"][int(r)].dev) * 14.0
		if int(v.rank) == 2:
			inc = 6.0
		inc *= 1.0 - _crown_take(v)
		v.gold = float(v.gold) + inc / 12.0
		# дружина растёт до предела, вассал платит за неё
		var cap := _troop_cap(v)
		if int(v.army) < 0 and float(v.troops) < cap and float(v.gold) > 15:
			v.troops = minf(cap, float(v.troops) + 0.15)
			v.gold = float(v.gold) - 1.0
		# просьбы и обиды
		if int(w["turn"]) >= int(v.get("ask_turn", 0)):
			v.ask_turn = int(w["turn"]) + (randi_range(48, 110) if int(v.nat) == game.player else randi_range(18, 48))
			_vassal_ask(v)
	# неотвеченные просьбы забываются, но с обидой; просьбы исчезнувших вассалов — сразу
	for a in C.asks.duplicate():
		if vassal(a.vid).is_empty():
			C.asks.erase(a)
			continue
		if int(w["turn"]) - int(a.turn) > 12:
			C.asks.erase(a)
			var av := vassal(a.vid)
			if not av.is_empty():
				av.loy = float(av.loy) - 4
	# вернувшиеся с войны дружины
	for k2 in C.vassals:
		var v2: Dictionary = C.vassals[k2]
		if int(v2.army) >= 0 and sim.army_by_id(int(v2.army)).is_empty():
			v2.army = -1


## Сколько податей с земель вассала уходит короне
func _crown_take(v: Dictionary) -> float:
	var tax := float(v.tax)
	if v.privs.has("mint"):
		tax -= 0.1
	return clampf(tax, 0.0, 0.8)


## Доля полного дохода, что корона получает с области вассала
func region_share(v: Dictionary) -> float:
	var top := top_of(v)
	var n: Dictionary = w["nations"][int(v.nat)]
	var t := ct(n)
	var s := 0.6 + 0.4 * _crown_take(top) + 0.04 * (int(t.get("auth", 2)) - 2)
	if t.inst.has("census"):
		s += 0.05
	if top.privs.has("court"):
		s -= 0.03
	return clampf(s, 0.4, 1.0)


func _vassal_ask(v: Dictionary) -> void:
	var n: Dictionary = w["nations"][int(v.nat)]
	var c := ch(v.cid)
	if c.is_empty() or not c.alive:
		return
	var kind := ""
	var loy := float(v.loy)
	var pk: Array = VPRIVS.keys().filter(func(x): return not v.privs.has(x))
	if loy < 25 and float(v.tax) > 0.2:
		kind = "tax"
	elif pk.size() > 0 and randf() < 0.5:
		kind = "priv:" + String(pk.pick_random())
	elif v.interest == "war" and sim.enemies_of(int(n.id)).is_empty():
		kind = "war"
	else:
		kind = "gold"
	if int(n.id) == game.player:
		if C.asks.size() < 3 and not C.asks.any(func(a): return int(a.vid) == int(v.id)):
			C.asks.append({"vid": int(v.id), "kind": kind, "turn": int(w["turn"])})
			sim.event.emit("toast", {"text": "%s просит о милости. Загляните во «Двор»." % vassal_name(v)})
	else:
		# ИИ: уступает верным и сильным, отказывает слабым
		var yes := randf() < 0.35 + (0.3 if float(v.troops) > 3 else 0.0) + (0.2 if loy < 0 else 0.0)
		answer_ask_ai(v, kind, yes)


func ask_text(a: Dictionary) -> String:
	var v := vassal(a.vid)
	if v.is_empty():
		return ""
	var kind := String(a.kind)
	if kind == "tax":
		return "%s просит снизить подати до %d%%." % [vassal_name(v), int(maxf(0.1, float(v.tax) - 0.1) * 100)]
	if kind.begins_with("priv:"):
		var pk := kind.substr(5)
		return "%s просит привилегию «%s» (%s)." % [vassal_name(v), VPRIVS[pk].name, VPRIVS[pk].note]
	if kind == "war":
		return "%s скучает без войны и просит повести знать в поход. Если согласитесь, он соберёт войско и будет ждать приказа." % vassal_name(v)
	return "%s просит у казны 60 монет на постройку замка." % vassal_name(v)


func answer_ask(i: int, yes: bool) -> void:
	if i >= C.asks.size():
		return
	var a: Dictionary = C.asks[i]
	C.asks.remove_at(i)
	var v := vassal(a.vid)
	if v.is_empty():
		return
	answer_ask_ai(v, String(a.kind), yes)


func answer_ask_ai(v: Dictionary, kind: String, yes: bool) -> void:
	var n: Dictionary = w["nations"][int(v.nat)]
	if not yes:
		v.asked_no = int(w["turn"])
		v.loy = float(v.loy) - 8
		return
	if kind == "tax":
		v.tax = maxf(0.1, float(v.tax) - 0.1)
	elif kind.begins_with("priv:"):
		var pk := kind.substr(5)
		if not v.privs.has(pk):
			v.privs.append(pk)
	elif kind == "war":
		call_levy(int(n.id), int(v.id), true)
	else:
		if float(n.gold) < 60:
			v.asked_no = int(w["turn"])
			return
		n.gold = float(n.gold) - 60
		v.troops = float(v.troops) + 0.5
	v.loy = minf(100, float(v.loy) + 12)


func _vassal_inherit(v: Dictionary, keep_family := false) -> void:
	var old := ch(v.cid)
	var n: Dictionary = w["nations"][int(v.nat)]
	var heir: Dictionary = {}
	for k in kids_of(old):
		if age(k) >= 14 and int(k.nat) == int(n.id):
			heir = k
			break
	if heir.is_empty():
		var d0 := int(old.get("dyn", -1))
		if d0 < 0:
			d0 = new_dyn(n)
		heir = new_char(n, randf() < 0.15, game.year - randi_range(18, 40), d0)
		if not old.is_empty():
			_link_child(heir, {} if old.female else old, old if old.female else {})
	heir.role = "vassal"
	v.cid = int(heir.id)
	v.op = _grudge()
	if not v.privs.has("heredity") and not keep_family:
		v.loy = float(v.loy) * 0.6
		# наследник может попросить подтвердить лен
	bio(heir, "унаследовал%s лен: %s" % ["а" if heir.female else "", vassal_name(v)])


func _remove_vassal(v: Dictionary, quiet: bool) -> void:
	for sv in sub_vassals(int(v.id)):
		sv.liege = int(v.liege)
	var c := ch(v.cid)
	if not c.is_empty() and String(c.role) == "vassal":
		c.role = "courtier"
	C.vassals.erase(str(int(v.id)))
	# его просьбы больше некому исполнять
	C.asks = C.asks.filter(func(a): return int(a.vid) != int(v.id))
	_vdirty = true
	if not quiet:
		sim.add_log("%s: лен %s упразднён." % [w["nations"][int(v.nat)].name, vassal_name(v)], "info", [int(v.nat)])


## Пожаловать область из домена: новому вассалу или родне правителя
func grant_region(nid: int, pid: int, cid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var p: Dictionary = w["provinces"][pid]
	if p.owner != nid or pid == n.capital or not region_vassal(pid).is_empty():
		return {"ok": false, "why": "Эту область нельзя пожаловать."}
	var v := _add_vassal(n, 1, -1, [pid])
	if cid >= 0:
		var c := ch(cid)
		var tmp := ch(v.cid)
		C.chars.erase(str(int(tmp.id)))
		v.cid = cid
		c.role = "vassal"
		bio(c, "получил%s лен: %s" % ["а" if c.female else "", vassal_name(v)])
	v.loy = 60.0
	for v2 in vassals_of(nid):
		v2.loy = minf(100, float(v2.loy) + 2)
	if n.has("est_bonus"):
		n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) + 6, -60, 60)
	sim.add_log("%s пожаловала область %s: теперь это лен %s." % [n.name, p.name, full_name(ch(v.cid))], "info", [nid])
	return {"ok": true, "v": v}


## Передать область от одного вассала другому (или в домен, to = −1)
func transfer_region(nid: int, pid: int, to: int) -> Dictionary:
	var from := region_vassal(pid)
	var p: Dictionary = w["provinces"][pid]
	if p.owner != nid:
		return {"ok": false, "why": "Это не ваша область."}
	if not from.is_empty():
		from.regs.erase(pid)
		from.regs.erase(float(pid))
		from.loy = float(from.loy) - 30
		ct(w["nations"][nid]).tyranny = float(ct(w["nations"][nid]).get("tyranny", 0)) + 6
		if from.regs.is_empty() and int(from.rank) < 2:
			_remove_vassal(from, true)
	if to >= 0:
		var tv := vassal(to)
		tv.regs.append(pid)
		tv.loy = minf(100, float(tv.loy) + 15)
	elif demesne(nid).size() >= demesne_limit(nid):
		ct(w["nations"][nid]).tyranny = float(ct(w["nations"][nid]).get("tyranny", 0)) + 4
	_vdirty = true
	return {"ok": true}


## Отобрать титул целиком. Без вины вассала — это тирания, и знать запомнит
func revoke(nid: int, vid: int) -> Dictionary:
	var v := vassal(vid)
	if v.is_empty():
		return {"ok": false, "why": "Нет такого вассала."}
	var n: Dictionary = w["nations"][nid]
	var guilty: bool = int(w["turn"]) - int(v.refused) < 36 or float(v.loy) < -40
	var c := ch(v.cid)
	# сильный и злой вассал не отдаст земли
	if float(v.loy) < 0 and float(v.troops) > float(sim.strength(nid)) * 0.25 and randf() < 0.6:
		_new_faction(n, "independence", c, "%s отказался отдать земли и взялся за оружие" % vassal_name(v), [v])
		return {"ok": false, "why": "%s отказался подчиниться. Знать собирается против вас." % vassal_name(v)}
	var nm := vassal_name(v)
	_remove_vassal(v, true)
	ct(n).tyranny = float(ct(n).get("tyranny", 0)) + (5.0 if guilty else 18.0)
	for v2 in vassals_of(nid):
		v2.loy = float(v2.loy) - (2 if guilty else 10)
	if n.has("est_bonus"):
		n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) - (4 if guilty else 15), -60, 60)
	if not c.is_empty():
		bio(c, "лишён%s титула" % ["а" if c.female else ""])
	sim.add_log("%s отобрала титул у %s (%s)%s." % [n.name, full_name(c), nm, "" if guilty else ": знать ропщет о тирании"], "info", [nid])
	return {"ok": true}


func set_tax(vid: int, tax: float) -> void:
	_ver += 1
	var v := vassal(vid)
	if not v.is_empty():
		v.tax = clampf(tax, 0.05, 0.6)


func set_contract(nid: int, vid: int, con: String) -> Dictionary:
	_ver += 1
	var v := vassal(vid)
	if v.is_empty() or not CONTRACTS.has(con):
		return {"ok": false, "why": ""}
	var old_t: float = CONTRACTS[v.contract].tax
	var new_t: float = CONTRACTS[con].tax
	# вассал соглашается, если договор ему не хуже или он верен
	if new_t > old_t + 0.05 and float(v.loy) < 30:
		v.loy = float(v.loy) - 6
		return {"ok": false, "why": "%s отказался: ему это невыгодно." % vassal_name(v)}
	v.contract = con
	v.tax = new_t
	v.levy = float(CONTRACTS[con].levy)
	v.loy = minf(100, float(v.loy) + (8 if new_t < old_t else -4))
	return {"ok": true}


func grant_priv(vid: int, pk: String) -> void:
	_ver += 1
	var v := vassal(vid)
	if v.is_empty():
		return
	if v.privs.has(pk):
		v.privs.erase(pk)
		v.loy = float(v.loy) - int(VPRIVS[pk].loy) * 1.3
	else:
		v.privs.append(pk)
		v.loy = minf(100, float(v.loy) + int(VPRIVS[pk].loy) * 0.5)


func gift_vassal(nid: int, vid: int) -> bool:
	var n: Dictionary = w["nations"][nid]
	var v := vassal(vid)
	var cost := gift_cost(v)
	if v.is_empty() or float(n.gold) < cost:
		return false
	n.gold = float(n.gold) - cost
	v.gift = mini(30, int(v.get("gift", 0)) + 15)
	v.gold = float(v.gold) + cost * 0.5
	return true


func gift_cost(v: Dictionary) -> float:
	return roundf(30.0 + float(v.get("troops", 1)) * 12.0)


## Созвать дружину вассала. Нелояльный может отказаться
func call_levy(nid: int, vid: int, eager := false) -> Dictionary:
	var v := vassal(vid)
	if v.is_empty():
		return {"ok": false, "why": "Нет такого вассала."}
	if int(v.army) >= 0 and not sim.army_by_id(int(v.army)).is_empty():
		return {"ok": false, "why": "Его войско уже в поле."}
	if v.privs.has("exempt"):
		return {"ok": false, "why": "У него освобождение от службы."}
	var peace: bool = sim.enemies_of(nid).is_empty()
	var chance := 0.35 + float(v.loy) / 100.0 * 0.6 - (0.2 if peace else 0.0) + (0.3 if eager else 0.0)
	if randf() > chance:
		v.refused = int(w["turn"])
		v.loy = float(v.loy) - 4
		sim.add_log("%s отказал%s в службе: войско не придёт." % [vassal_name(v), "а" if ch(v.cid).get("female", false) else ""], "bad", [nid])
		return {"ok": false, "why": "%s отказался прислать войско. За нарушение долга можно отнять титул без гнева знати." % vassal_name(v)}
	var units := maxi(1, int(round(float(v.troops) * (0.4 + float(v.levy)))))
	v.troops = maxf(0.0, float(v.troops) - units)
	var at: int = w["provinces"][int(v.regs[0])].city if v.regs.size() > 0 else (int(v.sub) if int(v.sub) >= 0 else w["provinces"][w["nations"][nid].capital].city)
	var a := {"id": w["next_army"], "owner": nid, "units": units, "at": at, "path": [], "prog": 0.0, "edge": 0.0, "levy": int(v.id)}
	w["next_army"] += 1
	w["armies"].append(a)
	v.army = int(a.id)
	v.loy = float(v.loy) - (8 if peace else 3)
	return {"ok": true, "army": a, "units": units}


## Распустить ополчение: воины возвращаются в дружину вассала
func release_levy(vid: int) -> void:
	var v := vassal(vid)
	if v.is_empty():
		return
	var a: Dictionary = sim.army_by_id(int(v.army))
	if not a.is_empty():
		v.troops = float(v.troops) + float(a.units)
		w["armies"].erase(a)
	v.army = -1
	v.loy = minf(100, float(v.loy) + 3)


## Отпустить вассала: его земли становятся отдельной страной, дружественной
func grant_independence(nid: int, vid: int) -> Dictionary:
	var v := vassal(vid)
	if v.is_empty():
		return {"ok": false, "why": ""}
	var regs: Array = v.regs.duplicate()
	for sv in sub_vassals(vid):
		regs.append_array(sv.regs)
	if regs.is_empty() or _alive_count() >= NATION_CAP:
		return {"ok": false, "why": "Нельзя: слишком мало земли."}
	var c := ch(v.cid)
	var n: Dictionary = w["nations"][nid]
	var nn := spawn_nation(nid, regs, c, n.gov, "вольность")
	if nn.is_empty():
		return {"ok": false, "why": ""}
	sim.add_rel(nid, int(nn.id), 60)
	w["naps"][sim.key(nid, int(nn.id))] = int(w["turn"]) + 120
	if not sim.trading(nid, int(nn.id)):
		sim._accept("trade", nid, int(nn.id))
	sim.add_log("%s даровала независимость: %s теперь правит своей страной %s." % [n.name, full_name(c), nn.name], "ruler", [nid, int(nn.id)])
	return {"ok": true, "n": nn}


## Сделать слабую страну своим вассалом по договору
func vassalage_ok(a: int, b: int) -> Dictionary:
	if b == game.player:
		return {"ok": false, "why": ""}
	if sim.at_war(a, b):
		return {"ok": false, "why": "Сначала заключите мир."}
	var sa: float = sim.strength(a)
	var sb: float = sim.strength(b)
	var nb: Dictionary = w["nations"][b]
	if nb.has("rebel_of") or w["nations"][a].has("rebel_of"):
		return {"ok": false, "why": "С мятежниками таких договоров не заключают."}
	if sim.provinces_of(b).size() > 6:
		return {"ok": false, "why": "Слишком большая держава, чтобы стать вассалом."}
	if sb > sa * 0.4 and not (b < w["nations"].size() and in_crisis(b) and sb < sa * 0.6):
		return {"ok": false, "why": "Они не так слабы, чтобы присягать: нужно войско хотя бы в 2,5 раза больше."}
	if sim.rel(a, b) < 30 and not in_crisis(b):
		return {"ok": false, "why": "Нужны отношения от +30 или смута у них."}
	if not sim.are_neighbors(a, b):
		return {"ok": false, "why": "Присягают только соседям."}
	return {"ok": true}


func offer_vassalage(a: int, b: int) -> Dictionary:
	var ok := vassalage_ok(a, b)
	if not ok.ok:
		return ok
	vassalize(a, b)
	return {"ok": true}


## Страна b становится вассалом страны a (присяга или условие мирного договора)
func vassalize(a: int, b: int) -> void:
	var nb: Dictionary = w["nations"][b]
	var rb := ruler_of(b)
	var regs: Array = sim.provinces_of(b).map(func(p): return p.id)
	var name_b: String = nb.name
	merge_into(a, b, "присяга")
	# прежний правитель становится герцогом
	var na: Dictionary = w["nations"][a]
	var v := _add_vassal(na, 0, -1, regs)
	C.chars.erase(str(int(v.cid)))
	v.cid = int(rb.id)
	rb.role = "vassal"
	rb.nat = a
	v.loy = 55.0
	v.contract = "free"
	v.tax = float(CONTRACTS.free.tax)
	v.levy = float(CONTRACTS.free.levy)
	sim.add_log("%s принесла присягу: %s стал вассалом страны %s." % [name_b, full_name(rb), na.name], "ruler", [a, b])


# ---------- Клики и гражданские войны ----------

func _new_faction(n: Dictionary, goal: String, leader: Dictionary, why: String, members: Array = []) -> void:
	if C.factions.any(func(f): return int(f.nat) == int(n.id)) or civil_war_of(int(n.id)) >= 0:
		return
	if int(ct(n).get("cw_until", 0)) > game.year and goal != "independence":
		return
	var f := {"id": int(C.next_f), "nat": int(n.id), "goal": goal, "leader": int(leader.get("id", -1)), "members": [],
		"since": int(w["turn"]), "why": why, "asked": false}
	C.next_f = int(f.id) + 1
	for v in members:
		f.members.append(int(v.id))
	# недовольные вассалы примыкают
	for v in vassals_of(int(n.id)):
		if f.members.has(int(v.id)):
			continue
		if float(v.loy) < -10 or (goal == "throne" and float(v.loy) < 15 and randf() < 0.4):
			f.members.append(int(v.id))
	if f.members.is_empty() and goal != "throne":
		return
	C.factions.append(f)
	sim.faith.chron_add("Династический кризис" if goal == "throne" else "Смута знати", "%s: %s." % [n.name, why], int(n.id))
	sim.add_log("%s: смута! %s. С ними %d %s." % [n.name, why[0].to_upper() + why.substr(1), f.members.size(), sim.plural(f.members.size(), "вассал", "вассала", "вассалов")], "bad", [n.id])
	if int(n.id) == game.player:
		sim.event.emit("toast", {"text": "Знать недовольна: %s. Смотрите «Двор» → «Смуты»." % why})


func faction_power(f: Dictionary) -> float:
	var s := 0.0
	for vid in f.members:
		var v := vassal(vid)
		if not v.is_empty():
			s += float(v.troops)
			for sv in sub_vassals(int(vid)):
				if not f.members.has(int(sv.id)):
					s += float(sv.troops) * 0.5
	if String(f.goal) == "throne":
		s += 2.0
	return s


const GOALS := {
	"throne": "посадить на трон своего претендента",
	"independence": "отделиться и править своими землями",
	"power": "ослабить корону: снизить её власть и подати",
}


func _factions_month() -> void:
	# новые клики из недовольных
	for n in w["nations"]:
		if not n.alive or (int(w["turn"]) + int(n.id)) % 6 != 0:
			continue
		var angry := vassals_of(int(n.id)).filter(func(v): return float(v.loy) < -15)
		if angry.size() >= 2 or (angry.size() == 1 and float(angry[0].troops) > float(sim.strength(int(n.id))) * 0.3):
			angry.sort_custom(func(a, b): return float(a.troops) > float(b.troops))
			var lead: Dictionary = angry[0]
			var goal := "power"
			if lead.interest == "power" and float(lead.troops) > 3 or faith_of_region(int(lead.regs[0]) if lead.regs.size() > 0 else 0) != faith_of(int(n.id)):
				goal = "independence"
			var cls := claimants(int(n.id)).filter(func(x): return int(x[0].nat) == int(n.id) and age(x[0]) >= ADULT)
			if cls.size() > 0 and float(ct(n).get("legit", 70)) < 60:
				goal = "throne"
				_new_faction(n, goal, cls[0][0], "знать хочет посадить на трон %s" % full_name(cls[0][0]), angry)
			else:
				_new_faction(n, goal, ch(lead.cid), "%s и недовольные вассалы хотят %s" % [vassal_name(lead), GOALS[goal]], angry)
	for f in C.factions.duplicate():
		var n: Dictionary = w["nations"][int(f.nat)]
		f.members = f.members.filter(func(vid): return not vassal(vid).is_empty())
		if not n.alive or (f.members.is_empty() and String(f.goal) != "throne") or ch(f.leader).get("alive", false) == false:
			C.factions.erase(f)
			continue
		# довольные уходят из клики
		for vid in f.members.duplicate():
			if float(vassal(vid).loy) > 25:
				f.members.erase(vid)
		var pw := faction_power(f)
		var crown := float(sim.strength(int(n.id)))
		if pw >= crown * 0.18 and int(w["turn"]) - int(f.since) >= 3 and not f.asked:
			f.asked = true
			if int(n.id) == game.player:
				w["pending"].append({"type": "faction", "from": int(n.id), "fid": int(f.id)})
			else:
				# ИИ: уступает, если слаб
				answer_faction(int(f.id), pw > crown * 0.8 or randf() < 0.35)
		elif int(w["turn"]) - int(f.since) > 60:
			C.factions.erase(f)


func faction_by_id(fid: int) -> Dictionary:
	for f in C.factions:
		if int(f.id) == fid:
			return f
	return {}


func faction_text(f: Dictionary) -> String:
	var demand := ""
	match String(f.goal):
		"throne":
			demand = "Они требуют отречься в пользу %s." % full_name(ch(f.leader))
		"independence":
			demand = "Они требуют отпустить их земли: %s." % ", ".join(_faction_regs(f).map(func(pid): return w["provinces"][pid].name))
		"power":
			demand = "Они требуют ослабить власть короны и снизить им подати."
	return "Клика знати (%s, %d тыс. воинов). %s Если откажете — будет гражданская война." % [f.why, int(faction_power(f)), demand]


func _faction_regs(f: Dictionary) -> Array:
	var out: Array = []
	for vid in f.members:
		var v := vassal(vid)
		for r in v.get("regs", []):
			out.append(int(r))
		for sv in sub_vassals(int(vid)):
			for r in sv.regs:
				if not out.has(int(r)):
					out.append(int(r))
	return out


func answer_faction(fid: int, yes: bool) -> void:
	var f := faction_by_id(fid)
	if f.is_empty():
		return
	C.factions.erase(f)
	var n: Dictionary = w["nations"][int(f.nat)]
	var t := ct(n)
	if yes:
		match String(f.goal):
			"throne":
				_usurp(n, ch(f.leader), "знать вынудила правителя отречься")
			"independence":
				var regs := _faction_regs(f)
				var lv := vassal(f.members[0]) if f.members.size() > 0 else {}
				if regs.size() > 0 and not lv.is_empty() and _alive_count() < NATION_CAP:
					var nn := spawn_nation(int(n.id), regs, ch(lv.cid), n.gov, "вольность")
					if not nn.is_empty():
						sim.add_rel(int(n.id), int(nn.id), 20)
						for vid in f.members:
							var v := vassal(vid)
							if not v.is_empty():
								_remove_vassal(v, true)
						sim.add_log("%s отпустила мятежную знать: возникла страна %s." % [n.name, nn.name], "ruler", [n.id, nn.id])
			"power":
				t.auth = maxi(0, int(t.auth) - 1)
				for vid in f.members:
					var v := vassal(vid)
					if not v.is_empty():
						v.tax = maxf(0.1, float(v.tax) - 0.1)
						v.loy = minf(100, float(v.loy) + 35)
				sim.add_log("%s уступила знати: власть короны ослаблена, подати вассалам снижены." % n.name, "info", [n.id])
		for vid in f.members:
			var v2 := vassal(vid)
			if not v2.is_empty():
				v2.loy = minf(100, float(v2.loy) + 25)
		return
	_start_civil_war(n, f)


func _start_civil_war(n: Dictionary, f: Dictionary) -> void:
	var regs := _faction_regs(f).filter(func(pid): return pid != int(n.capital) and int(w["provinces"][pid].owner) == int(n.id))
	var leader := ch(f.leader)
	if regs.is_empty():
		# претендент без земель: поднимает самую слабую область
		var own: Array = sim.provinces_of(int(n.id)).filter(func(p): return p.id != n.capital)
		if own.is_empty():
			return
		own.sort_custom(func(a, b): return a.dev < b.dev)
		regs = [own[0].id]
	if _alive_count() >= NATION_CAP:
		return
	var goal := String(f.goal)
	var label: String = {"throne": "сторонники", "independence": "мятеж", "power": "лига знати"}.get(goal, "мятеж")
	# дружины мятежников выходят в поле
	var units := 0
	var mem: Array = []
	for vid in f.members:
		var v := vassal(vid)
		if v.is_empty():
			continue
		units += int(round(float(v.troops)))
		v.troops = 0.5
		mem.append(v)
	units = maxi(units, 3)
	var rn := spawn_nation(int(n.id), regs, leader, n.gov, label)
	if rn.is_empty():
		return
	rn.rebel_of = int(n.id)
	for v in mem:
		if not vassal(v.id).is_empty():
			v.nat = int(rn.id)
	var cap_city: int = w["provinces"][rn.capital].city
	var a := {"id": w["next_army"], "owner": int(rn.id), "units": units, "at": cap_city, "path": [], "prog": 0.0, "edge": 0.0}
	w["next_army"] += 1
	w["armies"].append(a)
	rn.gold = 150.0 + units * 10.0
	sim._start_war(int(rn.id), int(n.id))
	sim.add_rel(int(rn.id), int(n.id), -80)
	sim.faith.chron_add("Гражданская война", "%s: %s хотят %s." % [n.name, rn.name, GOALS[goal]], int(n.id))
	C.civil.append({"rebel": int(rn.id), "parent": int(n.id), "goal": goal, "leader": int(leader.id), "since": int(w["turn"]), "members": f.members.duplicate()})
	ct(n).cw_until = game.year + 15
	sim.add_log("Гражданская война в стране %s! %s: %s. У мятежников %d тыс. воинов." % [n.name, rn.name, GOALS[goal], units], "war", [n.id, rn.id])
	if int(n.id) == game.player:
		sim.event.emit("toast", {"text": "Гражданская война! Мятежники хотят %s." % GOALS[goal]})
	# покровители претендента и хищные соседи
	for m in w["nations"]:
		if not m.alive or int(m.id) == int(n.id) or int(m.id) == int(rn.id) or int(m.id) == game.player:
			continue
		var tie = C.ties.has(sim.key(int(m.id), int(n.id))) and int(leader.get("origin", -1)) == int(m.id)
		if (tie or (sim.are_neighbors(int(m.id), int(n.id)) and sim.rel(int(m.id), int(n.id)) < -20 and randf() < float(m.get("aggr", 0.5)) * 0.5)) and sim.can_declare(int(m.id), int(n.id)).ok:
			sim._start_war(int(m.id), int(n.id))
			sim.add_log("%s вступает в смуту на стороне мятежников против страны %s." % [m.name, n.name], "war", [m.id, n.id])
			break


func _civil_month() -> void:
	for cw in C.civil.duplicate():
		var p: Dictionary = w["nations"][int(cw.parent)]
		var r: Dictionary = w["nations"][int(cw.rebel)]
		var months := int(w["turn"]) - int(cw.since)
		if not p.alive:
			r.erase("rebel_of")
			C.civil.erase(cw)
			continue
		if not r.alive:
			# мятеж раздавлен
			sim.add_log("%s подавила мятеж: гражданская война окончена." % p.name, "war", [p.id])
			for vid in cw.members:
				var v := vassal(vid)
				if not v.is_empty():
					var lc := ch(v.cid)
					if not lc.is_empty():
						bio(lc, "заточён%s за мятеж" % ["а" if lc.female else ""])
					_remove_vassal(v, true)
			for v2 in vassals_of(int(p.id)):
				v2.loy = minf(100, float(v2.loy) + 10)
			ct(p).legit = minf(100, float(ct(p).legit) + 15)
			C.civil.erase(cw)
			continue
		var sc: int = sim.war_score(int(r.id), int(p.id))
		var holds_cap: bool = int(w["subs"][w["provinces"][p.capital].city].occ) == int(r.id) or int(w["provinces"][p.capital].owner) == int(r.id)
		var at_war: bool = sim.at_war(int(r.id), int(p.id))
		if sc >= 10 or holds_cap or (not at_war and months > 2):
			_rebels_win(cw, p, r, at_war)
		elif sc <= -10:
			_rebels_lose(cw, p, r)
		elif months > 72:
			# долгая война без перевеса: мир на условиях мятежников-сепаратистов или возврат
			if String(cw.goal) == "independence":
				_rebels_win(cw, p, r, at_war)
			else:
				_rebels_lose(cw, p, r)


func _rebels_win(cw: Dictionary, p: Dictionary, r: Dictionary, at_war: bool) -> void:
	C.civil.erase(cw)
	if at_war:
		sim.make_peace(int(r.id), int(p.id))
	var goal := String(cw.goal)
	if goal == "independence":
		r.erase("rebel_of")
		sim.add_log("Гражданская война окончена: %s отстояла независимость от страны %s." % [r.name, p.name], "war", [p.id, r.id])
		for vid in cw.members:
			var v := vassal(vid)
			if not v.is_empty() and int(v.nat) == int(r.id):
				_remove_vassal(v, true)
		return
	var leader := ch(cw.leader)
	merge_into(int(p.id), int(r.id), "смута")
	for vid in cw.members:
		var v2 := vassal(vid)
		if not v2.is_empty():
			v2.nat = int(p.id)
			v2.loy = 60.0
	if goal == "throne" and not leader.is_empty() and leader.alive:
		_usurp(p, leader, "мятежники победили в гражданской войне")
	else:
		var t := ct(p)
		t.auth = maxi(0, int(t.auth) - 1)
		for v3 in vassals_of(int(p.id)):
			v3.tax = maxf(0.1, float(v3.tax) - 0.1)
		sim.add_log("%s: знать победила в гражданской войне. Власть короны ослаблена, подати снижены." % p.name, "war", [p.id])


func _rebels_lose(cw: Dictionary, p: Dictionary, r: Dictionary) -> void:
	C.civil.erase(cw)
	if sim.at_war(int(r.id), int(p.id)):
		sim.make_peace(int(r.id), int(p.id))
	merge_into(int(p.id), int(r.id), "смута")
	for vid in cw.members:
		var v := vassal(vid)
		if not v.is_empty():
			_remove_vassal(v, true)
	var lc := ch(cw.leader)
	if not lc.is_empty() and lc.alive:
		bio(lc, "проиграл%s гражданскую войну и бежал%s" % ["а" if lc.female else "", "а" if lc.female else ""])
	ct(p).legit = minf(100, float(ct(p).legit) + 15)
	sim.add_log("%s выиграла гражданскую войну: мятежники сложили оружие, их земли вернулись к короне." % p.name, "war", [p.id])


## Войны за чужой престол: выигравший сажает своего претендента
func _claims_month() -> void:
	for k in C.claim_wars.keys():
		var cwd: Dictionary = C.claim_wars[k]
		var by := int(cwd.by)
		var tg := int(cwd.target)
		if not w["nations"][by].alive or not w["nations"][tg].alive or not sim.at_war(by, tg):
			C.claim_wars.erase(k)
			continue
		var sc: int = sim.war_score(by, tg)
		var cl := ch(cwd.claimant)
		if cl.is_empty() or not cl.alive:
			C.claim_wars.erase(k)
			continue
		if sc >= 10:
			C.claim_wars.erase(k)
			sim.make_peace(by, tg)
			var tn: Dictionary = w["nations"][tg]
			if _rules(cl) and sim.provinces_of(tg).size() <= sim.provinces_of(by).size():
				sim.add_log("%s добилась своего: %s теперь правит и страной %s. Две державы под одной короной." % [w["nations"][by].name, full_name(cl), tn.name], "ruler", [by, tg])
				merge_into(by, tg, "уния")
			else:
				if _rules(cl):
					sim.add_rel(by, tg, 20)
					sim.add_log("%s отступила от престола страны %s: держава ей не по силам, но враг признал её силу." % [w["nations"][by].name, tn.name], "war", [by, tg])
					continue
				_usurp(tn, cl, "иноземное войско посадило на трон своего претендента")
				sim.add_rel(by, tg, 60)
				if not sim.allied(by, tg) and tg != game.player and by != game.player:
					sim._accept("alliance", by, tg)
		elif sc <= -10:
			C.claim_wars.erase(k)
			sim.make_peace(by, tg)
			sim.add_log("Притязания страны %s на престол страны %s провалились." % [w["nations"][by].name, w["nations"][tg].name], "war", [by, tg])


func press_claim(by: int, tg: int, cid: int) -> Dictionary:
	var cd: Dictionary = sim.can_declare(by, tg)
	if not cd.ok:
		return cd
	sim.declare_war(by, tg)
	C.claim_wars[sim.key(by, tg)] = {"by": by, "target": tg, "claimant": cid}
	var cl := ch(cid)
	sim.add_log("%s идёт войной на страну %s, чтобы посадить на трон %s." % [w["nations"][by].name, w["nations"][tg].name, full_name(cl)], "war", [by, tg])
	# коалиция: другие претенденты и враги примыкают
	for m in w["nations"]:
		if not m.alive or int(m.id) in [by, tg, game.player]:
			continue
		var has_claim := claimants(tg).any(func(x): return int(x[0].nat) == int(m.id))
		if (has_claim or sim.allied(int(m.id), by)) and sim.rel(int(m.id), tg) < 10 and sim.can_declare(int(m.id), tg).ok and randf() < 0.5:
			sim._start_war(int(m.id), tg)
			sim.add_log("%s вступает в коалицию претендентов против страны %s." % [m.name, w["nations"][tg].name], "war", [m.id, tg])
	return {"ok": true}


# ---------- Вера ----------

func _faith_month() -> void:
	var rf: Array = C.rf
	for p in w["provinces"]:
		if p.owner < 0 or p.id >= rf.size():
			continue
		var of := faith_of(p.owner)
		if String(rf[p.id]) == of:
			continue
		if String(rf[p.id]) == "":
			rf[p.id] = of
			continue
		var n: Dictionary = w["nations"][p.owner]
		var t := ct(n)
		var conv := 0.004 + council_skill(p.owner, "chaplain") * 0.0006 + (0.004 if n.gov == "theocracy" else 0.0)
		if randf() < conv:
			rf[p.id] = of
			continue
		# иноверцы бунтуют, если нет веротерпимости
		if not t.laws.get("tolerance", false) and not p.get("revolt") and p.id != n.capital and randf() < 0.0035 * (2.0 if n.gov == "theocracy" else 1.0):
			var units := maxi(2, int(round(p.dev * 1.3)))
			p.revolt = {"estate": "clergy", "units": units, "months": 0, "leader": _rebel_name(n), "faith": String(rf[p.id])}
			sim.add_log("%s: в области %s восстали иноверцы (%s). Мятежников %d тыс." % [n.name, p.name, rf[p.id], units], "bad", [n.id])
			if int(n.id) == game.player:
				sim.event.emit("toast", {"text": "Иноверцы восстали в области %s." % p.name})


func _rebel_name(n: Dictionary) -> String:
	return "%s %s" % [_given(n, false), ["Бородатый", "Хромой", "Кузнец", "Рыжий", "Праведник", "Волк", "Пахарь", "Безземельный"].pick_random()]


# ---------- Совет, законы, учреждения ----------

func council_skill(nid: int, seat: String) -> float:
	var n: Dictionary = w["nations"][nid]
	var c := ch(ct(n).get("council", {}).get(seat, -1))
	if c.is_empty() or not c.alive:
		return 0.0
	var s := float(skill(c, SEATS[seat].skill))
	if _loyalty_of(c, nid) < -30:
		s *= 0.5
	return s


func _loyalty_of(c: Dictionary, nid: int) -> float:
	for v in vassals_of(nid):
		if int(v.cid) == int(c.id):
			return float(v.loy)
	return float(c.get("loy", 30))


func council_candidates(nid: int, seat: String) -> Array:
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	var out: Array = []
	var rid := int(t.ruler)
	for c in family(nid):
		if int(c.id) != rid and age(c) >= ADULT:
			out.append(c)
	for v in vassals_of(nid):
		var c2 := ch(v.cid)
		if not c2.is_empty() and c2.alive and age(c2) >= ADULT:
			out.append(c2)
	for c3 in C.chars.values():
		if c3.alive and int(c3.nat) == nid and String(c3.get("role", "")) == "courtier" and not out.any(func(x): return int(x.id) == int(c3.id)):
			out.append(c3)
	var sk: String = SEATS[seat].skill
	out = out.filter(func(c): return not t.council.values().any(func(x): return int(x) == int(c.id)) or int(t.council.get(seat, -1)) == int(c.id))
	out.sort_custom(func(a, b): return skill(a, sk) > skill(b, sk))
	return out.slice(0, 8)


## Новые придворные, если некого назначить
func _ensure_courtiers(n: Dictionary) -> void:
	var have = C.chars.values().filter(func(c): return c.alive and int(c.nat) == int(n.id) and String(c.get("role", "")) == "courtier").size()
	for _i in maxi(0, 3 - have):
		var c := new_char(n, randf() < 0.2, game.year - randi_range(25, 55), new_dyn(n))
		c.role = "courtier"
		var sk: String = ["adm", "dip", "mil"].pick_random()
		c[sk] = randi_range(9, 16)


func appoint(nid: int, seat: String, cid: int) -> void:
	_ver += 1
	var t := ct(w["nations"][nid])
	var old := ch(t.council.get(seat, -1))
	if not old.is_empty() and int(old.id) != cid:
		old.loy = float(old.get("loy", 30)) - 15
		for v in vassals_of(nid):
			if int(v.cid) == int(old.id):
				v.loy = float(v.loy) - 15
	if cid < 0:
		t.council.erase(seat)
		return
	t.council[seat] = cid
	var c := ch(cid)
	c.loy = minf(100, float(c.get("loy", 30)) + 15)
	for v in vassals_of(nid):
		if int(v.cid) == cid:
			v.loy = minf(100, float(v.loy) + 12)
	bio(c, "назначен%s в совет: %s" % ["а" if c.female else "", SEATS[seat].name.to_lower()])


func _fill_council(n: Dictionary) -> void:
	_ensure_courtiers(n)
	var t := ct(n)
	for s in SEAT_ORDER:
		var cur := ch(t.council.get(s, -1))
		if cur.is_empty() or not cur.alive:
			var cand := council_candidates(int(n.id), s)
			if cand.size() > 0:
				t.council[s] = int(cand[0].id)


func auth_cost(nid: int) -> float:
	return 150.0 * (int(ct(w["nations"][nid]).get("auth", 2)) + 1) * float(w["nations"][nid].get("price_lvl", 1.0))


func can_raise_auth(nid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	if int(t.auth) >= 4:
		return {"ok": false, "why": "Власть и так самодержавная."}
	if int(t.regent) >= 0:
		return {"ok": false, "why": "При регенте корона не усилится."}
	if float(t.legit) < 50:
		return {"ok": false, "why": "Права правителя на трон слишком шатки (нужно от 50)."}
	if civil_war_of(nid) >= 0:
		return {"ok": false, "why": "Идёт гражданская война."}
	if int(w["turn"]) - int(t.auth_turn) < 24:
		return {"ok": false, "why": "Закон менялся недавно: подождите ещё %d мес." % (24 - (int(w["turn"]) - int(t.auth_turn)))}
	if float(n.gold) < auth_cost(nid):
		return {"ok": false, "why": "Не хватает монет."}
	return {"ok": true}


func change_auth(nid: int, up: bool) -> Dictionary:
	_ver += 1
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	if up:
		var ok := can_raise_auth(nid)
		if not ok.ok:
			return ok
		n.gold = float(n.gold) - auth_cost(nid)
		t.auth = int(t.auth) + 1
		for v in vassals_of(nid):
			v.loy = float(v.loy) - (12 if v.interest == "power" else 6)
		if n.has("est_bonus"):
			n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) - 15, -60, 60)
		sim.add_log("%s усилила королевскую власть: теперь она «%s»." % [n.name, AUTH_NAMES[int(t.auth)].to_lower()], "info", [nid])
	else:
		if int(t.auth) <= 0:
			return {"ok": false, "why": "Слабее некуда."}
		t.auth = int(t.auth) - 1
		for v in vassals_of(nid):
			v.loy = minf(100, float(v.loy) + 10)
		if n.has("est_bonus"):
			n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) + 12, -60, 60)
		sim.add_log("%s уступила знати: власть короны теперь «%s»." % [n.name, AUTH_NAMES[int(t.auth)].to_lower()], "info", [nid])
	t.auth_turn = int(w["turn"])
	return {"ok": true}


func toggle_law(nid: int, law: String) -> void:
	_ver += 1
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	var on: bool = not t.laws.get(law, false)
	t.laws[law] = on
	var eb: Dictionary = n.get("est_bonus", {})
	n.est_bonus = eb
	match law:
		"serfdom":
			eb["peasants"] = clampf(float(eb.get("peasants", 0.0)) + (-20 if on else 15), -60, 60)
			eb["nobles"] = clampf(float(eb.get("nobles", 0.0)) + (10 if on else -15), -60, 60)
		"charters":
			eb["merchants"] = clampf(float(eb.get("merchants", 0.0)) + (15 if on else -15), -60, 60)
			eb["artisans"] = clampf(float(eb.get("artisans", 0.0)) + (10 if on else -10), -60, 60)
		"tolerance":
			eb["clergy"] = clampf(float(eb.get("clergy", 0.0)) + (-10 if on else 5), -60, 60)
		"noble_limit":
			eb["nobles"] = clampf(float(eb.get("nobles", 0.0)) + (-15 if on else 10), -60, 60)
			for v in vassals_of(nid):
				v.loy = float(v.loy) + (-10 if on else 6)
				v.troops = minf(float(v.troops), _troop_cap(v))
	sim.add_log("%s %s закон «%s»." % [n.name, "приняла" if on else "отменила", LAWS[law].name], "info", [nid])


func set_est_tax(nid: int, k: String, lvl: int) -> void:
	_ver += 1
	var t := ct(w["nations"][nid])
	t.est_tax[k] = clampi(lvl, -1, 1)


func succ_cost(nid: int) -> float:
	return 220.0 * float(w["nations"][nid].get("price_lvl", 1.0))


func can_change_succ(nid: int, law: String) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	if not SUCC_BY_GOV.get(n.gov, []).has(law):
		return {"ok": false, "why": "Такой закон не годится для этого строя."}
	if String(t.succ) == law:
		return {"ok": false, "why": "Этот закон уже действует."}
	if int(t.auth) < 2:
		return {"ok": false, "why": "Нужна хотя бы обычная власть короны."}
	if String(t.succ) == "elective" and int(t.auth) < 3:
		return {"ok": false, "why": "Отнять у знати право выбора можно только при сильной короне."}
	if int(w["turn"]) - int(t.succ_turn) < 120:
		return {"ok": false, "why": "Закон о престоле меняли меньше десяти лет назад."}
	if float(n.gold) < succ_cost(nid):
		return {"ok": false, "why": "Не хватает монет."}
	return {"ok": true}


func change_succ(nid: int, law: String) -> Dictionary:
	var ok := can_change_succ(nid, law)
	if not ok.ok:
		return ok
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	n.gold = float(n.gold) - succ_cost(nid)
	var was := String(t.succ)
	t.succ = law
	t.succ_turn = int(w["turn"])
	for v in vassals_of(nid):
		v.loy = float(v.loy) - (20 if was == "elective" else 6)
	t.heir = heir_of(n)
	sim.add_log("%s меняет закон о престоле: теперь «%s»." % [n.name, SUCC[law].name.to_lower()], "info", [nid])
	return {"ok": true}


func build_inst(nid: int, k: String) -> Dictionary:
	_ver += 1
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	if t.inst.has(k):
		return {"ok": false, "why": "Уже есть."}
	var cost: float = INST[k].cost * float(n.get("price_lvl", 1.0))
	if float(n.gold) < cost:
		return {"ok": false, "why": "Не хватает монет."}
	n.gold = float(n.gold) - cost
	t.inst.append(k)
	if k == "standing_army" and n.has("est_bonus"):
		n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) - 8, -60, 60)
	sim.add_log("%s учредила: %s." % [n.name, INST[k].name.to_lower()], "info", [nid])
	return {"ok": true}


func close_inst(nid: int, k: String) -> void:
	_ver += 1
	ct(w["nations"][nid]).inst.erase(k)


# ---------- Связь с хозяйством и войском ----------

## Множитель податей короны: доля с вассальных земель, правитель, совет, учреждения, законы, налоги сословий
func tax_mult(nid: int) -> float:
	return _mults(nid)[0]


func army_mult(nid: int) -> float:
	if C.is_empty() or nid < 0:
		return 1.0
	return _mults(nid)[1]


func mp_mult(nid: int) -> float:
	return _mults(nid)[2]


func touch() -> void:
	_ver += 1


func _mults(nid: int) -> Array:
	if C.is_empty() or nid < 0 or nid >= w["nations"].size():
		return [1.0, 1.0, 1.0]
	var e: Array = _mcache.get(nid, [])
	if e.size() == 5 and int(e[0]) == int(w["turn"]) and int(e[1]) == _ver:
		return [e[2], e[3], e[4]]
	var r := [_tax_mult(nid), _army_mult(nid), _mp_mult(nid)]
	_mcache[nid] = [int(w["turn"]), _ver, r[0], r[1], r[2]]
	return r


func _tax_mult(nid: int) -> float:
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	var own: Array = sim.provinces_of(nid)
	var tot := 0.0
	var got := 0.0
	var stw := council_skill(nid, "steward")
	for p in own:
		var d := float(p.dev) + 0.5
		tot += d
		var v := region_vassal(p.id)
		if v.is_empty():
			got += d * (1.0 + clampf((stw - 6.0) * 0.015, -0.05, 0.12))
		else:
			got += d * region_share(v)
	var m := got / maxf(0.01, tot)
	var r := ch(t.get("ruler", -1))
	m *= 1.0 + clampf((skill(r, "adm") - 8) * 0.01, -0.08, 0.1)
	m *= 1.0 + clampf((council_skill(nid, "treasurer") - 6.0) * 0.01, -0.06, 0.1)
	if t.inst.has("treasury"):
		m *= 1.05
	if t.laws.get("charters", false):
		m *= 0.96
	var et := 0.0
	for k in t.get("est_tax", {}):
		et += float(t.est_tax[k]) * float(EST_TAXW.get(k, 0.0))
	m *= 1.0 + et
	if int(t.get("regent", -1)) >= 0:
		m *= 0.93
	return m


## Торговля слабеет в смуту
func trade_mult(nid: int) -> float:
	if C.is_empty():
		return 1.0
	var n: Dictionary = w["nations"][nid]
	var m := 1.0
	if civil_war_of(nid) >= 0 or n.has("rebel_of"):
		m *= 0.75
	elif in_crisis(nid):
		m *= 0.9
	if ct(n).get("laws", {}).get("charters", false):
		m *= 1.05
	return m


func _army_mult(nid: int) -> float:
	var t := ct(w["nations"][nid])
	var r := ch(t.get("ruler", -1))
	var m := 1.0 + clampf((skill(r, "mil") - 8) * 0.01, -0.06, 0.08)
	m *= 1.0 + clampf((council_skill(nid, "marshal") - 6.0) * 0.008, -0.04, 0.08)
	if t.get("inst", []).has("standing_army"):
		m *= 1.06
	return m


func _mp_mult(nid: int) -> float:
	var t := ct(w["nations"][nid])
	var m := 1.0 + clampf((council_skill(nid, "marshal") - 6.0) * 0.01, -0.05, 0.1)
	if t.get("laws", {}).get("serfdom", false):
		m *= 1.15
	return m


func upkeep(nid: int) -> float:
	if C.is_empty():
		return 0.0
	var n: Dictionary = w["nations"][nid]
	var s := 0.0
	for k in ct(n).get("inst", []):
		s += float(INST[k].upkeep)
	return s * float(n.get("price_lvl", 1.0))


## Войска вассалов, созванные на войну: казна их не кормит
func levy_units(nid: int) -> int:
	var s := 0
	for a in w["armies"]:
		if int(a.owner) == nid and int(a.get("levy", -1)) >= 0:
			s += int(a.units)
	return s


## Причины верности сословий от законов и налогов двора
func estate_parts(nid: int, k: String) -> Array:
	if C.is_empty():
		return []
	var n: Dictionary = w["nations"][nid]
	var t := ct(n)
	var out: Array = []
	var lv := int(t.get("est_tax", {}).get(k, 0))
	if lv != 0:
		out.append(["Налог с сословия" if lv > 0 else "Налоговая льгота", -lv * (25 if k in ["peasants", "merchants"] else 18)])
	var laws: Dictionary = t.get("laws", {})
	if laws.get("serfdom", false):
		if k == "peasants":
			out.append(["Крепостное право", -20])
		elif k == "nobles":
			out.append(["Крепостное право", 10])
	if laws.get("charters", false):
		if k == "merchants":
			out.append(["Городские хартии", 15])
		elif k == "artisans":
			out.append(["Городские хартии", 10])
		elif k == "nobles":
			out.append(["Городские хартии", -5])
	if k == "clergy":
		if laws.get("tolerance", false):
			out.append(["Веротерпимость", -10])
		else:
			out.append(["Единая вера", 5])
		if has_trait(ch(t.get("ruler", -1)), "pious"):
			out.append(["Набожный правитель", 8])
	if k == "nobles":
		var a := int(t.get("auth", 2))
		if a != 2:
			out.append(["Власть короны", -(a - 2) * 6])
		if laws.get("noble_limit", false):
			out.append(["Ограничение знати", -10])
		if t.get("inst", []).has("standing_army"):
			out.append(["Постоянное войско", -6])
		if int(t.get("regent", -1)) >= 0:
			out.append(["Регентство: знать вольна", 8])
	if civil_war_of(nid) >= 0:
		out.append(["Гражданская война", -12])
	return out


## Мирное объединение: страна b переходит к стране a со всеми землями и вассалами
func merge_into(a: int, b: int, why: String) -> void:
	var na: Dictionary = w["nations"][a]
	var nb: Dictionary = w["nations"][b]
	if not nb.alive or not na.alive or a == b:
		return
	for p in sim.provinces_of(b):
		p.owner = a
		if p.get("revolt"):
			p.revolt = null
		for sid in p.subs:
			w["subs"][sid].occ = -1
		sim._recalc_region(p)
		sim.changed_owner.emit(p.id)
	for sb in w["subs"]:
		if int(sb.occ) == b:
			sb.occ = -1
		# поселения, отданные стране b по договорам, теперь у a
		if int(sb.get("own", -1)) == b:
			sb.own = a
	for ar in w["armies"]:
		if int(ar.owner) == b:
			ar.owner = a
			ar.erase("levy")
	for v in vassals_of(b):
		v.nat = a
	for c in C.chars.values():
		if c.alive and int(c.nat) == b:
			c.nat = a
			if String(c.get("role", "")) == "ruler" and int(c.id) != int(ct(na).ruler):
				c.role = "courtier"
	na.gold = float(na.gold) + maxf(0.0, float(nb.gold))
	nb.gold = 0.0
	nb.alive = false
	# договоры и войны b исчезают
	var bi: int = sim.bloc_of(b)
	if bi >= 0:
		w["blocs"][bi].members.erase(b)
		sim._bloc_check(bi)
	for d in ["wars", "allies", "trades", "naps", "truces"]:
		for k in w[d].keys():
			var pr: PackedStringArray = k.split("|")
			if int(pr[0]) == b or int(pr[1]) == b:
				w[d].erase(k)
	w["pending"] = w["pending"].filter(func(x): return int(x.from) != b)
	sim._bdirty = true
	_vdirty = true
	if why != "смута":
		sim.add_log("%s вошла в состав страны %s (%s)." % [nb.name, na.name, why], "ruler", [a, b])
	sim.event.emit("nation_merged", {"into": a, "from": b})


func _alive_count() -> int:
	return w["nations"].filter(func(n): return n.alive).size()


## Новая страна из части земель: удел, вольность, мятеж
func spawn_nation(parent: int, regs: Array, ruler: Dictionary, gov: String, kind: String) -> Dictionary:
	if regs.is_empty() or ruler.is_empty():
		return {}
	var pn: Dictionary = w["nations"][parent]
	var id: int = w["nations"].size()
	var regp: Array = regs.map(func(r): return w["provinces"][int(r)])
	regp.sort_custom(func(x, y): return x.dev > y.dev)
	var cap: Dictionary = regp[0]
	var base: String = cap.name
	var title := String(WorldGen.GOVS[gov]["title"])
	if gov == "monarchy":
		title = "Княжество" if _culture(pn) == "tsar" else ("Герцогство" if kind != "удел" else "Удел")
	var nm := "%s %s" % [title, base]
	if kind == "мятеж":
		nm = "Отложившиеся земли (%s)" % cap.name
	elif kind == "сторонники":
		nm = "Мятежная знать (%s)" % String(ruler.name)
	elif kind == "лига знати":
		nm = "Лига знати (%s)" % cap.name
	base = cap.name
	var col: Color = pn.color
	col = Color.from_hsv(fposmod(col.h + randf_range(0.06, 0.16) * (1 if randf() < 0.5 else -1), 1.0), clampf(col.s * randf_range(0.8, 1.15), 0.25, 0.9), clampf(col.v * randf_range(0.85, 1.1), 0.35, 0.95))
	if kind in ["мятеж", "сторонники", "лига знати"]:
		col = Color(0.62, 0.12, 0.1).lerp(pn.color, 0.25)
	var n := {"id": id, "base": base, "name": nm, "gov": gov, "color": col, "capital": int(cap.id), "alive": true,
		"gold": 150.0, "stability": 45.0, "mood": 0.0, "skin": pn.get("skin", 0), "culture": pn.get("culture", ""),
		"faith": pn.get("faith", ""),
		"lore": {"founded": game.year, "desc": "Отделилась от страны %s в %d году (%s)." % [pn.name, game.year, kind], "past": []},
		"manpower": 5.0, "weary": 0.0, "aggr": randf_range(0.3, 0.8), "caution": randf_range(0.3, 0.8), "agents": 0,
		"stock": sim._new_stock()}
	w["nations"].append(n)
	for p in regp:
		p.owner = id
		p.revolt = null
		for sid in p.subs:
			w["subs"][sid].occ = -1
		sim._recalc_region(p)
		sim.changed_owner.emit(p.id)
	# отношения как у родителя
	for m in w["nations"]:
		if int(m.id) != id and m.alive:
			w["rel"][sim.key(id, int(m.id))] = sim.rel(parent, int(m.id)) if int(m.id) != parent else 0
	var t := ct(n)
	t.succ = SUCC_BY_GOV.get(gov, ["sons"])[0]
	t.auth = 1
	t.legit = 55.0
	t.regent = -1
	t.laws = {"serfdom": false, "charters": gov == "republic", "tolerance": false, "noble_limit": false}
	t.est_tax = {}
	t.council = {}
	t.inst = []
	t.tyranny = 0.0
	t.cw_until = game.year + 10
	t.auth_turn = -999
	t.succ_turn = -999
	# правитель и его семья переезжают
	var fam: Array = [ruler, ch(ruler.get("spouse", -1))] + kids_of(ruler)
	for c in fam:
		if not c.is_empty() and c.alive:
			c.nat = id
	for v in vassals_of(parent):
		if int(v.cid) == int(ruler.id):
			_remove_vassal(v, true)
	for s in ct(pn).council.keys():
		if int(ct(pn).council[s]) == int(ruler.id):
			ct(pn).council.erase(s)
	ruler.role = "ruler"
	t.ruler = int(ruler.id)
	n.ruler = {"name": ruler.name, "female": ruler.female, "born": int(ruler.born), "since": game.year, "deeds": sim._no_deeds(), "cid": int(ruler.id)}
	bio(ruler, "стал%s правителем страны %s" % ["а" if ruler.female else "", nm])
	sim._est_init(n)
	_ensure_courtiers(n)
	_fill_council(n)
	t.heir = heir_of(n)
	if gov != "republic":
		sim._pick_strategy(n)
	else:
		n.strategy = "merchant"
	sim._bdirty = true
	_vdirty = true
	sim.update_vis()
	sim.faith.on_spawn(id)
	sim.event.emit("spawned", {"id": id})
	# у страны-родителя могли забрать столицу или все земли
	sim.fix_nations()
	return n


# ---------- ИИ двора ----------

func _ai_court(n: Dictionary) -> void:
	var t := ct(n)
	var nid := int(n.id)
	_fill_council(n)
	# вассалы: задобрить злых, прижать слишком сильных
	for v in vassals_of(nid):
		var loy := float(v.loy)
		if loy < -15:
			if float(v.tax) > 0.15 and randf() < 0.4:
				v.tax = maxf(0.1, float(v.tax) - 0.05)
			elif float(n.gold) > gift_cost(v) + 300 and randf() < 0.5:
				gift_vassal(nid, int(v.id))
			elif v.privs.size() < 2 and randf() < 0.3:
				var pk: Array = VPRIVS.keys().filter(func(x): return not v.privs.has(x))
				if pk.size() > 0:
					grant_priv(int(v.id), pk.pick_random())
		elif loy > 60 and float(v.tax) < float(CONTRACTS[v.contract].tax) and randf() < 0.2:
			v.tax = float(CONTRACTS[v.contract].tax)
	# война: созвать знать
	if not sim.enemies_of(nid).is_empty() and randf() < 0.3:
		for v in vassals_of(nid):
			if int(v.army) < 0 and float(v.troops) >= 1.5 and float(v.loy) > 0:
				call_levy(nid, int(v.id))
				break
	elif sim.enemies_of(nid).is_empty():
		for v in vassals_of(nid):
			if int(v.army) >= 0 and randf() < 0.3:
				release_levy(int(v.id))
	# домен: лишние земли раздать, чтобы знать не роптала
	var dem := demesne(nid)
	if dem.size() > demesne_limit(nid) + 1 and randf() < 0.2:
		var cand: Array = dem.filter(func(p): return p.id != n.capital)
		if cand.size() > 0:
			var heirless: Array = family(nid).filter(func(c): return age(c) >= 18 and not c.female and int(c.id) != int(t.ruler) and int(c.id) != int(t.get("heir", -1)) and not vassals_of(nid).any(func(v): return int(v.cid) == int(c.id)))
			grant_region(nid, cand.pick_random().id, int(heirless[0].id) if heirless.size() > 0 else -1)
	if float(n.gold) < -100 and t.inst.size() > 0:
		close_inst(nid, t.inst[t.inst.size() - 1])
	# законы и учреждения
	if game.month == 6:
		if float(n.gold) > 1200:
			for k in INST:
				if not t.inst.has(k) and randf() < 0.3:
					build_inst(nid, k)
					break
		var nl = sim.estate_loy01(n, "nobles")
		if nl > 0.25 and can_raise_auth(nid).ok and float(n.gold) > auth_cost(nid) + 600 and randf() < 0.3:
			change_auth(nid, true)
		elif nl < -0.5 and int(t.auth) > 1 and randf() < 0.3:
			change_auth(nid, false)
		# налоги сословий по нужде
		for k in EST_TAXW:
			var l = sim.estate_loy01(n, k) if n.get("estates", {}).has(k) else 0.0
			var cur := int(t.est_tax.get(k, 0))
			if float(n.gold) < 0 and l > -0.2 and cur < 1:
				t.est_tax[k] = cur + 1
			elif l < -0.45 and cur > -1:
				t.est_tax[k] = cur - 1
			elif l > 0.4 and cur < 0 and float(n.gold) > 500:
				t.est_tax[k] = cur + 1
		# закон о престоле: нет сыновей — старший ребёнок
		if String(t.succ) == "sons" and kids_of(ch(t.ruler)).all(func(c): return c.female) and kids_of(ch(t.ruler)).size() > 0 and can_change_succ(nid, "eldest").ok:
			change_succ(nid, "eldest")
	# хищник: сосед в смуте — повод напасть; права на чужой трон — повод тем более
	if game.month == 9 and float(n.weary) < 25 and sim.enemies_of(nid).is_empty():
		for m in w["nations"]:
			if not m.alive or int(m.id) == nid or m.has("rebel_of"):
				continue
			var mid := int(m.id)
			if not sim.are_neighbors(nid, mid) or not sim.can_declare(nid, mid).ok:
				continue
			var ratio := float(sim.strength(nid)) / maxf(1.0, float(sim.strength(mid)))
			var my_claim: Array = claimants(mid).filter(func(x): return int(x[0].nat) == nid)
			if my_claim.size() > 0 and ratio > 0.9 and randf() < float(n.aggr) * 0.6 and sim.rel(nid, mid) < 30:
				press_claim(nid, mid, int(my_claim[0][0].id))
				if mid == game.player:
					sim.event.emit("toast", {"text": "%s идёт на вас войной: хочет посадить на ваш трон %s." % [n.name, full_name(my_claim[0][0])]})
				break
			if in_crisis(mid) and ratio > 1.2 and sim.rel(nid, mid) < 15 and randf() < float(n.aggr) * 0.5:
				sim.declare_war(nid, mid)
				sim.add_log("%s пользуется смутой в стране %s и нападает." % [n.name, m.name], "war", [nid, mid])
				if mid == game.player:
					sim.event.emit("toast", {"text": "%s пользуется вашей смутой и объявляет войну!" % n.name})
				break
	# мирное поглощение слабых соседей
	if game.month == 4 and randf() < 0.15 and String(n.get("strategy", "")) != "isolation":
		for m in w["nations"]:
			if m.alive and int(m.id) != nid and int(m.id) != game.player and not m.has("rebel_of") and vassalage_ok(nid, int(m.id)).ok and randf() < 0.3:
				offer_vassalage(nid, int(m.id))
				break


## Подобрать пару: чужой двор или своя знать
func _ai_find_match(c: Dictionary, quiet: bool) -> void:
	var nid := int(c.nat)
	var n: Dictionary = w["nations"][nid]
	var best: Dictionary = {}
	var bs := -999.0
	for m in w["nations"]:
		if not m.alive or int(m.id) == nid or sim.at_war(nid, int(m.id)) or m.has("rebel_of"):
			continue
		var mid := int(m.id)
		var r = sim.rel(nid, mid)
		if r < -10:
			continue
		for o in family(mid):
			if not o.alive or o.female == c.female or int(o.spouse) >= 0 or age(o) < 16 or absi(age(o) - age(c)) > 12 or _rules(o) and _rules(c):
				continue
			if String(ct(m).succ) == "priestly":
				continue
			var sc = float(r) + (25.0 if sim.are_neighbors(nid, mid) else 0.0) + (30.0 if sim.allied(nid, mid) else 0.0) + sim.provinces_of(mid).size() * 1.5 + randf_range(0, 15)
			if _rules(o) or int(ct(m).get("heir", -1)) == int(o.id):
				sc += 15.0
			if sc > bs:
				bs = sc
				best = o
	if not best.is_empty() and bs > 15:
		var mid2 := int(best.nat)
		if mid2 == game.player:
			if not quiet and not w["pending"].any(func(x): return int(x.from) == nid):
				w["pending"].append({"type": "marriage", "from": nid, "a": int(c.id), "b": int(best.id)})
			return
		var acc := marriage_accept(c, best)
		if acc.ok:
			marry(c, best, quiet)
			return
	# своя знать: дочь или сын вассала
	if randf() < 0.6:
		var vs := vassals_of(nid)
		var d := _noble_dyn(n, vs)
		var sp := new_char(n, not c.female, int(c.born) + randi_range(-4, 6), d)
		sp.role = "consort" if _rules(c) else ""
		marry(c, sp, true)
		for v in vs:
			if int(ch(v.cid).get("dyn", -1)) == d:
				v.loy = minf(100, float(v.loy) + 15)


func _noble_dyn(n: Dictionary, vs: Array) -> int:
	if not vs.is_empty():
		var d := int(ch(vs.pick_random().cid).get("dyn", -1))
		if d >= 0:
			return d
	return new_dyn(n)


## Согласится ли чужой двор на брак
func marriage_accept(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	var a := int(mine.nat)
	var b := int(theirs.nat)
	if a == b:
		return {"ok": true, "why": ""}
	if int(theirs.spouse) >= 0 or not theirs.alive:
		return {"ok": false, "why": "Уже в браке."}
	if mine.female == theirs.female:
		return {"ok": false, "why": "Брак невозможен."}
	if age(mine) < 16 or age(theirs) < 16:
		return {"ok": false, "why": "Ещё слишком юн."}
	if sim.at_war(a, b):
		return {"ok": false, "why": "Идёт война."}
	var sc := float(sim.rel(a, b)) + 20.0
	sc += (15.0 if ct(w["nations"][a]).inst.has("chancery") else 0.0) + council_skill(a, "chancellor") * 0.8
	sc += (sim.provinces_of(a).size() - sim.provinces_of(b).size()) * 1.2
	if _rules(mine) or int(ct(w["nations"][a]).get("heir", -1)) == int(mine.id):
		sc += 15.0
	if _rules(theirs):
		sc -= 15.0
	sc -= absi(age(mine) - age(theirs)) * 1.0
	if sc >= 20:
		return {"ok": true, "why": ""}
	return {"ok": false, "why": "Двор страны %s отказал: нужны отношения теплее или жених знатнее." % w["nations"][b].base}


## Кандидаты в пару для человека игрока: [[человек, страна, согласие], ...]
func match_options(c: Dictionary) -> Array:
	var out: Array = []
	var nid := int(c.nat)
	for m in w["nations"]:
		if not m.alive or int(m.id) == nid or m.has("rebel_of") or String(ct(m).get("succ", "")) == "priestly":
			continue
		if not sim.knows_nation(int(m.id)) and nid == game.player:
			continue
		for o in family(int(m.id)):
			if o.alive and o.female != c.female and int(o.spouse) < 0 and age(o) >= 16 and absi(age(o) - age(c)) <= 15:
				out.append([o, m, marriage_accept(c, o)])
	out.sort_custom(func(x, y): return sim.provinces_of(int(x[1].id)).size() > sim.provinces_of(int(y[1].id)).size())
	return out.slice(0, 10)


## Сватовство страны-ИИ к игроку: [их человек, ваш человек] или пусто
func player_match(from: int) -> Array:
	for o in family(from):
		if not o.alive or int(o.spouse) >= 0 or age(o) < 16:
			continue
		for c in family(game.player):
			if c.alive and int(c.spouse) < 0 and c.female != o.female and age(c) >= 16 and absi(age(c) - age(o)) <= 14:
				return [o, c]
	return []


func local_match(c: Dictionary) -> void:
	var n: Dictionary = w["nations"][int(c.nat)]
	var vs := vassals_of(int(n.id))
	var d := _noble_dyn(n, vs)
	var sp := new_char(n, not c.female, int(c.born) + randi_range(-3, 5), d)
	if _rules(c):
		sp.role = "consort"
	marry(c, sp, true)
	sim.add_log("%s: %s %s в брак с %s из местной знати." % [n.name, full_name(c), "вступила" if c.female else "вступил", full_name(sp)], "ruler", [n.id])
	for v in vs:
		if int(ch(v.cid).get("dyn", -1)) == d:
			v.loy = minf(100, float(v.loy) + 15)


# ---------- Сохранение ----------

func to_save() -> Dictionary:
	return C


func apply_save(sv: Dictionary) -> void:
	if sv.is_empty():
		init_all()
		return
	C = sv
	w["court"] = C
	for k in ["next_c", "next_d", "next_v", "next_f"]:
		C[k] = int(C.get(k, 1))
	for k in ["factions", "civil", "asks", "rf"]:
		if not C.has(k):
			C[k] = []
	for k in ["claim_wars", "ties", "chars", "dyns", "vassals"]:
		if not C.has(k):
			C[k] = {}
	for c in C.chars.values():
		for k in ["id", "born", "dyn", "father", "mother", "spouse", "nat", "origin", "died", "adm", "dip", "mil"]:
			c[k] = int(c.get(k, -1))
		c.kids = c.get("kids", []).map(func(x): return int(x))
		c.health = float(c.get("health", 80))
	for d in C.dyns.values():
		d.id = int(d.id)
		d.nat = int(d.nat)
		d.prestige = int(d.get("prestige", 0))
	for v in C.vassals.values():
		for k in ["id", "nat", "cid", "rank", "liege", "sub", "since", "refused", "army", "ask_turn"]:
			v[k] = int(v.get(k, -1))
		v.regs = v.regs.map(func(x): return int(x))
	for f in C.factions:
		f.id = int(f.id)
		f.nat = int(f.nat)
		f.leader = int(f.leader)
		f.since = int(f.since)
		f.members = f.members.map(func(x): return int(x))
	for cw in C.civil:
		for k in ["rebel", "parent", "leader", "since"]:
			cw[k] = int(cw[k])
		cw.members = cw.get("members", []).map(func(x): return int(x))
	for k in C.claim_wars:
		var cwd: Dictionary = C.claim_wars[k]
		cwd.by = int(cwd.by)
		cwd.target = int(cwd.target)
		cwd.claimant = int(cwd.claimant)
	for a in C.asks:
		a.vid = int(a.vid)
		a.turn = int(a.turn)
	while C.rf.size() < w["provinces"].size():
		C.rf.append("")
	for n in w["nations"]:
		var t := ct(n)
		for k in ["ruler", "regent", "auth", "heir", "cw_until", "auth_turn", "succ_turn", "elect_at"]:
			if t.has(k):
				t[k] = int(t[k])
		var cc := {}
		for s in t.get("council", {}):
			cc[s] = int(t.council[s])
		t.council = cc
		var et := {}
		for k in t.get("est_tax", {}):
			et[k] = int(t.est_tax[k])
		t.est_tax = et
		if n.has("rebel_of"):
			n.rebel_of = int(n.rebel_of)
		if not t.has("succ"):
			_init_nation(n)
	_vdirty = true
