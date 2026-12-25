class_name Pirates
extends RefCounted
## Пираты: логово на небольшом острове, флоты выходят на морские торговые пути,
## встают на линии и грабят корабли, пока страна не пришлёт флот.
## Можно откупиться (пираты уходят с ваших путей на год) или разгромить логово
## (через пять лет пираты заводятся снова, в другом месте).
## Всё хранится в w["pirates"], координаты — в клетках карты.

var sim
var w: Dictionary
var game

const SPEED := 1.4            # клеток в час
const MAX_FLEETS := 3
const BASE_POWER := 12.0      # сила логова при штурме
const RAID_MONTHS := 9        # сколько месяцев флот грабит, потом уходит с добычей
const RESPAWN := 60           # месяцев до новых пиратов после разгрома

## Острова-кандидаты в логово (доли карты) для «Мира Столетий»
const PRESET_BASES := [[0.36, 0.72], [0.44, 0.93], [0.385, 0.47], [0.93, 0.62], [0.555, 0.525]]


func _init(s) -> void:
	sim = s
	w = s.w
	game = s.game


func P() -> Dictionary:
	if not w.has("pirates") or typeof(w["pirates"]) != TYPE_DICTIONARY:
		w["pirates"] = {"alive": false, "base": [0.0, 0.0], "fleets": [], "next": 1, "respawn": 6, "payoff": {}, "hunts": []}
	return w["pirates"]


func init_all() -> void:
	var p := P()
	p.respawn = 0
	_new_base()


func alive() -> bool:
	return bool(P().alive)


func base_pos() -> Vector2:
	var b: Array = P().base
	return Vector2(float(b[0]), float(b[1]))


func fleets() -> Array:
	return P().fleets


# ---------- Логово ----------

func _sea(x: int, y: int) -> bool:
	var W: int = w["W"]
	var H: int = w["H"]
	if x < 0 or y < 0 or x >= W or y >= H:
		return false
	return int(w["sub_of"][y * W + x]) < 0


## Клетка моря у самого берега, ближайшая к точке (или (-1, -1))
func _coast_near(cx: int, cy: int) -> Vector2:
	var W: int = w["W"]
	var H: int = w["H"]
	for rr in range(0, 16):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if absi(dx) != rr and absi(dy) != rr:
					continue
				var x := cx + dx
				var y := cy + dy
				if x < 1 or y < 1 or x >= W - 1 or y >= H - 1 or not _sea(x, y):
					continue
				if not _sea(x + 1, y) or not _sea(x - 1, y) or not _sea(x, y + 1) or not _sea(x, y - 1):
					return Vector2(x, y)
	return Vector2(-1, -1)


func _owner_at(x: int, y: int) -> int:
	var W: int = w["W"]
	var sid := int(w["sub_of"][y * W + x])
	if sid < 0:
		return -2
	return int(w["provinces"][int(w["subs"][sid].region)].owner)


## Логово — у берега небольшого ничейного острова (или любого острова, если ничейных нет)
func _new_base() -> void:
	var p := P()
	var W: int = w["W"]
	var H: int = w["H"]
	var cands: Array = []
	for b in PRESET_BASES:
		cands.append(Vector2(float(b[0]) * W, float(b[1]) * H))
	# в случайных мирах — точки моря рядом с морскими путями
	if not w.has("geo"):
		cands.clear()
		for rk in sim.routes:
			var r: Dictionary = sim.routes[rk]
			if r.mode == "sea":
				var pts: PackedVector2Array = r.pts
				cands.append(pts[pts.size() / 2] + Vector2(randf_range(-25, 25), randf_range(-25, 25)))
	cands.shuffle()
	var best := Vector2(-1, -1)
	var best_free := false
	for c in cands:
		var spot := _coast_near(int(c.x), int(c.y))
		if spot.x < 0:
			continue
		# остров ничей? смотрим сушу рядом с найденным берегом
		var free := true
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var x := int(spot.x) + dx
				var y := int(spot.y) + dy
				if x >= 0 and y >= 0 and x < W and y < H and not _sea(x, y) and _owner_at(x, y) >= 0:
					free = false
		if best.x < 0 or (free and not best_free):
			best = spot
			best_free = free
		if best_free:
			break
	if best.x < 0:
		best = Vector2(W * 0.5, H * 0.5)
	p.base = [best.x, best.y]
	p.alive = true
	p.fleets = []
	p.hunts = []


# ---------- Время ----------

## Каждый час флоты плывут к цели
func hour() -> void:
	var p := P()
	if not bool(p.alive):
		return
	for f in p.fleets:
		var pos := Vector2(float(f.pos[0]), float(f.pos[1]))
		var goal := Vector2(float(f.goal[0]), float(f.goal[1]))
		var d := pos.distance_to(goal)
		if d <= SPEED:
			f.pos = [goal.x, goal.y]
			if String(f.state) == "out":
				f.state = "raid"
				_raid_started(f)
			elif String(f.state) == "home":
				f.state = "rest"
		else:
			var np := pos + (goal - pos) / d * SPEED
			f.pos = [np.x, np.y]
	if game.hour == 0:
		_hunts_day()


## Где флот на карте сейчас (с долей часа — плавно)
func fleet_pos(f: Dictionary) -> Vector2:
	var pos := Vector2(float(f.pos[0]), float(f.pos[1]))
	var goal := Vector2(float(f.goal[0]), float(f.goal[1]))
	var d := pos.distance_to(goal)
	if d < 0.01 or String(f.state) == "raid" or String(f.state) == "rest":
		return pos
	return pos + (goal - pos) / d * minf(d, SPEED * game.hour_fraction())


func month() -> void:
	var p := P()
	if not bool(p.alive):
		p.respawn = int(p.respawn) - 1
		if int(p.respawn) <= 0:
			_new_base()
			sim.add_log("У дальнего острова снова завелись пираты.", "bad", [])
		return
	var t := int(w.get("turn", 0))
	# откупы истекают
	for k in p.payoff.keys():
		if int(p.payoff[k]) <= t:
			p.payoff.erase(k)
	# флоты: грабят, растут, уходят домой с добычей
	for i in range(p.fleets.size() - 1, -1, -1):
		var f: Dictionary = p.fleets[i]
		match String(f.state):
			"raid":
				var r: Dictionary = sim.routes.get(String(f.rk), {})
				if r.is_empty() or _paid(int(r.a), int(r.b)):
					_send_home(f)
					continue
				_rob(f, r)
				f.months = int(f.months) + 1
				if int(f.months) % 3 == 0:
					f.ships = mini(12, int(f.ships) + 1)
				if int(f.months) >= RAID_MONTHS:
					_send_home(f)
			"rest":
				# отдохнули — снова в море
				f.months = int(f.months) + 1
				if int(f.months) >= 3:
					p.fleets.remove_at(i)
	if p.fleets.size() < MAX_FLEETS and randf() < 0.45:
		_spawn()
	_ai_month()


func _paid(a: int, b: int) -> bool:
	var po: Dictionary = P().payoff
	return po.has(str(a)) or po.has(str(b))


## Самый ходовой морской путь недалеко от логова
func _pick_route() -> String:
	var bp := base_pos()
	var busy := {}
	for f in P().fleets:
		busy[String(f.get("rk", ""))] = true
	var best := ""
	var bs := 0.0
	for rk in sim.routes:
		var r: Dictionary = sim.routes[rk]
		if r.mode != "sea" or busy.has(rk) or _paid(int(r.a), int(r.b)):
			continue
		var pts: PackedVector2Array = r.pts
		if pts.size() < 3:
			continue
		var mid := pts[pts.size() / 2]
		var d := bp.distance_to(mid)
		if d > 320:
			continue
		var fl := float(sim.route_flow.get(rk, 0.0)) + 1.0
		var sc := fl / (1.0 + d / 80.0)
		if sc > bs:
			bs = sc
			best = rk
	return best


func _spawn() -> void:
	var p := P()
	var rk := _pick_route()
	if rk == "":
		return
	var r: Dictionary = sim.routes[rk]
	var pts: PackedVector2Array = r.pts
	# встаём на путь там, где он ближе к логову
	var bp := base_pos()
	var bi := pts.size() / 2
	var bd := INF
	for i in range(pts.size() / 5, pts.size() * 4 / 5):
		var d := bp.distance_squared_to(pts[i])
		if d < bd:
			bd = d
			bi = i
	var spot := pts[bi]
	var f := {"id": int(p.next), "pos": [bp.x, bp.y], "goal": [spot.x, spot.y], "state": "out", "rk": rk,
		"ships": 3 + randi() % 4, "loot": 0.0, "months": 0}
	p.next = int(p.next) + 1
	p.fleets.append(f)


func _send_home(f: Dictionary) -> void:
	var bp := base_pos()
	f.goal = [bp.x, bp.y]
	f.state = "home"
	f.months = 0


func _raid_started(f: Dictionary) -> void:
	var r: Dictionary = sim.routes.get(String(f.rk), {})
	if r.is_empty():
		return
	var a := int(r.a)
	var b := int(r.b)
	sim.add_log("Пираты (%d кораблей) встали на морском пути между странами %s и %s и грабят купцов." % [int(f.ships), sim.nation(a).name, sim.nation(b).name], "bad", [a, b])
	if a == game.player or b == game.player:
		sim.event.emit("toast", {"text": "Пираты грабят ваш морской путь со страной %s. Пошлите флот или откупитесь — в окне «Торговля»." % sim.nation(b if a == game.player else a).name})


## Месяц грабежа: обе страны теряют часть оборота пути, добыча копится у пиратов
func _rob(f: Dictionary, r: Dictionary) -> void:
	var fl := float(sim.route_flow.get(String(f.rk), 0.0))
	var take := clampf(fl * 0.18 + float(f.ships) * 1.5, 2.0, 60.0)
	for id in [int(r.a), int(r.b)]:
		var n: Dictionary = sim.nation(id)
		var g := minf(take * 0.5, maxf(0.0, float(n.gold)))
		n.gold = float(n.gold) - g
		f.loot = float(f.loot) + g


## Путь под пиратами: доставка дороже, торговли меньше
func raided(rk: String) -> bool:
	for f in P().fleets:
		if String(f.state) == "raid" and String(f.rk) == rk:
			return true
	return false


## Пираты на путях страны
func raids_on(nid: int) -> Array:
	var out: Array = []
	for f in P().fleets:
		if String(f.state) != "raid":
			continue
		var r: Dictionary = sim.routes.get(String(f.rk), {})
		if not r.is_empty() and (int(r.a) == nid or int(r.b) == nid):
			out.append(f)
	return out


# ---------- Ответ стран ----------

func hunting(nid: int, fid: int) -> bool:
	for h in P().hunts:
		if int(h.nid) == nid and int(h.fid) == fid:
			return true
	return false


## Послать флот на пиратов: сколько дней идти
func send_navy(nid: int, fid: int) -> Dictionary:
	var f := fleet_by_id(fid)
	if f.is_empty():
		return {"ok": false, "why": "Пиратов там уже нет."}
	if sim.navy(nid) < 2.0:
		return {"ok": false, "why": "Нет флота: постройте верфь или военный порт."}
	if hunting(nid, fid):
		return {"ok": false, "why": "Флот уже в пути."}
	var cap: Dictionary = w["provinces"][int(sim.nation(nid).capital)]
	var dist := Vector2(float(cap.x), float(cap.y)).distance_to(fleet_pos(f))
	var days := clampi(int(dist / 40.0) + 2, 2, 20)
	P().hunts.append({"nid": nid, "fid": fid, "days": days})
	return {"ok": true, "days": days}


func fleet_by_id(fid: int) -> Dictionary:
	for f in P().fleets:
		if int(f.id) == fid:
			return f
	return {}


func _hunts_day() -> void:
	var p := P()
	for i in range(p.hunts.size() - 1, -1, -1):
		var h: Dictionary = p.hunts[i]
		h.days = int(h.days) - 1
		if int(h.days) > 0:
			continue
		p.hunts.remove_at(i)
		var f := fleet_by_id(int(h.fid))
		if f.is_empty():
			continue
		_sea_fight(int(h.nid), f)


## Бой флота страны с пиратами: пираты лихие, у них сила полтора корабля за корабль
func _sea_fight(nid: int, f: Dictionary) -> void:
	var nv = sim.navy(nid)
	var pp := float(f.ships) * 1.5
	var ch = nv / maxf(1.0, nv + pp)
	var n: Dictionary = sim.nation(nid)
	if randf() < ch:
		var loot := float(f.loot)
		n.gold = float(n.gold) + loot
		P().fleets.erase(f)
		sim.add_log("Флот страны %s разбил пиратов (%d кораблей) и вернул %d монет добычи." % [n.name, int(f.ships), int(loot)], "good", [nid])
		if nid == game.player:
			sim.event.emit("toast", {"text": "Ваш флот разбил пиратов и вернул %d монет." % int(loot)})
	else:
		var lost := 1 + randi() % 3
		var st: Dictionary = n.get("stock", {})
		st["ships"] = maxf(0.0, float(st.get("ships", 0)) - lost)
		f.ships = mini(12, int(f.ships) + 1)
		sim.add_log("Пираты отбились от флота страны %s: потоплено %d кораблей." % [n.name, lost], "bad", [nid])
		if nid == game.player:
			sim.event.emit("toast", {"text": "Пираты отбились: вы потеряли %d кораблей." % lost})


## Откуп: пираты год не трогают пути страны
func payoff_cost(nid: int) -> int:
	var tot := 0.0
	for f in raids_on(nid):
		tot += 25.0 + float(f.ships) * 12.0
	return int(round(maxf(40.0, tot)))


func pay_off(nid: int) -> Dictionary:
	var c := payoff_cost(nid)
	var n: Dictionary = sim.nation(nid)
	if float(n.gold) < c:
		return {"ok": false, "why": "Не хватает монет: нужно %d." % c}
	n.gold = float(n.gold) - c
	P().payoff[str(nid)] = int(w.get("turn", 0)) + 12
	for f in raids_on(nid):
		f.loot = float(f.loot) + c / maxf(1.0, raids_on(nid).size())
		_send_home(f)
	sim.add_log("%s откупилась от пиратов: %d монет, год пираты не тронут её купцов." % [n.name, c], "info", [nid])
	return {"ok": true}


## Разгромить логово: нужен сильный флот
func storm_base(nid: int) -> Dictionary:
	if not alive():
		return {"ok": false, "why": "Логова нет."}
	var nv = sim.navy(nid)
	if nv < 8.0:
		return {"ok": false, "why": "Нужен флот хотя бы 8 кораблей."}
	var n: Dictionary = sim.nation(nid)
	if float(n.gold) < 120:
		return {"ok": false, "why": "Поход стоит 120 монет."}
	n.gold = float(n.gold) - 120
	var defend := BASE_POWER
	for f in P().fleets:
		if String(f.state) == "rest" or String(f.state) == "home":
			defend += float(f.ships)
	var ch = nv / (nv + defend)
	if randf() < ch:
		var loot := 0.0
		for f in P().fleets:
			loot += float(f.loot)
		loot += 80.0
		n.gold = float(n.gold) + loot
		var p := P()
		p.alive = false
		p.fleets = []
		p.hunts = []
		p.respawn = RESPAWN
		sim.add_log("Флот страны %s сжёг логово пиратов и забрал %d монет добычи." % [n.name, int(loot)], "good", [nid])
		return {"ok": true, "won": true, "loot": int(loot)}
	var st: Dictionary = n.get("stock", {})
	st["ships"] = maxf(0.0, float(st.get("ships", 0)) - 3)
	sim.add_log("Штурм логова пиратов провалился: флот страны %s потерял 3 корабля." % n.name, "bad", [nid])
	return {"ok": true, "won": false}


func storm_chance(nid: int) -> float:
	var nv = sim.navy(nid)
	var defend := BASE_POWER
	for f in P().fleets:
		if String(f.state) == "rest" or String(f.state) == "home":
			defend += float(f.ships)
	return nv / maxf(1.0, nv + defend)


## Страны с флотом сами гоняют пиратов со своих путей
func _ai_month() -> void:
	# ИИ как игрок: сильный флот жжёт логово, слабый откупается, если пираты грабят его пути
	for n in w["nations"]:
		var nid: int = n.id
		if not n.alive or nid == game.player or raids_on(nid).is_empty():
			continue
		if alive() and sim.navy(nid) >= 10.0 and storm_chance(nid) > 0.6 and float(n.gold) > 400.0 and randf() < 0.25:
			storm_base(nid)
		elif sim.navy(nid) < 3.0 and float(n.gold) > float(payoff_cost(nid)) * 3.0 and int(P().payoff.get(str(nid), 0)) <= int(w.get("turn", 0)) and randf() < 0.4:
			pay_off(nid)
	for f in P().fleets:
		if String(f.state) != "raid":
			continue
		var r: Dictionary = sim.routes.get(String(f.rk), {})
		if r.is_empty():
			continue
		for id in [int(r.a), int(r.b)]:
			if id == game.player or hunting(id, int(f.id)):
				continue
			if sim.navy(id) >= float(f.ships) * 1.6 and randf() < 0.5:
				send_navy(id, int(f.id))
				break
