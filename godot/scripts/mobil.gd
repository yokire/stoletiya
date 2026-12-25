class_name Mobil
extends RefCounted
## Мобилизация: войско не стоит в каждом городе, его собирают из людей областей.
## У каждой области свой резерв (годные к службе мужчины), часть уже призвана.
## Сбор занимает дни, стоит денег, а призванные не работают в полях и мастерских.
## В столице — только небольшая постоянная стража (против разбойников и для вольных городов).
## Демобилизация возвращает людей домой не сразу, а за пару месяцев.
## Единица — тысяча воинов, как и везде в игре.

const LEVELS := {
	0: {"name": "Мирное время", "share": 0.35, "note": "служат добровольцы; хозяйство не страдает"},
	1: {"name": "Частичная мобилизация", "share": 0.65, "note": "призывают молодых и холостых; поля пустеют заметно"},
	2: {"name": "Полная мобилизация", "share": 1.0, "note": "под ружьё все годные; хозяйство и порядок страдают"},
}
## Военные традиции народов: какая доля мужчин годится в войско
const TRADITION := {"steppe": 1.35, "north": 1.2, "highland": 1.2, "tsar": 1.1, "west": 1.0, "jungle": 1.05,
	"sultan": 0.95, "ashur": 1.0, "republic": 0.8, "priest": 0.85}

var sim
var w: Dictionary
var game


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


func st(n: Dictionary) -> Dictionary:
	if not n.has("mob"):
		n.mob = {"level": 0, "queue": [], "ret": []}
	return n.mob


# ---------- Резервы ----------

## Сколько тысяч годных к службе в области (без учёта уже призванных)
func reserve(p: Dictionary) -> float:
	var o: int = p.owner
	if o < 0:
		return 0.0
	var n: Dictionary = w["nations"][o]
	var men := float(p.pop) * 100.0 / 1000.0 * 0.5  # мужчины, тысяч (в игре один «житель» — сто человек)
	var fit := men * 0.32                            # в годах службы
	var trad: float = TRADITION.get(String(n.get("culture", "west")), 1.0)
	# бедный и неверный край даёт меньше; развитой — больше обученных
	var loy := 0.6 + 0.4 * clampf(float(n.get("stability", 60.0)) / 100.0, 0.0, 1.0)
	var wealth := 0.85 + 0.05 * minf(6.0, float(p.dev))
	# полям нужны руки: часть крестьян не призовёшь никогда
	var farm_keep := 0.75
	var ruin = 1.0 - 0.5 * sim.region_ruin(p)
	var keep = 1.0 - sim.occup.ceded_share(p)
	return fit * 0.12 * trad * loy * wealth * farm_keep * ruin * keep


func drawn(p: Dictionary) -> float:
	return float(p.get("drawn", 0.0))


## Сколько ещё можно призвать в области при нынешнем уровне мобилизации
func available(p: Dictionary) -> float:
	if p.owner < 0 or _occupied(p):
		return 0.0
	var n: Dictionary = w["nations"][p.owner]
	var share: float = LEVELS[int(st(n).level)].share
	var tired := 1.0 - clampf(float(n.get("weary", 0.0)) / 200.0, 0.0, 0.4)
	return maxf(0.0, reserve(p) * share * tired - drawn(p))


func _occupied(p: Dictionary) -> bool:
	return int(w["subs"][p.city].occ) >= 0


func total_available(nid: int) -> float:
	var s := 0.0
	for p in sim.provinces_of(nid):
		s += available(p)
	return s


func total_reserve(nid: int) -> float:
	var s := 0.0
	for p in sim.provinces_of(nid):
		s += reserve(p)
	return s


func total_drawn(nid: int) -> float:
	var s := 0.0
	for p in sim.provinces_of(nid):
		s += drawn(p)
	return s


func queued(nid: int) -> int:
	var s := 0
	for q in st(w["nations"][nid]).queue:
		s += int(q.units)
	return s


# ---------- Стража столицы ----------

func guard_cap(nid: int) -> int:
	var n: Dictionary = w["nations"][nid]
	var cp: Dictionary = w["provinces"][int(n.capital)]
	var small = sim.provinces_of(nid).size() <= 3
	return 2 + int(cp.dev) / 2 + (2 if small else 0)


func hire_guard(nid: int, count: int) -> Dictionary:
	var n: Dictionary = w["nations"][nid]
	var cp: Dictionary = w["provinces"][int(n.capital)]
	if cp.owner != nid:
		return {"ok": false, "why": "Столица не в ваших руках."}
	var room := guard_cap(nid) - int(cp.army)
	if room <= 0:
		return {"ok": false, "why": "Стража столицы полная (%d тыс.). Большое войско собирают мобилизацией." % guard_cap(nid)}
	var uc: float = sim.unit_cost(nid) * 1.2
	var can := mini(mini(count, room), int(floor(float(n.gold) / uc)))
	can = mini(can, int(available(cp)))
	if can <= 0:
		return {"ok": false, "why": "Не хватает монет или людей в столичной области."}
	n.gold = float(n.gold) - can * uc
	cp.army = int(cp.army) + can
	cp.drawn = drawn(cp) + can
	return {"ok": true, "count": can, "cost": can * uc}


# ---------- Мобилизация ----------

func days_for(units: int, nid: int) -> int:
	var barr: int = sim.bld_count(nid).get("barracks", 0)
	var lvl := int(st(w["nations"][nid]).level)
	var d := 8.0 + float(units) * 1.6
	d *= 1.0 - minf(0.4, barr * 0.1)
	d *= [1.0, 0.85, 0.7][lvl]
	return maxi(3, int(round(d)))


func cost_for(units: int, nid: int) -> float:
	return roundf(float(units) * sim.unit_cost(nid))


## Призвать войско из области: люди собираются в главном городе области за несколько дней.
## militia — городское ополчение: быстро, дёшево, но всё ополченцы
func mobilize(nid: int, pid: int, count: int, militia := false, rally := -1) -> Dictionary:
	var p: Dictionary = w["provinces"][pid]
	var n: Dictionary = w["nations"][nid]
	if p.owner != nid:
		return {"ok": false, "why": "Это не ваша область."}
	if _occupied(p):
		return {"ok": false, "why": "Город области занят врагом."}
	var av := int(floor(available(p)))
	if militia:
		av = mini(av, 2 + int(p.dev))
	var uc: float = sim.unit_cost(nid) * (0.45 if militia else 1.0)
	var can := mini(count, av)
	can = mini(can, int(floor(float(n.gold) / uc)))
	if can <= 0:
		if av <= 0:
			return {"ok": false, "why": "В области не осталось годных к службе. Поднимите уровень мобилизации или ищите людей в других областях."}
		return {"ok": false, "why": "Не хватает монет."}
	n.gold = float(n.gold) - can * uc
	p.drawn = drawn(p) + can
	var days := 3 + can / 2 if militia else days_for(can, nid)
	st(n).queue.append({"pid": pid, "units": can, "left": days, "total": days, "militia": militia, "rally": rally})
	return {"ok": true, "count": can, "cost": can * uc, "days": days}


## Призыв по всей стране: из каждой области понемногу, пропорционально её резерву
func mobilize_all(nid: int, count: int, rally := -1) -> Dictionary:
	if rally < 0:
		rally = int(w["nations"][nid].capital)
	var provs: Array = sim.provinces_of(nid).filter(func(p): return available(p) >= 1.0)
	if provs.is_empty():
		return {"ok": false, "why": "Резервы исчерпаны."}
	var tot := 0.0
	for p in provs:
		tot += available(p)
	var got := 0
	var cost := 0.0
	for p in provs:
		var k := int(round(float(count) * available(p) / tot))
		if k <= 0:
			continue
		var r := mobilize(nid, p.id, k, false, rally)
		if r.ok:
			got += int(r.count)
			cost += float(r.cost)
	return {"ok": got > 0, "count": got, "cost": cost, "why": "Не хватает монет или людей."}


func cancel(nid: int, i: int) -> void:
	var q: Array = st(w["nations"][nid]).queue
	if i < 0 or i >= q.size():
		return
	var it: Dictionary = q[i]
	var p: Dictionary = w["provinces"][int(it.pid)]
	p.drawn = maxf(0.0, drawn(p) - float(it.units))
	q.remove_at(i)


func set_level(nid: int, lvl: int) -> void:
	var n: Dictionary = w["nations"][nid]
	var old := int(st(n).level)
	st(n).level = clampi(lvl, 0, 2)
	if lvl > old:
		sim.add_log("%s объявляет: %s." % [n.name, String(LEVELS[lvl].name).to_lower()], "war", [nid])
		if lvl == 2:
			n.stability = maxf(0.0, float(n.stability) - 4.0)


## Распустить войско: люди возвращаются домой за два месяца, раненые — не все
func demobilize(a: Dictionary) -> Dictionary:
	var nid: int = a.owner
	var n: Dictionary = w["nations"][nid]
	var sb: Dictionary = w["subs"][a.at]
	var home: int = sb.region
	if w["provinces"][home].owner != nid:
		home = int(n.capital)
	var men := int(a.units)
	var mercs := mini(int(n.get("mercs", 0)), men) if a.get("merc", false) else 0
	if mercs > 0:
		n.mercs = int(n.mercs) - mercs
	var back := int(round(float(men - mercs) * 0.9))
	if back > 0:
		st(n).ret.append({"pid": home, "units": back, "left": 2})
	if int(a.get("gen", -1)) >= 0:
		a.gen = -1
	w["armies"].erase(a)
	return {"ok": true, "back": back}


# ---------- Ход времени ----------

func day() -> void:
	for n in w["nations"]:
		if not n.alive or not n.has("mob"):
			continue
		var q: Array = n.mob.queue
		for i in range(q.size() - 1, -1, -1):
			var it: Dictionary = q[i]
			it.left = int(it.left) - 1
			if int(it.left) > 0:
				continue
			q.remove_at(i)
			var p: Dictionary = w["provinces"][int(it.pid)]
			if int(it.get("rally", -1)) >= 0:
				p = w["provinces"][int(it.rally)]
			var at: int = p.city
			if p.owner != n.id or int(w["subs"][at].occ) >= 0:
				at = w["provinces"][int(n.capital)].city
			var a := {"id": w["next_army"], "owner": n.id, "units": int(it.units), "at": at, "path": [], "prog": 0.0, "edge": 0.0}
			if it.get("militia", false):
				a.regs = {"militia": float(it.units)}
				a.morale = 60.0
			# в месте сбора уже стоит своё войско — пополняем его
			var join: Dictionary = {}
			for b in w["armies"]:
				if int(b.owner) == int(n.id) and int(b.at) == at and b.path.is_empty() and int(b.get("siege", -1)) < 0 and int(b.get("battle", -1)) < 0 and not b.get("merc", false):
					join = b
					break
			if not join.is_empty():
				sim.war.comp(a)
				sim.war.merge_into(join, a)
				join.units = int(join.units) + int(a.units)
				continue
			w["next_army"] += 1
			w["armies"].append(a)
			sim.war.comp(a)
			if n.id == game.player:
				sim.event.emit("toast", {"text": "Войско собрано в городе %s: %d тыс." % [w["subs"][at].name, int(it.units)]})


func month() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		var m := st(n)
		# возвращение домой
		var ret: Array = m.ret
		for i in range(ret.size() - 1, -1, -1):
			var r: Dictionary = ret[i]
			r.left = int(r.left) - 1
			if int(r.left) <= 0:
				var p: Dictionary = w["provinces"][int(r.pid)]
				p.drawn = maxf(0.0, drawn(p) - float(r.units))
				ret.remove_at(i)
		# новые поколения подрастают: призванные и погибшие понемногу восполняются
		for p in sim.provinces_of(n.id):
			if drawn(p) > 0.0:
				var regen := maxf(0.05, reserve(p) * 0.012)
				p.drawn = maxf(_in_service_floor(p), drawn(p) - regen)
		# старое число новобранцев в казне — для прежних кнопок и ИИ
		n.manpower = total_available(n.id)
		# полная мобилизация долго — порядок падает
		if int(m.level) == 2:
			n.stability = maxf(0.0, float(n.stability) - 0.4)
		# сколько месяцев народ под ружьём: чем дольше, тем глубже кризис в хозяйстве
		if total_drawn(n.id) >= 1.0:
			m.months = int(m.get("months", 0)) + 1
			if int(m.months) > 12:
				n.stability = maxf(0.0, float(n.stability) - 0.2)
		else:
			m.months = maxi(0, int(m.get("months", 0)) - 2)
		# усталость от войны: вассалы ропщут
		var wr := float(n.get("weary", 0.0))
		if wr > 30.0:
			for v in sim.court.vassals_of(int(n.id)):
				v.loy = float(v.loy) - (wr - 30.0) / 40.0
		if n.id != game.player:
			_ai(n)


func _in_service_floor(_p: Dictionary) -> float:
	return 0.0


## Какая доля рабочих рук ушла в войско (0…1)
func labor_loss(nid: int) -> float:
	# доля годных к службе мужчин, которых забрали из хозяйства (наёмники не в счёт)
	var pool := total_reserve(nid)
	if pool <= 0:
		return 0.0
	var serving := float(sim.strength(nid) + queued(nid)) - float(w["nations"][nid].get("mercs", 0))
	return clampf(serving / pool, 0.0, 1.0)


## Множители хозяйства от мобилизации: [доход от товаров, налоги]
var _ek := {}


func econ_k(nid: int) -> Array:
	var t := int(w.get("turn", 0))
	if _ek.has(nid) and int(_ek[nid][0]) == t:
		return _ek[nid][1]
	var v := _econ_k(nid)
	_ek[nid] = [t, v]
	return v


func _econ_k(nid: int) -> Array:
	var ll := labor_loss(nid)
	# небольшая армия почти незаметна, большая — сильно бьёт по полям;
	# долгая служба (больше года) углубляет удар до полутора раз
	var mo := int(st(w["nations"][nid]).get("months", 0))
	var deep := 1.0 + clampf((mo - 6) / 36.0, 0.0, 0.5)
	var hit := clampf(ll * 0.4 * deep, 0.0, 0.45)
	return [1.0 - hit, 1.0 - hit * 0.6, ll]


## Месяцев под ружьём подряд
func months_under_arms(nid: int) -> int:
	return int(st(w["nations"][nid]).get("months", 0))


# ---------- ИИ ----------

## Сколько войска ИИ хочет держать: в мире — небольшое постоянное войско, на войне и под угрозой — больше
func ai_target(nid: int) -> int:
	var n: Dictionary = w["nations"][nid]
	var eco: Dictionary = sim.economy(nid)
	var dev := float(eco.get("dev", 5.0))
	var spare := maxf(0.0, float(n.gold) - 600.0)
	var t := int(dev * 0.7) + guard_cap(nid)
	if not sim.enemies_of(nid).is_empty():
		t = int(dev * 1.6) + 10
	elif int(st(n).level) >= 1:
		t = int(dev * 1.2) + 4
	# богатая казна идёт в войско: гонка сил с соседями
	t += mini(int(dev * 0.9), int(spare / 220.0))
	# не больше, чем можно прокормить: содержание не должно съедать доход
	if float(eco.get("net", 0.0)) < 0 and float(n.gold) < 800:
		t = mini(t, sim.strength(nid))
	return t

func _ai(n: Dictionary) -> void:
	var nid: int = n.id
	var enemies: Array = sim.enemies_of(nid)
	var threat := not enemies.is_empty()
	if not threat:
		# соседи-соперники сильнее нас — готовимся
		var rv: int = sim.war.rival(nid)
		if rv >= 0 and sim.strength(rv) > sim.strength(nid) * 1.4:
			threat = true
	var want := 0
	if not enemies.is_empty():
		var es := 0
		for e in enemies:
			es += sim.strength(e.id)
		want = 2 if es > sim.strength(nid) * 1.2 else 1
	elif threat:
		want = 1
	# готовим войну: войско собирают заранее
	if n.has("war_plan"):
		want = maxi(want, 1)
	# казна не тянет — не держим полную мобилизацию
	var eco: Dictionary = sim.economy(nid)
	if float(eco.get("net", 0.0)) < -50.0 and float(n.gold) < 300.0:
		want = mini(want, 1 if not enemies.is_empty() else 0)
	if want != int(st(n).level):
		set_level(nid, want)
	# стража столицы
	var cp: Dictionary = w["provinces"][int(n.capital)]
	if cp.owner == nid and int(cp.army) < guard_cap(nid) and float(n.gold) > 200.0:
		hire_guard(nid, 1)
	# мир: распускаем лишнее войско, кроме стражи
	if enemies.is_empty():
		var extra = sim.strength(nid) - int(ai_target(nid) * 1.15)
		for a in sim.armies_of(nid).duplicate():
			if extra <= 0:
				break
			if a.path.is_empty() and int(a.get("siege", -1)) < 0 and int(a.get("levy", -1)) < 0 and int(a.get("battle", -1)) < 0 and int(a.units) <= extra + 2:
				var sb: Dictionary = w["subs"][a.at]
				if w["provinces"][sb.region].owner == nid:
					extra -= int(a.units)
					demobilize(a)


# ---------- Переход старых сохранений и новой игры ----------

## Гарнизоны всех городов, кроме столицы, уходят в резерв; в столице остаётся стража
func convert_garrisons() -> void:
	for n in w["nations"]:
		if not n.alive:
			continue
		st(n)
		var cap := int(n.capital)
		for p in sim.provinces_of(n.id):
			if p.id == cap:
				var g := mini(int(p.army), guard_cap(n.id))
				p.drawn = drawn(p) + g
				p.army = g
			else:
				p.army = 0
		n.manpower = total_available(n.id)


func init_all() -> void:
	convert_garrisons()
	w["mobil_v"] = 1


func apply_save() -> void:
	if int(w.get("mobil_v", 0)) < 1:
		convert_garrisons()
		w["mobil_v"] = 1
	for n in w["nations"]:
		var m := st(n)
		m.level = int(m.get("level", 0))
		for q in m.queue:
			q.pid = int(q.pid)
			q.units = int(q.units)
			q.left = int(q.left)
			q.total = int(q.total)
		for r in m.ret:
			r.pid = int(r.pid)
			r.units = int(r.units)
			r.left = int(r.left)
