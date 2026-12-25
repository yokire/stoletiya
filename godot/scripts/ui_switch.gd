class_name UiSwitch
extends Button
## Переключатель «вкл/выкл»: золотая дорожка и бегунок, который плавно переезжает.
## Обычная кнопка с toggle_mode: сигнал toggled(on) как у CheckButton.

var _k := 0.0          # 0 — выключено, 1 — включено (для рисования бегунка)
var _track_off: StyleBox
var _track_on: StyleBox
var _knob: Texture2D


func _init(on := false) -> void:
	toggle_mode = true
	button_pressed = on
	_k = 1.0 if on else 0.0
	custom_minimum_size = Vector2(62, 30)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_END
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(st, empty)
	_track_off = UiTheme.skin("v2_pill", [14, 14, 14, 14], [0, 0, 0, 0])
	_track_on = UiTheme.skin("v2_pill_on", [14, 14, 14, 14], [0, 0, 0, 0])
	_knob = UiTheme.tex("v2_round")
	toggled.connect(_on_toggled)


## Поставить значение без анимации и без сигнала
func set_on(on: bool) -> void:
	set_pressed_no_signal(on)
	_k = 1.0 if on else 0.0
	queue_redraw()


func _on_toggled(on: bool) -> void:
	var to := 1.0 if on else 0.0
	if not UiAnim.on():
		_k = to
		queue_redraw()
		return
	var t = UiAnim.tw(self, "tw_k")
	t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float):
		_k = v
		queue_redraw(), _k, to, UiAnim.dur(0.22))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var h := minf(size.y, 30.0)
	var tr := Rect2(Vector2(0, (size.y - h) / 2.0), Vector2(size.x, h))
	# дорожка: синяя, золото проявляется по мере включения
	draw_style_box(_track_off, tr)
	if _k > 0.01:
		var c := Color(1, 1, 1, clampf(_k, 0.0, 1.0))
		draw_set_transform(Vector2.ZERO)
		_track_on.modulate_color = c
		draw_style_box(_track_on, tr)
		_track_on.modulate_color = Color.WHITE
	# бегунок: круглая золотая пуговица
	var d := h + 4.0
	var x := lerpf(-2.0, size.x - d + 2.0, clampf(_k, -0.1, 1.1))
	var kr := Rect2(Vector2(x, (size.y - d) / 2.0), Vector2(d, d))
	draw_circle(kr.get_center() + Vector2(0, 2), d * 0.42, Color(0, 0, 0, 0.35))
	if _knob:
		draw_texture_rect(_knob, kr, false, Color(1.15, 1.1, 1.0) if is_hovered() and not disabled else Color.WHITE)
	if disabled:
		draw_rect(r, Color(0.05, 0.05, 0.08, 0.45))
