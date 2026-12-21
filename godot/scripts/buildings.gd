class_name Buildings
extends RefCounted
## Постройки: четыре направления — экономика, производство, военное дело и море.
## В главном городе области до 12 построек, в посёлке и деревне — до 5.
## Доход и содержание — монет в год; производство и расход — единиц в месяц.

const CITY_SLOTS := 12
const SUB_SLOTS := 5

const BRANCHES := [
	["eco", "Экономика"],
	["prod", "Сырьё"],
	["craft", "Ремесло"],
	["mil", "Военное"],
	["sea", "Морское"],
]

## Зарплата одного работника мастерской, монет в месяц
const WAGE := 0.06

## Товары страны. tier: 0 — сырьё, 1 — полуфабрикаты, 2 — готовые товары.
## price — обычная цена за единицу в монетах (мировой рынок будет её менять).
const GOODS := {
	"grain": {"name": "Зерно", "tier": 0, "price": 1.0, "note": "еда для войска и народа, из него мелют муку"},
	"fish": {"name": "Рыба", "tier": 0, "price": 1.2, "note": "еда для народа"},
	"wool": {"name": "Шерсть", "tier": 0, "price": 1.5, "note": "из неё ткут сукно"},
	"hides": {"name": "Шкуры", "tier": 0, "price": 1.5, "note": "из них выделывают кожу"},
	"grapes": {"name": "Виноград", "tier": 0, "price": 1.2, "note": "из него делают вино"},
	"wood": {"name": "Дерево", "tier": 0, "price": 1.0, "note": "для досок, плавилен, деревянных стен и мостов"},
	"stone": {"name": "Камень", "tier": 0, "price": 1.2, "note": "для каменных стен, замков и крепостей"},
	"ore": {"name": "Руда", "tier": 0, "price": 1.5, "note": "из неё плавят железо"},
	"horses": {"name": "Кони", "tier": 0, "price": 6.0, "note": "конница: войско сильнее до 10%"},
	"flour": {"name": "Мука", "tier": 1, "price": 1.8, "note": "из неё пекут хлеб"},
	"planks": {"name": "Доски", "tier": 1, "price": 2.0, "note": "для инструментов, оружия и кораблей"},
	"iron": {"name": "Железо", "tier": 1, "price": 4.0, "note": "из него куют мечи, оружие и инструменты"},
	"cloth": {"name": "Сукно", "tier": 1, "price": 3.5, "note": "из него шьют одежду и паруса"},
	"leather": {"name": "Кожа", "tier": 1, "price": 3.0, "note": "для одежды и сбруи"},
	"bread": {"name": "Хлеб", "tier": 2, "price": 1.6, "note": "лучшая еда: кормит вдвое сытнее зерна"},
	"clothes": {"name": "Одежда", "tier": 2, "price": 6.0, "note": "народ покупает и становится довольнее"},
	"wine": {"name": "Вино", "tier": 2, "price": 5.0, "note": "народ покупает и становится веселее"},
	"tools": {"name": "Инструменты", "tier": 2, "price": 4.0, "note": "мастерские с инструментами дают на 20% больше"},
	"swords": {"name": "Мечи", "tier": 2, "price": 5.0, "note": "войско сильнее до 15%"},
	"weapons": {"name": "Луки и копья", "tier": 2, "price": 4.0, "note": "войско сильнее до 10%"},
	"ships": {"name": "Корабли", "tier": 2, "price": 40.0, "note": "строят флот; дорого продаются за море"},
}

## Цепочки для окна «Экономика»: сырьё → мастерская → товар
const CHAINS := [
	["grain", "mill", "flour", "bakery", "bread"],
	["wool", "weaver", "cloth", "tailor", "clothes"],
	["hides", "tannery", "leather", "tailor", "clothes"],
	["ore", "smelter", "iron", "smithy", "swords"],
	["wood", "carpenter", "planks", "toolsmith", "tools"],
	["grapes", "winery", "wine"],
	["planks", "shipyard", "ships"],
]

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
	"warehouse": {"name": "Склад", "branch": "eco", "where": "any", "cost": 60, "months": 2, "income": 0, "upkeep": 2, "store": 1,
		"desc": "Товары лежат вдвое дольше и не портятся. Доставка в страну и из неё дешевле на 10%."},
	"caravanserai": {"name": "Караван-сарай", "branch": "eco", "where": "city", "cost": 90, "months": 3, "income": 6, "upkeep": 3, "caravan": 1,
		"desc": "Приют для караванов: доставка по суше и рекам дешевле на 15%, +6 монет в год."},
	"monastery": {"name": "Монастырь", "branch": "eco", "where": "any", "cost": 80, "months": 3, "income": 4, "upkeep": 2,
		"desc": "Духовенство довольнее и его больше, порядок крепче. +4 монеты в год."},
	"university": {"name": "Университет", "branch": "eco", "where": "city", "cost": 200, "months": 6, "income": 0, "upkeep": 8,
		"need": {"has": "townhall"}, "desc": "Растит учёных: стройки дешевле, мастерские работают лучше. Нужна мэрия."},
	# ---- Производство ----
	"farm": {"name": "Ферма", "branch": "prod", "where": "any", "cost": 40, "months": 2, "income": 6, "upkeep": 2,
		"make": {"grain": 3}, "workers": 20, "desc": "Зерно +3 в месяц, людей в области больше."},
	"extract": {"name": "Добыча ресурса", "branch": "prod", "where": "any", "cost": 0, "months": 4, "income": 0, "upkeep": 4,
		"need": {"res": true}, "workers": 25, "desc": "Добывает ресурс области: доход, а руда, лес, камень, кони, рыба и шкуры идут в запас."},
	"sawmill": {"name": "Лесопилка", "branch": "prod", "where": "any", "cost": 50, "months": 2, "income": 0, "upkeep": 3,
		"need": {"terrain": ["forest", "taiga", "jungle"]}, "make": {"wood": 3}, "workers": 15, "desc": "Дерево +3 в месяц. Только в лесу."},
	"quarry": {"name": "Каменоломня", "branch": "prod", "where": "any", "cost": 60, "months": 3, "income": 0, "upkeep": 4,
		"need": {"terrain": ["hills", "mountains"], "or_res": "stone"}, "make": {"stone": 3}, "workers": 20, "desc": "Камень +3 в месяц. В холмах, горах или где есть камень."},
	"stud": {"name": "Конный завод", "branch": "prod", "where": "any", "cost": 80, "months": 4, "income": 0, "upkeep": 6,
		"need": {"terrain": ["steppe", "plains"], "or_res": "horses"}, "make": {"horses": 2}, "use": {"grain": 1}, "workers": 10,
		"desc": "Кони +2 в месяц, ест 1 зерно. В степи, на равнине или где есть лошади."},
	"pasture": {"name": "Овчарня", "branch": "prod", "where": "any", "cost": 45, "months": 2, "income": 0, "upkeep": 2,
		"need": {"terrain": ["plains", "hills", "steppe", "mountains"]}, "make": {"wool": 3}, "workers": 15,
		"desc": "Шерсть +3 в месяц. На равнине, в холмах, горах и степи."},
	"hunt": {"name": "Охотничий двор", "branch": "prod", "where": "small", "cost": 35, "months": 2, "income": 0, "upkeep": 1,
		"need": {"terrain": ["forest", "taiga", "tundra", "jungle"], "or_res": "furs"}, "make": {"hides": 2}, "workers": 10,
		"desc": "Шкуры +2 в месяц. В лесу, тайге, тундре и джунглях."},
	"vineyard": {"name": "Виноградник", "branch": "prod", "where": "small", "cost": 50, "months": 3, "income": 0, "upkeep": 2,
		"need": {"terrain": ["plains", "hills", "desert"], "or_res": "wine"}, "make": {"grapes": 3}, "workers": 20,
		"desc": "Виноград +3 в месяц. На тёплых равнинах и холмах."},
	"mine": {"name": "Рудник", "branch": "prod", "where": "any", "cost": 70, "months": 3, "income": 0, "upkeep": 4,
		"need": {"terrain": ["hills", "mountains"], "or_res": "iron"}, "make": {"ore": 3}, "workers": 25,
		"desc": "Руда +3 в месяц. В холмах, горах или где есть железо."},
	# ---- Ремесло: сырьё становится товаром ----
	"mill": {"name": "Мельница", "branch": "craft", "where": "any", "cost": 50, "months": 2, "income": 0, "upkeep": 2,
		"make": {"flour": 4}, "use": {"grain": 4}, "workers": 10, "desc": "Мелет 4 зерна в 4 муки в месяц."},
	"bakery": {"name": "Пекарня", "branch": "craft", "where": "city", "cost": 60, "months": 2, "income": 0, "upkeep": 2,
		"make": {"bread": 6}, "use": {"flour": 3}, "workers": 15, "desc": "Печёт 6 хлеба из 3 муки. Хлеб кормит вдвое сытнее зерна."},
	"carpenter": {"name": "Плотницкая", "branch": "craft", "where": "any", "cost": 50, "months": 2, "income": 0, "upkeep": 2,
		"make": {"planks": 3}, "use": {"wood": 3}, "workers": 15, "desc": "Пилит 3 дерева в 3 доски."},
	"smelter": {"name": "Плавильня", "branch": "craft", "where": "any", "cost": 90, "months": 3, "income": 0, "upkeep": 4,
		"make": {"iron": 2}, "use": {"ore": 3, "wood": 1}, "workers": 20, "desc": "Плавит 3 руды на 1 дереве в 2 железа."},
	"weaver": {"name": "Ткацкая", "branch": "craft", "where": "any", "cost": 70, "months": 3, "income": 0, "upkeep": 3,
		"make": {"cloth": 2}, "use": {"wool": 3}, "workers": 20, "desc": "Ткёт 2 сукна из 3 шерсти."},
	"tannery": {"name": "Дубильня", "branch": "craft", "where": "small", "cost": 50, "months": 2, "income": 0, "upkeep": 2,
		"make": {"leather": 2}, "use": {"hides": 2}, "workers": 10, "desc": "Выделывает 2 кожи из 2 шкур."},
	"tailor": {"name": "Портняжная", "branch": "craft", "where": "city", "cost": 90, "months": 3, "income": 0, "upkeep": 3,
		"make": {"clothes": 3}, "use": {"cloth": 2, "leather": 1}, "workers": 15, "desc": "Шьёт 3 одежды из 2 сукна и 1 кожи."},
	"toolsmith": {"name": "Инструментальная", "branch": "craft", "where": "any", "cost": 90, "months": 3, "income": 0, "upkeep": 3,
		"make": {"tools": 3}, "use": {"iron": 1, "planks": 1}, "workers": 15, "desc": "Делает 3 инструмента из 1 железа и 1 доски. С инструментами мастерские дают больше."},
	"winery": {"name": "Винодельня", "branch": "craft", "where": "any", "cost": 70, "months": 3, "income": 0, "upkeep": 2,
		"make": {"wine": 2}, "use": {"grapes": 3}, "workers": 10, "desc": "Делает 2 вина из 3 винограда."},
	"smithy": {"name": "Кузница", "branch": "craft", "where": "any", "cost": 90, "months": 3, "income": 0, "upkeep": 6,
		"make": {"swords": 3}, "use": {"iron": 2}, "workers": 15, "desc": "Мечи +3 в месяц из 2 железа. Без железа стоит."},
	"armory": {"name": "Оружейная", "branch": "craft", "where": "city", "cost": 130, "months": 4, "income": 0, "upkeep": 8,
		"make": {"weapons": 3}, "use": {"iron": 1, "planks": 2}, "workers": 20, "desc": "Луки и копья +3 в месяц из 1 железа и 2 досок."},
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
		"need": {"coast": true}, "make": {"fish": 3}, "workers": 15, "desc": "Рыба +3 в месяц, +6 монет в год. Только у моря."},
	"shipyard": {"name": "Верфь", "branch": "sea", "where": "city", "cost": 180, "months": 5, "income": 0, "upkeep": 6,
		"need": {"coast": true}, "make": {"ships": 1}, "use": {"planks": 4, "cloth": 2, "iron": 1}, "workers": 30,
		"desc": "Строит 1 корабль в месяц из 4 досок, 2 сукна и 1 железа. Корабли дорого продаются."},
	"trade_port": {"name": "Торговый порт", "branch": "sea", "where": "any", "cost": 150, "months": 5, "income": 30, "upkeep": 6,
		"need": {"coast": true}, "trade_bonus": 5, "desc": "+30 монет в год и +5 за каждого торгового партнёра. Морская доставка дешевле на 15%, корабли идут отсюда."},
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


## Экономика мастерской за месяц по обычным ценам: выпуск, сырьё, зарплата, содержание и прибыль
static func econ(id: String, prices := {}) -> Dictionary:
	var D: Dictionary = DEFS[id]
	var out_v := 0.0
	var in_v := 0.0
	for g in D.get("make", {}):
		out_v += float(D.make[g]) * float(prices.get(g, GOODS[g]["price"]))
	for g in D.get("use", {}):
		in_v += float(D.use[g]) * float(prices.get(g, GOODS[g]["price"]))
	var wages := float(D.get("workers", 0)) * WAGE
	var upk := float(D.upkeep) / 12.0
	return {"out": out_v, "in": in_v, "wages": wages, "upkeep": upk, "profit": out_v - in_v - wages - upk,
		"workers": int(D.get("workers", 0))}


## Что идёт в мастерскую и что выходит, строкой: «3 шерсти → 2 сукна»
static func recipe(id: String) -> String:
	var D: Dictionary = DEFS[id]
	var a: Array = []
	for g in D.get("use", {}):
		a.append("%s %s" % [str(D.use[g]), GOODS[g]["name"].to_lower()])
	var b: Array = []
	for g in D.get("make", {}):
		b.append("%s %s" % [str(D.make[g]), GOODS[g]["name"].to_lower()])
	return (" + ".join(a) + " → " if a.size() > 0 else "") + " + ".join(b)

