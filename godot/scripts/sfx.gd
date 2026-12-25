class_name Sfx
extends Node
## Звуки событий (присланы автором игры, сделаны в Stable Audio): рог войны, зов мира, взятый город.
## «Без звука» — общий с музыкой, громкость — своя (шина Sfx, ползунок «Звуки событий»).

const SOUNDS := {
	"war": ["res://sfx/horn_drum_long.ogg", "res://sfx/horn_drum_short.ogg"],
	"peace": ["res://sfx/horn_call.ogg"],
	"victory": ["res://sfx/war_climax.ogg"],
}
## Что важнее: слабый звук не перебивает сильный, пока тот играет
const RANK := {"peace": 1, "victory": 2, "war": 3}
## Один и тот же звук не чаще, чем раз в столько миллисекунд
const GAP := 20000

var music: Music
var _p: AudioStreamPlayer
var _streams := {}
var _turn := {}
var _last := {}
var _now := ""
var _sim: Sim
var _me := -1
var _foes := {}


func _ready() -> void:
	_p = AudioStreamPlayer.new()
	# шина «Sfx»: громкость — ползунок «Звуки событий» в настройках
	_p.bus = "Sfx" if AudioServer.get_bus_index("Sfx") >= 0 else "Master"
	add_child(_p)
	for k in SOUNDS:
		_streams[k] = SOUNDS[k].filter(func(f): return ResourceLoader.exists(f)).map(func(f): return load(f))


## Следит за войнами игрока: появился новый враг — рог войны, врагов стало меньше — зов мира
func watch(sim: Sim, me: int) -> void:
	var cur := {}
	for n in sim.enemies_of(me):
		cur[int(n.id)] = true
	if sim != _sim or me != _me:
		# Новая или загруженная игра: старые войны не объявляем заново
		_sim = sim
		_me = me
		_foes = cur
		return
	var fresh := cur.keys().any(func(id): return not _foes.has(id))
	var gone := _foes.keys().any(func(id): return not cur.has(id))
	_foes = cur
	if fresh:
		play("war")
	elif gone:
		play("peace")


func play(kind: String) -> bool:
	var lst: Array = _streams.get(kind, [])
	if lst.is_empty() or not music or music.muted:
		return false
	var t := Time.get_ticks_msec()
	if _last.has(kind) and t - int(_last[kind]) < GAP:
		return false
	if _p.playing and int(RANK[_now]) > int(RANK[kind]):
		return false
	var i := int(_turn.get(kind, 0))
	_turn[kind] = i + 1
	_last[kind] = t
	_now = kind
	_p.stream = lst[i % lst.size()]
	_p.volume_db = -1.0
	_p.play()
	return true
