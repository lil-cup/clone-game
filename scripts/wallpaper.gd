extends Control

const KEY := "menu_wallpaper"
const CLASSIC := 7
const DEFAULT := 4  # Новогодний
const DOODLE := Color(1, 1, 1, 0.09)
const DOODLE_STEP := 170.0
const THEMES := [
	{"name": "Синий", "top": Color("1970cf"), "image": "blue"},
	{"name": "Сиреневый", "top": Color("6e4abb"), "image": "lilac"},
	{"name": "Мятный", "top": Color("218b81"), "image": "mint"},
	{"name": "Новогодний", "top": Color("3860a1"), "image": "winter"},
	{"name": "Персиковый", "top": Color("c95083"), "image": "peach"},
	{"name": "Лимонный", "top": Color("799947"), "image": "lemon"},
	{"name": "Классический", "top": Color("1321b5"), "image": ""},
]

# Храним только активный фон между сценами, без текстур миниатюр.
static var last_texture: Texture2D
static var last_path := ""
static var edge_colors := {}

var theme_id := CLASSIC
var portrait_only := false
var illustration: Texture2D
var illustration_path := ""
var classic_gradient: GradientTexture2D
var web_bottom_blend: GradientTexture2D


static func current_id() -> int:
	var saved := Progress.read(KEY)
	if saved >= 1 and saved <= THEMES.size():
		return saved
	return DEFAULT


func _ready() -> void:
	resized.connect(update_illustration)
	update_illustration()


func apply(id: int) -> void:
	theme_id = id
	update_illustration()
	update_web_edge_colors()


func update_web_edge_colors() -> void:
	if portrait_only or not OS.has_feature("web"):
		return
	var backdrop := JavaScriptBridge.get_interface("gameBackdrop")
	if backdrop == null:
		return
	var top: Color = THEMES[theme_id - 1].top
	var bottom := top
	if edge_colors.has(illustration_path):
		top = edge_colors[illustration_path][0]
		bottom = edge_colors[illustration_path][1]
	elif theme_id == CLASSIC:
		top = Color("1079da")
		bottom = Color("0d73d9")
	backdrop.setEdgeColors("#" + top.to_html(false), "#" + bottom.to_html(false))
	if backdrop.needsBottomBlend == true:
		var colors := Gradient.new()
		colors.colors = PackedColorArray([Color(bottom, 0), bottom])
		web_bottom_blend = GradientTexture2D.new()
		web_bottom_blend.gradient = colors
		web_bottom_blend.fill_to = Vector2(0, 1)
		web_bottom_blend.width = 1
		web_bottom_blend.height = 64
		queue_redraw()


func update_illustration() -> void:
	if theme_id == CLASSIC:
		if not portrait_only:
			last_texture = null
			last_path = ""
		if classic_gradient == null:
			classic_gradient = radial_gradient()
		illustration = null
		illustration_path = ""
		queue_redraw()
		return
	var suffix := "-wide" if not portrait_only and size.x > size.y else ""
	var path := "res://assets/wallpapers/%s%s.webp" % [THEMES[theme_id - 1].image, suffix]
	if path != illustration_path:
		illustration = last_texture if path == last_path else load_wallpaper(path)
		if not portrait_only and illustration != null:
			last_texture = illustration
			last_path = path
		illustration_path = path
	queue_redraw()


# В пакет входит исходный WebP. Читаем цвета до отправки текстуры на видеокарту.
func load_wallpaper(path: String) -> Texture2D:
	var pixels := UI.read_webp(path)
	if pixels == null or pixels.is_empty():
		return null
	if OS.has_feature("web") and not portrait_only:
		var x := pixels.get_width() / 2
		edge_colors[path] = [pixels.get_pixel(x, 0), pixels.get_pixel(x, pixels.get_height() - 1)]
	return ImageTexture.create_from_image(pixels)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var area := Rect2(Vector2.ZERO, size)
	if theme_id == CLASSIC and classic_gradient != null:
		draw_texture_rect(classic_gradient, area, false)
		var pattern_scale := 0.55 if portrait_only else 1.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * pattern_scale)
		draw_doodles(size / pattern_scale)
		draw_set_transform(Vector2.ZERO)
	elif illustration != null:
		var image_size := illustration.get_size()
		var scale_to_cover := maxf(size.x / image_size.x, size.y / image_size.y)
		var visible_size := size / scale_to_cover
		var source := Rect2((image_size - visible_size) * 0.5, visible_size)
		draw_texture_rect_region(illustration, area, source)
	if web_bottom_blend != null:
		var blend_height := minf(94.0, size.y)
		draw_texture_rect(web_bottom_blend,
			Rect2(0, size.y - blend_height, size.x, blend_height), false)


func radial_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color("0dc8f6"), Color("0798f0"), Color("095bd7")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.49)
	texture.fill_to = Vector2(1.15, 0.5)
	texture.width = 256
	texture.height = 256
	return texture


func draw_doodles(canvas_size: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := ceili(canvas_size.x / DOODLE_STEP) + 1
	var rows := ceili(canvas_size.y / DOODLE_STEP) + 1
	for row in rows:
		for col in cols:
			var shift := DOODLE_STEP / 2.0 if row % 2 else 0.0
			var c := Vector2(col * DOODLE_STEP + shift, row * DOODLE_STEP)
			c += Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
			var r := rng.randf_range(24, 36)
			var turn := rng.randf_range(-0.5, 0.5)
			match (row * 3 + col) % 4:
				0:
					draw_arc(c, r, 0, TAU, 28, DOODLE, 5, true)
					for side in [-1, 1]:
						draw_circle(c + Vector2(side * r * 0.35, -r * 0.15).rotated(turn), r * 0.12, DOODLE, true, -1.0, true)
					draw_arc(c, r * 0.55, 0.3 + turn, PI - 0.3 + turn, 12, DOODLE, 5, true)
				1:
					var star := PackedVector2Array()
					for k in 11:
						var rr := r if k % 2 == 0 else r * 0.45
						star.append(c + Vector2.from_angle(turn - PI / 2.0 + PI * k / 5.0) * rr)
					draw_polyline(star, DOODLE, 5, true)
				2:
					var hex := PackedVector2Array()
					for k in 7:
						hex.append(c + Vector2.from_angle(turn - PI / 2.0 + TAU * k / 6.0) * r)
					draw_polyline(hex, DOODLE, 5, true)
					for k in [1, 3, 5]:
						draw_line(c, hex[k], DOODLE, 5, true)
				_:
					draw_arc(c, r * 0.8, 0, TAU, 24, DOODLE, 5, true)
					draw_arc(c, r * 0.35, 0, TAU, 16, DOODLE, 5, true)
