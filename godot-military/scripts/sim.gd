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
const RULER_TITLE := {"monarchy": "Монарх", "republic": "Консул", "tribes": "Вождь", "theocracy": "Первосвященник"}
const PERSON_A := ["Ар", "Бо", "Ве", "Да", "Ел", "За", "Ил", "Ка", "Ле", "Ми", "Но", "Ор", "Ра", "Се", "Та",
	"Ул", "Фе", "Эр", "Яр", "Ви", "Го", "Лу", "Ти", "Мо"]
const PERSON_B := ["вин", "дар", "мир", "слав", "рон", "лен", "тан", "гор", "мар", "вет", "рис", "дем",
	"сан", "нор", "вид", "лан", "рет", "мон"]
const TERRAIN_DEF := {"plains": 0.0, "forest": 0.15, "hills": 0.3, "mountains": 0.6}

var w: Dictionary
var game


func _init(world: Dictionary, g) -> void:
	w = world
	game = g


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
		n.ruler = make_ruler(n, 20, 50)
		n.agents = 1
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


func make_ruler(n: Dictionary, age_min: int, age_max: int) -> Dictionary:
	var base: String = PERSON_A[randi() % PERSON_A.size()] + PERSON_B[randi() % PERSON_B.size()]
	return {"name": base, "born": game.year - randi_range(age_min, age_max), "since": game.year}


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
	return 1.0 + minf(0.3, iron * 0.06)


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
	var dev := 0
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
			dev += p.dev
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
	var dist := {from: 0.0}
	var prev := {}
	var open: Array = [from]
	var done := {}
	while open.size() > 0:
		var best_i := 0
		for i in open.size():
			if dist[open[i]] < dist[open[best_i]]:
				best_i = i
		var cur: int = open[best_i]
		open.remove_at(best_i)
		if done.has(cur):
			continue
		done[cur] = true
		if cur == to:
			break
		if cur != from and not _passable(owner, cur):
			continue
		for nb in w["subs"][cur].nb:
			if done.has(nb) or not can_enter(owner, nb):
				continue
			var nd: float = dist[cur] + edge_hours(cur, nb, regs)
			if not dist.has(nb) or nd < dist[nb]:
				dist[nb] = nd
				prev[nb] = cur
				open.append(nb)
	if not prev.has(to):
		return []
	var path: Array = [to]
	var c: int = to
	while prev.has(c) and prev[c] != from:
		c = prev[c]
		path.push_front(c)
	return path


## Своё или союзное поселение, либо уже занятое нами: идём не останавливаясь
func _passable(owner: int, sid: int) -> bool:
	var sb: Dictionary = w["subs"][sid]
	var o: int = w["provinces"][sb.region].owner
	return o == owner or allied(owner, o) or sb.occ == owner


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


func _move_armies() -> void:
	for a in w["armies"].duplicate():
		if a.path.is_empty() or not w["armies"].has(a):
			continue
		a.prog += 1.0
		if a.prog >= a.edge:
			var nxt: int = a.path.pop_front()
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
			sb.occ = a.owner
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
	var p: Dictionary = w["provinces"][pid]
	var old: int = p.owner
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
	add_log("Новая война: %s напала. Противник: %s." % [nation(a).name, nation(b).name], "war", [a, b])
	# Союзники защитника вступают
	for al in allies_of(b):
		if al.id != a and not at_war(al.id, a) and not allied(al.id, a):
			_start_war(al.id, a)
			add_log("%s вступает в войну как союзник. Защищает: %s." % [al.name, nation(b).name], "war", [al.id, a])
	# Другие страны недовольны агрессором
	for n in w["nations"]:
		if n.alive and n.id != a and n.id != b:
			add_rel(n.id, a, -5)
	return {"ok": true}


func _start_war(a: int, b: int) -> void:
	w["wars"][key(a, b)] = {"start": w["turn"]}
	w["trades"].erase(key(a, b))


func make_peace(a: int, b: int) -> void:
	w["wars"].erase(key(a, b))
	w["truces"][key(a, b)] = int(w["turn"]) + TRUCE_MONTHS
	for sb in w["subs"]:
		if sb.occ >= 0:
			var o: int = w["provinces"][sb.region].owner
			if (sb.occ == a and o == b) or (sb.occ == b and o == a):
				sb.occ = -1
				changed_sub.emit(sb.id)
	add_log("%s и %s заключили мир." % [nation(a).name, nation(b).name], "peace", [a, b])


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
			if allies_of(b).size() >= 3:
				return {"yes": false, "why": "У них уже три союзника."}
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
			add_log("%s и %s заключили союз." % [nation(a).name, nation(b).name], "dip", [a, b])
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
	if yes:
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
	add_log("%s разрывает союз. Бывший союзник: %s." % [nation(a).name, nation(b).name], "dip", [a, b])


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
			p.pop = mini(cap, int(p.pop * (1.004 if fish else 1.002) + 5))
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
	_occupation_cleanup()
	_world_news()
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
		if (id + game.month) % 2 == 1:
			_ai_military(id)
	if game.month == 0:
		_year()


func _year() -> void:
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
			n.ruler = make_ruler(n, 16, 40)
			var how: String = ["скончался в преклонных годах", "умер во сне"].pick_random() if age >= 60 else \
				["упал с коня на охоте и разбился", "отравлен на пиру", "утонул при переправе через реку", "погиб от руки заговорщиков", "сгорел от лихорадки за три дня"].pick_random()
			add_log("%s: %s %s %s в %d %s. Теперь правит %s." % [n.name, RULER_TITLE[n.gov].to_lower(), old.name, how, age, plural(age, "год", "года", "лет"), n.ruler.name], "ruler", [n.id])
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
			if not p.coastal:
				return
			var lost := mini(int(n.gold), randi_range(15, 40))
			n.gold -= lost
			text = "Пираты напали на побережье у %s (%s) и унесли %d %s." % [p.name, n.name, lost, plural(lost, "монету", "монеты", "монет")]
			kind = "disaster"
	add_log(text, kind, [n.id])
	if n.id == game.player:
		event.emit("toast", {"text": text})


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
	if randf() < n.aggr * 0.6 and float(n.weary) < 20:
		var my := strength(id)
		var best := -1
		var best_v := 0.0
		for m in neighbors:
			if not can_declare(id, m.id).ok or rel(id, m.id) > 10:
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
		if p.army < 3:
			continue
		var border := false
		for q in p.nb:
			var o: int = w["provinces"][q].owner
			if (o < 0 and enemies.is_empty()) or at_war(id, o):
				border = true
				break
		if not border:
			continue
		var r := muster(id, p.id, enemies.is_empty())
		if r.ok:
			var a: Dictionary = r.army
			var best := _nearest_target(a.at, targets, a.units)
			if best >= 0:
				order_move(a, best)
			else:
				disband_into_city(a)


func _nearest_target(from_sub: int, targets: Array, units: int) -> int:
	var fs: Dictionary = w["subs"][from_sub]
	var best := -1
	var best_d := INF
	for p in targets:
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
	for sb in w["subs"]:
		if sb.occ >= 0:
			occ.append([sb.id, sb.occ])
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
	for o in s.occ:
		w["subs"][int(o[0])].occ = int(o[1])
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
