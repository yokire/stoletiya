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
	D = {"sieges": {}, "reports": [], "rivals": {}}
	w["war"] = D
	for n in w["nations"]:
		mil(n)
	for a in w["armies"]:
		comp(a)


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
		"ua": int(info.ua), "uf": int(info.uf), "la": int(info.ua) - (int(a.units) if w["armies"].has(a) else 0),
		"lf": int(info.uf) - (int(f.units) if w["armies"].has(f) else 0),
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
			sim.add_log("%s взяла штурмом %s." % [w["nations"][owner].name, where], "war", [owner, o])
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
	for k in ["sieges", "rivals"]:
		if not D.has(k):
			D[k] = {}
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
		a.siege = int(a.get("siege", -1))
	for n in w["nations"]:
		mil(n)
