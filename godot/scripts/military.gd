class_name Military
extends RefCounted
## Средневековая военная система: типы войск, состав армий, полководцы, тактика,
## сражения с отчётом, осады, снабжение, наёмники и вассальные войска.
## Только средневековье: никаких пушек, ружей и современной техники.

## Отряд — 1000 воинов. cost — наём, upkeep — содержание в год, speed — множитель
## времени в пути (меньше — быстрее), supply — сколько съедает снабжения.
const UNITS := {
	"militia": {"name": "Крестьянское ополчение", "short": "Ополчение", "cls": "inf", "cost": 6.0, "upkeep": 1.0, "atk": 0.6, "def": 0.7, "speed": 1.0, "morale": 40, "supply": 0.8, "req": [], "vs": {}},
	"spearmen": {"name": "Копейщики", "short": "Копейщики", "cls": "inf", "cost": 10.0, "upkeep": 1.6, "atk": 0.9, "def": 1.25, "speed": 1.0, "morale": 55, "supply": 1.0, "req": [], "vs": {"cav": 1.7}},
	"swordsmen": {"name": "Мечники", "short": "Мечники", "cls": "inf", "cost": 14.0, "upkeep": 2.0, "atk": 1.35, "def": 1.05, "speed": 1.0, "morale": 60, "supply": 1.0, "req": ["iron"], "vs": {"inf": 1.15}},
	"archers": {"name": "Лучники", "short": "Лучники", "cls": "ranged", "cost": 11.0, "upkeep": 1.6, "atk": 1.15, "def": 0.6, "speed": 1.0, "morale": 50, "supply": 0.9, "req": [], "vs": {"inf": 1.3}},
	"crossbowmen": {"name": "Арбалетчики", "short": "Арбалетчики", "cls": "ranged", "cost": 15.0, "upkeep": 2.0, "atk": 1.4, "def": 0.8, "speed": 1.05, "morale": 55, "supply": 1.0, "req": ["iron"], "vs": {"cav": 1.35, "inf": 1.15}},
	"heavy_inf": {"name": "Тяжёлая пехота", "short": "Тяж. пехота", "cls": "inf", "cost": 20.0, "upkeep": 2.8, "atk": 1.45, "def": 1.7, "speed": 1.25, "morale": 70, "supply": 1.3, "req": ["iron"], "vs": {"ranged": 1.2}},
	"light_cav": {"name": "Лёгкая кавалерия", "short": "Лёгк. конница", "cls": "cav", "cost": 18.0, "upkeep": 2.6, "atk": 1.25, "def": 0.8, "speed": 0.65, "morale": 60, "supply": 1.5, "req": ["horses"], "vs": {"ranged": 1.6}},
	"heavy_cav": {"name": "Тяжёлая кавалерия", "short": "Тяж. конница", "cls": "cav", "cost": 26.0, "upkeep": 3.6, "atk": 1.95, "def": 1.3, "speed": 0.8, "morale": 75, "supply": 1.8, "req": ["horses", "iron"], "vs": {"inf": 1.25, "ranged": 1.4}},
	"knights": {"name": "Рыцари", "short": "Рыцари", "cls": "cav", "cost": 34.0, "upkeep": 4.6, "atk": 2.4, "def": 1.75, "speed": 0.85, "morale": 90, "supply": 2.0, "req": ["horses", "iron"], "vs": {"inf": 1.3, "ranged": 1.4}},
	"mercs": {"name": "Наёмники", "short": "Наёмники", "cls": "inf", "cost": 0.0, "upkeep": 0.0, "atk": 1.5, "def": 1.3, "speed": 1.0, "morale": 70, "supply": 1.1, "req": [], "vs": {}},
	"engineers": {"name": "Осадные инженеры", "short": "Инженеры", "cls": "siege", "cost": 16.0, "upkeep": 2.0, "atk": 0.3, "def": 0.4, "speed": 1.3, "morale": 45, "supply": 0.9, "req": [], "vs": {}},
}
const RECRUIT_ORDER := ["militia", "spearmen", "swordsmen", "archers", "crossbowmen", "heavy_inf", "light_cav", "heavy_cav", "knights", "engineers"]

const STANCES := {
	"aggressive": {"name": "Агрессивная атака", "note": "сила +15%, но и потери больше на 20%"},
	"cautious": {"name": "Осторожное наступление", "note": "потери меньше на 15%"},
	"defensive": {"name": "Оборонительная позиция", "note": "в обороне сила +20%"},
	"hold": {"name": "Удержание территории", "note": "стоит на месте, в обороне +10%, не идёт за врагом"},
	"retreat": {"name": "Отступление", "note": "уходит от боя к своим землям, теряя часть людей"},
	"ambush": {"name": "Засада", "note": "в лесу и холмах сила +35%, на равнине −10%"},
}

const WEATHER := {
	"clear": {"name": "ясно"},
	"rain": {"name": "дождь", "note": "луки и арбалеты слабее"},
	"snow": {"name": "снег", "note": "все слабее, конница особенно"},
	"fog": {"name": "туман", "note": "засады сильнее"},
	"heat": {"name": "зной", "note": "тяжёлые войска быстрее устают"},
}

const TRAITS := {
	"brave": {"name": "Смелый", "skill": "off"},
	"careful": {"name": "Осторожный", "skill": "def"},
	"cunning": {"name": "Хитрый", "skill": "siege"},
	"rider": {"name": "Прирождённый всадник", "skill": "cav"},
	"thrifty": {"name": "Бережливый", "skill": "supply"},
	"cruel": {"name": "Жестокий", "skill": "off"},
	"noble": {"name": "Благородный", "skill": "def"},
	"stubborn": {"name": "Упрямый", "skill": "def"},
}
const SKILLS := {"off": "Наступление", "def": "Оборона", "siege": "Осады", "cav": "Конные битвы", "supply": "Снабжение"}
const RANKS := ["Сотник", "Рыцарь", "Барон", "Граф", "Маршал", "Великий полководец"]
const GEN_COST := [40, 90, 160]
const GEN_MAX := 6

const MERC_NAMES := ["Чёрная рота", "Белые копья", "Вольные клинки", "Железные волки", "Рота Серого Ворона",
	"Сыны бури", "Золотые щиты", "Лесные стрелки", "Братство Алой Розы", "Северные секиры", "Пёстрая рота",
	"Каменные щиты", "Степные всадники", "Кровавые знамёна"]
const VASSAL_TITLES := ["Барон", "Граф", "Герцог", "Ландграф", "Маркграф"]

const SIEGE_EQUIP := {
	"ram": {"name": "Таран", "days": 6, "bonus": 0.25},
	"tower": {"name": "Осадная башня", "days": 12, "bonus": 0.35},
	"catapult": {"name": "Катапульта", "days": 10, "bonus": 0.3},
	"trebuchet": {"name": "Требушет", "days": 18, "bonus": 0.5},
}


# ---------- Состав ----------

static func total(r: Dictionary) -> int:
	var t := 0
	for k in r:
		t += int(r[k])
	return t


static func add(dst: Dictionary, src: Dictionary) -> void:
	for k in src:
		dst[k] = int(dst.get(k, 0)) + int(src[k])
		if dst[k] <= 0:
			dst.erase(k)


## Забрать n отрядов поровну из всех видов войск
static func take(r: Dictionary, n: int) -> Dictionary:
	var tot := total(r)
	var out := {}
	if tot <= 0 or n <= 0:
		return out
	n = mini(n, tot)
	var keys: Array = r.keys()
	var got := 0
	var rem: Array = []
	for k in keys:
		var exact := float(r[k]) * n / tot
		var f := int(floor(exact))
		if f > 0:
			out[k] = f
			got += f
		rem.append([exact - f, k])
	rem.sort_custom(func(a, b): return a[0] > b[0])
	var i := 0
	while got < n and i < rem.size():
		var k: String = rem[i][1]
		if int(out.get(k, 0)) < int(r[k]):
			out[k] = int(out.get(k, 0)) + 1
			got += 1
		i += 1
	for k in out:
		r[k] = int(r[k]) - int(out[k])
		if r[k] <= 0:
			r.erase(k)
	return out


## Потери поровну по видам; возвращает, сколько каких отрядов погибло
static func lose(r: Dictionary, n: int) -> Dictionary:
	return take(r, n)


static func recount(a: Dictionary) -> void:
	a.units = total(a.regs)


static func recount_p(p: Dictionary) -> void:
	p.army = total(p.get("regs", {}))


static func describe(r: Dictionary) -> String:
	var parts: Array = []
	for k in RECRUIT_ORDER + ["mercs"]:
		if r.has(k) and int(r[k]) > 0:
			parts.append("%s %d" % [UNITS[k]["short"].to_lower(), int(r[k])])
	return ", ".join(parts)


static func class_share(r: Dictionary) -> Dictionary:
	var tot := float(maxi(1, total(r)))
	var s := {"inf": 0.0, "ranged": 0.0, "cav": 0.0, "siege": 0.0}
	for k in r:
		s[UNITS[k]["cls"]] += r[k] / tot
	return s


## Скорость армии: самый медленный вид войск задаёт шаг
static func speed_mult(r: Dictionary) -> float:
	var m := 0.0
	for k in r:
		if int(r[k]) > 0:
			m = maxf(m, float(UNITS[k]["speed"]))
	return m if m > 0 else 1.0


static func new_army(sim, owner: int, regs: Dictionary, at: int) -> Dictionary:
	var a := {"id": sim.w["next_army"], "owner": owner, "regs": regs, "units": total(regs), "at": at, "path": [],
		"prog": 0.0, "edge": 0.0, "morale": 80.0, "supply": 100.0, "exp": 0.0, "gen": -1, "stance": "cautious",
		"reserve": false, "merc": -1, "levy": -1, "siege": -1, "retreat_to": -1}
	sim.w["next_army"] = int(sim.w["next_army"]) + 1
	sim.w["armies"].append(a)
	return a


# ---------- Полководцы ----------

static func make_general(sim, owner: int, level := 1) -> Dictionary:
	var trait_key: String = TRAITS.keys().pick_random()
	var skills := {"off": 0, "def": 0, "siege": 0, "cav": 0, "supply": 0}
	skills[TRAITS[trait_key]["skill"]] = 1
	for _i in level - 1:
		skills[skills.keys().pick_random()] += 1
	var provs: Array = sim.provinces_of(owner)
	var origin: String = provs.pick_random().name if provs.size() > 0 else "дальних земель"
	var g := {"id": sim.w["next_gen"], "owner": owner, "name": Sim.person() + " " + ["Смелый", "Седой", "Рыжий", "Старый", "Младший", "Железный", "Чёрный", "Мудрый"].pick_random(),
		"origin": origin, "level": level, "exp": 0.0, "skills": skills, "trait": trait_key, "loyalty": randi_range(55, 85),
		"prestige": 0, "army": -1, "wins": 0, "losses": 0}
	sim.w["next_gen"] = int(sim.w["next_gen"]) + 1
	sim.w["generals"].append(g)
	return g


static func rank_of(g: Dictionary) -> String:
	return RANKS[clampi(int(g.level) - 1 + (1 if int(g.prestige) >= 30 else 0), 0, RANKS.size() - 1)]


static func gen_skill(g: Dictionary, k: String) -> int:
	return int(g.skills.get(k, 0)) if not g.is_empty() else 0


static func gain_exp(sim, g: Dictionary, amount: float) -> void:
	if g.is_empty():
		return
	g.exp = float(g.exp) + amount
	var need := 30.0 * int(g.level)
	while g.exp >= need and int(g.level) < 6:
		g.exp -= need
		g.level = int(g.level) + 1
		var pref: String = TRAITS[g.trait]["skill"]
		var pick: String = pref if randf() < 0.5 else SKILLS.keys().pick_random()
		g.skills[pick] = int(g.skills[pick]) + 1
		if int(g.owner) == sim.game.player:
			sim.event.emit("toast", {"text": "Полководец %s получил новый чин: %s. Навык «%s» вырос." % [g.name, rank_of(g), SKILLS[pick]]})
		need = 30.0 * int(g.level)
	if int(g.level) >= 4 and int(g.prestige) >= 30 and not g.get("famous", false):
		g.famous = true
		sim.add_log("%s: о полководце %s слагают песни. Он стал знаменит." % [sim.nation(g.owner).name, g.name], "war", [g.owner])


# ---------- Сила стороны в бою ----------

static func side_power(sim, side: Dictionary, enemy_regs: Dictionary, attacking: bool, terrain: String, weather: String) -> float:
	var es := class_share(enemy_regs)
	var g: Dictionary = side.get("gen_d", {})
	var p := 0.0
	for k in side.regs:
		var u: Dictionary = UNITS[k]
		var n := float(side.regs[k])
		var base: float = u.atk * 0.6 + u.def * 0.4 if attacking else u.def * 0.6 + u.atk * 0.4
		var mult := 1.0
		for c in u.vs:
			mult += (float(u.vs[c]) - 1.0) * float(es[c])
		if u.cls == "cav":
			if terrain == "forest" or terrain == "mountains":
				mult *= 0.72
			elif terrain == "hills":
				mult *= 0.88
			if weather == "snow":
				mult *= 0.8
			mult *= 1.0 + gen_skill(g, "cav") * 0.06
		if u.cls == "ranged" and weather == "rain":
			mult *= 0.78
		if k == "heavy_inf" or k == "knights":
			if weather == "heat":
				mult *= 0.88
		p += n * base * mult
	p *= 0.5 + float(side.morale) / 200.0
	p *= 1.0 + float(side.get("exp", 0)) / 250.0
	p *= 0.6 + float(side.get("supply", 100)) / 250.0
	p *= sim.army_bonus(int(side.owner)) if int(side.owner) >= 0 else 1.0
	if weather == "snow":
		p *= 0.9
	if attacking:
		p *= 1.0 + gen_skill(g, "off") * 0.05
	else:
		p *= 1.0 + gen_skill(g, "def") * 0.05
		p *= 1.0 + float(Sim.TERRAIN_DEF[terrain]) * 0.5
	match String(side.get("stance", "cautious")):
		"aggressive":
			p *= 1.15
		"defensive":
			if not attacking:
				p *= 1.2
		"hold":
			if not attacking:
				p *= 1.1
		"ambush":
			if terrain == "forest" or terrain == "hills":
				p *= 1.35 if weather != "fog" else 1.5
			else:
				p *= 0.9
	if side.get("border", false):
		p *= 1.15
	return maxf(0.1, p)


static func roll_weather(month: int, terrain: String) -> String:
	var r := randf()
	if month == 11 or month <= 1:
		return "snow" if r < 0.45 else ("fog" if r < 0.6 else "clear")
	if month >= 5 and month <= 7:
		return "heat" if r < 0.3 else ("rain" if r < 0.42 else "clear")
	if terrain == "forest" and r < 0.2:
		return "fog"
	return "rain" if r < 0.3 else ("fog" if r < 0.4 else "clear")


## Сражение в поле. Возвращает отчёт; армии меняются на месте.
static func field_battle(sim, a: Dictionary, f: Dictionary, p: Dictionary) -> Dictionary:
	var weather := roll_weather(sim.game.month, p.terrain)
	var ga: Dictionary = sim.general_by_id(int(a.gen))
	var gf: Dictionary = sim.general_by_id(int(f.gen))
	var sa := {"owner": a.owner, "regs": a.regs, "morale": a.morale, "supply": a.supply, "exp": a.exp, "gen_d": ga, "stance": a.stance}
	var sf := {"owner": f.owner, "regs": f.regs, "morale": f.morale, "supply": f.supply, "exp": f.exp, "gen_d": gf, "stance": f.stance,
		"border": p.get("border", 0) > 0 and int(p.owner) == int(f.owner)}
	var pa := side_power(sim, sa, f.regs, true, p.terrain, weather)
	var pf := side_power(sim, sf, a.regs, false, p.terrain, weather)
	var r := pa / (pa + pf)
	var start_a: int = a.units
	var start_f: int = f.units
	var la := float(a.units) * (0.08 + 0.32 * (1.0 - r))
	var lf := float(f.units) * (0.08 + 0.32 * r)
	if a.stance == "aggressive":
		la *= 1.2
	elif a.stance == "cautious":
		la *= 0.85
	if f.stance == "aggressive":
		lf *= 1.2
	elif f.stance == "cautious":
		lf *= 0.85
	var won := pa > pf
	# Преследование: разбитое войско теряет больше
	if won:
		lf *= 1.25
	else:
		la *= 1.25
	var lost_a := lose(a.regs, int(round(la)))
	var lost_f := lose(f.regs, int(round(lf)))
	recount(a)
	recount(f)
	a.morale = clampf(float(a.morale) - (la / maxf(1, start_a)) * 110.0 - (0.0 if won else 15.0), 0, 100)
	f.morale = clampf(float(f.morale) - (lf / maxf(1, start_f)) * 110.0 - (15.0 if won else 0.0), 0, 100)
	a.exp = minf(100, float(a.exp) + 6)
	f.exp = minf(100, float(f.exp) + 6)
	var notes: Array = []
	var win_side: Dictionary = a if won else f
	var lose_side: Dictionary = f if won else a
	var win_g: Dictionary = ga if won else gf
	var lose_g: Dictionary = gf if won else ga
	gain_exp(sim, win_g, 14)
	gain_exp(sim, lose_g, 6)
	if not win_g.is_empty():
		win_g.wins = int(win_g.wins) + 1
		win_g.prestige = int(win_g.prestige) + 5
	if not lose_g.is_empty():
		lose_g.losses = int(lose_g.losses) + 1
		if randf() < 0.12:
			notes.append("Полководец %s пал в бою." % lose_g.name)
			sim.kill_general(lose_g)
	var routed: bool = lose_side.morale < 20 or lose_side.units <= 0
	if lose_side.units > 0 and routed:
		var extra := int(lose_side.units * 0.3)
		lose(lose_side.regs, extra)
		recount(lose_side)
		notes.append("Войско %s бежало в беспорядке и потеряло ещё %d тыс." % [sim.nation(lose_side.owner).base, extra])
	var outcome := "destroyed"
	if lose_side.units > 0:
		var back: int = sim.retreat_spot(lose_side)
		if back >= 0:
			lose_side.at = back
			lose_side.path = []
			lose_side.siege = -1
			outcome = "retreated"
			notes.append("Остатки войска %s отступили к %s." % [sim.nation(lose_side.owner).base, sim.w["subs"][back].name])
		else:
			lose_side.units = 0
	if lose_side.units <= 0:
		sim.remove_army(lose_side)
		notes.append("Войско %s уничтожено." % sim.nation(lose_side.owner).base)
	if win_side.units <= 0:
		sim.remove_army(win_side)
	return {
		"type": "field", "place": sim.w["subs"][a.at if sim.w["armies"].has(a) else f.at].name, "region": p.name,
		"date": sim.game.date_text(), "weather": WEATHER[weather]["name"], "terrain": WorldGen.TERRAIN[p.terrain]["name"],
		"winner": int(win_side.owner), "loser": int(lose_side.owner), "outcome": outcome, "notes": notes,
		"sides": [
			{"owner": int(a.owner), "role": "наступали", "start": start_a, "lost": int(round(la)), "lost_regs": lost_a, "gen": ga.get("name", ""), "morale": int(a.morale), "power": int(pa * 10), "stance": STANCES[a.stance]["name"]},
			{"owner": int(f.owner), "role": "оборонялись", "start": start_f, "lost": int(round(lf)), "lost_regs": lost_f, "gen": gf.get("name", ""), "morale": int(f.morale), "power": int(pf * 10), "stance": STANCES[f.stance]["name"]},
		],
	}


## Штурм стен: гарнизон за стенами, осадные машины помогают
static func assault(sim, a: Dictionary, p: Dictionary, siege: Dictionary) -> Dictionary:
	var weather := roll_weather(sim.game.month, p.terrain)
	var ga: Dictionary = sim.general_by_id(int(a.gen))
	var garrison: Dictionary = p.regs
	var g_morale := 70.0 if siege.is_empty() else clampf(40.0 + float(siege.food) / maxf(1, float(siege.food_max)) * 50.0, 15, 90)
	var cmd: Dictionary = sim.general_by_id(int(p.get("commander", -1)))
	var sa := {"owner": a.owner, "regs": a.regs, "morale": a.morale, "supply": a.supply, "exp": a.exp, "gen_d": ga, "stance": "aggressive"}
	var sd := {"owner": p.owner, "regs": garrison, "morale": g_morale, "supply": 100.0, "exp": 20.0, "gen_d": cmd, "stance": "defensive"}
	var pa := side_power(sim, sa, garrison, true, p.terrain, weather)
	var pd := side_power(sim, sd, a.regs, false, p.terrain, weather) + (1.0 if p.owner < 0 else 0.0)
	var walls := 1.0 + int(p.fort) * 0.45 + int(p.get("castle", 0)) * 0.6
	var equip_bonus := 0.0
	if not siege.is_empty():
		for e in siege.equip:
			if int(siege.equip[e]) >= int(SIEGE_EQUIP[e]["days"]):
				equip_bonus += float(SIEGE_EQUIP[e]["bonus"])
	var eng := float(a.regs.get("engineers", 0)) / maxf(1, a.units)
	walls = maxf(1.0, walls - equip_bonus - eng * 1.5 - gen_skill(ga, "siege") * 0.08)
	pd *= walls
	var r := pa / (pa + pd)
	var start_a: int = a.units
	var start_d: int = p.army
	var la := float(a.units) * (0.12 + 0.35 * (1.0 - r))
	var ld := float(p.army) * (0.1 + 0.3 * r)
	var won := pa > pd
	if won:
		ld = float(p.army)
	lose(a.regs, int(round(la)))
	lose(garrison, int(round(ld)))
	recount(a)
	recount_p(p)
	a.morale = clampf(float(a.morale) - (la / maxf(1, start_a)) * 90.0, 0, 100)
	gain_exp(sim, ga, 12 if won else 5)
	return {
		"type": "assault", "place": p.name, "region": p.name, "date": sim.game.date_text(), "weather": WEATHER[weather]["name"],
		"terrain": WorldGen.TERRAIN[p.terrain]["name"], "winner": int(a.owner) if won else int(p.owner), "loser": int(p.owner) if won else int(a.owner),
		"outcome": "captured" if won else "repelled", "walls": "%.0f%%" % ((walls - 1.0) * 100), "notes": [],
		"sides": [
			{"owner": int(a.owner), "role": "штурмовали", "start": start_a, "lost": int(round(la)), "gen": ga.get("name", ""), "morale": int(a.morale), "power": int(pa * 10), "stance": "Штурм"},
			{"owner": int(p.owner), "role": "держали стены", "start": start_d, "lost": int(round(ld)), "gen": cmd.get("name", ""), "morale": int(g_morale), "power": int(pd * 10), "stance": "Оборона стен"},
		],
	}
