extends Control

const Soundtrack := preload("res://scripts/soundtrack.gd")

const AWNING_HEIGHT := 210.0
const CANOPY_COLORS := [Color("6264df"), Color("54b8f1")]

var heart: Control
var life_label: Label
var lives := 0
var top_inset := 0.0


func _ready() -> void:
	Soundtrack.play(get_tree(), preload("res://sounds/pocket_parade.mp3"))
	resized.connect(queue_redraw)
	top_inset = UI.web_safe_vertical(get_viewport(), "top")
	var header := HBoxContainer.new()
	header.position = Vector2(110, 42 + top_inset)
	header.add_theme_constant_override("separation", 14)
	add_child(header)

	var back := UI.round_button("Назад", UI.PURPLE, 72, close_shop)
	back.name = "BackButton"
	back.position = Vector2(24, 37 + top_inset)
	back.tooltip_text = "Назад"
	back.draw.connect(draw_back_arrow.bind(back))
	back.button_down.connect(back.queue_redraw)
	back.button_up.connect(back.queue_redraw)
	add_child(back)
	var lives_row := add_counter(header)
	heart = Control.new()
	heart.custom_minimum_size = Vector2(56, 52)
	heart.draw.connect(draw_heart)
	lives_row.add_child(heart)
	life_label = UI.label("", 30)
	life_label.custom_minimum_size.x = 86
	lives_row.add_child(life_label)

	var coins_row := add_counter(header)
	coins_row.add_child(CoinIcon.make(49))
	coins_row.add_child(UI.label(str(Progress.coins()), 32))
	add_counter(header).add_child(UI.crystal_amount(Progress.crystals(), 32, 46))

	var title := UI.label("Магазин", 45)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	title.offset_left = 0.0
	title.offset_right = 0.0
	title.offset_top = 124 + top_inset
	title.offset_bottom = title.offset_top + title.get_combined_minimum_size().y
	title.add_theme_color_override("font_outline_color", Color("2f2c77"))
	title.add_theme_constant_override("outline_size", 11)

	update_lives()
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.autostart = true
	timer.timeout.connect(update_lives)
	add_child(timer)


func draw_back_arrow(button: Button) -> void:
	var center := button.size / 2.0 + Vector2(0, 0 if button.button_pressed else -4)
	var points := PackedVector2Array([
		center + Vector2(5, -12), center + Vector2(-7, 0), center + Vector2(5, 12),
	])
	button.draw_polyline(points, Color.WHITE, 7.0, true)
	for point in points:
		button.draw_circle(point, 3.5, Color.WHITE, true, -1.0, true)


func add_counter(header: HBoxContainer) -> HBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("252a6ad9")
	style.set_corner_radius_all(26)
	style.content_margin_left = 10
	style.content_margin_right = 16
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", style)
	header.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	return row


func update_lives() -> void:
	lives = Progress.lives()
	life_label.text = "Макс" if lives >= Progress.MAX_LIVES else Progress.format_wait(Progress.next_life_in())
	heart.queue_redraw()


func draw_heart() -> void:
	UI.draw_heart(heart, heart.size / 2.0 - Vector2(0, 3), 46.0)
	var font := UI.number_font()
	var at := Vector2(0, heart.size.y / 2.0 + 8.0)
	heart.draw_string_outline(font, at, str(lives), HORIZONTAL_ALIGNMENT_CENTER, 56, 27, 8, ResultScreen.OUTLINE)
	heart.draw_string(font, at, str(lives), HORIZONTAL_ALIGNMENT_CENTER, 56, 27, Color.WHITE)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("28336d"))
	var stripes := maxi(5, roundi(size.x / 104.0))
	var width := size.x / stripes
	var radius := roundi(width * 0.45)
	for index in stripes:
		var color: Color = CANOPY_COLORS[index % CANOPY_COLORS.size()]
		var x := index * width
		var hem := StyleBoxFlat.new()
		hem.bg_color = color.darkened(0.28)
		hem.corner_radius_bottom_left = radius
		hem.corner_radius_bottom_right = radius
		draw_style_box(hem, Rect2(x, 0, width + 0.5, top_inset + AWNING_HEIGHT))
		var fabric := hem.duplicate() as StyleBoxFlat
		fabric.bg_color = color
		draw_style_box(fabric, Rect2(x, 0, width + 0.5, top_inset + AWNING_HEIGHT - 9))
		draw_rect(Rect2(x + 2, 0, width - 3, 80), Color(1, 1, 1, 0.10))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_shop()


func close_shop() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
