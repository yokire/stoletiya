class_name PixelIcons
extends RefCounted
## Пиксельные рисунки 24×24 из res://icons (рисует ui_src/make_icons.py): ресурсы, запасы,
## разделы, дипломатия, верхняя панель. Если рисунка нет, берётся прежний линейный значок.

static var _cache := {}

## Подпись плитки → рисунок (плитки в панелях подбирают рисунок по своей подписи)
const BY_LABEL := {
	"Области": "region", "Войско": "army", "Казна": "coins", "Порядок": "order", "За год": "income",
	"Народ": "people", "Отношения": "relation", "Войны": "war", "Союзники": "alliance", "Договоры": "trade",
	"Зерно": "grain", "Дерево": "wood", "Камень": "stone", "Железо": "iron", "Кони": "horses",
	"Мечи": "swords", "Луки и копья": "weapons", "Монеты": "coins", "Доход": "income", "Расход": "coins",
	"Настроение": "mood", "Довольство": "mood", "Армии": "army_tab", "Новобранцы": "people",
	"Усталость": "war", "Стройки": "build", "Город": "neighbor", "Посёлок": "neighbor", "Деревня": "neighbor", "Постройки": "build", "Шпионы": "spy", "Агенты": "spy",
}


static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var path := "res://icons/%s.png" % name
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else Icons.tex(name, 48, 1.8)
	_cache[name] = t
	return t


static func has(name: String) -> bool:
	return ResourceLoader.exists("res://icons/%s.png" % name)


## Рисунок в рамке нужного размера, пиксели без размытия
static func rect(name: String, size := 24) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(name)
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Кнопка с рисунком слева от текста
static func on(b: Button, name: String) -> Button:
	b.icon = tex(name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 24)
	b.add_theme_constant_override("h_separation", 8)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return b
