extends VBoxContainer

enum Icon { NONE, LANDSCAPE, BOOK, RESET, FLAG, PULSE, CODE, SHIELD, DOCUMENT, COOKIE, HEADSET, GEAR, PLAY, HOME, BACK }

const Soundtrack := preload("res://scripts/soundtrack.gd")
const Wallpaper := preload("res://scripts/wallpaper.gd")
const ROW_HEIGHT := 90
const GAP := 14
const SCROLL_GAP := 12
const KNOB_RADIUS := 21.0

var list := preload("res://scripts/smooth_scroll.gd").new()
var rows := VBoxContainer.new()
var footer: Label
var apply_button: Button
var pending := 0
var active := 0
var tiles: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", GAP)
	list.name = "Scroll"
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.follow_focus = true
	var bar := list.get_v_scroll_bar()
	var track := UI.surface(UI.CARD, 4)
	track.content_margin_left = 10
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, UI.surface(Color("82a8ec"), 5))
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", GAP)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = SIZE_EXPAND_FILL
	inset.add_child(rows)
	list.add_child(inset)
	var update_gap := func():
		inset.add_theme_constant_override("margin_right", SCROLL_GAP if bar.visible else 0)
	bar.visibility_changed.connect(update_gap)
	update_gap.call()
	add_child(list)


func _ready() -> void:
	get_viewport().size_changed.connect(fit_height)
	fit_height()


func fit_height() -> void:
	var viewport := get_viewport()
	var inset := maxf(UI.web_safe_vertical(viewport, "top"), UI.web_safe_vertical(viewport, "bottom"))
	var height := viewport.get_visible_rect().size.y
	# Рамка имеет по 24 точки отступа. На длинном экране список помещается целиком.
	var available := minf(height * 0.88, height - 2 * inset - 32) - 48
	if footer != null:
		# В начальной позиции видны целые строки, а не половина надписи у края.
		var fixed := float(GAP * (get_child_count() - 1))
		for child in get_children():
			if child != list:
				fixed += child.get_combined_minimum_size().y
		var amount := clampi(floori((available - fixed + GAP) / (ROW_HEIGHT + GAP)), 1, rows.get_child_count())
		available = fixed + amount * (ROW_HEIGHT + GAP) - GAP
	else:
		available = minf(available, 1140)
	custom_minimum_size.y = available


func heading(title: String, close: Callable) -> void:
	var header := UI.label(title, 52)
	UI.Finish.heading(header, false)
	header.custom_minimum_size.y = 90
	header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(header)
	move_child(header, 0)
	var dismiss := UI.close_button(close, 70)
	dismiss.name = "Close"
	dismiss.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	dismiss.grow_horizontal = GROW_DIRECTION_BEGIN
	dismiss.grow_vertical = GROW_DIRECTION_BOTH
	header.add_child(dismiss)


func build_home(close: Callable, build: String) -> void:
	heading("Настройки", close)
	var controls := audio_controls()
	add_child(controls)
	move_child(controls, 1)
	add_row("Политика конфиденциальности", Callable(), UI.ROW, Icon.SHIELD)
	add_row("Лицензионное соглашение", Callable(), UI.ROW, Icon.DOCUMENT)
	add_row("Информация о Cookie", Callable(), UI.ROW, Icon.COOKIE)
	add_row("Онлайн-поддержка", Callable(), UI.ACCEPT, Icon.HEADSET)
	footer = UI.label(build, 26)
	footer.custom_minimum_size.y = 52
	footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", UI.SECONDARY)
	add_child(footer)
	fit_height()


# Стрелка обозначает переход к следующему экрану. Подтверждение действия сюда не относится.
func add_navigation(title: String, action: Callable, icon: Icon) -> void:
	rows.add_child(navigation(title, action, icon))


static func navigation(title: String, action: Callable, icon: Icon) -> Button:
	var button := make_row(title, action, UI.ROW, icon)
	var arrow := Line2D.new()
	arrow.name = "Chevron"
	arrow.points = PackedVector2Array([Vector2(-7, -12), Vector2(5, 0), Vector2(-7, 12)])
	arrow.width = 5
	arrow.default_color = Color.WHITE
	arrow.antialiased = true
	button.add_child(arrow)
	button.resized.connect(func():
		arrow.position = Vector2(button.size.x - 35, button.size.y / 2 - 2))
	for state in ["normal", "hover", "pressed"]:
		button.get_theme_stylebox(state).content_margin_right = 64
	return button


func add_row(title: String, action: Callable, color := UI.ROW, icon := Icon.NONE) -> void:
	rows.add_child(make_row(title, action, color, icon))


static func make_row(title: String, action: Callable, color: Color, icon: Icon) -> Button:
	var font_size := 32 if action.is_valid() else 30
	var button := UI.popup_button(title, color, action, Vector2(0, ROW_HEIGHT), font_size)
	button.name = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.disabled = not action.is_valid()
	button.mouse_filter = MOUSE_FILTER_IGNORE if button.disabled else MOUSE_FILTER_PASS
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxFlat
		style.content_margin_left = 28 if icon == Icon.NONE else 82
		style.content_margin_right = 20
	if icon != Icon.NONE:
		var symbol := make_icon(icon)
		if button.disabled:
			symbol.self_modulate = button.get_theme_color("font_disabled_color")
		button.add_child(symbol)
	if button.disabled:
		button.add_theme_constant_override("outline_size", 0)
		button.accessibility_name = title + ". Пока недоступно"
		var disabled := button.get_theme_stylebox("disabled") as StyleBoxFlat
		disabled.content_margin_bottom = 30
		var hint := UI.label("Пока недоступно", 21)
		hint.add_theme_color_override("font_color", UI.SECONDARY)
		hint.position = Vector2(disabled.content_margin_left, 50)
		hint.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(hint)
	return button


# У кнопок меню и паузы общий набор значков в сетке 40 × 40.
static func make_icon(icon: Icon, centered := false) -> Control:
	var symbol := Control.new()
	symbol.name = "LeadingIcon"
	symbol.mouse_filter = MOUSE_FILTER_IGNORE
	symbol.set_anchors_preset(PRESET_CENTER if centered else PRESET_CENTER_LEFT)
	symbol.offset_left = -20 if centered else 26
	symbol.offset_right = symbol.offset_left + 40
	symbol.offset_top = -22
	symbol.offset_bottom = 18
	symbol.draw.connect(draw_row_icon.bind(symbol, icon))
	return symbol


# Значок слева обозначает смысл кнопки, стрелка справа — переход.
static func draw_row_icon(symbol: Control, icon: Icon) -> void:
	const INK := Color.WHITE
	const PEN := 3.5
	match icon:
		Icon.GEAR:
			var center := Vector2(20, 20)
			var rim := PackedVector2Array()
			var tooth := PackedVector2Array([Vector2(-5.4, -12.4), Vector2(-4.3, -13.1),
					Vector2(-3.4, -17.2), Vector2(-2.5, -18), Vector2(2.5, -18),
					Vector2(3.4, -17.2), Vector2(4.3, -13.1), Vector2(5.4, -12.4)])
			for i in 6:
				for point in tooth:
					rim.append(center + point.rotated(i * TAU / 6.0))
			rim.append(rim[0])
			symbol.draw_polyline(rim, INK, PEN, true)
			symbol.draw_arc(center, 5.8, 0, TAU, 32, INK, PEN, true)
		Icon.PLAY:
			symbol.draw_polyline(PackedVector2Array([Vector2(8, 20), Vector2(8, 6),
					Vector2(10, 5), Vector2(35, 19), Vector2(35, 21), Vector2(10, 35),
					Vector2(8, 34), Vector2(8, 20)]), INK, PEN, true)
		Icon.HOME:
			symbol.draw_polyline(PackedVector2Array([Vector2(5, 23), Vector2(5, 16),
					Vector2(20, 4), Vector2(35, 16), Vector2(35, 35), Vector2(25, 35),
					Vector2(25, 23), Vector2(15, 23), Vector2(15, 35), Vector2(5, 35),
					Vector2(5, 23)]), INK, PEN, true)
		Icon.BACK:
			symbol.draw_polyline(PackedVector2Array([Vector2(18, 6), Vector2(4, 20),
					Vector2(18, 34)]), INK, PEN, true)
			symbol.draw_line(Vector2(5, 20), Vector2(37, 20), INK, PEN, true)
		Icon.LANDSCAPE:
			var frame := UI.surface(Color.TRANSPARENT, 5)
			frame.set_border_width_all(3)
			frame.border_color = INK
			symbol.draw_style_box(frame, Rect2(1, 4, 38, 32))
			symbol.draw_circle(Vector2(12, 14), 3.5, INK, true, -1, true)
			symbol.draw_polyline(PackedVector2Array([Vector2(3, 30), Vector2(12, 22),
					Vector2(18, 27), Vector2(28, 16), Vector2(37, 26)]), INK, PEN, true)
		Icon.BOOK:
			for side in [-1, 1]:
				symbol.draw_polyline(PackedVector2Array([Vector2(20, 10), Vector2(20 + side * 8, 6),
						Vector2(20 + side * 17, 6), Vector2(20 + side * 17, 31),
						Vector2(20 + side * 8, 31), Vector2(20, 35)]), INK, PEN, true)
			symbol.draw_line(Vector2(20, 9), Vector2(20, 36), INK, PEN, true)
		Icon.RESET:
			symbol.draw_arc(Vector2(21, 21), 15, -2.54, 2.67, 40, INK, 4, true)
			symbol.draw_polyline(PackedVector2Array([Vector2(7, 3), Vector2(7, 14),
					Vector2(18, 14)]), INK, 4, true)
		Icon.FLAG:
			symbol.draw_polyline(PackedVector2Array([Vector2(6, 37), Vector2(6, 6),
					Vector2(15, 4), Vector2(25, 8), Vector2(35, 6), Vector2(35, 23),
					Vector2(25, 25), Vector2(15, 21), Vector2(6, 23)]), INK, PEN, true)
		Icon.PULSE:
			symbol.draw_polyline(PackedVector2Array([Vector2(1, 21), Vector2(10, 21),
					Vector2(16, 5), Vector2(24, 35), Vector2(30, 21), Vector2(39, 21)]),
					INK, PEN, true)
		Icon.CODE:
			symbol.draw_polyline(PackedVector2Array([Vector2(12, 10), Vector2(2, 20),
					Vector2(12, 30)]), INK, PEN, true)
			symbol.draw_line(Vector2(24, 4), Vector2(16, 36), INK, PEN, true)
			symbol.draw_polyline(PackedVector2Array([Vector2(28, 10), Vector2(38, 20),
					Vector2(28, 30)]), INK, PEN, true)
		Icon.SHIELD:
			symbol.draw_polyline(PackedVector2Array([Vector2(20, 3), Vector2(35, 9),
					Vector2(35, 19), Vector2(32, 27), Vector2(27, 32), Vector2(20, 37),
					Vector2(13, 32), Vector2(8, 27), Vector2(5, 19), Vector2(5, 9),
					Vector2(20, 3)]), INK, PEN, true)
			symbol.draw_polyline(PackedVector2Array([Vector2(13, 19), Vector2(18, 24),
					Vector2(27, 14)]), INK, PEN, true)
		Icon.DOCUMENT:
			symbol.draw_polyline(PackedVector2Array([Vector2(7, 4), Vector2(23, 4),
					Vector2(33, 14), Vector2(33, 36), Vector2(7, 36), Vector2(7, 4)]), INK, PEN, true)
			symbol.draw_polyline(PackedVector2Array([Vector2(23, 4), Vector2(23, 14),
					Vector2(33, 14)]), INK, PEN, true)
			symbol.draw_line(Vector2(13, 21), Vector2(27, 21), INK, PEN, true)
			symbol.draw_line(Vector2(13, 28), Vector2(23, 28), INK, PEN, true)
		Icon.COOKIE:
			symbol.draw_arc(Vector2(20, 20), 17, 0, PI * 1.5, 36, INK, PEN, true)
			symbol.draw_arc(Vector2(28, 3), 8, PI / 2, PI, 12, INK, PEN, true)
			symbol.draw_arc(Vector2(37, 11), 9, PI / 2, PI, 12, INK, PEN, true)
			for chip in [Vector2(13, 15), Vector2(17, 27), Vector2(26, 22)]:
				symbol.draw_circle(chip, 2.5, INK, true, -1, true)
		Icon.HEADSET:
			symbol.draw_arc(Vector2(20, 20), 16, PI, TAU, 24, INK, PEN, true)
			var pad := UI.surface(INK, 3)
			for x in [2, 30]:
				symbol.draw_style_box(pad, Rect2(x, 18, 8, 12))
			symbol.draw_polyline(PackedVector2Array([Vector2(34, 29), Vector2(30, 35),
					Vector2(20, 35)]), INK, PEN, true)
			symbol.draw_circle(Vector2(20, 35), 3, INK, true, -1, true)


# Одна пара ползунков в меню и на паузе. Уровень под окном остаётся остановленным.
static func audio_controls() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "AudioControls"
	panel.add_theme_stylebox_override("panel", UI.surface(Color.TRANSPARENT, 24, 16))
	panel.draw.connect(UI.Finish.well.bind(panel))
	var controls := VBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	panel.add_child(controls)
	add_volume(controls, "Музыка", Soundtrack.MUSIC, Progress.MUSIC_VOLUME)
	add_volume(controls, "Звуковые эффекты", Soundtrack.EFFECTS, Progress.EFFECTS_VOLUME)
	return panel


static func add_volume(box: VBoxContainer, title: String, bus: StringName, key: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(52, 48)
	icon.draw.connect(draw_symbol.bind(icon, bus == Soundtrack.MUSIC))
	line.add_child(icon)
	var label := UI.label(title, 32)
	UI.Finish.typeface(label, UI.INSET, 5)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(label)
	box.add_child(line)
	var slider := HSlider.new()
	slider.name = bus
	slider.accessibility_name = title
	slider.scrollable = false
	slider.max_value = 100
	slider.step = 1
	slider.value = Progress.volume(key)
	slider.custom_minimum_size.y = 72
	# Оставляем родной захват и управление с клавиатуры. Рисуем дорожку и бегунок вместе.
	var blank := ImageTexture.create_from_image(Image.create_empty(42, 42, false, Image.FORMAT_RGBA8))
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, blank)
	for state in ["slider", "grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	slider.add_theme_stylebox_override("focus", UI.focus_ring())
	slider.draw.connect(draw_slider.bind(slider))
	# Слышим изменения сразу, а запись в профиль выполняем после жеста.
	var save := Timer.new()
	save.one_shot = true
	save.wait_time = 0.25
	slider.add_child(save)
	var store := func(): Progress.write(key, int(slider.value))
	save.timeout.connect(store)
	slider.value_changed.connect(func(value: float):
		Soundtrack.set_volume(bus, int(value))
		save.start())
	var flush := func():
		if not save.is_stopped():
			save.stop()
			store.call()
	slider.drag_ended.connect(func(changed: bool):
		flush.call()
		if changed and bus == Soundtrack.EFFECTS and slider.value > 0:
			UI.play_click(slider))
	slider.tree_exiting.connect(flush)
	slider.visibility_changed.connect(func():
		if not slider.is_visible_in_tree():
			flush.call())
	box.add_child(slider)


static func draw_symbol(icon: Control, music: bool) -> void:
	var c := Vector2(27, icon.size.y * 0.5)
	if music:
		icon.draw_polyline(PackedVector2Array([c + Vector2(-11, 16), c + Vector2(-11, -11),
				c + Vector2(15, -17), c + Vector2(15, 11)]), Color.WHITE, 6, true)
		for p in [Vector2(-16, 15), Vector2(10, 10)]:
			icon.draw_circle(c + p, 8, Color.WHITE, true, -1, true)
	else:
		var shape := PackedVector2Array([Vector2(-21,-7), Vector2(-13,-7), Vector2(-3,-16),
				Vector2(-3,16), Vector2(-13,7), Vector2(-21,7)])
		UI.smooth_polygon(icon, UI.shift(shape, c), Color.WHITE, 2)
		for radius in [11, 21]:
			icon.draw_arc(c, radius, -0.84, 0.84, 18, Color.WHITE, 5, true)


static func draw_slider(slider: HSlider) -> void:
	var left := Vector2(KNOB_RADIUS, slider.size.y * 0.5)
	var right := Vector2(slider.size.x - KNOB_RADIUS, left.y)
	var knob := left.lerp(right, slider.ratio)
	var groove := Rect2(left.x - 12, left.y - 14, right.x - left.x + 24, 28)
	UI.Finish.slab(slider, groove, 14, UI.Finish.EDGE)
	UI.Finish.gradient(slider, groove.grow(-3), 11, Color("07235f"), Color("1655bc"))
	groove.size.x = knob.x - left.x + 24
	UI.Finish.gradient(slider, groove.grow(-3), 11, Color("fffc57"), Color("ff9415"))
	if knob.x > left.x + 8:
		slider.draw_line(left - Vector2(0, 6), knob - Vector2(0, 6), Color("ffffa2"), 4, true)
	UI.draw_disc(slider, Color("f5fcff"), knob, KNOB_RADIUS * 2.2)


func build_wallpapers(current: int, confirm: Callable, back: Callable) -> void:
	active = current
	heading("Фоны", back)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	rows.add_child(grid)
	for id in range(1, Wallpaper.THEMES.size() + 1):
		var tile := wallpaper_tile(id)
		if id == Wallpaper.THEMES.size() and id % 2 == 1:
			tile.custom_minimum_size.y = 144
			rows.add_child(tile)
		else:
			grid.add_child(tile)
		tiles.append(tile)
	apply_button = UI.popup_button("Применить", UI.ACCEPT, func(): confirm.call(pending))
	add_child(apply_button)
	add_child(UI.popup_button("Назад", UI.INSET, back, Vector2(0, 78), 31))
	select_wallpaper(active)
	fit_height()


func wallpaper_tile(id: int) -> Button:
	var tile := UI.popup_button("", UI.ROW, select_wallpaper.bind(id), Vector2(0, 200))
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.mouse_filter = MOUSE_FILTER_PASS
	var clip := Panel.new()
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	clip.mouse_filter = MOUSE_FILTER_IGNORE
	clip.add_theme_stylebox_override("panel", UI.surface(Color.WHITE, 12))
	clip.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip.offset_left = 7
	clip.offset_top = 7
	clip.offset_right = -7
	clip.offset_bottom = -57
	tile.add_child(clip)
	var picture := Wallpaper.new()
	picture.portrait_only = true
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture.apply(id)
	clip.add_child(picture)
	var label := UI.label(Wallpaper.THEMES[id - 1].name, 27)
	UI.Finish.typeface(label, UI.INSET, 5)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	label.offset_top = -56
	label.offset_bottom = -5
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tile.add_child(label)
	var ring := UI.focus_ring()
	ring.set_border_width_all(5)
	tile.draw.connect(func():
		if pending != id:
			return
		tile.draw_style_box(ring, Rect2(Vector2.ZERO, tile.size)))
	var check := Control.new()
	check.name = "Selected"
	check.mouse_filter = MOUSE_FILTER_IGNORE
	check.set_anchors_preset(PRESET_TOP_RIGHT)
	check.position = Vector2(tile.size.x - 36, 34)
	check.draw.connect(func():
		check.draw_circle(Vector2.ZERO, 21, UI.ACCENT, true, -1, true)
		check.draw_polyline(PackedVector2Array([Vector2(-10,0), Vector2(-3,8), Vector2(11,-8)]),
				UI.INSET, 5, true))
	tile.add_child(check)
	return tile


func select_wallpaper(id: int) -> void:
	pending = id
	apply_button.disabled = pending == active
	for index in tiles.size():
		var tile := tiles[index]
		tile.get_node("Selected").visible = index + 1 == pending
		var status := " · Активный" if index + 1 == active else ""
		if index + 1 == pending and pending != active:
			status = " · Выбран"
		tile.accessibility_name = Wallpaper.THEMES[index].name + status
		tile.queue_redraw()
