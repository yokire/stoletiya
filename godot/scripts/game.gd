class_name Game
extends RefCounted
## Состояние партии: мир, время, казна. Время идёт по часам, как в веб-версии.

signal hour_passed
signal month_passed

const MONTHS := ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа",
	"сентября", "октября", "ноября", "декабря"]
const MONTH_DAYS := 30
## Сколько секунд длится игровой час: на 1× сутки идут около 5 минут, на 5× — 10 секунд
const HOUR_SEC := {1: 12.0, 2: 4.0, 3: 1.5, 5: 0.4}

var world: Dictionary
var player := -1
var year := 1200
var month := 0
var day := 0
var hour := 0
var speed := 1
var paused := true
var _acc := 0.0
var sim_us := 0
var sim_n := 0


var sim: Sim


func _init(w: Dictionary, start_year: int = 1200) -> void:
	world = w
	year = start_year
	sim = Sim.new(w, self)


func nation(id: int) -> Dictionary:
	return world["nations"][id] if id >= 0 else {}


func economy(id: int) -> Dictionary:
	return sim.economy(id)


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
		var t0 := Time.get_ticks_usec()
		_advance_hour()
		sim_us += Time.get_ticks_usec() - t0
		sim_n += 1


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
	sim.hour()
	hour_passed.emit()


func _month_tick() -> void:
	sim.month()
	month_passed.emit()
