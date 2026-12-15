extends PanelContainer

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
	var style := StyleBoxFlat.new()
	style.bg_color = Color("fff9ed")
	style.border_color = Color("6944ae")
	style.set_border_width_all(5)
	style.border_width_bottom = 11
	style.set_corner_radius_all(34)
	style.shadow_color = Color("16113266")
	style.shadow_size = 9
	style.shadow_offset = Vector2(0, 5)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 14
	style.content_margin_bottom = 20
	add_theme_stylebox_override("panel", style)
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
	title.add_theme_color_override("font_color", Color("6431ad"))
	body.add_theme_color_override("font_color", ResultScreen.OUTLINE)
	var actions := HBoxContainer.new()
	actions.mouse_filter = MOUSE_FILTER_IGNORE
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 22)
	column.add_child(actions)
	skip_button = UI.button("Пропустить", Color("7369a0"), skip, Vector2(194, 64), 24, 21)
	next = UI.button("Далее", UI.GREEN, advance, Vector2(208, 64), 27, 21)
	actions.add_child(skip_button)
	actions.add_child(next)

func draw_icon() -> void:
	icon.draw_circle(Vector2(50, 50), 50, Color("9564e7"), true, -1, true)
	icon.draw_circle(Vector2(50, 48), 44, Color("e6d6ff"), true, -1, true)
	if booster != "":
		BoosterBar.draw_icon(booster, icon, Vector2(50, 50), 40)

# Модель статична. Рисуем портрет один раз, не нагружая мобильный GPU каждый кадр.
func make_portrait() -> void:
	portrait = TextureRect.new()
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	portrait.size = Vector2(100, 100)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.add_child(portrait)
	var view := SubViewport.new()
	view.size = Vector2i(160, 160)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	portrait.add_child(view)
	portrait.texture = view.get_texture()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -28, 0)
	sun.light_energy = 1.6
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.6
	camera.size = 2.7
	camera.position = Vector3(0, 1.3, 5)
	camera.rotation_degrees.x = -6
	view.add_child(camera)
	var panda := Shooter.new()
	view.add_child(panda)
	panda.setup("Y", 1)
	panda.label.hide()
	panda.rotation_degrees.y = 165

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
