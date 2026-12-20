class_name Icons
extends RefCounted
## Линейные значки (как в браузерной версии): SVG-контуры превращаются в текстуры.
## Рисуются белым, цвет задаётся при выводе (modulate).

const PATHS := {
	# Разделы
	"build": "M4 21V10l3-2 3 2v11 M4 10h6 M5.5 7V5h3v2 M10 21h10v-7l-3-3-3 3 M14 21v-4h2v4 M15 4l5 5 M13 6l2-2 2 2-2 2z",
	"economy": "M5 6a7 2.6 0 1 0 14 0a7 2.6 0 1 0-14 0 M5 6v4c0 1.4 3.1 2.6 7 2.6s7-1.2 7-2.6V6 M5 10v4c0 1.4 3.1 2.6 7 2.6s7-1.2 7-2.6v-4 M5 14v4c0 1.4 3.1 2.6 7 2.6s7-1.2 7-2.6v-4",
	"army": "M4 4l11 11 M4 4h4l9 9 M20 4L9 15 M20 4h-4l-9 9 M13 17l4-4M18 14l2 2-2 2-2-2M7 13l4 4M6 14l-2 2 2 2 2-2",
	"news": "M7 4h11a2 2 0 0 1 2 2v1h-4 M16 7v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-1h10v1a2 2 0 0 0 2 2 M7 4a2 2 0 0 0-2 2v11 M8 9h5M8 12h5M8 15h3",
	"diplomacy": "M2 12l4-5 4 2 3-2 4 1 5 4 M6 7l-4 5 4 4 M22 12l-4 4 M8 13l3 3a1.5 1.5 0 0 0 2-2 M10 11l4 4a1.5 1.5 0 0 0 2-2l-3-3 M13 9l4 4",
	"realm": "M3 8l4 4 5-7 5 7 4-4-2 11H5z M5 19h14 M12 11.6a1.4 1.4 0 1 0 0.01 0z",
	"menu": "M4 7h16M4 12h16M4 17h16",
	"journal": "M5 4h10a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3z M5 17a3 3 0 0 1 3-3h10 M9 8h6 M9 11h4",
	# Ресурсы
	"iron": "M3 18l3-8h12l3 8z M8 10l1-4h6l1 4",
	"horses": "M7 4v8a5 5 0 0 0 10 0V4 M5 6h4 M15 6h4 M7 9h2 M15 9h2",
	"wood": "M12 3l6 8h-3l4 6H5l4-6H6z M12 17v4",
	"stone": "M3 19l4-8 3 3 4-7 7 12z",
	"gold": "M12 3a9 9 0 1 0 0.01 0z M12 7a5 5 0 1 0 0.01 0z",
	"silver": "M4 9a8 3 0 1 0 16 0a8 3 0 1 0-16 0 M4 9v5c0 1.7 3.6 3 8 3s8-1.3 8-3V9",
	"diamond": "M6 4h12l4 6-10 11L2 10z M2 10h20 M9 4l3 6 3-6 M12 10v11",
	"salt": "M3 19h18l-4-7H7z M9 12l3-5 3 5",
	"spices": "M7 20c6 0 11-5 11-12 M18 8c-1-2-3-3-5-2 M18 8l2-4",
	"silk": "M6 4h12 M6 20h12 M8 4v16 M16 4v16 M8 8l8 3 M8 13l8 3",
	"wine": "M7 3h10l-1 6a4 4 0 0 1-8 0z M12 13v6 M8 21h8",
	"furs": "M6 4l3 3h6l3-3v6l2 4-4 2v4H8v-4l-4-2 2-4z",
	"fish": "M3 12c4-6 11-6 15 0-4 6-11 6-15 0z M18 12l3-4v8z M8 11h1",
	# Постройки
	"city": "M3 9l9-5 9 5 M5 9v10 M9 9v10 M15 9v10 M19 9v10 M3 20h18",
	"fort": "M5 21V8h2V5h2v3h2V5h2v3h2V5h2v3h2v13z M10 21v-4h4v4",
	"farm": "M12 21V9 M12 9c-3 0-4-3-4-6 3 0 4 3 4 6z M12 9c3 0 4-3 4-6-3 0-4 3-4 6z M12 15c-3 0-5-2-5-5 3 0 5 2 5 5z M12 15c3 0 5-2 5-5-3 0-5 2-5 5z",
	"mine": "M3 21l10-10 M7 6c4-3 10-3 14 1-4-1-8 0-11 3z",
}

static var _cache := {}


static func tex(name: String, size := 48, width := 1.7) -> Texture2D:
	var key := "%s:%d:%.1f" % [name, size, width]
	if _cache.has(key):
		return _cache[key]
	var d: String = PATHS.get(name, "M12 10a2 2 0 1 0 0.01 0z")
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="%d" height="%d"><path d="%s" fill="none" stroke="#ffffff" stroke-width="%.2f" stroke-linecap="round" stroke-linejoin="round"/></svg>' % [size, size, d, width]
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 1.0)
	var t: Texture2D = null
	if err == OK:
		t = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t
