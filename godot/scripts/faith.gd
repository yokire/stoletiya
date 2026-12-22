class_name Faith
extends RefCounted
## Религия, церковь, культура, образование и мировые события.
## В каждой области живут люди нескольких вер и народов: доли меняются медленно — проповедь,
## политика государства, школы, торговля и переселения. Церкви — самостоятельные силы: у них
## свой глава, земли, казна, влияние и мнение о каждом правителе; они поддерживают, осуждают,
## отлучают, требуют уступок, шлют миссионеров и зовут в священные походы за святыни.
## Образование растёт от монастырей, соборных и церковных школ, университетов и казённых денег:
## даёт грамотность, толковых чиновников и знания. События возникают сами из положения мира
## и идут по этапам: раскол, мор, голод, переселение, проповедник, спор церкви с королём,
## культурное возрождение. Данные — в w["faith"] и в n.fa каждой страны.

const RELIGIONS := {
	"Солнечный Завет": {"family": "sun", "org": "Солнечный Престол", "kind": "papacy", "head": "Верховный понтифик",
		"color": "#e8c84a", "t1": "церковь", "t2": "собор", "t3": "великий собор", "trad": ["tithe", "pilgrim", "holy_war"],
		"note": "Вера в Солнце-Творца. Строгая церковь с понтификом во главе, десятина и паломничества к мощам."},
	"Белая церковь": {"family": "sun", "org": "Патриархат Белогорья", "kind": "patriarchate", "head": "Патриарх",
		"color": "#dfe8f2", "t1": "церковь", "t2": "собор", "t3": "лавра", "trad": ["monastic", "tithe", "ancestor"],
		"note": "Восточная ветвь солнечной веры: патриархи, монастыри и старцы."},
	"Северные боги": {"family": "pagan", "org": "Великое капище", "kind": "center", "head": "Верховный годи",
		"color": "#6f8fb3", "t1": "капище", "t2": "храм богов", "t3": "великое капище", "trad": ["warrior", "ancestor"],
		"note": "Старые боги грома, моря и войны. Смерть в бою — честь."},
	"Древние рощи": {"family": "pagan", "org": "Круг друидов", "kind": "center", "head": "Верховный друид",
		"color": "#4f8a3a", "t1": "священная роща", "t2": "каменный круг", "t3": "великий круг", "trad": ["ancestor", "monastic"],
		"note": "Почитание рощ, камней и рек. Друиды хранят знания и законы."},
	"Вечное Небо": {"family": "sky", "org": "Совет шаманов", "kind": "center", "head": "Верховный шаман",
		"color": "#7fb7e0", "t1": "святилище", "t2": "обо", "t3": "великое обо", "trad": ["warrior", "merchant"],
		"note": "Вера степи: Вечное Небо и мать-земля. Терпима к чужим богам."},
	"Учение Звезды": {"family": "star", "org": "Звёздный имамат", "kind": "imamate", "head": "Великий имам",
		"color": "#3f9a6a", "t1": "мечеть", "t2": "соборная мечеть", "t3": "великая мечеть", "trad": ["pilgrim", "merchant", "holy_war"],
		"note": "Учение пророка Звезды: молитва, милостыня, паломничество в священный город."},
	"Храмы Солнца": {"family": "nile", "org": "Верховный храм", "kind": "archbishopric", "head": "Верховный жрец",
		"color": "#d8954a", "t1": "храм", "t2": "великий храм", "t3": "храм-город", "trad": ["tithe", "monastic"],
		"note": "Древние храмы Солнца-Ра: жрецы, писцы и великие святилища."},
	"Огни Ашура": {"family": "fire", "org": "Жречество Огня", "kind": "archbishopric", "head": "Хранитель Огня",
		"color": "#c8502a", "t1": "храм огня", "t2": "великий храм огня", "t3": "вечный огонь", "trad": ["holy_war", "tithe"],
		"note": "Вечный огонь Ашура: чистота, клятвы и суровый закон."},
	"Духи предков": {"family": "pagan", "org": "Совет духовидцев", "kind": "center", "head": "Старший духовидец",
		"color": "#9a6a3a", "t1": "святилище", "t2": "дом духов", "t3": "великий дом духов", "trad": ["ancestor", "warrior"],
		"note": "Предки и духи леса берегут род. Обряды у священных деревьев."},
}

const TRADS := {
	"tithe": {"name": "Десятина", "note": "подати +4%, крестьяне ворчат"},
	"pilgrim": {"name": "Паломничества", "note": "паломников и их денег вдвое больше"},
	"holy_war": {"name": "Священная война", "note": "войско +4%, священные походы охотнее"},
	"monastic": {"name": "Монашество", "note": "грамотность растёт быстрее"},
	"ancestor": {"name": "Почитание предков", "note": "порядок крепче"},
	"warrior": {"name": "Культ воинов", "note": "новобранцев +8%"},
	"merchant": {"name": "Благословение торговли", "note": "торговля +5%"},
}

const KINDS := {"papacy": "Папство", "patriarchate": "Патриархат", "archbishopric": "Архиепископство",
	"order": "Монашеский орден", "center": "Религиозный центр", "imamate": "Имамат", "community": "Община"}

const POLICIES := {
	"persecute": {"name": "Преследование иноверцев", "note": "обращение втрое быстрее, но иноверцы бунтуют, их единоверцы злы"},
	"one": {"name": "Единая вера", "note": "государственная вера главная, иноверцы терпят"},
	"tolerate": {"name": "Веротерпимость", "note": "иноверцы спокойны и платят подати, обращение медленное, церковь ворчит"},
}
const CPOLS := {
	"forced": {"name": "Принудительная ассимиляция", "note": "свой язык и обычаи насаждаются: быстро, но инородцы бунтуют"},
	"natural": {"name": "Добровольное слияние", "note": "народы сближаются сами, через школы, торговлю и браки"},
	"preserve": {"name": "Сохранение обычаев", "note": "местные порядки не трогают: спокойно, но слияния почти нет"},
}

const GROUPS := {
	"west": {"name": "Западные народы", "lang": "западная речь", "near": ["highland", "north"],
		"trad": ["рыцарские турниры", "городские хартии", "суды присяжных", "майские празднества"], "cust": ["пиры в честь урожая", "гильдейские шествия", "майорат"],
		"free": "вольные поселяне"},
	"highland": {"name": "Горные кланы", "lang": "горское наречие", "near": ["west", "north"],
		"trad": ["клановые собрания", "песни бардов", "кровная месть"], "cust": ["пёстрые пледы", "состязания силачей"], "free": "горные кланы"},
	"north": {"name": "Северяне", "lang": "северная речь", "near": ["highland", "west", "tsar"],
		"trad": ["тинг свободных людей", "саги и скальды", "морские походы"], "cust": ["погребальные ладьи", "зимние пиры"], "free": "фьордовые люди"},
	"tsar": {"name": "Восточные земли", "lang": "восточная речь", "near": ["north", "steppe"],
		"trad": ["вече", "былины", "общинная земля"], "cust": ["бани", "масленичные гулянья"], "free": "лесные племена"},
	"steppe": {"name": "Степняки", "lang": "степная речь", "near": ["tsar", "sultan"],
		"trad": ["курултай", "конные игры", "закон предков"], "cust": ["кочевья", "кумыс и сказители"], "free": "степные кочевники"},
	"sultan": {"name": "Народы Звезды", "lang": "звёздный язык", "near": ["steppe", "ashur", "priest_south"],
		"trad": ["караванные союзы", "поэзия и каллиграфия", "базары"], "cust": ["чайные беседы", "сады и фонтаны"], "free": "пустынные кочевники"},
	"priest_south": {"name": "Речные народы", "lang": "язык храмов", "near": ["sultan", "ashur", "jungle"],
		"trad": ["писцы и свитки", "разливы реки", "храмовые праздники"], "cust": ["бальзамирование", "речные шествия"], "free": "речные племена"},
	"ashur": {"name": "Народы Ашура", "lang": "ашурский язык", "near": ["sultan", "priest_south"],
		"trad": ["клинопись законов", "царские охоты", "огненные клятвы"], "cust": ["крылатые быки у ворот", "звездочёты"], "free": "холмовые племена"},
	"jungle": {"name": "Народы джунглей", "lang": "лесная речь", "near": ["priest_south"],
		"trad": ["барабанная речь", "советы старейшин", "резьба по дереву"], "cust": ["маски предков", "праздник дождей"], "free": "лесные племена джунглей"},
}

const TECHS := [
	["three_field", "Трёхполье", 60.0, "подати +3%"],
	["mills", "Водяные мельницы", 120.0, "подати +3%"],
	["bookkeeping", "Двойная запись", 200.0, "подати +4%"],
	["crossbow", "Стальные арбалеты", 280.0, "войско +4%"],
	["compass", "Компас и карты", 380.0, "торговля +6%"],
	["vaults", "Готические своды", 500.0, "храмы вдвое дешевле"],
	["medicine", "Учёная медицина", 640.0, "мор и голод слабее"],
	["plate", "Латный доспех", 800.0, "войско +5%"],
	["banking", "Векселя и банки", 1000.0, "торговля +6%, подати +3%"],
]
const EDU_COST := [0.0, 30.0, 80.0, 160.0]
const EDU_NAMES := ["нет", "монастырские школы", "соборные школы", "королевские школы"]
const TEMPLE_COST := [0.0, 60.0, 180.0, 420.0]
const SCHOOL_COST := 90.0

var sim
var w: Dictionary
var game
var F: Dictionary
var _cache := {}
var _ver := 0


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


func touch() -> void:
	_ver += 1


# ---------- Справки ----------

func fa(n: Dictionary) -> Dictionary:
	if not n.has("fa"):
		var cu: String = n.get("culture", "west")
		n.fa = {"policy": "one", "cpol": "natural", "church": 30.0, "lit": {"republic": 16.0, "theocracy": 14.0, "monarchy": 9.0, "tribes": 4.0}.get(n.gov, 8.0),
			"edu": 0, "tech": 0.0, "techs": [], "monk": false, "accepted": [], "primary": -1, "excom": false, "concordat": 0,
			"invest": false, "crisis_until": 0, "unity": 1.0, "prestige": 0.0}
	return n.fa


func rel_info(f: String) -> Dictionary:
	if RELIGIONS.has(f):
		return RELIGIONS[f]
	return F.get("rels", {}).get(f, RELIGIONS["Солнечный Завет"])


func rel_color(f: String) -> Color:
	var r := rel_info(f)
	return Color(String(r.get("color", "#888888")))


func faith_of(nid: int) -> String:
	if nid < 0 or nid >= w["nations"].size():
		return ""
	return String(w["nations"][nid].get("faith", ""))


func temple_name(f: String, lvl: int) -> String:
	if lvl <= 0:
		return "нет"
	return String(rel_info(f).get("t%d" % clampi(lvl, 1, 3), "храм"))


func org(id) -> Dictionary:
	return F.get("orgs", {}).get(str(int(id)), {})


func orgs_of(f: String) -> Array:
	return F.orgs.values().filter(func(o): return String(o.faith) == f)


## Церковь, с которой имеет дело страна: своё архиепископство, иначе глава веры
func church_of(nid: int) -> Dictionary:
	var f := faith_of(nid)
	var head: Dictionary = {}
	for o in F.orgs.values():
		if String(o.faith) != f:
			continue
		if String(o.kind) in ["archbishopric", "community"] and int(o.get("nat", -1)) == nid:
			return o
		if int(o.get("parent", -1)) < 0 and String(o.kind) != "order":
			head = o
	return head


func opinion(o: Dictionary, nid: int) -> float:
	if o.is_empty():
		return 0.0
	return float(o.opin.get(str(nid), 0.0))


func cul(id) -> Dictionary:
	return F.get("cul", {}).get(str(int(id)), {})


func region_cul(pid: int) -> Dictionary:
	return F.rc[pid] if pid < F.rc.size() else {}


func region_rel(pid: int) -> Dictionary:
	return F.rr[pid] if pid < F.rr.size() else {}


func top_of(d: Dictionary) -> String:
	var best := ""
	var bv := -1.0
	for k in d:
		if float(d[k]) > bv:
			bv = float(d[k])
			best = String(k)
	return best


func primary_cul(nid: int) -> int:
	if nid < 0:
		return -1
	return int(fa(w["nations"][nid]).get("primary", -1))


func accepted(nid: int, cid: int) -> bool:
	var a := fa(w["nations"][nid])
	return int(a.primary) == cid or a.accepted.has(cid) or a.accepted.has(float(cid))


## Доля людей в области чужого народа и чужой веры для её хозяина
func alien_share(pid: int) -> float:
	var o: int = w["provinces"][pid].owner
	if o < 0:
		return 0.0
	var s := 0.0
	var rc := region_cul(pid)
	for k in rc:
		if not accepted(o, int(k)):
			s += float(rc[k])
	return s


func infidel_share(pid: int) -> float:
	var o: int = w["provinces"][pid].owner
	if o < 0:
		return 0.0
	var f := faith_of(o)
	return 1.0 - float(region_rel(pid).get(f, 0.0))


func cul_color(cid: int) -> Color:
	var c := cul(cid)
	var keys: Array = GROUPS.keys()
	var gi: int = keys.find(String(c.get("group", "west")))
	return Color.from_hsv(fmod(gi * 0.111 + (cid % 4) * 0.025, 1.0), 0.45 + (cid % 3) * 0.12, 0.72 - (cid % 2) * 0.15)


func has_trad(nid: int, t: String) -> bool:
	return rel_info(faith_of(nid)).get("trad", []).has(t)


func has_tech(nid: int, t: String) -> bool:
	return fa(w["nations"][nid]).techs.has(t)


func is_holy(pid: int) -> String:
	for f in F.holy:
		if F.holy[f].has(pid) or F.holy[f].has(float(pid)):
			return String(f)
	return ""


func holy_def(p: Dictionary) -> float:
	if F.is_empty() or p.owner < 0:
		return 1.0
	var f := is_holy(p.id)
	return 1.25 if f != "" and f == faith_of(p.owner) else 1.0


# ---------- Начало ----------

func init_all() -> void:
	F = {"rels": {}, "orgs": {}, "cul": {}, "rc": [], "rr": [], "tem": [], "sch": [], "events": [], "chron": [],
		"next_o": 1, "next_c": 1, "next_e": 1, "crusades": [], "pacts": {}, "holy": {}, "orel": {}, "schisms": 0, "plague": {}}
	w["faith"] = F
	# народы: по одному у каждой страны и вольные племена у каждой группы
	var by_nat := {}
	for n in w["nations"]:
		fa(n)
		var c := _new_culture(String(n.get("culture", "west")), _demonym(String(n.base)), int(n.id))
		by_nat[int(n.id)] = int(c.id)
		n.fa.primary = int(c.id)
	var free_c := {}
	for p in w["provinces"]:
		var o: int = p.owner
		var rc := {}
		var rr := {}
		var near := o
		if o < 0:
			near = _nearest_nation(p)
			var g: String = w["nations"][near].get("culture", "west") if near >= 0 else "west"
			if not free_c.has(g):
				free_c[g] = int(_new_culture(g, String(GROUPS.get(g, GROUPS.west).free), -1).id)
			rc[str(free_c[g])] = 1.0
		else:
			rc[str(by_nat[o])] = randf_range(0.85, 1.0)
		var f: String = w["nations"][near].faith if near >= 0 else "Духи предков"
		rr[f] = randf_range(0.8, 1.0) if o >= 0 else 1.0
		# пограничье: немного людей соседей
		for q in p.nb:
			var qo: int = w["provinces"][q].owner
			if qo >= 0 and qo != o and randf() < 0.4:
				var ck := str(by_nat[qo])
				rc[ck] = float(rc.get(ck, 0.0)) + randf_range(0.04, 0.12)
				var qf: String = w["nations"][qo].faith
				rr[qf] = float(rr.get(qf, 0.0)) + randf_range(0.03, 0.1)
		F.rc.append(_norm(rc))
		F.rr.append(_norm(rr))
		F.tem.append(1 if p.dev >= 4 or (o >= 0 and w["nations"][o].capital == p.id) else 0)
		F.sch.append(0)
	for n in w["nations"]:
		var cp: int = n.capital
		F.tem[cp] = 2
	# святыни и церкви
	_make_orgs()
	_sync_court()
	for n in w["nations"]:
		_update_unity(n)


func _demonym(base: String) -> String:
	var b := base.to_lower()
	for suf in ["ия", "ья", "ье", "а", "я", "и", "ь"]:
		if b.ends_with(suf) and b.length() > 4:
			b = b.substr(0, b.length() - suf.length())
			break
	if b.ends_with("ск"):
		return b + "ие"
	return b + "цы"


func _nearest_nation(p: Dictionary) -> int:
	var best := -1
	var bd := INF
	for n in w["nations"]:
		var c: Dictionary = w["provinces"][n.capital]
		var d := Vector2(c.x - p.x, c.y - p.y).length_squared()
		if d < bd:
			bd = d
			best = int(n.id)
	return best


func _new_culture(group: String, name: String, nat: int) -> Dictionary:
	var id := int(F.next_c)
	F.next_c = id + 1
	var G: Dictionary = GROUPS.get(group, GROUPS.west)
	var tr: Array = G.trad.duplicate()
	tr.shuffle()
	var cu: Array = G.cust.duplicate()
	cu.shuffle()
	var c := {"id": id, "name": name, "group": group, "lang": "%s (%s говор)" % [G.lang, name.trim_suffix("цы").trim_suffix("ие")],
		"trad": tr.slice(0, 2), "cust": cu.slice(0, 1), "dev": randf_range(15, 35) if nat >= 0 else randf_range(5, 15), "nat": nat}
	F.cul[str(id)] = c
	return c


func _norm(d: Dictionary) -> Dictionary:
	var t := 0.0
	for k in d:
		t += float(d[k])
	var out := {}
	if t <= 0:
		return d
	for k in d:
		var v := float(d[k]) / t
		if v >= 0.01:
			out[String(k)] = snappedf(v, 0.001)
	return out


func _make_orgs() -> void:
	var seen := {}
	for n in w["nations"]:
		var f: String = n.faith
		if seen.has(f):
			continue
		seen[f] = true
		var R := rel_info(f)
		# престол — столица теократии этой веры, иначе первой её страны
		var seat: int = n.capital
		for m in w["nations"]:
			if String(m.faith) == f and m.gov == "theocracy":
				seat = m.capital
		var o := _new_org(String(R.org), String(R.kind), f, seat, -1, -1)
		o.holdings = [seat]
		F.holy[f] = [seat]
		# вторая святыня — у ближайшего иноверца
		var sp: Dictionary = w["provinces"][seat]
		var best := -1
		var bd := INF
		for p in w["provinces"]:
			if p.owner < 0 or String(w["nations"][p.owner].faith) == f:
				continue
			var d := Vector2(p.x - sp.x, p.y - sp.y).length_squared()
			if d < bd:
				bd = d
				best = p.id
		if best >= 0 and bd < 60000:
			F.holy[f].append(best)
		# архиепископства в странах с церковной лестницей
		if String(R.kind) in ["papacy", "patriarchate"]:
			for m in w["nations"]:
				if String(m.faith) == f and int(m.capital) != seat:
					var a := _new_org("Архиепископство " + String(m.base), "archbishopric", f, m.capital, int(o.id), int(m.id))
					a.holdings = []
	# монашеские ордена
	for e in [["Орден Белого Посоха", "Солнечный Завет"], ["Братство Святого Колодца", "Белая церковь"], ["Орден Звёздных Странников", "Учение Звезды"]]:
		if seen.has(e[1]):
			var fn: Array = w["nations"].filter(func(m): return String(m.faith) == e[1])
			if fn.size() > 0:
				var m0: Dictionary = fn.pick_random()
				_new_org(e[0], "order", e[1], m0.capital, int(orgs_of(e[1])[0].id), -1)
	for o in F.orgs.values():
		for n in w["nations"]:
			var base := 25.0 if String(n.faith) == String(o.faith) else -10.0
			if n.gov == "theocracy" and String(n.faith) == String(o.faith):
				base = 60.0
			o.opin[str(int(n.id))] = base + randf_range(-10, 10)


func _new_org(name: String, kind: String, f: String, seat: int, parent: int, nat: int) -> Dictionary:
	var id := int(F.next_o)
	F.next_o = id + 1
	var o := {"id": id, "name": name, "kind": kind, "faith": f, "seat": seat, "parent": parent, "nat": nat,
		"holdings": [], "gold": randf_range(80, 300) if parent < 0 else randf_range(30, 90), "infl": randf_range(35, 60) if parent < 0 else randf_range(15, 35),
		"interest": ["purity", "power", "wealth", "peace", "crusade"].pick_random(), "opin": {}, "founded": game.year,
		"head": _new_head(seat), "demand_turn": int(w["turn"]) + randi_range(12, 48), "condemn_turn": -999}
	F.orgs[str(id)] = o
	return o


func _new_head(seat: int) -> Dictionary:
	var o: int = w["provinces"][seat].owner
	var n: Dictionary = w["nations"][maxi(0, o)]
	var nm = String(sim.court._given(n, false)) if o >= 0 else sim.person()
	return {"name": nm, "born": game.year - randi_range(45, 70), "trait": ["zealot", "reformer", "politician", "greedy", "saintly"].pick_random()}


const HEAD_TRAITS := {"zealot": "ревнитель веры", "reformer": "реформатор", "politician": "политик", "greedy": "корыстолюбец", "saintly": "праведник"}


func _sync_court() -> void:
	# у двора — господствующая вера каждой области
	var rf: Array = w.get("court", {}).get("rf", [])
	for p in w["provinces"]:
		if p.id < rf.size():
			rf[p.id] = top_of(region_rel(p.id))


func _update_unity(n: Dictionary) -> void:
	var f: String = n.faith
	var t := 0.0
	var s := 0.0
	for p in sim.provinces_of(int(n.id)):
		var wgt := float(p.dev) + 1.0
		t += wgt
		s += wgt * float(region_rel(p.id).get(f, 0.0))
	fa(n).unity = s / t if t > 0 else 1.0


# ---------- Месяц ----------

func month() -> void:
	if F.is_empty():
		return
	_regions_month()
	for n in w["nations"]:
		if not n.alive:
			continue
		var a := fa(n)
		if int(a.primary) < 0:
			a.primary = _majority_culture(int(n.id))
		_update_unity(n)
		_edu_month(n)
		_church_effects(n)
		if n.id != game.player and (int(w["turn"]) + int(n.id)) % 6 == 0:
			_ai_faith(n)
	_orgs_month()
	_crusades_month()
	_events_month()
	if game.month == 0:
		_year()
	_sync_court()
	_ver += 1


func _majority_culture(nid: int) -> int:
	var t := {}
	for p in sim.provinces_of(nid):
		for k in region_cul(p.id):
			t[k] = float(t.get(k, 0.0)) + float(region_cul(p.id)[k]) * (float(p.dev) + 1.0)
	var k0 := top_of(t)
	return int(k0) if k0 != "" else -1


## Обращение, ассимиляция, соседи; восстания иноверцев и инородцев
func _regions_month() -> void:
	for p in w["provinces"]:
		var o: int = p.owner
		if o < 0:
			continue
		var n: Dictionary = w["nations"][o]
		var a := fa(n)
		var pid: int = p.id
		# вера
		var f: String = n.faith
		var rr := region_rel(pid)
		var have := float(rr.get(f, 0.0))
		if have < 0.999:
			var r = 0.0025 * {"persecute": 3.0, "one": 1.0, "tolerate": 0.35}[a.policy]
			r *= 1.0 + 0.35 * float(F.tem[pid])
			r *= 1.0 + sim.court.council_skill(o, "chaplain") * 0.03
			if n.gov == "theocracy":
				r *= 1.4
			if has_trad(o, "monastic"):
				r *= 1.15
			_shift(rr, f, r)
		# народ
		var rc := region_cul(pid)
		var pc: int = int(a.primary)
		if pc >= 0 and float(rc.get(str(pc), 0.0)) < 0.999:
			var al := alien_share(pid)
			if al > 0.001:
				var r2 = 0.0015 * {"forced": 3.0, "natural": 1.0, "preserve": 0.2}[a.cpol]
				var main_c := cul(int(top_of(rc)))
				if String(main_c.get("group", "")) == String(cul(pc).get("group", "-")):
					r2 *= 2.0
				if int(F.sch[pid]) > 0:
					r2 *= 1.4
				if float(rr.get(f, 0.0)) > 0.6:
					r2 *= 1.3
				var cap: Dictionary = w["provinces"][n.capital]
				if Vector2(p.x - cap.x, p.y - cap.y).length() > 160:
					r2 *= 0.6
				_shift_alien(rc, o, pc, r2)
			# соседи понемногу смешиваются через торговлю и браки
			if randf() < 0.05 and p.nb.size() > 0:
				var q: Dictionary = w["provinces"][p.nb.pick_random()]
				var qk := top_of(region_cul(q.id))
				if qk != "" and q.owner >= 0 and (q.owner == o or sim.trading(o, q.owner)):
					rc[qk] = float(rc.get(qk, 0.0)) + 0.004
					F.rc[pid] = _norm(rc)
		# восстания иноверцев и инородцев
		if p.get("revolt") or pid == n.capital:
			continue
		var inf := infidel_share(pid)
		var ali := alien_share(pid)
		var stab := float(n.stability)
		var ch := 0.0
		var why := ""
		if inf > 0.4:
			ch = inf * {"persecute": 0.008, "one": 0.0025, "tolerate": 0.0004}[a.policy]
			why = "faith"
		if ali > 0.5:
			var c2 = ali * {"forced": 0.007, "natural": 0.0015, "preserve": 0.0003}[a.cpol]
			if c2 > ch:
				ch = c2
				why = "culture"
		ch *= 1.3 - stab / 100.0
		if ch > 0 and randf() < ch:
			var units := maxi(2, int(round(p.dev * 1.4)))
			var lead: String = sim.court._rebel_name(n)
			var rv := {"estate": "clergy" if why == "faith" else "peasants", "units": units, "months": 0, "leader": lead}
			if why == "faith":
				rv.faith = top_of(rr) if top_of(rr) != f else _second(rr, f)
				sim.add_log("%s: в области %s восстали иноверцы (%s). Вожак — %s, мятежников %d тыс." % [n.name, p.name, rv.faith, lead, units], "bad", [o])
			else:
				var oc := cul(int(_second(rc, str(pc)) if top_of(rc) == str(pc) else top_of(rc)))
				rv.culture = String(oc.get("name", "местные"))
				sim.add_log("%s: в области %s поднялись %s — не хотят чужих порядков. Вожак — %s, мятежников %d тыс." % [n.name, p.name, rv.culture, lead, units], "bad", [o])
			p.revolt = rv
			if o == game.player:
				sim.event.emit("toast", {"text": "Восстание в области %s: %s." % [p.name, "иноверцы" if why == "faith" else rv.culture]})


func _second(d: Dictionary, not_k: String) -> String:
	var best := ""
	var bv := -1.0
	for k in d:
		if String(k) != not_k and float(d[k]) > bv:
			bv = float(d[k])
			best = String(k)
	return best


func _shift(d: Dictionary, to: String, r: float) -> void:
	var moved := 0.0
	for k in d.keys():
		if String(k) == to:
			continue
		var take := float(d[k]) * r
		d[k] = float(d[k]) - take
		moved += take
		if float(d[k]) < 0.005:
			moved += float(d[k])
			d.erase(k)
	d[to] = float(d.get(to, 0.0)) + moved


func _shift_alien(d: Dictionary, nid: int, to: int, r: float) -> void:
	var moved := 0.0
	for k in d.keys():
		if accepted(nid, int(k)):
			continue
		var take := float(d[k]) * r
		d[k] = float(d[k]) - take
		moved += take
		if float(d[k]) < 0.005:
			moved += float(d[k])
			d.erase(k)
	var tk := str(to)
	d[tk] = float(d.get(tk, 0.0)) + moved


# ---------- Образование ----------

func lit_target(n: Dictionary) -> Array:
	var nid := int(n.id)
	var a := fa(n)
	var bc: Dictionary = sim.bld_count(nid)
	var parts: Array = [["Основа", 4.0]]
	var mo := int(bc.get("monastery", 0))
	if mo > 0:
		parts.append(["Монастырские школы (%d)" % mo, mo * 1.5 * (1.4 if has_trad(nid, "monastic") else 1.0)])
	var cat := 0
	var sch := 0
	for p in sim.provinces_of(nid):
		if int(F.tem[p.id]) >= 2:
			cat += 1
		sch += int(F.sch[p.id])
	if cat > 0:
		parts.append(["Соборные школы (%d)" % cat, cat * 2.0])
	if sch > 0:
		parts.append(["Церковные школы (%d)" % sch, sch * 2.5])
	var un := int(bc.get("university", 0))
	if un > 0:
		parts.append(["Университеты (%d)" % un, un * 6.0])
	if int(a.edu) > 0:
		parts.append(["Казна: %s" % EDU_NAMES[int(a.edu)], int(a.edu) * 7.0])
	var sk = sim.estate_loy01(n, "scholars")
	if absf(sk) > 0.1:
		parts.append(["Учёные", sk * 6.0])
	var cd := float(cul(a.primary).get("dev", 20))
	parts.append(["Развитие народа", cd * 0.12])
	var t := 0.0
	for pt in parts:
		t += float(pt[1])
	return [clampf(t, 0, 90), parts]


func _edu_month(n: Dictionary) -> void:
	var a := fa(n)
	var tg: float = lit_target(n)[0]
	a.lit = clampf(float(a.lit) + (tg - float(a.lit)) * 0.012, 0, 100)
	# знания
	var bc: Dictionary = sim.bld_count(int(n.id))
	a.tech = float(a.tech) + float(a.lit) * 0.018 + int(bc.get("university", 0)) * 0.45 + maxf(0.0, sim.estate_loy01(n, "scholars")) * 0.3
	for t in TECHS:
		if a.techs.has(t[0]):
			continue
		if float(a.tech) >= float(t[2]):
			a.techs.append(t[0])
			sim.add_log("%s: учёные освоили новое знание — %s (%s)." % [n.name, t[1].to_lower(), t[3]], "good", [n.id])
			if int(n.id) == game.player:
				sim.event.emit("toast", {"text": "Новое знание: %s — %s." % [t[1], t[3]]})
			_ver += 1
		break
	# культура народа растёт с грамотностью
	var c := cul(a.primary)
	if not c.is_empty():
		c.dev = clampf(float(c.dev) + (float(a.lit) - float(c.dev) * 0.5) * 0.002, 0, 100)


func set_edu(nid: int, lvl: int) -> void:
	fa(w["nations"][nid]).edu = clampi(lvl, 0, 3)
	_ver += 1


# ---------- Церковь и государство ----------

func church_target(nid: int, o: Dictionary) -> Array:
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	var parts: Array = []
	if String(n.faith) != String(o.faith):
		parts.append(["Иноверцы", -25])
		if (F.pacts.has(sim.key(nid, _org_nation(o))) if _org_nation(o) >= 0 else false):
			parts.append(["Договор о свободе веры", 15])
		if a.has("recognize") and a.recognize.has(int(o.id)):
			parts.append(["Признали главу церкви", 20])
		return _sum(parts)
	parts.append(["Единоверцы", 25])
	var r: Dictionary = sim.court.ruler_of(nid)
	if sim.court.has_trait(r, "pious"):
		parts.append(["Набожный правитель", 15])
	if n.gov == "theocracy":
		parts.append(["Священная земля", 25])
	match String(a.policy):
		"persecute":
			parts.append(["Преследует иноверцев", 10 if String(o.head.trait) == "zealot" else 4])
		"tolerate":
			parts.append(["Веротерпимость", -12 if String(o.head.trait) == "zealot" else -5])
	var lands := 0
	for pid in o.holdings:
		if int(w["provinces"][int(pid)].owner) == nid:
			lands += 1
	if lands > 0:
		parts.append(["Церковные земли в стране (%d)" % lands, mini(20, lands * 6)])
	var tem := 0
	for p in sim.provinces_of(nid):
		tem += int(F.tem[p.id])
	if tem > 0:
		parts.append(["Храмы", mini(15, tem)])
	if a.monk:
		parts.append(["Казна кормит монастыри", 10])
	if int(a.concordat) > game.year:
		parts.append(["Конкордат", 15])
	if a.invest:
		parts.append(["Король ставит епископов сам", -15 if String(o.head.trait) != "politician" else -6])
	var don := float(a.get("donated", 0.0))
	if don >= 1:
		parts.append(["Пожертвования", int(don)])
	var seized := float(a.get("seized", 0.0))
	if seized >= 1:
		parts.append(["Отнятые земли", -int(seized)])
	for e in sim.enemies_of(nid):
		if String(e.faith) == String(o.faith):
			parts.append(["Воюет с единоверцами", -8])
			break
	if String(o.head.trait) == "greedy" and not a.monk and don < 5:
		parts.append(["Глава церкви ждёт даров", -6])
	return _sum(parts)


func _sum(parts: Array) -> Array:
	var t := 0.0
	for p in parts:
		t += float(p[1])
	return [clampf(t, -100, 100), parts]


func _org_nation(o: Dictionary) -> int:
	return int(w["provinces"][int(o.seat)].owner)


func _church_effects(n: Dictionary) -> void:
	var nid := int(n.id)
	var a := fa(n)
	var o := church_of(nid)
	if o.is_empty():
		return
	var op := opinion(o, nid)
	var t: Dictionary = sim.court.ct(n)
	a.church = op
	if a.has("donated"):
		a.donated = float(a.donated) * 0.97
	if a.has("seized"):
		a.seized = float(a.seized) * 0.98
	if op >= 50:
		t.legit = minf(100, float(t.get("legit", 70)) + 0.25)
		n.stability = minf(100, float(n.stability) + 0.1)
	if a.excom:
		n.stability = maxf(0, float(n.stability) - 0.35)
		t.legit = maxf(0, float(t.get("legit", 70)) - 0.3)
		if op > 10:
			a.excom = false
			sim.add_log("%s: церковь сняла отлучение с правителя." % n.name, "info", [nid])
			_chron("Отлучение снято", "%s примирилась с церковью." % n.name, nid)


func _orgs_month() -> void:
	for o in F.orgs.values():
		var f := String(o.faith)
		# доход: земли, десятина единоверцев, паломники святынь
		var inc := 0.0
		for pid in o.holdings:
			inc += float(w["provinces"][int(pid)].dev) * 0.4
		for n in w["nations"]:
			if n.alive and String(n.faith) == f and opinion(o, int(n.id)) > 0 and int(o.parent) < 0:
				inc += 0.6 + (0.6 if has_trad(int(n.id), "tithe") else 0.0)
		if String(o.kind) == "archbishopric" and int(o.nat) >= 0:
			inc += 1.0
		o.gold = float(o.gold) + inc
		var hs: int = F.holy.get(f, []).filter(func(pid): return faith_of(int(w["provinces"][int(pid)].owner)) == f).size()
		var foll := 0
		for n in w["nations"]:
			if n.alive and String(n.faith) == f:
				foll += 1
		var it := 20.0 + hs * 12.0 + foll * 4.0 + minf(20.0, float(o.gold) / 100.0)
		if String(o.head.trait) == "saintly":
			it += 10.0
		if int(o.parent) >= 0:
			it *= 0.6
		o.infl = clampf(float(o.infl) + (it - float(o.infl)) * 0.03, 0, 100)
		# мнения о правителях
		for n in w["nations"]:
			if not n.alive:
				continue
			var nid := int(n.id)
			var tg: float = church_target(nid, o)[0]
			var cur := opinion(o, nid)
			o.opin[str(nid)] = clampf(cur + (tg - cur) * 0.05 + randf_range(-0.4, 0.4), -100, 100)
		# глава стареет и уходит
		var age: int = game.year - int(o.head.born)
		if randf() < (0.004 if age < 65 else 0.02):
			var old: String = o.head.name
			o.head = _new_head(int(o.seat))
			var msg := "%s: умер %s, глава церкви. Новый глава — %s (%s)." % [o.name, old, o.head.name, HEAD_TRAITS[o.head.trait]]
			sim.add_log(msg, "ruler", [])
			_chron("Новый глава церкви", msg, -1)
			if String(o.head.trait) in ["saintly", "zealot"] and randf() < 0.5:
				_start_event("prophet_head", _org_nation(o), {"org": int(o.id)})
		_org_ai(o)


func _org_ai(o: Dictionary) -> void:
	var f := String(o.faith)
	var turn := int(w["turn"])
	# миссионеры к иноверцам у границ
	if float(o.gold) > 140 and randf() < 0.08:
		var cands: Array = []
		for p in w["provinces"]:
			if p.owner < 0 or float(region_rel(p.id).get(f, 0.0)) > 0.7:
				continue
			for q in p.nb:
				var qo: int = w["provinces"][q].owner
				if qo >= 0 and faith_of(qo) == f:
					cands.append(p)
					break
		if cands.size() > 0:
			var p: Dictionary = cands.pick_random()
			var rr := region_rel(p.id)
			var pol := String(fa(w["nations"][p.owner]).policy) if faith_of(p.owner) != f else "one"
			var amt := 0.04 if pol != "persecute" else 0.01
			rr[f] = float(rr.get(f, 0.0)) + amt
			F.rr[p.id] = _norm(rr)
			o.gold = float(o.gold) - 60
			if p.owner == game.player and faith_of(p.owner) != f:
				sim.event.emit("toast", {"text": "Миссионеры %s проповедуют в области %s." % [o.name, p.name]})
	# к правителям: поддержка, осуждение, отлучение, требования
	for n in w["nations"]:
		if not n.alive or String(n.faith) != f:
			continue
		var nid := int(n.id)
		if int(church_of(nid).get("id", -1)) != int(o.id):
			continue
		var op := opinion(o, nid)
		var a := fa(n)
		if op < 0 and turn - int(o.condemn_turn) > 18 and randf() < 0.15:
			o.condemn_turn = turn
			var t: Dictionary = sim.court.ct(n)
			t.legit = maxf(0, float(t.get("legit", 70)) - 8)
			if n.has("est_bonus"):
				n.est_bonus["clergy"] = clampf(float(n.est_bonus.get("clergy", 0.0)) - 12, -60, 60)
			for v in sim.court.vassals_of(nid):
				if String(v.interest) == "faith":
					v.loy = float(v.loy) - 12
			var msg := "%s осуждает правителя страны %s с амвонов. Набожная знать и духовенство отворачиваются от трона." % [o.name, n.name]
			sim.add_log(msg, "bad", [nid])
			if nid == game.player:
				sim.event.emit("toast", {"text": "Церковь осуждает вас: законность и верность набожных вассалов падают."})
			if op < -40 and not a.excom:
				a.excom = true
				_start_event("church_king", nid, {"org": int(o.id)})
		if turn >= int(o.demand_turn) and op > -40 and op < 45:
			o.demand_turn = turn + randi_range(24, 60)
			var kind: String = ["lands", "gold", "persecute", "monk"].pick_random()
			if kind == "persecute" and String(a.policy) == "persecute":
				kind = "gold"
			if kind == "monk" and a.monk:
				kind = "gold"
			if nid == game.player:
				if not w["pending"].any(func(x): return String(x.type) == "church"):
					w["pending"].append({"type": "church", "from": nid, "org": int(o.id), "kind": kind})
			else:
				answer_church(nid, int(o.id), kind, randf() < 0.45 + op / 200.0)
	# священный поход за святыню
	if float(o.infl) > 40 and float(o.gold) > 250 and int(o.parent) < 0 and not F.crusades.any(func(c): return int(c.org) == int(o.id)) and randf() < 0.02:
		for pid in F.holy.get(f, []):
			var holder: int = w["provinces"][int(pid)].owner
			if holder >= 0 and faith_of(holder) != f and not F.pacts.has("h%d" % holder):
				call_crusade(o, int(pid))
				break


func demand_text(kind: String, o: Dictionary) -> String:
	match kind:
		"lands":
			return "%s требует передать церкви земли одной из ваших областей. Откажете — церковь вас осудит." % o.name
		"gold":
			return "%s требует пожертвовать %d монет на храмы. Откажете — церковь вас осудит." % [o.name, int(_demand_gold())]
		"persecute":
			return "%s требует начать преследование иноверцев. Откажете — церковь вас осудит." % o.name
		"monk":
			return "%s требует, чтобы казна кормила монастыри. Откажете — церковь вас осудит." % o.name
	return ""


func _demand_gold() -> float:
	return 120.0


func answer_church(nid: int, oid: int, kind: String, yes: bool) -> void:
	var o := org(oid)
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	if o.is_empty():
		return
	if not yes:
		o.opin[str(nid)] = opinion(o, nid) - 20
		return
	match kind:
		"lands":
			var dem: Array = sim.court.demesne(nid).filter(func(p): return p.id != n.capital and not o.holdings.has(p.id))
			if dem.is_empty():
				dem = sim.provinces_of(nid).filter(func(p): return p.id != n.capital and not o.holdings.has(p.id))
			if dem.size() > 0:
				grant_lands(nid, dem.pick_random().id)
		"gold":
			var g := minf(_demand_gold(), maxf(0.0, float(n.gold)))
			n.gold = float(n.gold) - g
			o.gold = float(o.gold) + g
			a.donated = float(a.get("donated", 0.0)) + 15
		"persecute":
			set_policy(nid, "persecute")
		"monk":
			a.monk = true
	o.opin[str(nid)] = opinion(o, nid) + 12
	_ver += 1


## Пожертвование церкви
func donate(nid: int) -> bool:
	var n: Dictionary = w["nations"][nid]
	var o := church_of(nid)
	var g := 100.0 * float(n.get("price_lvl", 1.0))
	if o.is_empty() or float(n.gold) < g:
		return false
	n.gold = float(n.gold) - g
	o.gold = float(o.gold) + g
	var a := fa(n)
	a.donated = float(a.get("donated", 0.0)) + 20
	if n.has("est_bonus"):
		n.est_bonus["clergy"] = clampf(float(n.est_bonus.get("clergy", 0.0)) + 6, -60, 60)
	return true


func grant_lands(nid: int, pid: int) -> void:
	var o := church_of(nid)
	if o.is_empty() or o.holdings.has(pid):
		return
	o.holdings.append(pid)
	var n: Dictionary = w["nations"][nid]
	o.opin[str(nid)] = opinion(o, nid) + 18
	if n.has("est_bonus"):
		n.est_bonus["clergy"] = clampf(float(n.est_bonus.get("clergy", 0.0)) + 10, -60, 60)
		n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) - 4, -60, 60)
	sim.add_log("%s передала церкви земли в области %s." % [n.name, w["provinces"][pid].name], "info", [nid])
	_ver += 1


## Отнять церковные земли и ограничить привилегии: казне деньги, церковь в гневе
func seize_lands(nid: int) -> float:
	var n: Dictionary = w["nations"][nid]
	var got := 0.0
	for o in F.orgs.values():
		for pid in o.holdings.duplicate():
			if int(w["provinces"][int(pid)].owner) == nid and int(pid) != int(o.seat):
				o.holdings.erase(pid)
				got += float(w["provinces"][int(pid)].dev) * 30.0
				o.opin[str(nid)] = opinion(o, nid) - 35
		if int(o.get("nat", -1)) == nid or String(o.faith) == String(n.faith):
			var take := minf(float(o.gold) * 0.3, 200.0)
			o.gold = float(o.gold) - take
			got += take
	n.gold = float(n.gold) + got
	var a := fa(n)
	a.seized = float(a.get("seized", 0.0)) + 40
	if n.has("est_bonus"):
		n.est_bonus["clergy"] = clampf(float(n.est_bonus.get("clergy", 0.0)) - 30, -60, 60)
	sim.add_log("%s отняла церковные земли и урезала права духовенства. Казна получила %d монет." % [n.name, int(got)], "bad", [nid])
	_chron("Король против церкви", "%s отняла земли у церкви." % n.name, nid)
	_ver += 1
	return got


func set_monk(nid: int, on: bool) -> void:
	fa(w["nations"][nid]).monk = on
	_ver += 1


## Ставить епископов самому (инвеститура)
func set_invest(nid: int, on: bool) -> void:
	var a := fa(w["nations"][nid])
	a.invest = on
	var o := church_of(nid)
	if on and not o.is_empty():
		o.opin[str(nid)] = opinion(o, nid) - 15
		sim.add_log("%s сама ставит епископов: церковь недовольна." % w["nations"][nid].name, "info", [nid])
	_ver += 1


func concordat_ok(nid: int) -> Dictionary:
	var o := church_of(nid)
	if o.is_empty():
		return {"ok": false, "why": "Нет церкви."}
	if opinion(o, nid) < 20:
		return {"ok": false, "why": "Церковь не верит вам (нужно мнение от +20)."}
	if int(fa(w["nations"][nid]).concordat) > game.year:
		return {"ok": false, "why": "Конкордат уже действует."}
	return {"ok": true}


func concordat(nid: int) -> Dictionary:
	var ok := concordat_ok(nid)
	if not ok.ok:
		return ok
	var a := fa(w["nations"][nid])
	a.concordat = game.year + 20
	a.invest = false
	var o := church_of(nid)
	o.opin[str(nid)] = opinion(o, nid) + 10
	sim.add_log("%s заключила конкордат с церковью (%s) на 20 лет: церковь поддерживает трон, король не вмешивается в её дела." % [w["nations"][nid].name, o.name], "info", [nid])
	_ver += 1
	return {"ok": true}


func repent(nid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var o := church_of(nid)
	var g := 250.0 * float(n.get("price_lvl", 1.0))
	if float(n.gold) < g:
		return {"ok": false, "why": "Нужно %d монет на покаянные дары." % int(g)}
	n.gold = float(n.gold) - g
	o.gold = float(o.gold) + g
	o.opin[str(nid)] = maxf(opinion(o, nid), 0.0) + 25
	fa(n).excom = false
	fa(n).invest = false
	sim.add_log("%s: правитель принёс покаяние церкви. Отлучение снято." % n.name, "info", [nid])
	return {"ok": true}


func set_policy(nid: int, pol: String) -> void:
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	var was := String(a.policy)
	a.policy = pol
	sim.court.ct(n).laws["tolerance"] = pol == "tolerate"
	if pol == "persecute" and was != "persecute":
		sim.add_log("%s начала преследовать иноверцев." % n.name, "bad", [nid])
		_chron("Гонения", "%s начала преследовать иноверцев." % n.name, nid)
		for m in w["nations"]:
			if m.alive and int(m.id) != nid and String(m.faith) != String(n.faith):
				var mf := String(m.faith)
				var share := 0.0
				for p in sim.provinces_of(nid):
					share += float(region_rel(p.id).get(mf, 0.0))
				if share > 0.3:
					sim.add_rel(nid, int(m.id), -15)
	_ver += 1


func set_cpol(nid: int, pol: String) -> void:
	fa(w["nations"][nid]).cpol = pol
	_ver += 1


## Признать народ «своим»: без налоговых и военных потерь, но знать ворчит
func accept_ok(nid: int, cid: int) -> Dictionary:
	var a := fa(w["nations"][nid])
	var cap := 2 + int(sim.court.ct(w["nations"][nid]).get("auth", 2)) / 2
	if a.accepted.size() >= cap:
		return {"ok": false, "why": "Признать можно не больше %d народов." % cap}
	if share_in(nid, cid) < 0.08:
		return {"ok": false, "why": "Этого народа в стране слишком мало."}
	return {"ok": true}


func accept_culture(nid: int, cid: int, on: bool) -> void:
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	if on and not a.accepted.has(cid):
		a.accepted.append(cid)
		if n.has("est_bonus"):
			n.est_bonus["nobles"] = clampf(float(n.est_bonus.get("nobles", 0.0)) - 5, -60, 60)
		sim.add_log("%s признала народ %s равным своему." % [n.name, cul(cid).name], "info", [nid])
	elif not on:
		a.accepted.erase(cid)
		a.accepted.erase(float(cid))
	_ver += 1


func share_in(nid: int, cid: int) -> float:
	var t := 0.0
	var s := 0.0
	for p in sim.provinces_of(nid):
		var wgt := float(p.pop)
		t += wgt
		s += wgt * float(region_cul(p.id).get(str(cid), 0.0))
	return s / t if t > 0 else 0.0


func composition(nid: int, of_rel: bool) -> Array:
	var t := 0.0
	var acc := {}
	for p in sim.provinces_of(nid):
		var wgt := float(p.pop)
		t += wgt
		var d := region_rel(p.id) if of_rel else region_cul(p.id)
		for k in d:
			acc[k] = float(acc.get(k, 0.0)) + float(d[k]) * wgt
	var out: Array = []
	for k in acc:
		out.append([String(k), float(acc[k]) / maxf(1.0, t)])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out


## Сменить государственную веру (реформа)
func convert_ok(nid: int, f: String) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	if String(n.faith) == f:
		return {"ok": false, "why": "Это и так ваша вера."}
	var share := 0.0
	for e in composition(nid, true):
		if e[0] == f:
			share = float(e[1])
	if share < 0.2:
		return {"ok": false, "why": "Этой веры держится меньше пятой части народа (%d%%)." % int(share * 100)}
	if float(n.gold) < 300:
		return {"ok": false, "why": "Нужно 300 монет."}
	return {"ok": true}


func convert_state(nid: int, f: String) -> Dictionary:
	var ok := convert_ok(nid, f)
	if not ok.ok:
		return ok
	var n: Dictionary = w["nations"][nid]
	var old := String(n.faith)
	n.gold = float(n.gold) - 300
	n.faith = f
	n.stability = maxf(0, float(n.stability) - 15)
	var t: Dictionary = sim.court.ct(n)
	t.legit = maxf(0, float(t.get("legit", 70)) - 15)
	if n.has("est_bonus"):
		n.est_bonus["clergy"] = -40.0
	for o in F.orgs.values():
		if String(o.faith) == old:
			o.opin[str(nid)] = opinion(o, nid) - 50
		elif String(o.faith) == f:
			o.opin[str(nid)] = 40.0
	for m in w["nations"]:
		if m.alive and int(m.id) != nid:
			if String(m.faith) == old:
				sim.add_rel(nid, int(m.id), -20)
			elif String(m.faith) == f:
				sim.add_rel(nid, int(m.id), 20)
	sim.add_log("%s сменила веру: была «%s», теперь «%s». Духовенство в смятении." % [n.name, old, f], "ruler", [nid])
	_chron("Смена веры", "%s приняла веру «%s»." % [n.name, f], nid)
	_ver += 1
	return {"ok": true}


## Автокефалия: своя церковь, независимая от общего главы
func autocephaly_ok(nid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var o := church_of(nid)
	if o.is_empty() or String(o.kind) == "community":
		return {"ok": false, "why": "Своя церковь уже есть."}
	if int(o.get("nat", -1)) == nid and int(o.parent) < 0:
		return {"ok": false, "why": "Церковь и так в вашей столице."}
	if int(sim.court.ct(n).get("auth", 2)) < 3:
		return {"ok": false, "why": "Нужна сильная власть короны."}
	return {"ok": true}


func autocephaly(nid: int) -> Dictionary:
	var ok := autocephaly_ok(nid)
	if not ok.ok:
		return ok
	var n: Dictionary = w["nations"][nid]
	for o in F.orgs.values():
		if String(o.faith) == String(n.faith) and int(o.get("nat", -1)) == nid:
			F.orgs.erase(str(int(o.id)))
	var no := _new_org("Церковь " + String(n.base), "community", String(n.faith), n.capital, -1, nid)
	for m in w["nations"]:
		no.opin[str(int(m.id))] = 60.0 if int(m.id) == nid else 0.0
	for o in orgs_of(String(n.faith)):
		if int(o.id) != int(no.id) and int(o.parent) < 0:
			o.opin[str(nid)] = opinion(o, nid) - 40
	sim.add_log("%s провозгласила свою церковь, независимую от общего главы веры." % n.name, "ruler", [nid])
	_chron("Своя церковь", "%s провозгласила самостоятельную церковь." % n.name, nid)
	_ver += 1
	return {"ok": true}


# ---------- Храмы и школы ----------

func temple_cost(nid: int, pid: int) -> float:
	var lvl := int(F.tem[pid]) + 1
	if lvl > 3:
		return -1.0
	var c = TEMPLE_COST[lvl] * float(w["nations"][nid].get("price_lvl", 1.0))
	if has_tech(nid, "vaults"):
		c *= 0.5
	return c


func build_temple(nid: int, pid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var c := temple_cost(nid, pid)
	if c < 0:
		return {"ok": false, "why": "Здесь уже великий храм."}
	if float(n.gold) < c:
		return {"ok": false, "why": "Не хватает монет."}
	n.gold = float(n.gold) - c
	F.tem[pid] = int(F.tem[pid]) + 1
	var o := church_of(nid)
	if not o.is_empty():
		o.opin[str(nid)] = opinion(o, nid) + 4 * int(F.tem[pid])
	sim.add_log("%s построила: %s в области %s." % [n.name, temple_name(String(n.faith), int(F.tem[pid])), w["provinces"][pid].name], "good", [nid])
	_ver += 1
	return {"ok": true}


func build_school(nid: int, pid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var c := SCHOOL_COST * float(n.get("price_lvl", 1.0))
	if int(F.sch[pid]) > 0:
		return {"ok": false, "why": "Школа уже есть."}
	if int(F.tem[pid]) < 1:
		return {"ok": false, "why": "Сначала нужен храм."}
	if float(n.gold) < c:
		return {"ok": false, "why": "Не хватает монет."}
	n.gold = float(n.gold) - c
	F.sch[pid] = 1
	_ver += 1
	return {"ok": true}


# ---------- Священные походы ----------

func call_crusade(o: Dictionary, pid: int) -> void:
	var f := String(o.faith)
	var holder: int = w["provinces"][pid].owner
	var p: Dictionary = w["provinces"][pid]
	# предводитель — сильнейший единоверец рядом
	var best := -1
	var bv := -1.0
	for n in w["nations"]:
		if not n.alive or String(n.faith) != f or opinion(o, int(n.id)) < 20 or not sim.can_declare(int(n.id), holder).ok:
			continue
		var c: Dictionary = w["provinces"][n.capital]
		var v := float(sim.strength(int(n.id))) / (1.0 + Vector2(c.x - p.x, c.y - p.y).length() / 100.0)
		if v > bv:
			bv = v
			best = int(n.id)
	if best < 0:
		return
	if best == game.player:
		w["pending"].append({"type": "crusade", "from": best, "org": int(o.id), "pid": pid})
		return
	_launch_crusade(o, pid, best)


func _launch_crusade(o: Dictionary, pid: int, leader: int) -> void:
	var f := String(o.faith)
	var holder: int = w["provinces"][pid].owner
	sim.declare_war(leader, holder)
	var members: Array = [leader]
	for n in w["nations"]:
		var nid := int(n.id)
		if not n.alive or nid == leader or String(n.faith) != f or opinion(o, nid) < 35 or nid == game.player:
			continue
		if sim.can_declare(nid, holder).ok and (sim.are_neighbors(nid, holder) or randf() < 0.3) and randf() < 0.55:
			sim._start_war(nid, holder)
			members.append(nid)
	# лига единоверцев
	for i in members.size():
		for j in range(i + 1, members.size()):
			sim.add_rel(members[i], members[j], 15)
	o.gold = float(o.gold) - 150
	F.crusades.append({"org": int(o.id), "pid": pid, "members": members, "since": int(w["turn"]), "holder": holder})
	var msg := "%s объявил священный поход за святыню %s! Ведёт %s, с ним %d %s. Защищает святыню %s." % [o.name, w["provinces"][pid].name, w["nations"][leader].name, members.size() - 1, sim.plural(members.size() - 1, "союзник", "союзника", "союзников"), w["nations"][holder].name]
	sim.add_log(msg, "war", members + [holder])
	_chron("Священный поход", msg, leader)
	if holder == game.player:
		sim.event.emit("toast", {"text": "Против вас объявлен священный поход за %s!" % w["provinces"][pid].name})


func _crusades_month() -> void:
	for c in F.crusades.duplicate():
		var o := org(c.org)
		var p: Dictionary = w["provinces"][int(c.pid)]
		var f := String(o.get("faith", ""))
		var months := int(w["turn"]) - int(c.since)
		if faith_of(p.owner) == f:
			F.crusades.erase(c)
			o.infl = minf(100, float(o.infl) + 20)
			for m in c.members:
				var mn: Dictionary = w["nations"][int(m)]
				if mn.alive:
					var t: Dictionary = sim.court.ct(mn)
					t.legit = minf(100, float(t.get("legit", 70)) + 10)
					o.opin[str(int(m))] = opinion(o, int(m)) + 20
			var msg := "Священный поход победил: святыня %s в руках верных (%s)." % [p.name, f]
			sim.add_log(msg, "war", c.members)
			_chron("Победа священного похода", msg, int(c.members[0]))
			continue
		var still := false
		for m in c.members:
			if sim.at_war(int(m), int(c.holder)):
				still = true
		if not still or months > 60:
			F.crusades.erase(c)
			o.infl = maxf(0, float(o.infl) - 15)
			var msg2 := "Священный поход за %s окончился ничем." % p.name
			sim.add_log(msg2, "war", c.members)
			_chron("Поход провалился", msg2, -1)
		else:
			# война разоряет край святыни
			p.pop = maxi(200, int(p.pop * 0.995))


## Война между иноверцами: гарантии единоверцам
func on_war(a: int, b: int) -> void:
	if F.is_empty():
		return
	var fb := faith_of(b)
	if fb == faith_of(a):
		return
	for k in F.pacts.keys():
		var pc: Dictionary = F.pacts[k]
		if String(pc.kind) == "guarantee" and int(pc.to) == b and int(pc.until) > game.year:
			var g := int(pc.by)
			if w["nations"][g].alive and g != a and sim.can_declare(g, a).ok:
				sim._start_war(g, a)
				sim.add_log("%s по гарантии вступается за единоверцев: война со страной %s." % [w["nations"][g].name, w["nations"][a].name], "war", [g, a, b])


# ---------- Дипломатия веры ----------

func pact(a: int, b: int) -> Dictionary:
	return F.pacts.get(sim.key(a, b), {})


func freedom_ok(a: int, b: int) -> Dictionary:
	if faith_of(a) == faith_of(b):
		return {"ok": false, "why": "Вы одной веры."}
	if not pact(a, b).is_empty():
		return {"ok": false, "why": "Договор уже есть."}
	if String(fa(w["nations"][a]).policy) == "persecute" or String(fa(w["nations"][b]).policy) == "persecute":
		return {"ok": false, "why": "Пока одна из стран гонит иноверцев, договора не будет."}
	if sim.rel(a, b) < 10:
		return {"ok": false, "why": "Нужны отношения от +10."}
	if sim.at_war(a, b):
		return {"ok": false, "why": "Идёт война."}
	return {"ok": true}


func freedom_pact(a: int, b: int) -> Dictionary:
	var ok := freedom_ok(a, b)
	if not ok.ok:
		return ok
	F.pacts[sim.key(a, b)] = {"kind": "freedom", "by": a, "to": b, "until": game.year + 25}
	sim.add_rel(a, b, 15)
	sim.add_log("%s и %s подписали договор о свободе веры: единоверцы друг друга живут спокойно, святыни открыты паломникам." % [w["nations"][a].name, w["nations"][b].name], "dip", [a, b])
	_chron("Договор о свободе веры", "%s и %s." % [w["nations"][a].name, w["nations"][b].name], a)
	_ver += 1
	return {"ok": true}


func guarantee(a: int, b: int) -> Dictionary:
	if faith_of(a) != faith_of(b):
		return {"ok": false, "why": "Гарантию дают только единоверцам."}
	F.pacts["g%d|%d" % [a, b]] = {"kind": "guarantee", "by": a, "to": b, "until": game.year + 20}
	sim.add_rel(a, b, 10)
	sim.add_log("%s гарантирует защиту единоверцам из страны %s." % [w["nations"][a].name, w["nations"][b].name], "dip", [a, b])
	return {"ok": true}


func recognize(a: int, oid: int) -> void:
	var n: Dictionary = w["nations"][a]
	var fa_n := fa(n)
	if not fa_n.has("recognize"):
		fa_n.recognize = []
	if fa_n.recognize.has(oid):
		return
	fa_n.recognize.append(oid)
	var o := org(oid)
	for m in w["nations"]:
		if m.alive and String(m.faith) == String(o.faith) and int(m.id) != a:
			sim.add_rel(a, int(m.id), 6)
	var own := church_of(a)
	if not own.is_empty():
		own.opin[str(a)] = opinion(own, a) - 10
	sim.add_log("%s признала %s (%s) главой веры «%s»." % [n.name, o.head.name, o.name, o.faith], "dip", [a])


# ---------- События ----------

func _chron(title: String, text: String, nid: int) -> void:
	F.chron.append({"y": game.year, "m": game.month, "t": title, "x": text, "n": nid})
	if F.chron.size() > 80:
		F.chron.remove_at(0)


func chron_add(title: String, text: String, nid: int) -> void:
	if not F.is_empty():
		_chron(title, text, nid)


func _start_event(kind: String, nid: int, data: Dictionary) -> void:
	if F.events.any(func(e): return String(e.kind) == kind and int(e.nat) == nid):
		return
	var e := {"id": int(F.next_e), "kind": kind, "nat": nid, "stage": 0, "next": int(w["turn"]) + randi_range(4, 9), "data": data, "since": int(w["turn"])}
	F.next_e = int(e.id) + 1
	F.events.append(e)
	_event_step(e, true)


const EV_NAMES := {"schism": "Религиозный раскол", "order": "Новый монашеский орден", "migration": "Переселение народа",
	"trade_crisis": "Торговый кризис", "famine": "Голод", "plague": "Мор", "uprising": "Крестьянская война",
	"prophet": "Проповедник", "prophet_head": "Влиятельный глава церкви", "church_king": "Церковь против короля",
	"renaissance": "Культурное возрождение"}


func event_text(e: Dictionary) -> String:
	return String(e.get("text", EV_NAMES.get(e.kind, "")))


func _events_month() -> void:
	var turn := int(w["turn"])
	for e in F.events.duplicate():
		if turn >= int(e.next):
			e.stage = int(e.stage) + 1
			_event_step(e, false)
		if String(e.kind) == "plague":
			_plague_tick(e)
	# новые события из положения мира
	for n in w["nations"]:
		if not n.alive or (turn + int(n.id)) % 3 != 0:
			continue
		var nid := int(n.id)
		var a := fa(n)
		var em: Dictionary = n.get("eco_m", {})
		var food := float(em.get("cover", {}).get("food", 1.0))
		if food < 0.75 and randf() < 0.25:
			_start_event("famine", nid, {})
		if sim.estate_loy01(n, "peasants") < -0.65 and randf() < 0.12:
			_start_event("uprising", nid, {})
		if float(a.lit) > 30 and float(n.stability) > 60 and int(sim.bld_count(nid).get("university", 0)) > 0 and randf() < 0.01:
			_start_event("renaissance", nid, {})
		if float(a.church) > 45 and int(sim.bld_count(nid).get("monastery", 0)) >= 2 and randf() < 0.004:
			_start_event("order", nid, {})
		if randf() < 0.003:
			_start_event("prophet", nid, {})
		if float(a.church) < 10 and not sim.court.has_trait(sim.court.ruler_of(nid), "pious") and randf() < 0.02:
			_start_event("church_king", nid, {"org": int(church_of(nid).get("id", -1))})
		if randf() < 0.0012 or (bool(n.get("bankrupt", false)) and randf() < 0.05):
			_start_event("trade_crisis", nid, {})
	# мор: редко, чаще после войн
	if F.events.filter(func(e): return String(e.kind) == "plague").is_empty() and randf() < 0.004 + w["wars"].size() * 0.001:
		var p: Dictionary = w["provinces"].filter(func(q): return q.owner >= 0).pick_random()
		_start_event("plague", p.owner, {"pid": p.id})
	# раскол: большая вера, богатая или слабая церковь
	if int(F.schisms) < 2 and randf() < 0.004:
		for o in F.orgs.values():
			if int(o.parent) >= 0 or String(o.kind) == "order":
				continue
			var foll: Array = w["nations"].filter(func(m): return m.alive and String(m.faith) == String(o.faith))
			if foll.size() >= 3 and (float(o.gold) > 900 or float(o.infl) < 45 or String(o.head.trait) == "greedy"):
				var host: Dictionary = foll.pick_random()
				_start_event("schism", int(host.id), {"org": int(o.id)})
				break
	# переселения от разорения
	for p in w["provinces"]:
		if p.owner >= 0 and float(w["subs"][p.city].get("ruin", 0.0)) > 0.8 and randf() < 0.02:
			_start_event("migration", p.owner, {"pid": p.id})
			break


func _event_step(e: Dictionary, first: bool) -> void:
	var nid := int(e.nat)
	var n: Dictionary = w["nations"][nid] if nid >= 0 else {}
	var st := int(e.stage)
	var d: Dictionary = e.data
	var nm: String = n.get("name", "")
	var txt := ""
	var done := false
	match String(e.kind):
		"famine":
			if st == 0:
				txt = "%s: неурожай, хлеба не хватает. Люди голодают." % nm
			elif st <= 3:
				var mo := int(sim.bld_count(nid).get("monastery", 0))
				var k := 0.03 * (0.5 if mo >= 2 or fa(n).monk else 1.0) * (0.6 if has_tech(nid, "medicine") else 1.0)
				var worst: Array = sim.provinces_of(nid)
				worst.sort_custom(func(a, b): return a.pop > b.pop)
				for p in worst.slice(0, 3):
					p.pop = maxi(200, int(p.pop * (1.0 - k)))
				if n.has("est_bonus"):
					n.est_bonus["peasants"] = clampf(float(n.est_bonus.get("peasants", 0.0)) - 5, -60, 60)
				txt = "%s: голод продолжается%s." % [nm, ", монастыри кормят бедных" if mo >= 2 or fa(n).monk else ", люди бегут из деревень"]
				if st == 2 and worst.size() > 0:
					_start_event("migration", nid, {"pid": worst[0].id})
			else:
				txt = "%s: голод отступил." % nm
				done = true
		"plague":
			if st == 0:
				var p0: Dictionary = w["provinces"][int(d.pid)]
				F.plague[str(int(d.pid))] = 1
				txt = "Мор! В области %s (%s) люди умирают тысячами." % [p0.name, nm]
			elif st < 4:
				txt = "Мор расходится по соседним землям: болеют уже %d %s." % [F.plague.size(), sim.plural(F.plague.size(), "область", "области", "областей")]
			else:
				F.plague.clear()
				txt = "Мор утих. Земли опустели, но жизнь возвращается."
				done = true
		"migration":
			var p1: Dictionary = w["provinces"][int(d.pid)]
			if st == 0:
				txt = "Из разорённой области %s уходят беженцы." % p1.name
			else:
				var dest: Array = p1.nb.map(func(q): return w["provinces"][q]).filter(func(q): return q.owner >= 0)
				if dest.size() > 0:
					var q: Dictionary = dest.pick_random()
					var moved := int(p1.pop * 0.08)
					p1.pop = maxi(200, p1.pop - moved)
					q.pop += moved
					var ck := top_of(region_cul(p1.id))
					var rc := region_cul(q.id)
					rc[ck] = float(rc.get(ck, 0.0)) + 0.08
					F.rc[q.id] = _norm(rc)
					var fk := top_of(region_rel(p1.id))
					var rr := region_rel(q.id)
					rr[fk] = float(rr.get(fk, 0.0)) + 0.06
					F.rr[q.id] = _norm(rr)
					txt = "Беженцы из области %s осели в области %s: там теперь живут и %s." % [p1.name, q.name, cul(int(ck)).get("name", "чужаки")]
				done = true
		"trade_crisis":
			if st == 0:
				var g: String = ["cloth", "wine", "tools", "spices", "wool"].pick_random()
				if Buildings.GOODS.has(g):
					w["shocks"].append({"g": g, "d": 0.6, "s": 1.0, "left": 10, "text": "Торговый кризис: купцы разорены, спрос упал."})
				fa(n).crisis_until = int(w["turn"]) + 12
				if n.has("est_bonus"):
					n.est_bonus["merchants"] = clampf(float(n.est_bonus.get("merchants", 0.0)) - 15, -60, 60)
				txt = "%s: торговый кризис — лопнули торговые дома, купцы разорены, склады стоят." % nm
			else:
				txt = "%s: торговля понемногу оживает после кризиса." % nm
				done = true
		"uprising":
			if st == 0:
				var own: Array = sim.provinces_of(nid).filter(func(p): return p.id != n.capital and not p.get("revolt"))
				own.shuffle()
				var lead: String = sim.court._rebel_name(n)
				for p in own.slice(0, mini(3, own.size())):
					p.revolt = {"estate": "peasants", "units": maxi(2, int(p.dev * 1.5)), "months": 0, "leader": lead}
				txt = "%s: крестьянская война! Вожак %s поднял деревни сразу в нескольких областях." % [nm, lead]
			else:
				txt = "%s: крестьянская война утихает." % nm
				done = true
		"renaissance":
			if st == 0:
				var c := cul(fa(n).primary)
				c.dev = minf(100, float(c.get("dev", 20)) + 15)
				n.stability = minf(100, float(n.stability) + 5)
				if n.has("est_bonus"):
					n.est_bonus["scholars"] = clampf(float(n.est_bonus.get("scholars", 0.0)) + 15, -60, 60)
				var dy: Dictionary = sim.court.dyn(sim.court.ruler_of(nid).get("dyn", -1))
				if not dy.is_empty():
					dy.prestige = int(dy.get("prestige", 0)) + 15
				fa(n).tech = float(fa(n).tech) + 60
				txt = "%s: культурное возрождение! Поэты, зодчие и учёные прославляют народ %s." % [nm, c.get("name", "")]
				for m in w["nations"]:
					if m.alive and int(m.id) != nid and String(m.get("culture", "")) == String(n.get("culture", "")):
						sim.add_rel(nid, int(m.id), 5)
			done = st >= 1
		"order":
			var f := String(n.faith)
			var head := church_of(nid)
			var on: String = ["Орден", "Братство", "Обитель"].pick_random() + " " + ["Святого Света", "Тихой Молитвы", "Странноприимцев", "Книжников", "Белого Камня", "Милосердия"].pick_random()
			var oo := _new_org(on, "order", f, n.capital, int(head.get("id", -1)), nid)
			for m in w["nations"]:
				oo.opin[str(int(m.id))] = 40.0 if int(m.id) == nid else (20.0 if String(m.faith) == f else -10.0)
			fa(n).tech = float(fa(n).tech) + 20
			txt = "%s: основан новый монашеский орден — %s. Монахи учат грамоте и лечат бедных." % [nm, on]
			done = true
		"prophet", "prophet_head":
			var pn: String = d.get("pname", sim.court._given(n, randf() < 0.2) if not n.is_empty() else sim.person())
			d.pname = pn
			if st == 0:
				txt = "%s: появился проповедник %s. Толпы слушают его на площадях." % [nm, pn] if String(e.kind) == "prophet" else "Новый глава церкви — истинный %s. Вера крепнет." % ("ревнитель" if String(org(d.get("org", -1)).get("head", {}).get("trait", "")) == "zealot" else "праведник")
			else:
				if String(e.kind) == "prophet" and randf() < 0.35 and int(F.schisms) < 2:
					txt = "%s: проповедник %s обличает богатство церкви. Его учение расходится." % [nm, pn]
					e.kind = "schism"
					d.org = int(church_of(nid).get("id", -1))
					e.stage = 0
					e.next = int(w["turn"]) + randi_range(6, 10)
					_chron(EV_NAMES.schism, txt, nid)
					sim.add_log(txt, "event", [nid] if nid >= 0 else [])
					return
				var o := church_of(nid) if nid >= 0 else org(d.get("org", -1))
				if not o.is_empty():
					o.infl = minf(100, float(o.infl) + 10)
				for p in sim.provinces_of(nid):
					var rr2 := region_rel(p.id)
					_shift(rr2, String(n.get("faith", "")), 0.05)
				if not n.is_empty():
					n.stability = minf(100, float(n.stability) + 3)
				txt = "%s: проповедник %s укрепил веру народа. Иноверцы обращаются." % [nm, pn] if String(e.kind) == "prophet" else "Слово нового главы церкви разошлось далеко: вера крепнет повсюду."
				done = true
		"church_king":
			var o2 := org(d.get("org", -1))
			if o2.is_empty():
				done = true
			elif st == 0:
				txt = "%s: %s обличает правителя. Церковь и трон в ссоре." % [nm, o2.name]
			elif st == 1:
				if opinion(o2, nid) > 10:
					txt = "%s: правитель и церковь примирились." % nm
					done = true
				else:
					fa(n).excom = true
					txt = "%s: интердикт! %s отлучил правителя, храмы закрыты, колокола молчат. Народ ропщет." % [nm, o2.name]
					if nid == game.player:
						sim.event.emit("toast", {"text": "Вас отлучили от церкви! Покайтесь или отнимите церковные земли (вкладка «Церковь»)."})
					elif randf() < 0.4 and int(sim.court.ct(n).get("auth", 2)) >= 3:
						seize_lands(nid)
					elif float(n.gold) > 400:
						repent(nid)
			else:
				if fa(n).excom:
					if n.has("est_bonus"):
						n.est_bonus["peasants"] = clampf(float(n.est_bonus.get("peasants", 0.0)) - 8, -60, 60)
					if randf() < 0.5:
						var own2: Array = sim.provinces_of(nid).filter(func(p): return p.id != n.capital and not p.get("revolt"))
						if own2.size() > 0:
							var p2: Dictionary = own2.pick_random()
							p2.revolt = {"estate": "clergy", "units": maxi(2, int(p2.dev * 1.3)), "months": 0, "leader": "отец " + sim.court._given(n, false)}
					txt = "%s: церковь зовёт народ к неповиновению отлучённому правителю." % nm
				else:
					txt = "%s: ссора церкви и трона позади." % nm
				done = true
		"schism":
			var o3 := org(d.get("org", -1))
			if o3.is_empty():
				done = true
			elif st == 0:
				var pn2: String = d.get("pname", sim.court._given(n, false))
				d.pname = pn2
				txt = "%s: проповедник %s обличает %s и зовёт к очищению веры." % [nm, pn2, o3.name]
			elif st == 1:
				var nf := ""
				for cand in ["Чистая вера", "Путь Обновления", "Вера по совести", "Учение Странников", "Новый Свет"]:
					if not F.rels.has(cand) and not RELIGIONS.has(cand):
						nf = cand
						break
				if nf == "":
					nf = "Учение %d года" % game.year
				d.nf = nf
				var R := rel_info(String(o3.faith)).duplicate(true)
				R.org = "Община: " + nf
				R.kind = "community"
				R.head = "Старейшина общины"
				var cc := rel_color(String(o3.faith)).lerp(Color(randf(), randf(), randf()), 0.45)
				R.color = "#" + cc.to_html(false)
				R.note = "Обновлённое учение: без пышной церкви и десятины, вера по совести. Откололось от «%s» в %d году." % [o3.faith, game.year]
				R.trad = ["monastic", "merchant"]
				F.rels[nf] = R
				F.schisms = int(F.schisms) + 1
				for p in sim.provinces_of(nid).slice(0, 4):
					var rr3 := region_rel(p.id)
					rr3[nf] = float(rr3.get(nf, 0.0)) + randf_range(0.15, 0.35)
					F.rr[p.id] = _norm(rr3)
					for q in p.nb:
						if randf() < 0.3:
							var rq := region_rel(q)
							rq[nf] = float(rq.get(nf, 0.0)) + 0.08
							F.rr[q] = _norm(rq)
				var no := _new_org("Община: " + nf, "community", nf, n.capital, -1, nid)
				for m in w["nations"]:
					no.opin[str(int(m.id))] = 20.0
				txt = "Раскол! Последователи проповедника %s отделились от веры «%s» и назвали своё учение «%s»." % [String(d.get("pname", "")), o3.faith, nf]
				o3.infl = maxf(0, float(o3.infl) - 15)
			else:
				var nf2 := String(d.get("nf", ""))
				var r3: Dictionary = sim.court.ruler_of(nid)
				if nf2 != "" and opinion(o3, nid) < 30 and not sim.court.has_trait(r3, "pious") and nid != game.player and randf() < 0.6:
					var share := 0.0
					for ce in composition(nid, true):
						if ce[0] == nf2:
							share = float(ce[1])
					if share >= 0.1:
						n.gold = float(n.gold) + 300
						convert_state(nid, nf2)
						txt = "%s перешла в новую веру «%s»: правитель забрал у старой церкви богатства." % [nm, nf2]
				if txt == "":
					txt = "Новое учение «%s» живёт рядом со старой верой. Споры не утихают." % nf2
				done = true
	if txt != "":
		e.text = txt
		var important := String(e.kind) in ["schism", "plague", "uprising", "church_king", "renaissance", "order"] or first
		sim.add_log(txt, "event", [nid] if nid >= 0 else [])
		_chron(EV_NAMES.get(e.kind, "Событие"), txt, nid)
		if nid == game.player and important:
			sim.event.emit("toast", {"text": txt})
	if done:
		F.events.erase(e)
	else:
		e.next = int(w["turn"]) + randi_range(3, 7)


func _plague_tick(e: Dictionary) -> void:
	var newp := {}
	for k in F.plague.keys():
		var p: Dictionary = w["provinces"][int(k)]
		var o: int = p.owner
		var k2 := 0.025
		if o >= 0:
			if has_tech(o, "medicine"):
				k2 *= 0.6
			if int(sim.bld_count(o).get("monastery", 0)) >= 3:
				k2 *= 0.8
			w["nations"][o].stability = maxf(0, float(w["nations"][o].stability) - 0.15)
		p.pop = maxi(200, int(p.pop * (1.0 - k2)))
		for q in p.nb:
			if randf() < 0.12 and F.plague.size() + newp.size() < 18:
				newp[str(int(q))] = 1
	for k in newp:
		F.plague[k] = 1


# ---------- Год ----------

func _year() -> void:
	# вера и дипломатия: единоверцы ближе, иноверцы дальше; гонения злят
	for a in w["nations"]:
		for b in w["nations"]:
			if a.id >= b.id or not a.alive or not b.alive:
				continue
			var fa_ := String(a.faith)
			var fb := String(b.faith)
			if fa_ == fb:
				sim.add_rel(a.id, b.id, 2)
			elif rel_info(fa_).family != rel_info(fb).family:
				sim.add_rel(a.id, b.id, -1)
			if String(a.get("culture", "")) == String(b.get("culture", "")):
				sim.add_rel(a.id, b.id, 1)
			# святыни в чужих руках
			for pid in F.holy.get(fa_, []):
				if int(w["provinces"][int(pid)].owner) == int(b.id) and fb != fa_:
					sim.add_rel(a.id, b.id, -3)
			for pid in F.holy.get(fb, []):
				if int(w["provinces"][int(pid)].owner) == int(a.id) and fb != fa_:
					sim.add_rel(a.id, b.id, -3)
	# престиж от храмов и святынь
	for n in w["nations"]:
		if not n.alive:
			continue
		var pr := 0
		for p in sim.provinces_of(int(n.id)):
			pr += int(F.tem[p.id])
			if is_holy(p.id) == String(n.faith):
				pr += 5
		var dy: Dictionary = sim.court.dyn(sim.court.ruler_of(int(n.id)).get("dyn", -1))
		if not dy.is_empty():
			dy.prestige = int(dy.get("prestige", 0)) + pr / 4
		fa(n).prestige = pr
	# споры глав церквей одной семьи
	var heads: Array = F.orgs.values().filter(func(o): return int(o.parent) < 0 and String(o.kind) != "order")
	for i in heads.size():
		for j in range(i + 1, heads.size()):
			var x: Dictionary = heads[i]
			var y: Dictionary = heads[j]
			var k := "%d|%d" % [mini(int(x.id), int(y.id)), maxi(int(x.id), int(y.id))]
			var cur := float(F.orel.get(k, 0.0 if rel_info(String(x.faith)).family == rel_info(String(y.faith)).family else -20.0))
			if randf() < 0.012:
				var good: bool = String(x.head.trait) in ["reformer", "saintly"] and String(y.head.trait) in ["reformer", "saintly", "politician"]
				cur += 25.0 if good else -25.0
				var msg := ("%s и %s собрали собор примирения: их паства стала ближе." if good else "%s и %s предали друг друга анафеме: их паства в обиде.") % [x.name, y.name]
				sim.add_log(msg, "info", [])
				_chron("Собор" if good else "Анафема", msg, -1)
				for a in w["nations"]:
					for b in w["nations"]:
						if a.alive and b.alive and a.id < b.id and ((String(a.faith) == String(x.faith) and String(b.faith) == String(y.faith)) or (String(a.faith) == String(y.faith) and String(b.faith) == String(x.faith))):
							sim.add_rel(a.id, b.id, 6 if good else -6)
			F.orel[k] = clampf(cur * 0.95, -100, 100)


# ---------- ИИ страны ----------

func _ai_faith(n: Dictionary) -> void:
	var nid := int(n.id)
	var a := fa(n)
	var unity := float(a.unity)
	var o := church_of(nid)
	var op := opinion(o, nid)
	# политика веры
	var want := "one"
	if n.gov == "theocracy" and unity > 0.75:
		want = "persecute"
	elif unity < 0.65 or String(n.get("strategy", "")) == "merchant":
		want = "tolerate"
	if want != String(a.policy) and randf() < 0.3:
		set_policy(nid, want)
	# народы
	var cw := "natural"
	var rev: int = sim.provinces_of(nid).filter(func(p): return p.get("revolt")).size()
	if rev >= 2:
		cw = "preserve"
	elif String(n.get("strategy", "")) == "conqueror" and float(n.stability) > 60:
		cw = "forced"
	if cw != String(a.cpol) and randf() < 0.3:
		set_cpol(nid, cw)
	for e in composition(nid, false):
		if e[1] > 0.22 and not accepted(nid, int(e[0])) and accept_ok(nid, int(e[0])).ok and randf() < 0.3:
			accept_culture(nid, int(e[0]), true)
			break
	# церковь
	if a.excom and float(n.gold) > 400 and randf() < 0.5:
		repent(nid)
	elif op < 15 and float(n.gold) > 500 and randf() < 0.5:
		donate(nid)
	if not a.monk and float(n.gold) > 900 and randf() < 0.2:
		set_monk(nid, true)
	elif a.monk and float(n.gold) < 100:
		set_monk(nid, false)
	if op > 25 and concordat_ok(nid).ok and randf() < 0.1:
		concordat(nid)
	# образование
	var lvl := 0
	if float(n.gold) > 2500:
		lvl = 3
	elif float(n.gold) > 1200:
		lvl = 2
	elif float(n.gold) > 500:
		lvl = 1
	if lvl != int(a.edu):
		set_edu(nid, lvl)
	# храмы и школы
	if float(n.gold) > 700 and randf() < 0.5:
		var own: Array = sim.provinces_of(nid)
		own.sort_custom(func(x, y): return x.dev > y.dev)
		for p in own:
			if int(F.tem[p.id]) < 2 and temple_cost(nid, p.id) > 0 and float(n.gold) > temple_cost(nid, p.id) + 500:
				build_temple(nid, p.id)
				break
			if int(F.tem[p.id]) >= 1 and int(F.sch[p.id]) == 0 and float(n.gold) > 800:
				build_school(nid, p.id)
				break
	# вера в дипломатии
	if randf() < 0.15:
		for m in w["nations"]:
			if not m.alive or int(m.id) == nid or int(m.id) == game.player or not sim.are_neighbors(nid, int(m.id)):
				continue
			if String(m.faith) != String(n.faith) and freedom_ok(nid, int(m.id)).ok and sim.rel(nid, int(m.id)) > 25:
				freedom_pact(nid, int(m.id))
				break
			if String(m.faith) == String(n.faith) and sim.strength(int(m.id)) < sim.strength(nid) * 0.5 and not F.pacts.has("g%d|%d" % [nid, int(m.id)]) and sim.rel(nid, int(m.id)) > 30:
				guarantee(nid, int(m.id))
				break


# ---------- Связь с хозяйством ----------

func _mults(nid: int) -> Array:
	if F.is_empty() or nid < 0 or nid >= w["nations"].size():
		return [1.0, 1.0, 1.0, 1.0]
	var e: Array = _cache.get(nid, [])
	if e.size() == 6 and int(e[0]) == int(w["turn"]) and int(e[1]) == _ver:
		return [e[2], e[3], e[4], e[5]]
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	var tot := 0.0
	var tax := 0.0
	var mp := 0.0
	var tol: bool = String(a.policy) == "tolerate"
	for p in sim.provinces_of(nid):
		var wgt := float(p.dev) + 1.0
		tot += wgt
		var al := alien_share(p.id)
		var inf := infidel_share(p.id)
		var fr := 0.5 if tol else 1.0
		tax += wgt * (1.0 - 0.2 * al - 0.15 * inf * fr)
		mp += wgt * (1.0 - 0.3 * al)
	var tm := tax / tot if tot > 0 else 1.0
	var mm := mp / tot if tot > 0 else 1.0
	tm *= 1.0 + float(a.lit) * 0.0012
	for t in [["three_field", 0.03], ["mills", 0.03], ["bookkeeping", 0.04], ["banking", 0.03]]:
		if a.techs.has(t[0]):
			tm *= 1.0 + float(t[1])
	if has_trad(nid, "tithe"):
		tm *= 1.04
	if a.excom:
		tm *= 0.92
	var am := 1.0
	if a.techs.has("crossbow"):
		am *= 1.04
	if a.techs.has("plate"):
		am *= 1.05
	if has_trad(nid, "holy_war"):
		am *= 1.04
	if has_trad(nid, "warrior"):
		mm *= 1.08
	var trm := 1.0
	if a.techs.has("compass"):
		trm *= 1.06
	if a.techs.has("banking"):
		trm *= 1.06
	if has_trad(nid, "merchant"):
		trm *= 1.05
	if int(a.get("crisis_until", 0)) > int(w["turn"]):
		trm *= 0.8
	var r := [tm, am, mm, trm]
	_cache[nid] = [int(w["turn"]), _ver, r[0], r[1], r[2], r[3]]
	return r


func tax_mult(nid: int) -> float:
	return _mults(nid)[0]


func army_mult(nid: int) -> float:
	return _mults(nid)[1]


func mp_mult(nid: int) -> float:
	return _mults(nid)[2]


func trade_mult(nid: int) -> float:
	return _mults(nid)[3]


## Паломники и храмовая торговля, в год
func income(nid: int) -> float:
	if F.is_empty():
		return 0.0
	var n: Dictionary = w["nations"][nid]
	var s := 0.0
	var f := String(n.faith)
	var tol: bool = String(fa(n).policy) == "tolerate"
	for p in sim.provinces_of(nid):
		s += float(F.tem[p.id]) * 3.0
		var hf := is_holy(p.id)
		if hf != "":
			if hf == f:
				s += 30.0
			elif tol or _has_freedom_with_faith(nid, hf):
				s += 15.0
	if has_trad(nid, "pilgrim"):
		s *= 1.6
	if fa(n).excom:
		s *= 0.5
	return s


func _has_freedom_with_faith(nid: int, f: String) -> bool:
	for k in F.pacts:
		var pc: Dictionary = F.pacts[k]
		if String(pc.kind) == "freedom" and (int(pc.by) == nid or int(pc.to) == nid):
			var other := int(pc.to) if int(pc.by) == nid else int(pc.by)
			if faith_of(other) == f:
				return true
	return false


func upkeep(nid: int) -> float:
	if F.is_empty():
		return 0.0
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	var s = EDU_COST[int(a.edu)]
	if a.monk:
		s += 20.0 + int(sim.bld_count(nid).get("monastery", 0)) * 4.0
	for p in sim.provinces_of(nid):
		s += float(F.tem[p.id]) * 1.0 + float(F.sch[p.id]) * 3.0
	return s * float(n.get("price_lvl", 1.0))


func estate_parts(nid: int, k: String) -> Array:
	if F.is_empty():
		return []
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	var out: Array = []
	match k:
		"clergy":
			var op := float(a.church)
			if absf(op) > 10:
				out.append(["Церковь о правителе", int(op * 0.25)])
			if a.excom:
				out.append(["Отлучение", -25])
			if a.monk:
				out.append(["Казна кормит монастыри", 10])
			if a.invest:
				out.append(["Король ставит епископов", -10])
			var u := float(a.unity)
			if u < 0.7:
				out.append(["Много иноверцев", -int((0.7 - u) * 40)])
		"peasants":
			if a.excom:
				out.append(["Храмы закрыты", -8])
			if String(a.cpol) == "forced" and float(_avg_alien(nid)) > 0.2:
				out.append(["Насаждение чужих обычаев", -8])
			if has_trad(nid, "tithe"):
				out.append(["Десятина", -4])
		"scholars":
			if int(a.edu) > 0:
				out.append(["Казна платит школам", int(a.edu) * 5])
			if float(a.lit) > 30:
				out.append(["Грамотный народ", 5])
		"merchants":
			if int(a.get("crisis_until", 0)) > int(w["turn"]):
				out.append(["Торговый кризис", -15])
			if String(a.policy) == "tolerate":
				out.append(["Веротерпимость: торгуют со всеми", 5])
	return out


func _avg_alien(nid: int) -> float:
	var t := 0.0
	var s := 0.0
	for p in sim.provinces_of(nid):
		t += 1.0
		s += alien_share(p.id)
	return s / t if t > 0 else 0.0


# ---------- Новые страны ----------

func on_spawn(nid: int) -> void:
	if F.is_empty():
		return
	var n: Dictionary = w["nations"][nid]
	var a := fa(n)
	a.primary = _majority_culture(nid)
	_chron("Новое государство", "Возникла страна %s." % n.name, nid)
	for o in F.orgs.values():
		o.opin[str(nid)] = 20.0 if String(o.faith) == String(n.get("faith", "")) else -10.0


# ---------- Сохранение ----------

func to_save() -> Dictionary:
	return F


func apply_save(sv: Dictionary) -> void:
	if sv.is_empty():
		init_all()
		return
	F = sv
	w["faith"] = F
	for k in ["next_o", "next_c", "next_e", "schisms"]:
		F[k] = int(F.get(k, 1))
	for k in ["events", "chron", "crusades", "rc", "rr", "tem", "sch"]:
		if not F.has(k):
			F[k] = []
	for k in ["rels", "orgs", "cul", "pacts", "holy", "orel", "plague"]:
		if not F.has(k):
			F[k] = {}
	F.tem = F.tem.map(func(x): return int(x))
	F.sch = F.sch.map(func(x): return int(x))
	for f in F.holy:
		F.holy[f] = F.holy[f].map(func(x): return int(x))
	for o in F.orgs.values():
		for k in ["id", "seat", "parent", "nat", "founded", "demand_turn", "condemn_turn"]:
			o[k] = int(o.get(k, -1))
		o.holdings = o.holdings.map(func(x): return int(x))
		o.head.born = int(o.head.born)
	for c in F.cul.values():
		c.id = int(c.id)
		c.nat = int(c.nat)
	for e in F.events:
		e.id = int(e.id)
		e.nat = int(e.nat)
		e.stage = int(e.stage)
		e.next = int(e.next)
	for c in F.crusades:
		c.org = int(c.org)
		c.pid = int(c.pid)
		c.holder = int(c.holder)
		c.since = int(c.since)
		c.members = c.members.map(func(x): return int(x))
	for k in F.pacts:
		var pc: Dictionary = F.pacts[k]
		pc.by = int(pc.by)
		pc.to = int(pc.to)
		pc.until = int(pc.until)
	for n in w["nations"]:
		var a := fa(n)
		a.primary = int(a.get("primary", -1))
		a.edu = int(a.get("edu", 0))
		a.concordat = int(a.get("concordat", 0))
		a.crisis_until = int(a.get("crisis_until", 0))
		a.accepted = a.get("accepted", []).map(func(x): return int(x))
		if a.has("recognize"):
			a.recognize = a.recognize.map(func(x): return int(x))
	while F.tem.size() < w["provinces"].size():
		F.tem.append(0)
		F.sch.append(0)
		F.rc.append({})
		F.rr.append({})
	_ver += 1
