class_name Buildings
extends RefCounted
## Постройки: четыре направления — экономика, производство, военное дело и море.
## В главном городе области до 12 построек, в посёлке и деревне — до 5.
## Доход и содержание — монет в год; производство и расход — единиц в месяц.

const CITY_SLOTS := 12
const SUB_SLOTS := 5

const BRANCHES := [
	["eco", "Экономика"],
	["prod", "Производство"],
	["mil", "Военное"],
	["sea", "Морское"],
]

## Запасы страны, которые видны в «Журнале»
const GOODS := {
	"grain": {"name": "Зерно", "note": "кормит войско; без зерна народ недоволен"},
	"wood": {"name": "Дерево", "note": "для оружейных, деревянных стен и мостов"},
	"stone": {"name": "Камень", "note": "для каменных стен, замков и крепостей"},
	"iron": {"name": "Железо", "note": "из него куют мечи и оружие"},
	"horses": {"name": "Кони", "note": "конница: войско сильнее до 10%"},
	"swords": {"name": "Мечи", "note": "войско сильнее до 15%"},
	"weapons": {"name": "Луки и копья", "note": "войско сильнее до 10%"},
}

## where: any — везде, city — только главный город, small — только деревня или посёлок
## need: res — ресурс области, terrain — местность, coast — у моря, lake — у озера, has — постройка рядом
const DEFS := {
	# ---- Экономика ----
	"market": {"name": "Рынок", "branch": "eco", "where": "any", "cost": 70, "months": 3, "income": 24, "upkeep": 0,
		"desc": "Торговая площадь: +24 монеты в год."},
	"tavern": {"name": "Таверна", "branch": "eco", "where": "any", "cost": 50, "months": 2, "income": 8, "upkeep": 0, "mood": 2,
		"desc": "Народ веселее: +2 к настроению, +8 монет в год."},
	"treasury": {"name": "Казна", "branch": "eco", "where": "city", "cost": 120, "months": 4, "income": 0, "upkeep": 6, "tax": 0.05,
		"desc": "Сборщики налогов: доход страны +5%."},
	"townhall": {"name": "Мэрия", "branch": "eco", "where": "city", "cost": 100, "months": 4, "income": 0, "upkeep": 6, "order": 1.2,
		"desc": "Порядок в стране растёт: +1 за год."},
	"guild": {"name": "Гильдия купцов", "branch": "eco", "where": "city", "cost": 160, "months": 5, "income": 30, "upkeep": 6,
		"need": {"has": "market"}, "trade_bonus": 4, "desc": "+30 монет в год и +4 за каждого торгового партнёра. Нужен рынок."},
	"bank": {"name": "Банк", "branch": "eco", "where": "city", "cost": 220, "months": 6, "income": 20, "upkeep": 10, "tax": 0.08,
		"need": {"has": "treasury"}, "desc": "Доход страны +8% и +20 монет в год. Нужна казна."},
	# ---- Производство ----
	"farm": {"name": "Ферма", "branch": "prod", "where": "any", "cost": 40, "months": 2, "income": 6, "upkeep": 2,
		"make": {"grain": 3}, "desc": "Зерно +3 в месяц, людей в области больше."},
	"extract": {"name": "Добыча ресурса", "branch": "prod", "where": "any", "cost": 0, "months": 4, "income": 0, "upkeep": 4,
		"need": {"res": true}, "desc": "Добывает ресурс области: доход, а железо, лес, камень и кони идут в запас."},
	"sawmill": {"name": "Лесопилка", "branch": "prod", "where": "any", "cost": 50, "months": 2, "income": 0, "upkeep": 3,
		"need": {"terrain": ["forest", "taiga", "jungle"]}, "make": {"wood": 3}, "desc": "Дерево +3 в месяц. Только в лесу."},
	"quarry": {"name": "Каменоломня", "branch": "prod", "where": "any", "cost": 60, "months": 3, "income": 0, "upkeep": 4,
		"need": {"terrain": ["hills", "mountains"], "or_res": "stone"}, "make": {"stone": 3}, "desc": "Камень +3 в месяц. В холмах, горах или где есть камень."},
	"stud": {"name": "Конный завод", "branch": "prod", "where": "any", "cost": 80, "months": 4, "income": 0, "upkeep": 6,
		"need": {"terrain": ["steppe", "plains"], "or_res": "horses"}, "make": {"horses": 2}, "use": {"grain": 1},
		"desc": "Кони +2 в месяц, ест 1 зерно. В степи, на равнине или где есть лошади."},
	"smithy": {"name": "Кузница", "branch": "prod", "where": "any", "cost": 90, "months": 3, "income": 0, "upkeep": 6,
		"make": {"swords": 3}, "use": {"iron": 2}, "desc": "Мечи +3 в месяц из 2 железа. Без железа стоит."},
	"armory": {"name": "Оружейная", "branch": "prod", "where": "city", "cost": 130, "months": 4, "income": 0, "upkeep": 8,
		"make": {"weapons": 3}, "use": {"iron": 1, "wood": 2}, "desc": "Луки и копья +3 в месяц из 1 железа и 2 дерева."},
	# ---- Военное ----
	"barracks": {"name": "Казармы", "branch": "mil", "where": "any", "cost": 90, "months": 3, "income": 0, "upkeep": 10, "men": 3,
		"desc": "Новобранцев больше, наём дешевле на 10% (до 30%)."},
	"outpost": {"name": "Сторожевой пост", "branch": "mil", "where": "small", "cost": 40, "months": 2, "income": 0, "upkeep": 2,
		"desc": "Враг, занимая эту деревню, теряет тысячу воинов."},
	"wall_wood": {"name": "Деревянная стена", "branch": "mil", "where": "city", "cost": 60, "months": 3, "income": 0, "upkeep": 2,
		"goods": {"wood": 5}, "fort": 1, "desc": "Частокол вокруг города: стены +1. Нужно 5 дерева."},
	"wall_stone": {"name": "Каменная стена", "branch": "mil", "where": "city", "cost": 140, "months": 5, "income": 0, "upkeep": 4,
		"goods": {"stone": 10}, "fort": 1, "need": {"has": "wall_wood"}, "desc": "Стены +1. Нужна деревянная стена и 10 камня."},
	"castle": {"name": "Замок", "branch": "mil", "where": "city", "cost": 260, "months": 7, "income": 0, "upkeep": 8,
		"goods": {"stone": 20}, "fort": 1, "need": {"has": "wall_stone"}, "desc": "Стены +1, гарнизон стоит крепче. Нужна каменная стена и 20 камня."},
	"fortress": {"name": "Крепость", "branch": "mil", "where": "city", "cost": 420, "months": 9, "income": 0, "upkeep": 12,
		"goods": {"stone": 40}, "fort": 1, "need": {"has": "castle"}, "desc": "Стены +1, самая сильная защита. Нужен замок и 40 камня."},
	"bridge": {"name": "Мост", "branch": "mil", "where": "any", "cost": 80, "months": 4, "income": 0, "upkeep": 2,
		"goods": {"wood": 10}, "need": {"lake": true}, "desc": "Мост через озеро: войска переходят быстро и без опасности. Нужно 10 дерева."},
	# ---- Морское ----
	"fishery": {"name": "Рыбацкая пристань", "branch": "sea", "where": "any", "cost": 40, "months": 2, "income": 6, "upkeep": 1,
		"need": {"coast": true}, "make": {"grain": 2}, "desc": "Зерно +2 в месяц, +6 монет в год. Только у моря."},
	"trade_port": {"name": "Торговый порт", "branch": "sea", "where": "any", "cost": 150, "months": 5, "income": 30, "upkeep": 6,
		"need": {"coast": true}, "trade_bonus": 5, "desc": "+30 монет в год и +5 за каждого торгового партнёра."},
	"war_port": {"name": "Военный порт", "branch": "sea", "where": "city", "cost": 200, "months": 6, "income": 0, "upkeep": 12, "fort": 1,
		"need": {"coast": true}, "desc": "Стены у моря +1. Здесь будут строиться корабли (флот — следующий этап)."},
	"lighthouse": {"name": "Маяк", "branch": "sea", "where": "any", "cost": 70, "months": 3, "income": 4, "upkeep": 3,
		"need": {"coast": true}, "desc": "Пираты обходят ваши берега стороной."},
}


static func slots(sb: Dictionary) -> int:
	return CITY_SLOTS if sb.kind == "city" else SUB_SLOTS


static func name_of(id: String, res := "") -> String:
	if id == "extract" and res != "":
		var nm: String = Sim.RESOURCES[res]["mine"]
		for k in DEFS:
			if DEFS[k]["name"] == nm:
				return "Добыча: " + Sim.RESOURCES[res]["name"].to_lower()
		return nm
	return DEFS[id]["name"]
