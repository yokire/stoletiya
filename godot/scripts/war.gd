class_name War
extends RefCounted
## Военное дело: рода войск и состав армий, полководцы (люди двора), мораль, опыт и снабжение,
## тактики, бои с учётом местности, погоды и сильных и слабых сторон родов войск, подробные
## отчёты о битвах, осады с осадными машинами и сдачей городов, набор по «составу набора».
## Плюс ИИ войны: соперники, траты казны на войско, союзы против сильнейших.
## Число воинов армии по-прежнему в a.units; состав a.regs подстраивается под это число.

const UNITS := {
	"militia": {"name": "Ополчение", "short": "опол.", "cost": 0.6, "upkeep": 0.6, "atk": 0.7, "def": 0.8, "kind": "spear", "cls": "inf", "note": "дёшево, но слабо"},
	"spear": {"name": "Копейщики", "short": "коп.", "cost": 0.9, "upkeep": 0.9, "atk": 0.9, "def": 1.2, "kind": "spear", "cls": "inf", "note": "держат строй, бьют конницу"},
	"sword": {"name": "Мечники", "short": "меч.", "cost": 1.2, "upkeep": 1.1, "atk": 1.3, "def": 1.1, "kind": "sword", "cls": "inf", "need": "iron", "note": "сильная пехота, нужно железо"},
	"archer": {"name": "Лучники", "short": "луч.", "cost": 1.0, "upkeep": 1.0, "atk": 1.1, "def": 0.7, "kind": "bow", "cls": "rng", "note": "бьют издали, боятся конницы"},
	"xbow": {"name": "Арбалетчики", "short": "арб.", "cost": 1.3, "upkeep": 1.1, "atk": 1.3, "def": 0.9, "kind": "xbow", "cls": "rng", "need": "iron", "note": "пробивают латы, хороши на стенах"},
	"lcav": {"name": "Лёгкая конница", "short": "л.кон.", "cost": 1.5, "upkeep": 1.4, "atk": 1.2, "def": 0.8, "kind": "horse", "cls": "cav", "need": "horses", "note": "быстрая, рубит стрелков, гонит бегущих"},
	"hcav": {"name": "Рыцари", "short": "рыц.", "cost": 2.2, "upkeep": 2.0, "atk": 1.9, "def": 1.4, "kind": "horse", "cls": "cav", "need": "horses", "need2": "iron", "note": "страшный удар, но вязнут на копьях"},
	"eng": {"name": "Инженеры", "short": "инж.", "cost": 1.4, "upkeep": 1.2, "atk": 0.4, "def": 0.6, "kind": "sword", "cls": "inf", "note": "строят осадные машины втрое быстрее"},
}
const ORDER := ["militia", "spear", "sword", "archer", "xbow", "lcav", "hcav", "eng"]

## Кто кого бьёт: множитель силы рода против доли рода у врага
const COUNTER := {
	"spear": {"lcav": 0.5, "hcav": 0.7},
	"sword": {"spear": 0.2, "militia": 0.3},
	"archer": {"spear": 0.2, "sword": 0.15, "militia": 0.3, "lcav": -0.3, "hcav": -0.3},
	"xbow": {"hcav": 0.6, "sword": 0.2},
	"lcav": {"archer": 0.6, "xbow": 0.4, "militia": 0.3, "spear": -0.4},
	"hcav": {"sword": 0.3, "militia": 0.5, "archer": 0.4, "spear": -0.5},
	"militia": {},
	"eng": {},
}

## Состав набора: доли родов войск при найме
const DOCTRINES := {
	"balanced": {"name": "Сбалансированный", "mix": {"spear": 0.3, "sword": 0.2, "archer": 0.25, "militia": 0.15, "lcav": 0.1}},
	"infantry": {"name": "Пехота", "mix": {"spear": 0.4, "sword": 0.35, "archer": 0.15, "militia": 0.1}},
	"ranged": {"name": "Стрелки", "mix": {"spear": 0.3, "archer": 0.35, "xbow": 0.25, "militia": 0.1}},
	"cavalry": {"name": "Конница", "mix": {"lcav": 0.45, "hcav": 0.15, "archer": 0.25, "spear": 0.15}},
	"knights": {"name": "Рыцарское войско", "mix": {"hcav": 0.25, "sword": 0.3, "spear": 0.25, "xbow": 0.2}},
	"levy": {"name": "Ополчение", "mix": {"militia": 0.6, "spear": 0.25, "archer": 0.15}},
	"siege": {"name": "Осадное войско", "mix": {"spear": 0.3, "sword": 0.2, "xbow": 0.2, "eng": 0.2, "militia": 0.1}},
}

const STANCES := {
	"balanced": {"name": "Обычный строй", "note": "без особых плюсов и минусов"},
	"aggressive": {"name": "Натиск", "note": "сильнее в нападении (+15%), слабее в обороне (−10%)"},
	"defensive": {"name": "Оборона", "note": "крепче в обороне (+20%), слабее в нападении (−15%)"},
	"skirmish": {"name": "Перестрелка", "note": "стрелки сильнее, потери меньше на треть"},
	"ambush": {"name": "Засада", "note": "в лесу, холмах и тумане +30% к обороне"},
}

const EQUIP := {
	"ram": {"name": "Таран", "days": 10, "walls": 0.6, "note": "ломает ворота"},
	"tower": {"name": "Осадная башня", "days": 18, "walls": 0.8, "note": "воины прямо на стены"},
	"catapult": {"name": "Катапульта", "days": 25, "walls": 1.0, "note": "рушит стены издали"},
	"trebuchet": {"name": "Требушет", "days": 40, "walls": 1.6, "note": "сносит любые стены"},
}

const WEATHER := {"clear": "ясно", "rain": "дождь", "snow": "снег", "fog": "туман", "heat": "зной"}
const TERRAIN_RU := {"plains": "равнина", "forest": "лес", "hills": "холмы", "mountains": "горы", "desert": "пустыня",
	"steppe": "степь", "tundra": "тундра", "taiga": "тайга", "jungle": "джунгли", "swamp": "болото"}
const ROUGH := ["forest", "hills", "mountains", "taiga", "jungle", "swamp"]
const OPEN := ["plains", "steppe", "desert", "tundra"]

var sim
var w: Dictionary
var game
var D: Dictionary


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


func init_all() -> void:
	D = {"sieges": {}, "reports": [], "rivals": {}, "battles": [], "sea": []}
	w["war"] = D
	for n in w["nations"]:
		mil(n)
	for a in w["armies"]:
		comp(a)
	_init_fleets()
	# карта моря считается при загрузке, а не посреди игры (иначе рывок в первом морском бою)
	_ocean()


## У приморских стран с начала есть небольшой флот: по полтора корабля на приморский город
func _init_fleets() -> void:
	if D.get("fleets", false):
		return
	D.fleets = true
	for n in w["nations"]:
		if not n.alive:
			continue
		var k := 0
		for p in sim.provinces_of(n.id):
			if w["subs"][p.city].get("coast", false):
				k += 1
		if k > 0:
			if not n.has("stock"):
				n.stock = {}
			n.stock.ships = float(n.stock.get("ships", 0.0)) + k * 1.5


func mil(n: Dictionary) -> Dictionary:
	if not n.has("mil"):
		var cu: String = n.get("culture", "west")
		var doc := "balanced"
		if cu == "steppe":
			doc = "cavalry"
		elif cu in ["west", "north"] and n.gov == "monarchy":
			doc = "knights"
		elif n.gov == "tribes":
			doc = "levy" if cu == "jungle" else "infantry"
		elif n.gov == "republic":
			doc = "ranged"
		n.mil = {"doc": doc}
	return n.mil


# ---------- Состав ----------

## Доли набора страны с учётом того, чего нет: без коней конница — копейщики, без железа — ополчение
func doc_mix(nid: int) -> Dictionary:
	if nid < 0:
		return {"militia": 0.6, "spear": 0.25, "archer": 0.15}
	var n: Dictionary = w["nations"][nid]
	var mix: Dictionary = DOCTRINES[String(mil(n).doc)].mix.duplicate()
	var out := {}
	for k in mix:
		var kk: String = _subst(nid, k)
		out[kk] = float(out.get(kk, 0.0)) + float(mix[k])
	return out


## Чем заменить род войск, если для него нет коней или железа
func _subst(nid: int, k: String) -> String:
	var horses: bool = sim.has_res(nid, "horses")
	var iron: bool = sim.has_res(nid, "iron")
	match k:
		"hcav":
			if horses and iron:
				return k
			return "lcav" if horses else ("sword" if iron else "spear")
		"lcav":
			return k if horses else "spear"
		"sword":
			return k if iron else "spear"
		"xbow":
			return k if iron else "archer"
	return k


## Цена набора в долях обычного отряда
func doc_cost(nid: int) -> float:
	if nid < 0:
		return 1.0
	var m := doc_mix(nid)
	var c := 0.0
	for k in m:
		c += float(m[k]) * float(UNITS[k].cost)
	return c


func doc_upkeep(nid: int) -> float:
	var m := doc_mix(nid)
	var c := 0.0
	for k in m:
		c += float(m[k]) * float(UNITS[k].upkeep)
	return c


## Состав армии, подогнанный под число воинов
func comp(a: Dictionary) -> Dictionary:
	if not a.has("regs") or typeof(a.regs) != TYPE_DICTIONARY:
		a.regs = {}
	for k in ["morale", "exp", "supply"]:
		if not a.has(k):
			a[k] = {"morale": 80.0, "exp": 0.0, "supply": 100.0}[k]
	if not a.has("gen"):
		a.gen = -1
	if not a.has("stance"):
		a.stance = "balanced"
	if not a.has("siege"):
		a.siege = -1
	var r: Dictionary = a.regs
	var tot := 0.0
	for k in r:
		tot += float(r[k])
	var u := float(a.units)
	if absf(tot - u) < 0.01:
		return r
	if tot > u and tot > 0:
		var f := u / tot
		for k in r.keys():
			r[k] = float(r[k]) * f
			if float(r[k]) < 0.05:
				r.erase(k)
	else:
		var add := u - tot
		var m := doc_mix(int(a.owner))
		for k in m:
			r[k] = float(r.get(k, 0.0)) + add * float(m[k])
	return r


func share(a: Dictionary, cls: String) -> float:
	var r := comp(a)
	var s := 0.0
	for k in r:
		if String(UNITS[k].cls) == cls:
			s += float(r[k])
	return s / maxf(0.001, float(a.units))


func kind_share(a: Dictionary, k: String) -> float:
	return float(comp(a).get(k, 0.0)) / maxf(0.001, float(a.units))


func main_kind(a: Dictionary) -> String:
	var r := comp(a)
	var best := "spear"
	var bv := -1.0
	for k in r:
		if float(r[k]) > bv:
			bv = float(r[k])
			best = k
	if best == "hcav":
		return "knight"
	return String(UNITS[best].kind)


func describe(a: Dictionary) -> String:
	var r := comp(a)
	var parts: Array = []
	for k in ORDER:
		if float(r.get(k, 0.0)) >= 0.5:
			parts.append("%s %d" % [UNITS[k].short, int(round(float(r[k])))])
	if parts.is_empty() and int(a.units) > 0:
		var best := ""
		var bv := -1.0
		for k in r:
			if float(r[k]) > bv:
				bv = float(r[k])
				best = k
		if best != "":
			parts.append("%s %d" % [UNITS[best].short, int(a.units)])
	return ", ".join(parts)


func merge_into(main: Dictionary, b: Dictionary) -> void:
	var r := comp(main)
	var rb := comp(b)
	for k in rb:
		r[k] = float(r.get(k, 0.0)) + float(rb[k])
	var tot := float(main.units) + float(b.units)
	main.morale = (float(main.morale) * float(main.units) + float(b.morale) * float(b.units)) / maxf(1.0, tot)
	main.exp = (float(main.exp) * float(main.units) + float(b.exp) * float(b.units)) / maxf(1.0, tot)
	main.supply = minf(float(main.supply), float(b.supply))
	if int(main.get("siege", -1)) < 0:
		main.siege = int(b.get("siege", -1))
	if int(main.gen) < 0 and int(b.get("gen", -1)) >= 0:
		main.gen = b.gen


## Отделить один род войск в свою армию
func split_kind(a: Dictionary, k: String) -> Dictionary:
	var r := comp(a)
	var n := int(floor(float(r.get(k, 0.0))))
	if n < 1 or n >= int(a.units):
		return {}
	r[k] = float(r[k]) - n
	if float(r[k]) < 0.05:
		r.erase(k)
	a.units = int(a.units) - n
	var b := {"id": w["next_army"], "owner": a.owner, "units": n, "at": a.at, "path": [], "prog": 0.0, "edge": 0.0,
		"regs": {k: float(n)}, "morale": a.morale, "exp": a.exp, "supply": a.supply, "gen": -1, "stance": a.stance, "siege": -1}
	w["next_army"] += 1
	w["armies"].append(b)
	return b


## Передать тысячу воинов рода k из армии a в армию b (на одном месте)
func transfer(a: Dictionary, b: Dictionary, k: String) -> bool:
	if a.at != b.at:
		return false
	var r := comp(a)
	if float(r.get(k, 0.0)) < 1.0 or int(a.units) <= 1:
		return false
	r[k] = float(r[k]) - 1.0
	if float(r[k]) < 0.05:
		r.erase(k)
	a.units = int(a.units) - 1
	var rb := comp(b)
	rb[k] = float(rb.get(k, 0.0)) + 1.0
	b.units = int(b.units) + 1
	return true


# ---------- Полководцы ----------

func general(a: Dictionary) -> Dictionary:
	var g := int(a.get("gen", -1))
	if g < 0:
		return {}
	var c: Dictionary = sim.court.ch(g)
	if c.is_empty() or not c.alive:
		a.gen = -1
		return {}
	return c


func gen_skill(c: Dictionary) -> float:
	if c.is_empty():
		return 0.0
	return float(sim.court.skill(c, "mil")) + float(c.get("glevel", 0)) * 1.5


func gen_rank(c: Dictionary) -> String:
	var lv := int(c.get("glevel", 0))
	return ["Воевода", "Полководец", "Маршал", "Великий полководец"][clampi(lv / 2, 0, 3)]


func commanding(cid: int) -> Dictionary:
	for a in w["armies"]:
		if int(a.get("gen", -1)) == cid:
			return a
	return {}


## Кого можно поставить во главе армии: родня, вассалы, советники, придворные
func gen_candidates(nid: int) -> Array:
	var cr = sim.court
	var out: Array = []
	for c in cr.C.chars.values():
		if not c.alive or int(c.nat) != nid or cr.age(c) < 16:
			continue
		var role := String(c.get("role", ""))
		if role == "general" or (not c.get("female", false) and role != "ruler" and cr.age(c) <= 65):
			out.append(c)
	var rl: Dictionary = cr.ruler_of(nid)
	if not rl.is_empty() and cr.age(rl) >= 16:
		out.append(rl)
	out.sort_custom(func(x, y): return gen_skill(x) > gen_skill(y))
	return out.slice(0, 12)


func gen_cost(nid: int) -> float:
	return 90.0 * float(w["nations"][nid].get("price_lvl", 1.0))


## Нанять опытного полководца со стороны
func hire_general(nid: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var c := gen_cost(nid)
	if float(n.gold) < c:
		return {"ok": false, "why": "Не хватает монет."}
	n.gold = float(n.gold) - c
	var cr = sim.court
	var ch: Dictionary = cr.new_char(n, false, game.year - randi_range(30, 50), cr.new_dyn(n))
	ch.role = "general"
	ch.mil = randi_range(11, 17)
	ch.glevel = randi_range(0, 2)
	if not ch.traits.has("brave") and randf() < 0.5:
		ch.traits.append("brave")
	cr.bio(ch, "нанят%s полководцем" % ["а" if ch.female else ""])
	return {"ok": true, "c": ch}


func assign(a: Dictionary, cid: int) -> void:
	for b in w["armies"]:
		if int(b.get("gen", -1)) == cid:
			b.gen = -1
	a.gen = cid
	if cid >= 0:
		var c: Dictionary = sim.court.ch(cid)
		sim.court.bio(c, "принял%s командование войском" % ["а" if c.get("female", false) else ""])


# ---------- Сила в бою ----------

func _counter(r: Dictionary, units: float, enemy: Dictionary, eunits: float) -> float:
	var s := 0.0
	for k in r:
		var share_k := float(r[k]) / maxf(0.001, units)
		var c := 1.0
		for e in COUNTER[k]:
			c += float(COUNTER[k][e]) * float(enemy.get(e, 0.0)) / maxf(0.001, eunits)
		s += share_k * maxf(0.3, c)
	return s


func _quality(r: Dictionary, units: float, attacking: bool) -> float:
	var s := 0.0
	for k in r:
		s += float(r[k]) / maxf(0.001, units) * float(UNITS[k].atk if attacking else UNITS[k].def)
	return s


## Множитель силы армии a против врага с составом er/eu. Возвращает [множитель, причины]
func power(a: Dictionary, er: Dictionary, eu: float, terrain: String, weather: String, attacking: bool) -> Array:
	var r := comp(a)
	var u := float(a.units)
	var why: Array = []
	var m := _quality(r, u, attacking) / 1.02
	m *= _counter(r, u, er, eu)
	# местность
	var cav := share(a, "cav")
	var rng := share(a, "rng")
	if terrain in ROUGH and cav > 0.05:
		m *= 1.0 - 0.35 * cav
		why.append("конница вязнет на местности")
	elif terrain in OPEN and cav > 0.05:
		m *= 1.0 + 0.2 * cav
		why.append("простор для конницы")
	if terrain == "hills" and rng > 0.1:
		m *= 1.0 + 0.15 * rng
	match weather:
		"rain":
			m *= 1.0 - 0.35 * rng
		"snow":
			m *= (1.0 - 0.3 * cav) * (0.9 if attacking else 1.0)
		"heat":
			m *= 1.0 - 0.15 * kind_share(a, "hcav") - 0.1 * kind_share(a, "sword")
	# мораль, опыт, снабжение
	var mo := float(a.morale)
	m *= 0.55 + 0.45 * mo / 100.0
	if mo < 40:
		why.append("низкий дух")
	m *= 1.0 + float(a.exp) / 100.0 * 0.3
	var sp := float(a.supply)
	if sp < 30:
		m *= 0.7 + sp / 100.0
		why.append("голодное войско")
	# полководец
	var g := general(a)
	if not g.is_empty():
		var gs := gen_skill(g)
		m *= 1.0 + (gs - 8.0) * 0.025
		if sim.court.has_trait(g, "brave") and attacking:
			m *= 1.05
		if sim.court.has_trait(g, "craven"):
			m *= 0.93
		if gs >= 14:
			why.append("искусный полководец")
	else:
		m *= 0.92
	# тактика
	match String(a.stance):
		"aggressive":
			m *= 1.15 if attacking else 0.9
		"defensive":
			m *= 0.85 if attacking else 1.2
		"skirmish":
			m *= 1.0 + 0.3 * rng
		"ambush":
			if not attacking and (terrain in ROUGH or weather == "fog"):
				m *= 1.3
				why.append("засада")
	return [clampf(m, 0.25, 3.0), why]


func roll_weather() -> String:
	var mo: int = game.month
	if mo in [11, 0, 1]:
		return ["snow", "snow", "clear", "fog"].pick_random()
	if mo in [5, 6, 7]:
		return ["clear", "clear", "heat", "rain"].pick_random()
	return ["clear", "clear", "rain", "fog"].pick_random()


## Бой в поле: заменяет прежний расчёт сил; возвращает [сила атакующего, сила защитника, данные для отчёта]
func battle_powers(a: Dictionary, f: Dictionary, terrain: String) -> Array:
	var wt := roll_weather()
	for x in [a, f]:
		if int(x.owner) != game.player:
			x.stance = _ai_stance(x, x == a)
	var ra := comp(a)
	var rf := comp(f)
	var pa := power(a, rf, float(f.units), terrain, wt, true)
	var pf := power(f, ra, float(a.units), terrain, wt, false)
	return [pa[0], pf[0], {"weather": wt, "why_a": pa[1], "why_f": pf[1],
		"comp_a": describe(a), "comp_f": describe(f), "ua": int(a.units), "uf": int(f.units)}]


func after_battle(a: Dictionary, f: Dictionary, won: bool, info: Dictionary, where: String, terrain: String) -> void:
	var win: Dictionary = a if won else f
	var los: Dictionary = f if won else a
	var alive_w: bool = w["armies"].has(win)
	var alive_l: bool = w["armies"].has(los)
	if alive_w:
		win.morale = minf(100.0, float(win.morale) + 6.0)
		win.exp = minf(100.0, float(win.exp) + 6.0)
	if alive_l:
		los.morale = maxf(5.0, float(los.morale) - 25.0)
		los.exp = minf(100.0, float(los.exp) + 2.0)
		# лёгкая конница добивает бегущих
		if alive_w and share(win, "cav") > 0.15:
			los.units = maxi(1, int(round(float(los.units) * (1.0 - 0.12 * share(win, "cav")))))
	# стрелки в перестрелке теряют меньше
	var notes: Array = []
	for arr in [info.why_a, info.why_f]:
		for x in arr:
			if not notes.has(x):
				notes.append(x)
	var gw := general(win) if alive_w else {}
	var gl := general(los) if alive_l else {}
	var gw_name: String = sim.court.full_name(gw) if not gw.is_empty() else ""
	var gl_name: String = sim.court.full_name(gl) if not gl.is_empty() else ""
	if not gw.is_empty():
		gw.gexp = float(gw.get("gexp", 0.0)) + 10.0
		gw.wins = int(gw.get("wins", 0)) + 1
		_level_up(gw)
	if not gl.is_empty():
		gl.gexp = float(gl.get("gexp", 0.0)) + 4.0
		gl.losses = int(gl.get("losses", 0)) + 1
		if randf() < 0.08:
			sim.court.kill(gl, "пал%s в битве у %s" % ["а" if gl.get("female", false) else "", where])
			notes.append("полководец %s пал" % gl_name)
	var rep := {"y": game.year, "m": game.month, "where": where, "terrain": terrain, "weather": WEATHER[info.weather],
		"att": int(a.owner), "def": int(f.owner), "won": int(win.owner),
		"ua": int(info.ua), "uf": int(info.uf), "la": int(info.get("la", int(info.ua) - (int(a.units) if w["armies"].has(a) else 0))),
		"lf": int(info.get("lf", int(info.uf) - (int(f.units) if w["armies"].has(f) else 0))), "hours": int(info.get("hours", 0)),
		"ca": info.comp_a, "cf": info.comp_f, "ga": gw_name if won else gl_name, "gf": gl_name if won else gw_name,
		"sa": STANCES[String(a.stance)].name, "sf": STANCES[String(f.stance)].name, "notes": notes, "kind": "field"}
	_report(rep)


func _level_up(c: Dictionary) -> void:
	var lv := int(c.get("glevel", 0))
	if float(c.get("gexp", 0.0)) >= 25.0 * (lv + 1):
		c.gexp = 0.0
		c.glevel = lv + 1
		if randf() < 0.5:
			c.mil = int(c.get("mil", 5)) + 1
		sim.court.bio(c, "стал%s %s" % ["а" if c.get("female", false) else "", gen_rank(c).to_lower()])


func _report(rep: Dictionary) -> void:
	D.reports.append(rep)
	if D.reports.size() > 40:
		D.reports.remove_at(0)
	if int(rep.att) == game.player or int(rep.def) == game.player:
		sim.event.emit("battle_report", {"i": D.reports.size() - 1})


# ---------- Сражения во времени ----------
## Бой идёт часами: каждый час стороны теряют людей и дух, к бою подходят подкрепления.
## Кто первым дрогнет (дух ниже 20) или потеряет войско — проиграл. Полоса над боем — шансы сторон.

func battle_at(sid: int) -> Dictionary:
	for b in D.get("battles", []):
		if int(b.sub) == sid:
			return b
	return {}


func battle_of(a: Dictionary) -> Dictionary:
	var bid := int(a.get("battle", -1))
	if bid < 0:
		return {}
	for b in D.get("battles", []):
		if int(b.id) == bid:
			return b
	a.battle = -1
	return {}


func _side_armies(b: Dictionary, side: String) -> Array:
	var out: Array = []
	for aid in b[side]:
		var a: Dictionary = sim.army_by_id(int(aid))
		if not a.is_empty():
			out.append(a)
	return out


func side_units(b: Dictionary, side: String) -> int:
	var s := 0
	for a in _side_armies(b, side):
		s += int(a.units)
	return s


func start_battle(a: Dictionary, foes: Array, p: Dictionary) -> void:
	if not D.has("battles"):
		D.battles = []
	var sid: int = a.at
	var bp: Array = battle_powers(a, foes[0], String(p.terrain))
	var b := {"id": int(D.get("next_b", 1)), "sub": sid, "pid": int(p.id), "att": [int(a.id)], "def": [],
		"ao": int(a.owner), "do": int(foes[0].owner), "hours": 0, "pa": float(bp[0]), "pf": float(bp[1]), "info": bp[2],
		"acc_a": 0.0, "acc_d": 0.0, "ma": float(a.get("morale", 80.0)), "md": float(foes[0].get("morale", 80.0)),
		"lake": a.get("via_lake", false), "chance": 50.0, "sa": int(a.units), "sd": 0, "from": int(a.get("prev", sid))}
	D.next_b = int(b.id) + 1
	for f in foes:
		b.def.append(int(f.id))
		b.sd = int(b.sd) + int(f.units)
	b.maxh = clampi(10 + int((int(b.sa) + int(b.sd)) * 0.5), 10, 60)
	for x in _side_armies(b, "att") + _side_armies(b, "def"):
		x.battle = int(b.id)
		x.path = []
		x.prog = 0.0
	_update_chance(b)
	D.battles.append(b)
	sim.event.emit("battle_start", {"sub": sid, "mine": int(b.ao) == game.player or int(b.do) == game.player})
	if int(b.ao) == game.player or int(b.do) == game.player:
		sim.event.emit("toast", {"text": "Началась битва у %s." % w["subs"][sid].name})


## Войско подошло к идущему бою: встаёт на свою сторону
func join_battle(a: Dictionary, b: Dictionary) -> bool:
	var side := ""
	if int(a.owner) == int(b.ao) or sim.allied(int(a.owner), int(b.ao)) and sim.at_war(int(a.owner), int(b.do)):
		side = "att"
	elif int(a.owner) == int(b.do) or sim.allied(int(a.owner), int(b.do)) and sim.at_war(int(a.owner), int(b.ao)):
		side = "def"
	elif sim.at_war(int(a.owner), int(b.do)):
		side = "att"
	elif sim.at_war(int(a.owner), int(b.ao)):
		side = "def"
	if side == "":
		return false
	b[side].append(int(a.id))
	a.battle = int(b.id)
	a.path = []
	a.prog = 0.0
	if int(a.owner) == game.player:
		sim.event.emit("toast", {"text": "Подкрепление вступило в битву у %s." % w["subs"][int(b.sub)].name})
	return true


func _power(b: Dictionary, side: String) -> float:
	var arm := _side_armies(b, side)
	if arm.is_empty():
		return 0.0
	var p: Dictionary = w["provinces"][int(b.pid)]
	var s := 0.0
	for a in arm:
		s += float(a.units) * sim.army_bonus(int(a.owner))
	var mor := float(b.ma if side == "att" else b.md)
	s *= 0.45 + 0.55 * clampf(mor, 0.0, 100.0) / 100.0
	if side == "att":
		s *= float(b.pa) * (0.6 if b.get("lake", false) else 1.0)
	else:
		s *= float(b.pf) * (1.0 + float(sim.TERRAIN_DEF[p.terrain]) * 0.5)
	return s


func _update_chance(b: Dictionary) -> void:
	var pa := pow(maxf(0.01, _power(b, "att")), 1.6)
	var pd := pow(maxf(0.01, _power(b, "def")), 1.6)
	b.chance = 100.0 * pa / (pa + pd)


func _take_losses(b: Dictionary, side: String, acc_key: String) -> int:
	var lost := 0
	while float(b[acc_key]) >= 1.0:
		var arm := _side_armies(b, side)
		if arm.is_empty():
			b[acc_key] = 0.0
			break
		arm.sort_custom(func(x, y): return int(x.units) > int(y.units))
		var a: Dictionary = arm[0]
		a.units = int(a.units) - 1
		comp(a)
		lost += 1
		b[acc_key] = float(b[acc_key]) - 1.0
		if int(a.units) <= 0:
			w["armies"].erase(a)
	return lost


func battles_hour() -> void:
	if not D.has("battles") or D.battles.is_empty():
		return
	for b in D.battles.duplicate():
		var pa := _power(b, "att")
		var pd := _power(b, "def")
		if pa <= 0.0 or pd <= 0.0:
			_end_battle(b, pa > 0.0)
			continue
		b.hours = int(b.hours) + 1
		var ua := float(side_units(b, "att"))
		var ud := float(side_units(b, "def"))
		var hit_d := pa * 0.04 * randf_range(0.8, 1.2)
		var hit_a := pd * 0.04 * randf_range(0.8, 1.2)
		b.acc_a = float(b.acc_a) + hit_a
		b.acc_d = float(b.acc_d) + hit_d
		var la := _take_losses(b, "att", "acc_a")
		var ld := _take_losses(b, "def", "acc_d")
		b.la = int(b.get("la", 0)) + la
		b.ld = int(b.get("ld", 0)) + ld
		# дух падает от потерь и от того, что враг давит
		b.ma = float(b.ma) - hit_a / maxf(1.0, ua) * 55.0 - (1.6 if pd > pa else 0.4)
		b.md = float(b.md) - hit_d / maxf(1.0, ud) * 55.0 - (1.6 if pa > pd else 0.4)
		_update_chance(b)
		if side_units(b, "att") <= 0 or side_units(b, "def") <= 0 or float(b.ma) < 20.0 or float(b.md) < 20.0 or int(b.hours) >= int(b.maxh):
			var att_won: bool
			if side_units(b, "def") <= 0 or float(b.md) < 20.0:
				att_won = true
			elif side_units(b, "att") <= 0 or float(b.ma) < 20.0:
				att_won = false
			else:
				att_won = _power(b, "att") > _power(b, "def")
			_end_battle(b, att_won)


## Войско уходит из боя: теряет людей и дух
func withdraw(a: Dictionary) -> void:
	var b := battle_of(a)
	a.battle = -1
	if b.is_empty():
		return
	b.att.erase(int(a.id))
	b.def.erase(int(a.id))
	a.units = maxi(1, int(round(float(a.units) * 0.9)))
	a.morale = maxf(5.0, float(a.get("morale", 50.0)) - 20.0)
	comp(a)
	if b.att.is_empty() or b.def.is_empty():
		_end_battle(b, b.def.is_empty())


func _end_battle(b: Dictionary, att_won: bool) -> void:
	D.battles.erase(b)
	var sid := int(b.sub)
	var p: Dictionary = w["provinces"][int(b.pid)]
	var att := _side_armies(b, "att")
	var dfn := _side_armies(b, "def")
	for x in att + dfn:
		x.battle = -1
	var winners: Array = att if att_won else dfn
	var losers: Array = dfn if att_won else att
	var wo := int(b.ao) if att_won else int(b.do)
	var lo := int(b.do) if att_won else int(b.ao)
	# дух сторон переходит в войска
	for x in att:
		x.morale = clampf(float(b.ma), 5.0, 100.0)
	for x in dfn:
		x.morale = clampf(float(b.md), 5.0, 100.0)
	var where: String = w["subs"][sid].name
	var info: Dictionary = b.info.duplicate()
	info.ua = int(b.sa)
	info.uf = int(b.sd)
	info.la = int(b.get("la", 0))
	info.lf = int(b.get("ld", 0))
	info.hours = int(b.hours)
	var lead_a: Dictionary = att[0] if att.size() > 0 else {"owner": b.ao, "units": 0, "stance": "balanced", "morale": 0, "exp": 0, "gen": -1, "id": -1}
	var lead_d: Dictionary = dfn[0] if dfn.size() > 0 else {"owner": b.do, "units": 0, "stance": "balanced", "morale": 0, "exp": 0, "gen": -1, "id": -1}
	after_battle(lead_a, lead_d, att_won, info, where, String(p.terrain))
	sim._gear_loss(int(b.ao), int(info.la))
	sim._gear_loss(int(b.do), int(info.lf))
	sim.add_log("Битва у %s длилась %d ч. Победитель: %s. Проигравший: %s." % [where, int(b.hours), w["nations"][wo].name, w["nations"][lo].name], "war", [wo, lo])
	sim._war_point(wo, lo, 2 + mini(4, int(info.la + info.lf) / 10))
	sim._strain(lo, wo, p)
	sim.occup.hurt(p, {"farms": 0.06, "roads": 0.04})
	# проигравшие бегут; атакующие — туда, откуда пришли
	for x in losers:
		if not w["armies"].has(x):
			continue
		if not att_won:
			x.at = int(b.get("from", x.at))
		sim._defeat(x, int(x.at), b.get("lake", false), randf_range(0.15, 0.3))
	sim.event.emit("battle", {"sub": sid, "mine": wo == game.player or lo == game.player, "won_by": wo})
	# победивший нападавший идёт дальше: занимает поселение или идёт на приступ
	if att_won:
		for x in winners:
			if w["armies"].has(x) and int(x.at) == sid:
				sim._arrive(x, sid)
				break


## Обзор для карты: [поз., шансы нападающего, часы, войска сторон]
func battles() -> Array:
	return D.get("battles", [])


# ---------- Морские сражения ----------
## Флоты враждующих стран встречаются у берегов. Корабли — запас «ships» в казне страны.

func sea_battles() -> Array:
	return D.get("sea", [])


func naval_month() -> void:
	if not D.has("sea"):
		D.sea = []
	for k in w["wars"].keys():
		var pr: PackedStringArray = k.split("|")
		var a := int(pr[0])
		var b := int(pr[1])
		if not w["nations"][a].alive or not w["nations"][b].alive:
			continue
		var sa: float = sim.navy(a)
		var sb: float = sim.navy(b)
		if sa < 3.0 or sb < 3.0 or randf() > 0.3:
			continue
		if D.sea.any(func(x): return (int(x.a) == a and int(x.b) == b) or (int(x.a) == b and int(x.b) == a)):
			continue
		var spot := _sea_spot(a, b)
		if spot.x < 0:
			continue
		var near_name := _near_name
		var att := a if randf() < 0.5 else b
		var dfn := b if att == a else a
		var s := {"id": int(D.get("next_b", 1)), "x": spot.x, "y": spot.y, "a": att, "b": dfn, "hours": 0, "maxh": 18 + randi_range(0, 12),
			"ka": minf(sim.navy(att), 40.0), "kb": minf(sim.navy(dfn), 40.0), "chance": 50.0, "la": 0.0, "lb": 0.0}
		s.ka0 = s.ka
		s.kb0 = s.kb
		s.near = near_name
		D.next_b = int(s.id) + 1
		D.sea.append(s)
		_sea_chance(s)
		if att == game.player or dfn == game.player:
			sim.event.emit("toast", {"text": "Морское сражение: флот страны %s встретил флот страны %s." % [w["nations"][att].base, w["nations"][dfn].base]})


func _ship_power(nid: int, k: float) -> float:
	var bc: Dictionary = sim.bld_count(nid)
	return k * (1.0 + 0.05 * int(bc.get("war_port", 0)) + 0.03 * int(bc.get("shipyard", 0))) * (0.9 + 0.2 * float(sim.has_res(nid, "wood")))


func _sea_chance(s: Dictionary) -> void:
	var pa := pow(maxf(0.01, _ship_power(int(s.a), float(s.ka))), 1.6)
	var pb := pow(maxf(0.01, _ship_power(int(s.b), float(s.kb))), 1.6)
	s.chance = 100.0 * pa / (pa + pb)


func sea_hour() -> void:
	if not D.has("sea") or D.sea.is_empty():
		return
	for s in D.sea.duplicate():
		s.hours = int(s.hours) + 1
		var pa := _ship_power(int(s.a), float(s.ka))
		var pb := _ship_power(int(s.b), float(s.kb))
		var hb := pa * 0.05 * randf_range(0.7, 1.3)
		var ha := pb * 0.05 * randf_range(0.7, 1.3)
		s.ka = maxf(0.0, float(s.ka) - ha)
		s.kb = maxf(0.0, float(s.kb) - hb)
		s.la = float(s.la) + ha
		s.lb = float(s.lb) + hb
		_sea_chance(s)
		var done: bool = float(s.ka) < float(s.ka0) * 0.45 or float(s.kb) < float(s.kb0) * 0.45 or int(s.hours) >= int(s.maxh)
		if not done:
			continue
		D.sea.erase(s)
		var a_won := pa > pb
		var wo := int(s.a) if a_won else int(s.b)
		var lo := int(s.b) if a_won else int(s.a)
		for side in [["a", "la"], ["b", "lb"]]:
			var st: Dictionary = w["nations"][int(s[side[0]])].stock
			st.ships = maxf(0.0, float(st.get("ships", 0.0)) - float(s[side[1]]))
		sim._war_point(wo, lo, 4)
		var near: String = String(s.get("near", ""))
		sim.add_log("Морское сражение%s: победил флот страны %s, потоплено кораблей %d и %d." % [(" у " + near) if near != "" else "", w["nations"][wo].name, int(s.la), int(s.lb)], "war", [wo, lo])
		_report({"y": game.year, "m": game.month, "where": "море" + ((" у " + near) if near != "" else ""), "terrain": "sea", "weather": "—",
			"att": int(s.a), "def": int(s.b), "won": wo, "ua": int(s.ka0), "uf": int(s.kb0), "la": int(s.la), "lf": int(s.lb),
			"ca": "кораблей %d" % int(s.ka0), "cf": "кораблей %d" % int(s.kb0), "ga": "", "gf": "", "sa": "абордаж", "sf": "абордаж",
			"notes": ["морская победа: +4 очка войны"], "kind": "sea", "hours": int(s.hours)})


var _near_name := ""
var _ocean_set := {}


## Клетки открытого моря (связанные с краем карты), чтобы флоты не бились на озёрах
func _ocean() -> Dictionary:
	if not _ocean_set.is_empty():
		return _ocean_set
	var W: int = w["W"]
	var H: int = w["H"]
	var po: PackedInt32Array = w["prov_of"]
	var st: Array[int] = []
	for x in W:
		for y in [0, H - 1]:
			var i: int = y * W + x
			if po[i] < 0 and not _ocean_set.has(i):
				_ocean_set[i] = true
				st.append(i)
	for y in H:
		for x in [0, W - 1]:
			var i: int = y * W + x
			if po[i] < 0 and not _ocean_set.has(i):
				_ocean_set[i] = true
				st.append(i)
	while not st.is_empty():
		var i: int = st.pop_back()
		var x: int = i % W
		for j in [i - 1 if x > 0 else -1, i + 1 if x < W - 1 else -1, i - W, i + W]:
			if j >= 0 and j < W * H and po[j] < 0 and not _ocean_set.has(j):
				_ocean_set[j] = true
				st.append(j)
	return _ocean_set


## Точка на воде у берега одной из стран: рядом с приморским городом
func _sea_spot(a: int, b: int) -> Vector2i:
	var W: int = w["W"]
	var H: int = w["H"]
	var po: PackedInt32Array = w["prov_of"]
	var cands: Array = []
	for nid in [b, a]:
		for p in sim.provinces_of(nid):
			var sb: Dictionary = w["subs"][p.city]
			if sb.get("coast", false):
				cands.append(sb)
	if cands.is_empty():
		return Vector2i(-1, -1)
	var sb0: Dictionary = cands.pick_random()
	_near_name = String(sb0.name)
	for r in range(6, 15):
		for t in 16:
			var ang := TAU * t / 16.0
			var x := int(sb0.x + cos(ang) * r)
			var y := int(sb0.y + sin(ang) * r)
			if x < 0 or y < 0 or x >= W or y >= H:
				continue
			if po[y * W + x] < 0 and _ocean().has(y * W + x):
				var ok := true
				for dy in [-3, 0, 3]:
					for dx in [-4, 0, 4]:
						var xx := clampi(x + dx, 0, W - 1)
						var yy := clampi(y + dy, 0, H - 1)
						if po[yy * W + xx] >= 0:
							ok = false
				if ok:
					return Vector2i(x, y)
	return Vector2i(-1, -1)


# ---------- Осады ----------

func siege_of(pid: int) -> Dictionary:
	return D.sieges.get(str(pid), {})


func besiegers(pid: int) -> Array:
	return w["armies"].filter(func(x): return int(x.get("siege", -1)) == pid)


## Город со стенами не берут с налёта: начинается осада, если сил не вчетверо больше
func try_siege(a: Dictionary, p: Dictionary, att: float, def: float) -> bool:
	if int(p.fort) < 1 or att > def * 3.0:
		return false
	var s := siege_of(p.id)
	if s.is_empty():
		var food := 45.0 + float(p.fort) * 35.0 + float(p.dev) * 5.0
		s = {"pid": int(p.id), "owner": int(a.owner), "days": 0, "food": food, "food0": food, "equip": {}, "since": int(w["turn"])}
		D.sieges[str(int(p.id))] = s
		D["started"] = int(D.get("started", 0)) + 1
		p.siege = int(a.owner)
		sim.add_log("%s осаждает %s (%s). Запасов в городе на %d дн." % [sim.nation(a.owner).name, p.name, sim.nation(p.owner).name if p.owner >= 0 else "вольные", int(food)], "war", [a.owner, p.owner])
	a.siege = int(p.id)
	a.path = []
	return true


## Насколько город близок к падению (0…1): голод в городе и готовность к штурму
func siege_progress(pid: int) -> float:
	var s := siege_of(pid)
	if s.is_empty():
		return 0.0
	var p: Dictionary = w["provinces"][pid]
	var hunger := 1.0 - float(s.food) / maxf(1.0, float(s.food0))
	var ready := clampf(siege_att(pid) / maxf(0.1, siege_def(p) * 1.15), 0.0, 1.0)
	return clampf(maxf(hunger, ready * 0.95), 0.0, 1.0)


func walls_eff(p: Dictionary) -> float:
	var s := siege_of(p.id)
	var wv := float(p.fort)
	for k in s.get("equip", {}):
		if float(s.equip[k]) >= 1.0:
			wv -= float(EQUIP[k].walls)
	return maxf(0.0, wv)


func siege_def(p: Dictionary) -> float:
	var o: int = p.owner
	return (float(p.army) + sim.city_militia(p) * s_food(p)) * (1.0 + walls_eff(p) * 0.3 + float(sim.TERRAIN_DEF[p.terrain])) * sim.army_bonus(o) * sim.faith.holy_def(p) + (1.0 if o < 0 else 0.0)


## Голодное ополчение слабеет: доля хлеба в осаждённом городе
func s_food(p: Dictionary) -> float:
	var s := siege_of(p.id)
	if s.is_empty():
		return 1.0
	return clampf(0.3 + 0.7 * float(s.food) / maxf(1.0, float(s.food0)), 0.3, 1.0)


func siege_att(pid: int) -> float:
	var s := 0.0
	for a in besiegers(pid):
		s += float(a.units) * sim.army_bonus(int(a.owner)) * (0.55 + 0.45 * float(a.morale) / 100.0)
	# целые стены дорого обходятся штурмующим
	return s * maxf(0.4, 1.0 - 0.12 * walls_eff(w["provinces"][pid]))


func build_equip(pid: int, k: String) -> Dictionary:
	var s := siege_of(pid)
	if s.is_empty():
		return {"ok": false, "why": "Осады нет."}
	if s.equip.has(k):
		return {"ok": false, "why": "Уже строят."}
	var n: Dictionary = w["nations"][int(s.owner)]
	var cost := float(EQUIP[k].days) * 3.0
	if float(n.gold) < cost:
		return {"ok": false, "why": "Нужно %d монет." % int(cost)}
	n.gold = float(n.gold) - cost
	s.equip[k] = 0.0
	return {"ok": true}


func assault(pid: int) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var s := siege_of(pid)
	var bs := besiegers(pid)
	if s.is_empty() or bs.is_empty():
		return {"ok": false, "why": "Осады нет."}
	var att := siege_att(pid)
	var def := siege_def(p)
	var owner := int(s.owner)
	var won := att > def
	var where: String = p.name
	var ua := 0
	for a in bs:
		ua += int(a.units)
	var ud: int = p.army
	if won:
		for a in bs:
			a.units = maxi(1, int(a.units) - int(round(float(a.units) * (def / maxf(att, 1.0)) * 0.5)))
			a.siege = -1
			a.exp = minf(100, float(a.exp) + 8)
		end_siege(pid, "")
		var o: int = p.owner
		if o >= 0:
			sim.occup.take_city(pid, owner, bs[0] if bs.size() > 0 else null, "штурмом")
		else:
			sim.capture(pid, owner)
			sim.add_log("Войска страны %s взяли штурмом %s." % [w["nations"][owner].name, where], "war", [owner, o])
			sim.event.emit("captured", {"pid": pid, "by": owner, "from": o})
	else:
		p.army = maxi(0, int(p.army) - int(round(float(p.army) * (att / maxf(def, 1.0)) * 0.4)))
		for a in bs:
			a.units = maxi(1, int(a.units) - int(round(float(a.units) * 0.25)))
			a.morale = maxf(5.0, float(a.morale) - 20)
		sim.add_log("Штурм %s отбит: %s потеряла много людей у стен." % [where, w["nations"][owner].name], "war", [owner, p.owner])
	var eq: Array = []
	for k in s.get("equip", {}):
		if float(s.equip[k]) >= 1.0:
			eq.append(EQUIP[k].name.to_lower())
	var ua2 := 0
	for a in bs:
		if w["armies"].has(a):
			ua2 += int(a.units)
	_report({"y": game.year, "m": game.month, "where": where, "terrain": String(p.terrain), "weather": "—",
		"att": owner, "def": int(p.owner) if not won else -1, "won": owner if won else int(p.owner), "ua": ua, "uf": ud,
		"la": ua - ua2, "lf": ud - (0 if won else int(p.army)), "ca": "", "cf": "", "ga": "", "gf": "", "sa": "штурм", "sf": "стены",
		"notes": ["осадные машины: " + (", ".join(eq) if eq.size() > 0 else "нет"), "стены: %.1f из %d" % [walls_eff(p), int(p.fort)]], "kind": "assault"})
	return {"ok": true, "won": won}


func offer_surrender(pid: int) -> Dictionary:
	var s := siege_of(pid)
	var p: Dictionary = w["provinces"][pid]
	if s.is_empty():
		return {"ok": false, "why": "Осады нет."}
	var ch := (1.0 - float(s.food) / maxf(1.0, float(s.food0))) * 0.6 + clampf(siege_att(pid) / maxf(1.0, siege_def(p)) - 1.0, 0.0, 1.0) * 0.4 - 0.15
	if randf() < ch:
		_surrender(p, s, "открыл ворота на почётных условиях")
		return {"ok": true, "why": "Город сдался."}
	s.talks = int(s.get("talks", 0)) + 1
	return {"ok": false, "why": "Комендант отказал. Чем меньше в городе хлеба, тем охотнее он сдастся."}


func _surrender(p: Dictionary, s: Dictionary, how: String) -> void:
	var owner := int(s.owner)
	var o: int = p.owner
	var bs := besiegers(p.id)
	for a in bs:
		a.siege = -1
	end_siege(p.id, "")
	sim.add_log("%s: гарнизон %s." % [p.name, how], "war", [owner, o])
	if o >= 0:
		sim.occup.take_city(p.id, owner, bs[0] if bs.size() > 0 else null, "сдачей")
	else:
		sim.capture(p.id, owner)
		sim.event.emit("captured", {"pid": p.id, "by": owner, "from": o})


func end_siege(pid: int, why: String) -> void:
	D.sieges.erase(str(pid))
	var p: Dictionary = w["provinces"][pid]
	p.erase("siege")
	for a in w["armies"]:
		if int(a.get("siege", -1)) == pid:
			a.siege = -1
	if why != "":
		sim.add_log("Осада %s снята: %s." % [p.name, why], "war", [p.owner])


# ---------- День ----------

func day() -> void:
	if D.is_empty():
		return
	# осады
	for k in D.sieges.keys():
		var s: Dictionary = D.sieges[k]
		var p: Dictionary = w["provinces"][int(s.pid)]
		var bs := besiegers(int(s.pid))
		if bs.is_empty() or p.owner == int(s.owner) or not (p.owner < 0 or sim.at_war(int(s.owner), p.owner)):
			end_siege(int(s.pid), "осаждающие ушли" if bs.is_empty() else "")
			continue
		s.days = int(s.days) + 1
		s.food = maxf(0.0, float(s.food) - 1.0)
		if int(s.days) % 10 == 0:
			sim.occup.hurt(p, {"farms": 0.04, "stores": 0.04, "castle": 0.02 * float(s.equip.size())})
		var eng := 0.0
		var gs := 0.0
		for a in bs:
			eng += float(comp(a).get("eng", 0.0))
			gs = maxf(gs, gen_skill(general(a)))
		var speed := (1.0 + eng * 0.5) * (1.0 + maxf(0.0, gs - 8.0) * 0.05)
		for e in s.equip.keys():
			if float(s.equip[e]) < 1.0:
				s.equip[e] = minf(1.0, float(s.equip[e]) + speed / float(EQUIP[e].days))
		# голод в городе
		if float(s.food) <= 0.0:
			p.army = maxi(0, int(p.army) - 1)
			if p.army <= 0 or randf() < 0.1:
				_surrender(p, s, "сдался от голода")
				continue
		# ИИ осаждающих
		if int(s.owner) != game.player and int(s.days) % 5 == 0:
			var att := siege_att(int(s.pid))
			var def := siege_def(p)
			if att > def * 1.15:
				assault(int(s.pid))
				continue
			if not s.equip.has("ram") and float(w["nations"][int(s.owner)].gold) > 60:
				build_equip(int(s.pid), "ram")
			elif not s.equip.has("catapult") and int(p.fort) >= 2 and float(w["nations"][int(s.owner)].gold) > 120:
				build_equip(int(s.pid), "catapult")
			elif int(s.days) % 15 == 0 and randf() < 0.3:
				offer_surrender(int(s.pid))
	# снабжение и дух армий
	var winter: bool = game.month in [11, 0, 1]
	for a in w["armies"]:
		comp(a)
		var sb: Dictionary = w["subs"][a.at]
		var p2: Dictionary = w["provinces"][sb.region]
		var o: int = p2.owner
		var own: bool = o == int(a.owner) or (o >= 0 and sim.allied(int(a.owner), o))
		var g := general(a)
		var log_k := 1.0 - clampf((gen_skill(g) - 8.0) * 0.04, -0.2, 0.35) if not g.is_empty() else 1.15
		if own:
			a.supply = minf(100.0, float(a.supply) + 8.0)
			# усталая от войны страна: солдаты не верят в победу, дух не поднимается высоко
			var tired := float(w["nations"][int(a.owner)].get("weary", 0.0)) * 0.35
			var cap := 60.0 + float(a.exp) * 0.3 + (15.0 if not g.is_empty() else 0.0) - tired
			if float(a.morale) < cap:
				a.morale = minf(cap, float(a.morale) + 2.0)
		else:
			var drain := (2.0 + (2.0 if winter else 0.0)) * log_k
			if int(a.get("siege", -1)) >= 0:
				drain *= 0.7
			a.supply = maxf(0.0, float(a.supply) - drain)
			# фуражиры кормятся с края и разоряют его
			if float(a.supply) < 60 and randf() < 0.3:
				a.supply = minf(100.0, float(a.supply) + 6.0)
				sb.ruin = minf(1.0, float(sb.get("ruin", 0.0)) + 0.1)
				p2.pop = maxi(200, int(p2.pop * 0.998))
			if float(a.supply) <= 0.0:
				if randf() < 0.25:
					a.units = maxi(1, int(a.units) - 1)
				a.morale = maxf(5.0, float(a.morale) - 3.0)


## Стоимость содержания войска с учётом родов войск
var _uk := {}


func upkeep_mult(nid: int) -> float:
	var t := int(w.get("turn", 0))
	if _uk.has(nid) and int(_uk[nid][0]) == t:
		return float(_uk[nid][1])
	var v := _upkeep_mult(nid)
	_uk[nid] = [t, v]
	return v


func _upkeep_mult(nid: int) -> float:
	var tot := 0.0
	var c := 0.0
	for a in w["armies"]:
		if int(a.owner) == nid and int(a.get("levy", -1)) < 0:
			var r := comp(a)
			for k in r:
				c += float(r[k]) * float(UNITS[k].upkeep)
				tot += float(r[k])
	var garr := 0.0
	for p in sim.provinces_of(nid):
		garr += float(p.army)
	var dm := doc_upkeep(nid)
	c += garr * dm * 0.8
	tot += garr
	return c / tot if tot > 0 else 1.0


# ---------- ИИ ----------

func _ai_stance(a: Dictionary, attacking: bool) -> String:
	comp(a)
	var p: Dictionary = w["provinces"][w["subs"][a.at].region]
	if not attacking and String(p.terrain) in ROUGH:
		return "ambush"
	if float(a.morale) < 40:
		return "skirmish" if share(a, "rng") > 0.3 else "defensive"
	if attacking:
		return "aggressive" if share(a, "cav") > 0.3 or float(a.morale) > 75 else "balanced"
	return "defensive" if share(a, "rng") < 0.3 else "skirmish"


func ai(nid: int) -> void:
	var n: Dictionary = w["nations"][nid]
	# полководцы для крупных армий
	var arms: Array = sim.armies_of(nid)
	for a in arms:
		comp(a)
	arms.sort_custom(func(x, y): return x.units > y.units)
	var cands := gen_candidates(nid).filter(func(c): return commanding(int(c.id)).is_empty())
	for a in arms.slice(0, 3):
		if general(a).is_empty() and int(a.units) >= 4:
			if cands.is_empty() and float(n.gold) > gen_cost(nid) + 300:
				var r := hire_general(nid)
				if r.ok:
					cands.append(r.c)
			if not cands.is_empty():
				assign(a, int(cands.pop_front().id))
	# тактика по обстановке
	for a in arms:
		var want := "balanced"
		if sim.enemies_of(nid).is_empty():
			want = "defensive"
		elif float(a.morale) < 40:
			want = "skirmish" if share(a, "rng") > 0.3 else "defensive"
		elif share(a, "cav") > 0.35:
			want = "aggressive"
		a.stance = want
	# состав набора: без коней — без конницы
	var doc := String(mil(n).doc)
	if doc in ["cavalry", "knights"] and not sim.has_res(nid, "horses") and randf() < 0.2:
		mil(n).doc = "infantry"
	elif not sim.enemies_of(nid).is_empty() and doc != "siege" and randf() < 0.05:
		mil(n).doc = "siege"
	elif sim.enemies_of(nid).is_empty() and doc == "siege":
		mil(n).doc = "balanced"


## Раз в год: соперники и союзы против сильнейшего
func year() -> void:
	var alive: Array = w["nations"].filter(func(x): return x.alive)
	if alive.size() < 3:
		return
	for n in alive:
		var nid := int(n.id)
		if nid == game.player:
			continue
		var best := -1
		var bv := INF
		for m in alive:
			var mid := int(m.id)
			if mid == nid or not sim.are_neighbors(nid, mid):
				continue
			var ratio := float(sim.strength(mid)) / maxf(1.0, float(sim.strength(nid)))
			var v := absf(1.0 - ratio) * 50.0 + float(sim.rel(nid, mid))
			if v < bv:
				bv = v
				best = mid
		D.rivals[str(nid)] = best
		if best >= 0:
			sim.add_rel(nid, best, -5)
	# сильнейший пугает соседей
	var sts: Array = alive.map(func(x): return float(sim.strength(int(x.id))))
	sts.sort()
	var med: float = sts[sts.size() / 2]
	for n in alive:
		var s := float(sim.strength(int(n.id)))
		if s > med * 1.8 and String(n.get("strategy", "")) == "conqueror":
			var nb: Array = alive.filter(func(m): return int(m.id) != int(n.id) and sim.are_neighbors(int(m.id), int(n.id)))
			for x in nb:
				sim.add_rel(int(x.id), int(n.id), -4)
				for y in nb:
					if int(x.id) < int(y.id):
						sim.add_rel(int(x.id), int(y.id), 5)
			if nb.size() >= 2 and randf() < 0.3:
				sim.add_log("Соседи страны %s тревожатся её силой и сближаются друг с другом." % n.name, "dip", [int(n.id)])


func rival(nid: int) -> int:
	return int(D.get("rivals", {}).get(str(nid), -1))


# ---------- Сохранение ----------

func to_save() -> Dictionary:
	return D


func apply_save(sv: Dictionary) -> void:
	if sv.is_empty():
		init_all()
		return
	D = sv
	w["war"] = D
	_ocean()
	for k in ["sieges", "rivals"]:
		if not D.has(k):
			D[k] = {}
	for k in ["battles", "sea"]:
		if not D.has(k):
			D[k] = []
	_init_fleets()
	for b in D.battles:
		b.id = int(b.id)
		b.sub = int(b.sub)
		b.pid = int(b.pid)
		b.ao = int(b.ao)
		b.do = int(b.do)
		b.hours = int(b.hours)
		b.maxh = int(b.maxh)
		b.att = b.att.map(func(x): return int(x))
		b.def = b.def.map(func(x): return int(x))
	if not D.has("reports"):
		D.reports = []
	for k in D.sieges:
		var s: Dictionary = D.sieges[k]
		s.pid = int(s.pid)
		s.owner = int(s.owner)
		s.days = int(s.days)
		if int(s.pid) < w["provinces"].size():
			w["provinces"][int(s.pid)].siege = int(s.owner)
	for a in w["armies"]:
		comp(a)
		a.gen = int(a.get("gen", -1))
		a.battle = int(a.get("battle", -1))
		a.siege = int(a.get("siege", -1))
	for n in w["nations"]:
		mil(n)
