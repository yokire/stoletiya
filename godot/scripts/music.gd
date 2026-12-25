class_name Music
extends Node
## Фоновая музыка: главная тема — «March of the Conqueror» (присланная автором игры),
## в мире по очереди с ней играют «Мирное королевство» и «Дорога через степь»,
## в войне — присланные «Битва» и «Натиск», «Знамёна» и тот же марш. Свои пьесы сочинены кодом (music_src/make_music.py).
## Смена пьес плавная; громкость и «без звука» сохраняются в user://settings.cfg.

const TRACKS := {"menu": "res://music/menu.mp3", "epic1": "res://music/epic1.mp3", "epic2": "res://music/epic2.mp3", "epic3": "res://music/epic3.mp3", "onslaught": "res://music/onslaught.mp3", "battle": "res://music/battle.mp3", "conqueror": "res://music/conqueror.mp3", "peace": "res://music/peace.ogg", "journey": "res://music/journey.ogg", "war": "res://music/war.ogg"}
const NAMES := {"menu": "Тема главного меню", "epic1": "Эпос I", "epic2": "Эпос II", "epic3": "Эпос III: Великая битва", "onslaught": "Натиск (присланная запись)", "battle": "Битва (присланная запись)", "conqueror": "March of the Conqueror", "peace": "Мирное королевство", "journey": "Дорога через степь", "war": "Знамёна"}
## Очередь пьес: мирная и военная; кончилась пьеса — играет следующая
const PEACE_LIST := ["conqueror", "peace", "conqueror", "journey"]
const WAR_LIST := ["epic3", "battle", "epic1", "onslaught", "war", "epic2", "conqueror"]
## Короткие эпические темы, которые звучат, когда начинается ваша битва
const BATTLE_CUES := ["epic1", "epic2"]
const SETTINGS := "user://settings.cfg"
const FADE := 3.0

var volume := 0.6
var muted := false
var mood := "peace"
var current := ""

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _streams := {}
var _fade_t := 0.0
var _new: AudioStreamPlayer
var _old: AudioStreamPlayer
var _pi := 0
var _wi := 0


func _ready() -> void:
	_load_settings()
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		# своя шина «Music»: её громкость — ползунок «Музыка», общая — «Общая громкость»
		p.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
		p.volume_db = -80.0
		add_child(p)
	_a.finished.connect(_on_finished.bind(_a))
	_b.finished.connect(_on_finished.bind(_b))
	for k in TRACKS:
		if ResourceLoader.exists(TRACKS[k]):
			_streams[k] = load(TRACKS[k])
	play_mood("menu")


## Что играть сейчас: "peace" — мирные пьесы по очереди, "war" — военная
func play_mood(m: String) -> void:
	if m == mood and current != "":
		return
	mood = m
	_switch(_next_track())


var _bc := 0


## Началась ваша битва: если сейчас не эпическая тема — включить короткую эпическую
func battle_cue() -> void:
	if current.begins_with("epic"):
		return
	var t: String = BATTLE_CUES[_bc % BATTLE_CUES.size()]
	_bc += 1
	if _streams.has(t):
		_switch(t)


func _next_track() -> String:
	# в главном меню звучит только своя тема, по кругу
	if mood == "menu":
		return "menu" if _streams.has("menu") else "peace"
	var lst: Array = WAR_LIST if mood == "war" else PEACE_LIST
	for _i in lst.size():
		var t: String
		if mood == "war":
			t = lst[_wi % lst.size()]
			_wi += 1
		else:
			t = lst[_pi % lst.size()]
			_pi += 1
		if _streams.has(t) and (t != current or lst.size() == 1):
			return t
	return current


func _switch(track: String) -> void:
	if not _streams.has(track) or track == current:
		return
	current = track
	# Новая пьеса в свободном проигрывателе, старая затихает
	var p_new := _b if _new == _a else _a
	var p_old: AudioStreamPlayer = _new
	var s: AudioStream = _streams[track]
	# Пьесы играются по разу и сменяют друг друга по очереди
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = track == "menu"
	p_new.stream = s
	p_new.volume_db = -80.0
	p_new.play()
	_fade_t = FADE
	if _old and _old != p_new and _old != p_old:
		_old.stop()
	_new = p_new
	_old = p_old


func _on_finished(p: AudioStreamPlayer) -> void:
	if p != _new or mood == "menu":
		return
	# Пьеса кончилась: следующая по очереди
	var next := _next_track()
	current = ""
	_switch(next)


func _process(delta: float) -> void:
	var target := _db()
	var p_new := _new
	var p_old := _old
	if _fade_t > 0.0:
		_fade_t = maxf(0.0, _fade_t - delta)
		var k := 1.0 - _fade_t / FADE
		if p_new:
			p_new.volume_db = _mix_db(target, k)
		if p_old and p_old.playing:
			p_old.volume_db = _mix_db(target, 1.0 - k)
			if _fade_t == 0.0:
				p_old.stop()
	elif p_new:
		p_new.volume_db = target


func _db() -> float:
	if muted or volume <= 0.001:
		return -80.0
	return linear_to_db(volume * 0.8)


func _mix_db(target: float, k: float) -> float:
	if target <= -79.0 or k <= 0.001:
		return -80.0
	return target + linear_to_db(k)


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_save_settings()


func set_muted(m: bool) -> void:
	muted = m
	_save_settings()


func now_playing() -> String:
	return NAMES.get(current, "")


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		volume = float(cf.get_value("music", "volume", 0.6))
		muted = bool(cf.get_value("music", "muted", false))
	# Самопроверки и снимки экрана идут без звука
	if OS.has_environment("STOLETIYA_TEST"):
		muted = true


func _save_settings() -> void:
	if OS.has_environment("STOLETIYA_TEST"):
		return
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("music", "volume", volume)
	cf.set_value("music", "muted", muted)
	cf.save(SETTINGS)
