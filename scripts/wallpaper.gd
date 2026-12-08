extends Control

const KEY := "menu_wallpaper"
const WINTER := 4
const THEMES := [
	{"name": "Синий", "top": Color("1970cf"), "image": "blue"},
	{"name": "Сиреневый", "top": Color("6e4abb"), "image": "lilac"},
	{"name": "Мятный", "top": Color("218b81"), "image": "mint"},
	{"name": "Новогодний", "top": Color("3860a1"), "image": "winter"},
	{"name": "Персиковый", "top": Color("c95083"), "image": "peach"},
	{"name": "Лимонный", "top": Color("799947"), "image": "lemon"},
]

var theme_id := 1
var muted := false
var portrait_only := false
var illustration: Texture2D
var illustration_path := ""


static func current_id() -> int:
	var saved := Progress.read(KEY)
	if saved >= 1 and saved <= THEMES.size():
		return saved
	var today := Time.get_date_dict_from_system()
	if today.month == 12 or (today.month == 1 and today.day <= 14):
		return WINTER
	return 1


func _ready() -> void:
	resized.connect(update_illustration)
	update_illustration()


func apply(id: int) -> void:
	theme_id = id
	update_illustration()


func update_illustration() -> void:
	var suffix := "-wide" if not portrait_only and size.x > size.y else ""
	var path := "res://assets/wallpapers/%s%s.webp" % [THEMES[theme_id - 1].image, suffix]
	if path != illustration_path:
		illustration = load(path)
		illustration_path = path
	queue_redraw()


func _draw() -> void:
	if illustration == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var image_size := illustration.get_size()
	var scale_to_cover := maxf(size.x / image_size.x, size.y / image_size.y)
	var visible_size := size / scale_to_cover
	var source := Rect2((image_size - visible_size) * 0.5, visible_size)
	var area := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(illustration, area, source)
	if muted:
		draw_rect(area, Color(0.035, 0.045, 0.12, 0.40))
