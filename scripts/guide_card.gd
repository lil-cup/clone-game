extends PanelContainer

const Art := preload("res://scripts/shop_art.gd")

var title := UI.label("", 30)
var body := UI.label("", 26)
var next: Button
var skip_button: Button
var portrait: TextureRect
var icon := Control.new()
var booster := ""
var entrance: Tween

func build(advance: Callable, skip: Callable) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var style := UI.Finish.window(self)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 19
	style.content_margin_bottom = 26
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	icon.custom_minimum_size = Vector2(100, 100)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon)
	icon.draw.connect(draw_icon)
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text)
	for label in [title, body]:
		label.custom_minimum_size.x = 490
		label.size.x = 490
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(label)
	UI.Finish.typeface(title, UI.Finish.EDGE, 5)
	UI.Finish.typeface(body, UI.INSET, 3)
	title.add_theme_color_override("font_color", Color("ffe465"))
	body.add_theme_color_override("font_color", Color.WHITE)
	var actions := HBoxContainer.new()
	actions.mouse_filter = MOUSE_FILTER_IGNORE
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 22)
	column.add_child(actions)
	skip_button = UI.popup_button("Пропустить", UI.INSET, skip, Vector2(194, 64), 24, 21)
	next = UI.popup_button("Далее", UI.GREEN, advance, Vector2(208, 64), 27, 21)
	actions.add_child(skip_button)
	actions.add_child(next)

func draw_icon() -> void:
	UI.draw_disc(icon, Color("ffb621"), Vector2(50, 48), 91)
	if booster != "":
		BoosterBar.draw_icon(booster, icon, Vector2(50, 46), 40)


func make_portrait() -> void:
	portrait = Art.mascot(Art.Panda.GUIDE, Vector2(110, 108))
	portrait.position = Vector2(-4, -10)
	icon.add_child(portrait)


func present(heading: String, message: String, action: String, id: String, skippable: bool) -> void:
	title.text = heading
	body.text = message
	next.visible = action != ""
	next.text = action
	skip_button.visible = skippable
	next.get_parent().visible = next.visible or skippable
	booster = id
	if id == "" and not portrait:
		make_portrait()
	if portrait:
		portrait.visible = id == ""
	icon.queue_redraw()
	show()
	if entrance:
		entrance.kill()
	modulate.a = 0
	entrance = create_tween()
	entrance.tween_property(self, "modulate:a", 1.0, 0.18)
