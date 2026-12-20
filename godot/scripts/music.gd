class_name Music
extends Node
## Фоновая музыка: в мире играют «Мирное королевство» и «Дорога через степь»,
## в войне — «Знамёна». Пьесы сочинены и сыграны кодом (music_src/make_music.py).
## Смена пьес плавная; громкость и «без звука» сохраняются в user://settings.cfg.

const TRACKS := {"peace": "res://music/peace.ogg", "journey": "res://music/journey.ogg", "war": "res://music/war.ogg"}
const NAMES := {"peace": "Мирное королевство", "journey": "Дорога через степь", "war": "Знамёна"}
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
var _peace_next := "journey"


func _ready() -> void:
	_load_settings()
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		p.bus = "Master"
		p.volume_db = -80.0
		add_child(p)
	_a.finished.connect(_on_finished.bind(_a))
	_b.finished.connect(_on_finished.bind(_b))
	for k in TRACKS:
		if ResourceLoader.exists(TRACKS[k]):
			_streams[k] = load(TRACKS[k])
	play_mood("peace")


## Что играть сейчас: "peace" — мирные пьесы по очереди, "war" — военная
func play_mood(m: String) -> void:
	if m == mood and current != "":
		return
	mood = m
	_switch("war" if m == "war" else "peace")


func _switch(track: String) -> void:
	if not _streams.has(track) or track == current:
		return
	current = track
	# Новая пьеса в свободном проигрывателе, старая затихает
	var p_new := _b if _new == _a else _a
	var p_old: AudioStreamPlayer = _new
	var s: AudioStream = _streams[track]
	# Мирные пьесы играются по разу и сменяют друг друга, военная — по кругу
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = track == "war"
	p_new.stream = s
	p_new.volume_db = -80.0
	p_new.play()
	_fade_t = FADE
	if _old and _old != p_new and _old != p_old:
		_old.stop()
	_new = p_new
	_old = p_old


func _on_finished(p: AudioStreamPlayer) -> void:
	if p != _new or mood == "war":
		return
	# Мирная пьеса кончилась: следующая мирная
	var next := _peace_next
	_peace_next = current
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
