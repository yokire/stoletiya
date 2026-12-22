class_name Occup
extends RefCounted
## Оккупация, мир и восстановление.
## Взятый в войне город не присоединяется сразу: его занимают (оккупация) — владелец прежний,
## а держит город тот, кто взял. Область переходит к победителю только по мирному договору.
## Вольные города (малые республики) без защитников присоединяются сразу, как только взят их главный город.
## Мир: победитель выбирает отдельные области; каждая стоит очков войны. Капитуляция — когда дела совсем плохи.
## Восстановление: разрушения по видам (дома, рынки, дороги, поля, мастерские, склады, храмы, замок);
## сами понемногу отстраиваются в мире, за деньги — быстрее.

const ADM := {
	"military": {"name": "Военная администрация", "income": 0.5, "resist": -1.2, "cost": 3.0, "note": "крепкий порядок, но дорого и народ ропщет"},
	"temp": {"name": "Временная администрация", "income": 0.8, "resist": 0.3, "cost": 1.0, "note": "середина: умеренные сборы, умеренное недовольство"},
	"local": {"name": "Местное управление", "income": 1.0, "resist": 1.0, "cost": 0.0, "note": "дёшево и сборы полные, но легче поднять мятеж"},
	"ruler": {"name": "Назначенный наместник", "income": 0.9, "resist": -0.5, "cost": 1.5, "note": "свой человек из местных: стоит 60 монет сразу"},
}
const DMG := {"houses": "Дома", "market": "Рынки", "roads": "Дороги и мосты", "farms": "Поля и фермы",
	"crafts": "Мастерские", "stores": "Склады", "temples": "Храмы", "castle": "Замок и стены"}

var sim
var w: Dictionary
var game


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


# ---------- Кто держит область ----------

func city_sub(p: Dictionary) -> Dictionary:
	return w["subs"][p.city]


## Кто держит главный город области: хозяин или оккупант
func controller(p: Dictionary) -> int:
	var o := int(city_sub(p).occ)
	return o if o >= 0 else int(p.owner)


func occupied_by(p: Dictionary) -> int:
	return int(city_sub(p).occ)


## Доля области под чужим контролем: главный город — 40%, посёлок — 25%, деревни — остальное
func control_lost(p: Dictionary) -> float:
	var t := 0.0
	var wsum := 0.0
	for sid in p.subs:
		var sb: Dictionary = w["subs"][sid]
		var k := 0.4 if sb.kind == "city" else (0.25 if sb.kind == "town" else 0.35 / maxf(1.0, p.subs.size() - 2.0))
		wsum += k
		if int(sb.occ) >= 0:
			t += k
	return t / maxf(0.001, wsum)


func status(p: Dictionary) -> String:
	if p.get("revolt"):
		return "мятеж"
	if not sim.war.siege_of(p.id).is_empty():
		return "осаждается"
	if occupied_by(p) >= 0:
		return "оккупирована"
	if control_lost(p) > 0.0:
		return "в зоне боёв"
	if int(p.get("ceded", -1)) >= 0 and int(w["turn"]) - int(p.get("ceded_t", 0)) < 24:
		return "передана по миру"
	if damage(p) > 0.25:
		return "разрушена" if damage(p) > 0.5 else "частично разрушена"
	return "под контролем владельца"


# ---------- Поселения другой страны внутри области ----------
## По мирному договору можно отдать отдельный посёлок или деревню: область остаётся у прежнего хозяина,
## а это поселение (его земля, люди и доля доходов) — у нового.

func sub_owner(sb: Dictionary) -> int:
	var o := int(sb.get("own", -1))
	return o if o >= 0 else int(w["provinces"][sb.region].owner)


func sub_weight(p: Dictionary, sb: Dictionary) -> float:
	if sb.kind == "city":
		return 0.4
	if sb.kind == "town":
		return 0.25
	return 0.35 / maxf(1.0, p.subs.size() - 2.0)


var _cver := 0
var _cmap := {}
var _cmap_v := -1


func mark_ceded() -> void:
	_cver += 1
	sim._bdirty = true


## Доля области, отданная другим странам (0…1)
func ceded_share(p: Dictionary) -> float:
	_build_cmap()
	return float(_cmap.get("p%d" % int(p.id), 0.0))


## Чужие поселения страны: [[область, доля], ...]
func foreign_parts(nid: int) -> Array:
	_build_cmap()
	return _cmap.get(nid, [])


func _build_cmap() -> void:
	if _cmap_v == _cver:
		return
	_cmap_v = _cver
	_cmap.clear()
	for sb in w["subs"]:
		var o := int(sb.get("own", -1))
		if o < 0:
			continue
		var p: Dictionary = w["provinces"][sb.region]
		if o == int(p.owner):
			sb.own = -1
			continue
		var k := sub_weight(p, sb)
		_cmap["p%d" % int(p.id)] = float(_cmap.get("p%d" % int(p.id), 0.0)) + k
		if not _cmap.has(o):
			_cmap[o] = []
		var found := false
		for it in _cmap[o]:
			if int(it[0]) == int(p.id):
				it[1] = float(it[1]) + k
				found = true
		if not found:
			_cmap[o].append([int(p.id), k])


func sub_cost(sid: int, winner: int) -> int:
	var sb: Dictionary = w["subs"][sid]
	var p: Dictionary = w["provinces"][sb.region]
	var c := float(demand_cost(p.id, winner)) * sub_weight(p, sb) * 1.15
	if int(sb.occ) == winner:
		c *= 0.7
	return maxi(2, int(round(c)))


func is_free_city(nid: int) -> bool:
	if nid < 0:
		return false
	var n: Dictionary = w["nations"][nid]
	if String(n.name).begins_with("Вольн"):
		return true
	return n.gov == "republic" and sim.provinces_of(nid).size() <= 2


# ---------- Взятие города ----------

## Город взят штурмом или сдался: вольные земли и вольные города присоединяются, остальное — оккупация
func take_city(pid: int, by: int, army = null, how := "штурмом") -> void:
	var p: Dictionary = w["provinces"][pid]
	var o: int = p.owner
	if o < 0 or w["nations"][o].has("rebel_of"):
		sim.capture(pid, by)
		return
	if is_free_city(o) and int(w["nations"][o].capital) == pid and not _defended(o, by):
		_annex_free_city(o, by)
		return
	occupy(pid, by, army, how)


func _defended(city: int, by: int) -> bool:
	for al in sim.allies_of(city):
		if sim.at_war(al.id, by):
			return true
	var gu: Array = w["nations"][city].get("guarantors", [])
	for g in gu:
		if sim.at_war(int(g), by):
			return true
	return false


func _annex_free_city(city: int, by: int) -> void:
	var n: Dictionary = w["nations"][city]
	var name: String = n.name
	var regs: Array = sim.provinces_of(city).map(func(q): return q.id)
	for rid in regs:
		sim.capture(rid, by, true)
	sim._war_point(by, city, 10)
	sim.add_log("Войска страны %s взяли %s: вольный город присоединён без мирного договора — защитников у него не нашлось." % [w["nations"][by].name, name], "war", [by, city])
	if by == game.player:
		sim.event.emit("toast", {"text": "%s присоединён: у вольного города не было защитников." % name})


func occupy(pid: int, by: int, army = null, how := "штурмом") -> void:
	var p: Dictionary = w["provinces"][pid]
	var o: int = p.owner
	var sb: Dictionary = city_sub(p)
	if sim.war.D.get("sieges", {}).has(str(pid)):
		sim.war.end_siege(pid, "")
	sb.occ = by
	p.army = 0
	p.occ_since = int(w["turn"])
	p.adm = "military" if by != game.player else "temp"
	p.resist = 15.0
	# оккупант оставляет в городе свой отряд
	var gar := 1
	if army != null and w["armies"].has(army) and int(army.units) >= 3:
		gar = maxi(1, int(army.units) / 5)
		army.units = int(army.units) - gar
	sb.gar = gar
	# разрушения от штурма; при сдаче город почти цел
	if how == "штурмом":
		hurt(p, {"houses": 0.5, "market": 0.4, "castle": 0.6, "stores": 0.4, "roads": 0.2})
		sb.ruin = maxf(float(sb.get("ruin", 0.0)), 0.55)
		var cb: Array = sb.get("bld", [])
		for wall in ["fortress", "castle", "wall_stone", "wall_wood"]:
			if cb.has(wall):
				cb.erase(wall)
				p.fort = maxi(0, int(p.fort) - 1)
				break
	else:
		hurt(p, {"stores": 0.5, "farms": 0.2})
	sim._plunder(o, by, p)
	var on: Dictionary = w["nations"][o]
	var pts := 5
	if int(on.capital) == pid:
		pts = 15
		on.stability = maxf(0.0, float(on.stability) - 10.0)
		sim.add_log("Войска страны %s заняли столицу страны %s — %s. Держава не пала: двор держится в других городах." % [w["nations"][by].name, on.name, p.name], "war", [by, o])
	else:
		sim.add_log("Войска страны %s заняли город %s (%s, %s): область оккупирована, но принадлежит прежнему хозяину до мира." % [w["nations"][by].name, sb.name, p.name, on.name], "war", [by, o])
	sim._war_point(by, o, pts)
	sim._strain(o, by, p)
	sim._bdirty = true
	sim.court._vdirty = true
	sim.changed_sub.emit(sb.id)
	sim.changed_owner.emit(pid)
	sim.event.emit("occupied", {"pid": pid, "by": by, "from": o})


## Владелец (или союзник) вошёл в занятый город: отряд оккупанта бьётся или уходит
func try_liberate(a: Dictionary, p: Dictionary) -> bool:
	var sb: Dictionary = city_sub(p)
	var occ := int(sb.occ)
	if occ < 0:
		return true
	var gar := float(sb.get("gar", 0))
	var att: float = float(a.units) * sim.army_bonus(int(a.owner))
	var def: float = gar * sim.army_bonus(occ) * (1.0 + float(p.fort) * 0.3 + float(sim.TERRAIN_DEF[p.terrain]))
	if gar > 0 and att <= def:
		a.at = a.get("prev", a.at)
		sim._defeat(a, a.at, false)
		sim.add_log("Отряд страны %s отбил попытку освободить город %s." % [w["nations"][occ].name, sb.name], "war", [occ, a.owner])
		return false
	if gar > 0:
		a.units = maxi(1, int(a.units) - int(round(float(a.units) * def / maxf(att, 1.0) * 0.4)))
	liberate(p, int(a.owner))
	return true


func liberate(p: Dictionary, by: int) -> void:
	var sb: Dictionary = city_sub(p)
	var occ := int(sb.occ)
	sb.occ = -1
	sb.gar = 0
	p.erase("occ_since")
	p.erase("adm")
	p.resist = 0.0
	if occ >= 0 and p.owner >= 0:
		sim._war_point(int(p.owner), occ, 4)
		sim.add_log("Город %s освобождён и снова в руках страны %s." % [sb.name, w["nations"][p.owner].name], "war", [p.owner, occ])
	sim._bdirty = true
	sim.changed_sub.emit(sb.id)
	sim.changed_owner.emit(p.id)
	var _u = by


func set_adm(p: Dictionary, kind: String) -> Dictionary:
	var by := occupied_by(p)
	if by < 0:
		return {"ok": false, "why": "Область не занята."}
	if kind == "ruler":
		var n: Dictionary = w["nations"][by]
		if float(n.gold) < 60:
			return {"ok": false, "why": "Нужно 60 монет."}
		n.gold = float(n.gold) - 60.0
	p.adm = kind
	return {"ok": true}


## Доход оккупанта с занятых областей (сборы, поборы)
var _oi := {}
var _oi_t := -1


## Доход оккупанта (считается раз в месяц для всех стран сразу)
func occ_income(nid: int) -> float:
	var t := int(w.get("turn", 0))
	if _oi_t != t:
		_oi_t = t
		_oi.clear()
		for p in w["provinces"]:
			var by := occupied_by(p)
			if p.owner >= 0 and by >= 0:
				_oi[by] = float(_oi.get(by, 0.0)) + _occ_inc_one(p)
	return float(_oi.get(nid, 0.0))


func _occ_inc_one(p: Dictionary) -> float:
	var A: Dictionary = ADM[String(p.get("adm", "military"))]
	return float(p.dev) * 14.0 * 0.35 * float(A.income) * (1.0 - float(p.get("resist", 0.0)) / 150.0) * (1.0 - 0.5 * damage(p)) - float(A.cost) * 12.0


func _occ_income_old(nid: int) -> float:
	var s := 0.0
	for p in w["provinces"]:
		if p.owner >= 0 and occupied_by(p) == nid:
			var A: Dictionary = ADM[String(p.get("adm", "military"))]
			s += float(p.dev) * 14.0 * 0.35 * float(A.income) * (1.0 - float(p.get("resist", 0.0)) / 150.0) * (1.0 - 0.5 * damage(p))
			s -= float(A.cost) * 12.0
	return s


# ---------- Разрушения и восстановление ----------

func dmg(p: Dictionary) -> Dictionary:
	if not p.has("dmg") or typeof(p.dmg) != TYPE_DICTIONARY:
		p.dmg = {}
	return p.dmg


func hurt(p: Dictionary, parts: Dictionary) -> void:
	var d := dmg(p)
	for k in parts:
		d[k] = clampf(float(d.get(k, 0.0)) + float(parts[k]), 0.0, 1.0)


## Общий уровень разрушений области (0…1)
func damage(p: Dictionary) -> float:
	var d: Dictionary = p.get("dmg", {})
	var s := 0.0
	for k in DMG:
		s += float(d.get(k, 0.0))
	return s / float(DMG.size())


func rebuild_cost(p: Dictionary) -> float:
	var c := 30.0 + float(p.dev) * 40.0 * maxf(damage(p), sim.region_ruin(p))
	if p.owner >= 0:
		if sim.has_res(p.owner, "wood"):
			c *= 0.85
		if sim.has_res(p.owner, "stone"):
			c *= 0.85
		c *= float(w["nations"][p.owner].get("price_lvl", 1.0))
	return roundf(c)


## Ускоренное восстановление: деньги, полгода работ; под врагом и в мятеже — нельзя
func start_rebuild(p: Dictionary) -> Dictionary:
	var o: int = p.owner
	if o < 0:
		return {"ok": false, "why": ""}
	if occupied_by(p) >= 0 or p.get("revolt"):
		return {"ok": false, "why": "Под врагом и в мятеже не строят."}
	if damage(p) < 0.02 and sim.region_ruin(p) < 0.02:
		return {"ok": false, "why": "Разрушений нет."}
	if int(p.get("rebuild", 0)) > 0:
		return {"ok": false, "why": "Уже восстанавливают."}
	var n: Dictionary = w["nations"][o]
	var c := rebuild_cost(p)
	if float(n.gold) < c:
		return {"ok": false, "why": "Нужно %d монет." % int(c)}
	n.gold = float(n.gold) - c
	p.rebuild = 6
	return {"ok": true, "cost": c}


func month() -> void:
	var at_war_n := {}
	for n in w["nations"]:
		if n.alive:
			at_war_n[n.id] = not sim.enemies_of(n.id).is_empty()
	for p in w["provinces"]:
		var o: int = p.owner
		var occ := occupied_by(p)
		# восстановление: в мире быстрее, при людях и порядке; под врагом — нет
		var d := dmg(p)
		if occ < 0 and not p.get("revolt") and not d.is_empty():
			var rate := 0.03
			if o >= 0:
				rate *= 0.5 + float(w["nations"][o].get("stability", 50.0)) / 100.0
				if at_war_n.get(o, false):
					rate *= 0.5
			if int(p.get("rebuild", 0)) > 0:
				rate += 0.14
			for k in d.keys():
				d[k] = maxf(0.0, float(d[k]) - rate * (1.3 if k in ["houses", "farms"] else 1.0))
				if float(d[k]) <= 0.0:
					d.erase(k)
		if int(p.get("rebuild", 0)) > 0:
			p.rebuild = int(p.rebuild) - 1
			for sid in p.subs:
				var sb0: Dictionary = w["subs"][sid]
				sb0.ruin = maxf(0.0, float(sb0.get("ruin", 0.0)) - 0.12)
			if int(p.rebuild) <= 0:
				p.erase("rebuild")
				if o == game.player:
					sim.event.emit("toast", {"text": "%s отстроена: дома, рынки и мастерские снова работают." % p.name})
		if occ < 0:
			continue
		# оккупация: сопротивление и порядок
		if o < 0 or not sim.at_war(occ, o):
			continue
		var A: Dictionary = ADM[String(p.get("adm", "military"))]
		var r := float(p.get("resist", 0.0))
		var on: Dictionary = w["nations"][o]
		var bn: Dictionary = w["nations"][occ]
		var grow := 1.0 + float(A.resist)
		if String(on.get("culture", "")) != String(bn.get("culture", "")):
			grow += 1.0
		if String(on.get("faith", "")) != String(bn.get("faith", "")):
			grow += 1.2
		grow += damage(p) * 2.0
		grow += 0.03 * float(int(w["turn"]) - int(p.get("occ_since", w["turn"])))
		# отряд в городе и мирная жизнь гасят ропот
		var sb: Dictionary = city_sub(p)
		grow -= float(sb.get("gar", 0)) * 0.4
		if int(p.get("rebuild", 0)) > 0:
			grow -= 1.0
		r = clampf(r + grow, 0.0, 100.0)
		p.resist = r
		bn.gold = float(bn.gold) - float(A.cost)
		if r > 55.0 and randf() < (r - 50.0) / 220.0:
			# горожане поднялись: бьют отряд оккупанта
			sb.gar = int(sb.get("gar", 0)) - 1
			hurt(p, {"houses": 0.1, "market": 0.1})
			if int(sb.gar) <= 0:
				liberate(p, o)
				sim.add_log("%s: горожане восстали и выгнали отряд страны %s." % [sb.name, bn.name], "war", [o, occ])
				if occ == game.player:
					sim.event.emit("toast", {"text": "Восстание в %s: город потерян." % sb.name})
			else:
				sim.add_log("Беспорядки в занятом городе %s: отряд страны %s несёт потери." % [sb.name, bn.name], "bad", [occ, o])
	_ai_month()


# ---------- Очки войны и мир ----------

## Сколько очков войны стоит потребовать область
func demand_cost(pid: int, winner: int) -> int:
	var p: Dictionary = w["provinces"][pid]
	var c := 6.0 + float(p.dev) * 3.0 + float(p.pop) / 250000.0 + float(p.fort) * 3.0
	if p.get("res", "") != "":
		c += 3.0
	var o: int = p.owner
	if o >= 0 and int(w["nations"][o].capital) == pid:
		c += 12.0
	if occupied_by(p) == winner:
		c *= 0.5
	elif control_lost(p) > 0.3:
		c *= 0.8
	var near := false
	for q in p.nb:
		if w["provinces"][q].owner == winner:
			near = true
			break
	if not near:
		c *= 1.3
	return int(round(c))


func reparations_cost(loser: int, months: int) -> int:
	return int(round(months * 0.7))


## Сколько очков у победителя есть на требования
func available_pts(winner: int, loser: int) -> int:
	var s: float = maxf(0.0, float(sim.war_score(winner, loser)))
	s += float(w["nations"][loser].get("weary", 0.0)) * 0.3
	for p in sim.provinces_of(loser):
		if occupied_by(p) == winner:
			s += 4.0
	return int(round(s))


## Насколько проигравший готов принять условия (0…1)
func accept_chance(winner: int, loser: int, demand: int) -> float:
	var av := float(available_pts(winner, loser))
	if demand <= 0:
		return 0.95 if sim.war_score(winner, loser) >= 0 else 0.4
	var ratio := float(demand) / maxf(1.0, av)
	var L: Dictionary = w["nations"][loser]
	var desperate := 0.0
	var cp: Dictionary = w["provinces"][int(L.capital)]
	if occupied_by(cp) >= 0:
		desperate += 0.25
	if float(L.get("weary", 0.0)) > 60.0:
		desperate += 0.2
	var sl := float(sim.strength(loser))
	var sw := float(sim.strength(winner))
	if sl < sw * 0.3:
		desperate += 0.25
	var strong := 0.0
	if sl > sw * 1.2 and occupied_by(cp) < 0:
		strong = 0.45
	var p := 1.25 - ratio * 0.75 + desperate - strong
	if ratio > 1.0:
		p -= (ratio - 1.0) * 1.2
	return clampf(p, 0.0, 0.97)


## Условия мира: {"provs": [pid...], "rep": месяцев контрибуции, "vassal": bool}
func treaty_cost(winner: int, loser: int, t: Dictionary) -> int:
	var c := 0
	for pid in t.get("provs", []):
		c += demand_cost(int(pid), winner)
	for sid in t.get("subs", []):
		if not t.get("provs", []).has(int(w["subs"][int(sid)].region)):
			c += sub_cost(int(sid), winner)
	c += reparations_cost(loser, int(t.get("rep", 0)))
	if t.get("vassal", false):
		var tot := 0
		for p in sim.provinces_of(loser):
			tot += demand_cost(p.id, winner)
		c += int(tot * 0.6)
	return c


## Применить договор: области переходят, контрибуция, вассалитет; затем мир
func apply_treaty(winner: int, loser: int, t: Dictionary) -> void:
	var W: Dictionary = w["nations"][winner]
	var L: Dictionary = w["nations"][loser]
	var names: Array = []
	for pid in t.get("provs", []):
		var p: Dictionary = w["provinces"][int(pid)]
		if p.owner != loser:
			continue
		names.append(p.name)
		sim.capture(int(pid), winner, true)
		p.ceded = winner
		p.ceded_t = int(w["turn"])
	for sid in t.get("subs", []):
		var sb: Dictionary = w["subs"][int(sid)]
		var pp: Dictionary = w["provinces"][sb.region]
		if sb.kind == "city" or pp.owner != loser or t.get("provs", []).has(int(pp.id)) or sub_owner(sb) != loser:
			continue
		sb.own = winner
		sb.occ = -1
		sb.gar = 0
		names.append("%s (%s)" % [sb.name, pp.name])
		sim.changed_sub.emit(sb.id)
	mark_ceded()
	var rep := int(t.get("rep", 0))
	sim.make_peace(winner, loser, true)
	if rep > 0 and L.alive:
		var amt := roundf(maxf(5.0, float(sim.economy(loser).get("income", 100.0)) * 0.1 / 12.0 * 3.0))
		if not L.has("reparations"):
			L.reparations = []
		L.reparations.append({"to": winner, "amount": amt, "left": rep})
	var txt := "%s и %s подписали мир." % [W.name, L.name]
	if names.size() > 0:
		txt += " К победителю отходят: %s." % ", ".join(names)
	if rep > 0:
		txt += " Контрибуция на %d мес." % rep
	sim.add_log(txt, "peace", [winner, loser])
	if t.get("vassal", false) and L.alive and loser != game.player:
		sim.court.vassalize(winner, loser)


## Условия, которых добьётся ИИ: занятые им области в пределах очков, остальное — деньгами
func auto_terms(winner: int, loser: int) -> Dictionary:
	var av := available_pts(winner, loser)
	var provs: Array = []
	var used := 0
	var occ: Array = sim.provinces_of(loser).filter(func(p): return occupied_by(p) == winner)
	occ.sort_custom(func(a, b): return demand_cost(a.id, winner) < demand_cost(b.id, winner))
	for p in occ:
		var c := demand_cost(p.id, winner)
		if used + c <= av and sim.provinces_of(loser).size() - provs.size() > 1:
			provs.append(p.id)
			used += c
	var subs: Array = []
	for p in sim.provinces_of(loser):
		if provs.has(p.id):
			continue
		for sid in p.subs:
			var sb: Dictionary = w["subs"][sid]
			if sb.kind != "city" and int(sb.occ) == winner and sub_owner(sb) == loser:
				var c2 := sub_cost(sid, winner)
				if used + c2 <= av:
					subs.append(sid)
					used += c2
	var rep := clampi(int((av - used) / 0.7), 0, 36)
	return {"provs": provs, "subs": subs, "rep": rep}


## Положение страны отчаянное: столица занята, армии нет, народ устал
func desperate(nid: int, vs: int) -> bool:
	var n: Dictionary = w["nations"][nid]
	var cp: Dictionary = w["provinces"][int(n.capital)]
	var lost := 0
	var own: Array = sim.provinces_of(nid)
	for p in own:
		if occupied_by(p) >= 0:
			lost += 1
	var pts := 0
	if occupied_by(cp) >= 0:
		pts += 2
	if lost * 2 >= own.size():
		pts += 2
	if float(n.get("weary", 0.0)) > 70.0:
		pts += 1
	if sim.strength(nid) < sim.strength(vs) * 0.25:
		pts += 1
	return pts >= 3


func _ai_month() -> void:
	# ИИ: управление занятыми землями и капитуляция
	for p in w["provinces"]:
		var occ := occupied_by(p)
		if occ < 0 or occ == game.player:
			continue
		var r := float(p.get("resist", 0.0))
		var want := "temp"
		if r > 45.0:
			want = "military"
		elif r < 15.0 and float(w["nations"][occ].gold) > 300.0:
			want = "local"
		if String(p.get("adm", "")) != want:
			p.adm = want
	for k in w["wars"].keys():
		var pr: PackedStringArray = k.split("|")
		var a := int(pr[0])
		var b := int(pr[1])
		for pair in [[a, b], [b, a]]:
			var lo: int = pair[0]
			var wi: int = pair[1]
			if lo == game.player or not w["nations"][lo].alive or not w["nations"][wi].alive:
				continue
			if not desperate(lo, wi) or randf() > 0.5:
				continue
			var t := auto_terms(wi, lo)
			if wi == game.player:
				# проигравший сам просит пощады у игрока
				if not w["pending"].any(func(x): return x.type == "capit" and int(x.from) == lo):
					w["pending"].append({"type": "capit", "from": lo, "to": wi, "terms": t})
			else:
				sim.add_log("%s капитулирует перед страной %s." % [w["nations"][lo].name, w["nations"][wi].name], "war", [lo, wi])
				apply_treaty(wi, lo, t)
			break
