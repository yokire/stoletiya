class_name UiAnim
extends Node
## Анимации интерфейса: окна выезжают и проявляются, карточки появляются по очереди, кнопки
## откликаются на мышь, числа в казне бегут, колокольчик мигает. Все длительности умножаются на
## speed (Настройки → Интерфейс): 0 — без анимаций, 0.6 — быстрые, 1 — обычные, 1.5 — плавные.

static var speed := 1.0
static var inst: UiAnim


func _enter_tree() -> void:
	inst = self


func _ready() -> void:
	# Любая кнопка, появившаяся в игре, сама получает отклик на наведение и нажатие
	get_tree().node_added.connect(_on_node_added)


static func on() -> bool:
	return speed > 0.01


## Длительность с учётом настройки
static func dur(sec: float) -> float:
	return maxf(0.001, sec * speed)


## Своя анимация у элемента по ключу: прежнюю с тем же ключом останавливаем
static func tw(c: Node, key := "tw") -> Tween:
	if c.has_meta(key):
		var old = c.get_meta(key)
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	var t := c.create_tween()
	c.set_meta(key, t)
	return t


static func stop(c: Node, key := "tw") -> void:
	if c.has_meta(key):
		var old = c.get_meta(key)
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		c.remove_meta(key)


# ---------- Кнопки ----------

func _on_node_added(n: Node) -> void:
	if not (n is BaseButton) or n.has_meta("anim_hooked") or n.has_meta("no_anim"):
		return
	var b := n as BaseButton
	b.set_meta("anim_hooked", true)
	b.mouse_entered.connect(_hover.bind(b, true))
	b.mouse_exited.connect(_hover.bind(b, false))
	b.button_down.connect(_press.bind(b, true))
	b.button_up.connect(_press.bind(b, false))


## Насколько кнопка подрастает: маленькие заметнее, широкие карточки чуть-чуть
static func _grow(b: Control) -> float:
	return 1.0 + clampf(5.0 / maxf(36.0, b.size.x), 0.012, 0.07)


func _hover(b: BaseButton, enter: bool) -> void:
	if not is_instance_valid(b) or not on():
		return
	if enter and b.disabled:
		return
	b.set_meta("hovered", enter)
	b.pivot_offset = b.size / 2.0
	var t := tw(b, "tw_h")
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale", Vector2.ONE * (_grow(b) if enter else 1.0), dur(0.12))


func _press(b: BaseButton, down: bool) -> void:
	if not is_instance_valid(b) or not on() or b.disabled:
		return
	b.pivot_offset = b.size / 2.0
	var t := tw(b, "tw_h")
	if down:
		t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(b, "scale", Vector2.ONE * 0.95, dur(0.05))
	else:
		var to := _grow(b) if bool(b.get_meta("hovered", false)) else 1.0
		t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(b, "scale", Vector2.ONE * to, dur(0.2))


# ---------- Появление и исчезновение ----------

## Проявиться из прозрачного
static func fade_in(c: CanvasItem, sec := 0.18, delay := 0.0) -> void:
	if not on():
		c.modulate.a = 1.0
		return
	c.modulate.a = 0.0
	var t := tw(c, "tw_f")
	t.tween_property(c, "modulate:a", 1.0, dur(sec)).set_delay(dur(delay))


## Растаять и спрятаться
static func fade_out(c: CanvasItem, sec := 0.2, done := Callable()) -> void:
	if not on():
		c.visible = false
		if done.is_valid():
			done.call()
		return
	var t := tw(c, "tw_f")
	t.tween_property(c, "modulate:a", 0.0, dur(sec))
	t.tween_callback(func():
		c.visible = false
		c.modulate.a = 1.0
		if done.is_valid():
			done.call())


## Выехать сбоку: элемент уже стоит на своём месте, мы сдвигаем его и плавно возвращаем
static func slide_in(c: Control, from := Vector2(-28, 0), sec := 0.24) -> void:
	stop(c, "tw_s")
	if not on():
		c.modulate.a = 1.0
		return
	var home := c.position
	c.position = home + from
	c.modulate.a = 0.0
	var t := tw(c, "tw_s")
	t.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "position", home, dur(sec))
	t.tween_property(c, "modulate:a", 1.0, dur(sec * 0.75))


## Уехать в сторону и спрятаться; в конце элемент возвращается на место (уже невидимым)
static func slide_out(c: Control, to := Vector2(-24, 0), sec := 0.16, done := Callable()) -> void:
	if not on() or not c.visible:
		c.visible = false
		if done.is_valid():
			done.call()
		return
	var home := c.position
	var t := tw(c, "tw_s")
	t.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(c, "position", home + to, dur(sec))
	t.tween_property(c, "modulate:a", 0.0, dur(sec))
	t.chain().tween_callback(func():
		c.visible = false
		c.position = home
		c.modulate.a = 1.0
		if done.is_valid():
			done.call())


## Окно «выпрыгивает»: из чуть меньшего размера и прозрачности, с лёгким пружинящим доводом
static func pop(c: Control, sec := 0.24) -> void:
	if not on():
		c.modulate.a = 1.0
		c.scale = Vector2.ONE
		return
	c.modulate.a = 0.0
	c.scale = Vector2.ONE * 0.93
	var t := tw(c, "tw_p")
	# сначала дождаться раскладки, чтобы знать середину окна
	t.tween_callback(func(): c.pivot_offset = c.size / 2.0)
	t.set_parallel(true)
	t.tween_property(c, "scale", Vector2.ONE, dur(sec)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, dur(sec * 0.6))


## Части окна появляются по очереди сверху вниз
static func stagger(items: Array, step := 0.03, sec := 0.2, limit := 16) -> void:
	if not on():
		return
	var i := 0
	for it in items:
		if not (it is CanvasItem) or not (it as CanvasItem).visible:
			continue
		if i >= limit:
			break
		fade_in(it, sec, step * i)
		i += 1


## Короткий «толчок»: элемент на миг подрастает (новое сообщение, изменилось число)
static func bump(c: Control, k := 1.06, sec := 0.22) -> void:
	if not on():
		return
	c.pivot_offset = c.size / 2.0
	var t := tw(c, "tw_b")
	t.tween_property(c, "scale", Vector2.ONE * k, dur(sec * 0.35)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, dur(sec * 0.65)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Вспышка цветом: текст или значок на миг окрашивается и возвращается
static func flash(c: CanvasItem, col: Color, sec := 0.6) -> void:
	if not on():
		return
	var t := tw(c, "tw_c")
	c.self_modulate = col
	t.tween_property(c, "self_modulate", Color.WHITE, dur(sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Мерцание, пока есть что-то непрочитанное; stop_pulse — перестать
static func pulse(c: CanvasItem, col := Color(1.35, 1.2, 0.85), period := 1.4) -> void:
	if not on():
		return
	if c.has_meta("tw_pulse") and (c.get_meta("tw_pulse") as Tween).is_valid():
		return
	var t := tw(c, "tw_pulse")
	t.set_loops()
	t.tween_property(c, "self_modulate", col, dur(period * 0.5)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(c, "self_modulate", Color.WHITE, dur(period * 0.5)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


static func stop_pulse(c: CanvasItem) -> void:
	stop(c, "tw_pulse")
	c.self_modulate = Color.WHITE


## Бегущее число: показ плавно доходит до нового значения; fmt превращает число в текст
static func count(c: Control, to: float, fmt: Callable, sec := 0.5) -> void:
	var shown := float(c.get_meta("count_val", to))
	if not c.has_meta("count_val") or not on() or absf(to - shown) < 0.5:
		c.set_meta("count_val", to)
		c.set("text", fmt.call(to))
		return
	if is_equal_approx(float(c.get_meta("count_to", INF)), to):
		return
	c.set_meta("count_to", to)
	var t := tw(c, "tw_n")
	t.tween_method(func(v: float):
		c.set_meta("count_val", v)
		c.set("text", fmt.call(v)), shown, to, dur(sec)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
