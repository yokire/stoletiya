class_name Game
extends RefCounted
## Состояние партии: мир, время, казна. Время идёт по часам, как в веб-версии.

signal hour_passed
signal month_passed

const MONTHS := ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа",
	"сентября", "октября", "ноября", "декабря"]
const MONTH_DAYS := 30
## Сколько секунд длится игровой час на каждой скорости
const HOUR_SEC := {1: 600.0, 2: 60.0, 3: 10.0, 5: 1.0}

var world: Dictionary
var player := -1
var year := 1200
var month := 0
var day := 0
var hour := 0
var speed := 1
var paused := true
var _acc := 0.0


func _init(w: Dictionary, start_year: int = 1200) -> void:
	world = w
	year = start_year


func nation(id: int) -> Dictionary:
	return world["nations"][id] if id >= 0 else {}


func provinces_of(id: int) -> Array:
	return world["provinces"].filter(func(p): return p.owner == id)


## Доход и расходы страны за год
func economy(id: int) -> Dictionary:
	var dev := 0
	var pop := 0
	var army := 0
	var count := 0
	for p in world["provinces"]:
		if p.owner == id:
			dev += p.dev
			pop += p.pop
			army += p.army
			count += 1
	var n := nation(id)
	var mult := 1.0
	if n.get("gov", "") == "republic":
		mult *= 1.15
	mult *= 0.7 + float(n.get("stability", 60)) * 0.006
	var income := (dev * 14.0 + pop / 1000.0 * 1.2) * mult
	var upkeep := army * 2.2
	return {"dev": dev, "pop": pop, "army": army, "provinces": count,
		"income": income, "upkeep": upkeep, "net": income - upkeep}


func date_text() -> String:
	return "%d %s %d, %02d:00" % [day + 1, MONTHS[month], year, hour]


func tick(delta: float) -> void:
	if paused:
		return
	_acc += delta
	var step: float = HOUR_SEC[speed]
	var guard := 0
	while _acc >= step and guard < 48:
		_acc -= step
		guard += 1
		_advance_hour()


func hour_fraction() -> float:
	return clampf(_acc / HOUR_SEC[speed], 0.0, 1.0)


func _advance_hour() -> void:
	hour += 1
	if hour >= 24:
		hour = 0
		day += 1
		if day >= MONTH_DAYS:
			day = 0
			month += 1
			if month >= 12:
				month = 0
				year += 1
			_month_tick()
	hour_passed.emit()


func _month_tick() -> void:
	for n in world["nations"]:
		if not n.alive:
			continue
		var eco := economy(n.id)
		n.gold = float(n.gold) + eco.net / 12.0
	# Народ понемногу растёт
	for p in world["provinces"]:
		var cap: int = p.dev * 2600 + p.cells * 6
		if p.pop < cap:
			p.pop = mini(cap, int(p.pop * 1.002 + 5))
	month_passed.emit()
