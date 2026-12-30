class_name UI

const Finish := preload("res://scripts/shop_finish.gd")

# Общие элементы интерфейса для меню и игры.

const GREEN := Color("4cc46a")
const ORANGE := Color("ff9f43")
const PURPLE := Color("7d6fc4")
# Цвета действий в окнах меню и игры.
const CARD := Color("2b53a1")
const POPUP_DIM := Color("0d193bc4")
const ROW := Color("178af5")
const INSET := Color("173774")
const ACCENT := Color("ffbf38")
const ACCEPT := Color("13857f")
const SECONDARY := Color("c4d6fa")
const DANGER := Color("ff425d")

# Цвета соответствуют порядку Level.DIFFICULTY_NAMES.
const TIMED_LEVEL_COLOR := Color("f0bc28")
const DIFFICULTY_COLORS := [Color("2f80ff"), Color("8b3ff0"), Color("e5394f"), Color("13b985")]

static var click_player: AudioStreamPlayer


static func number_font() -> Font:
	return preload("res://fonts/nunito_numbers.tres")


# Готовые WebP в режиме Keep лежат в пакете по исходным путям.
static func read_webp(path: String) -> Image:
	var pixels := Image.new()
	if pixels.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		push_error("Не удалось открыть иллюстрацию %s" % path)
		return null
	return pixels


# Глянцевое сердце в стиле монетки: тёмная подошва снизу, обводка, светлая фаска, блик.
# Заливка многоугольника в Godot без сглаживания, поэтому каждый слой обводим тонкой
# сглаженной линией своего же цвета — иначе на маленьком сердце края идут ступеньками.
# width — ширина сердца в пикселях; cracked — с трещиной посередине.
static func draw_heart(c: CanvasItem, center: Vector2, width: float, cracked := false) -> void:
	const RED := Color("ff3c73")
	const RED_LIGHT := Color("ff9db7")
	const RED_DARK := Color("bf1958")
	const INK := Color("3b1755")
	var k := width / 32.0
	var line := maxf(width * 0.075, 2.5)
	var depth := Vector2(0, width * 0.07)
	var shape := heart_shape(center - Vector2(0, 3.5 * k), k)
	smooth_polygon(c, shift(shape, depth), INK, line * 2.0)
	smooth_polygon(c, shape, INK, line * 2.0)
	smooth_polygon(c, shift(shape, depth), RED_DARK, 1.5)
	smooth_polygon(c, shape, RED, 1.5)
	# Светлая фаска: сердце поменьше и чуть выше.
	smooth_polygon(c, heart_shape(center - Vector2(0, 3.5 * k + width * 0.05), k * 0.84), RED_LIGHT.lerp(RED, 0.28), 1.5)
	smooth_polygon(c, heart_shape(center - Vector2(0, 3.5 * k + width * 0.02), k * 0.73), RED.lerp(RED_LIGHT, 0.12), 1.5)
	# Блики: вытянутый овал на левой половинке и точка рядом.
	# Сглаживание растягивается вместе с радиусом, поэтому сжимаем только малую ось.
	c.draw_set_transform(center + Vector2(-8.5, -8.5) * k, -0.7, Vector2(1.0, 2.4 / 4.2))
	c.draw_circle(Vector2.ZERO, 4.2 * k, Color(1, 1, 1, 0.8), true, -1.0, true)
	c.draw_set_transform(Vector2.ZERO)
	c.draw_circle(center + Vector2(-3.5, -11) * k, 1.1 * k, Color(1, 1, 1, 0.8), true, -1.0, true)
	if cracked:
		var top := center + Vector2(0, -6.5) * k
		var crack := PackedVector2Array([top, top + Vector2(-2.6, 5) * k, top + Vector2(1.6, 9) * k,
				top + Vector2(-1.8, 14) * k, top + Vector2(-0.6, 18) * k])
		c.draw_polyline(crack, INK, line * 1.1, true)


static func heart_shape(center: Vector2, k: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 96:
		var p := center + ResultScreen.heart_point(TAU * i / 96) * k
		if points.is_empty() or p.distance_to(points[-1]) > 0.6:
			points.append(p)
	return points


static func shift(points: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p + by)
	return out


# Заливка с гладким краем: многоугольник плюс сглаженная обводка того же цвета.
static func smooth_polygon(c: CanvasItem, points: PackedVector2Array, color: Color, edge: float) -> void:
	c.draw_colored_polygon(points, color)
	var outline := points.duplicate()
	outline.append(points[0])
	c.draw_polyline(outline, color, edge, true)


# Добавляем отступ на iOS и в PWA, и во вкладке Safari.
static func ios_web_header_spacing() -> float:
	if not OS.has_feature("web"):
		return 0.0
	var backdrop := JavaScriptBridge.get_interface("gameBackdrop")
	if backdrop == null:
		return 44.0 if OS.has_feature("web_ios") else 0.0
	return float(backdrop.headerSpacing)


# Переводим безопасный отступ из CSS-пикселей в координаты игрового окна.
static func web_safe_vertical(viewport: Viewport, edge: String) -> float:
	if not OS.has_feature("web"):
		return 0.0
	var backdrop := JavaScriptBridge.get_interface("gameBackdrop")
	if backdrop == null:
		return 0.0
	var ratio: Variant = backdrop.safeInsetRatio(edge)
	if not (ratio is float or ratio is int):
		return 0.0
	return clampf(float(ratio), 0.0, 0.15) * viewport.get_visible_rect().size.y



static func header_row_center(viewport: Viewport) -> float:
	return 48.0 + web_safe_vertical(viewport, "top") + maxf(0.0, ios_web_header_spacing() - 24.0)


static func center_header_counter(counter: Control, center_y: float) -> void:
	var align := func(): counter.position.y = center_y - counter.size.y / 2.0
	counter.resized.connect(align)
	align.call()



class TestLevelPicker extends VBoxContainer:
	var field := LineEdit.new()

	func _init(initial: int) -> void:
		add_theme_constant_override("separation", 10)
		field.text = str(initial)
		field.alignment = HORIZONTAL_ALIGNMENT_CENTER
		field.custom_minimum_size = Vector2(0, 68)
		field.add_theme_font_size_override("font_size", 34)
		field.add_theme_stylebox_override("normal", UI.surface(UI.INSET, 15, 6))
		field.add_theme_stylebox_override("focus", UI.focus_ring())
		field.add_theme_color_override("font_color", Color.WHITE)
		field.max_length = str(Level.count()).length()
		field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		field.select_all_on_focus = true
		field.accessibility_name = "Номер тестового уровня"
		add_child(field)

		var jumps := HBoxContainer.new()
		jumps.alignment = BoxContainer.ALIGNMENT_CENTER
		jumps.add_theme_constant_override("separation", 8)
		for offset in [-10, -1, 1, 10]:
			var caption := ("+" if offset > 0 else "") + str(offset)
			var jump := UI.popup_button(caption, UI.ROW, shift.bind(offset), Vector2(122, 76), 29, 16)
			jumps.add_child(jump)
		add_child(jumps)

	func level_number() -> int:
		var value := field.text.strip_edges()
		if not value.is_valid_int():
			return 0
		var number := int(value)
		return number if number >= 1 and number <= Level.count() else 0

	func shift(offset: int) -> void:
		field.text = str(clampi(int(field.text) + offset, 1, Level.count()))


static func level_color(index: int) -> Color:
	return TIMED_LEVEL_COLOR if Level.time_limit_for(index) > 0 else DIFFICULTY_COLORS[Level.display_difficulty(index)]


static func timer_text(seconds: int) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func button(text: String, color: Color, action: Callable, min_size := Vector2(380, 92), font_size := 36, radius := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	b.add_theme_color_override("font_shadow_color", color.darkened(0.45))
	b.add_theme_constant_override("shadow_offset_y", 3)
	b.add_theme_stylebox_override("normal", button_style(color, false, radius))
	b.add_theme_stylebox_override("hover", button_style(color.lightened(0.12), false, radius))
	b.add_theme_stylebox_override("pressed", button_style(color.darkened(0.08), true, radius))
	b.add_theme_stylebox_override("disabled", button_style(color, false, radius))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if not text.is_empty():
		b.add_theme_color_override("font_outline_color", color.darkened(0.55))
		b.add_theme_constant_override("outline_size", maxi(3, roundi(font_size * 0.14)))
		if min_size.x >= 180:
			b.draw.connect(func():
				if b.disabled or b.get_theme_stylebox("normal") is StyleBoxEmpty:
					return
				var inset := 4.0 if b.button_pressed else 0.0
				var at := Vector2(radius, radius + inset)
				b.draw_arc(at, radius * 0.59, -2.96, -1.58, 14, Color(1,1,1,0.65), 3, true)
				var tip := at - Vector2.DOWN * radius * 0.59
				b.draw_line(tip, tip + Vector2.RIGHT * radius, Color(1,1,1,0.29), 3, true))
	b.button_down.connect(play_click.bind(b))
	if action.is_valid():
		b.pressed.connect(action)
	return b


static func disc_button(diameter: float, action: Callable) -> Button:
	var b := button("", PURPLE, action, Vector2.ONE * diameter)
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	if action.is_valid():
		b.pivot_offset = b.custom_minimum_size / 2.0
		b.button_down.connect(func(): b.scale = Vector2.ONE * 0.94)
		b.button_up.connect(func():
			b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.19).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b


static func draw_disc(b: Control, color: Color, center: Vector2, diameter: float) -> void:
	b.draw_set_transform(center, 0, Vector2.ONE * diameter / 104.0)
	var at := Vector2.ZERO
	var edge := color.lightened(0.56)
	b.draw_circle(at + Vector2.DOWN * 5, 53, Color("17132e"), true, -1, true)
	b.draw_circle(at + Vector2.DOWN * 3, 50, color.darkened(0.49), true, -1, true)
	b.draw_circle(at, 52, Color("221933"), true, -1, true)
	b.draw_circle(at, 49, edge, true, -1, true)
	b.draw_circle(at, 45, color.darkened(0.28), true, -1, true)
	b.draw_circle(at - Vector2.DOWN * 3, 42, color, true, -1, true)
	b.draw_arc(at, 47, PI + 0.26, TAU - 0.51, 36, edge.lightened(0.65), 3, true)
	b.draw_arc(at, 39, 3.78, 4.32, 12, Color(1, 1, 1, 0.45), 4, true)
	b.draw_set_transform(Vector2.ZERO)


static func round_button(title: String, color: Color, diameter: float, action: Callable) -> Button:
	var b := disc_button(diameter, action)
	b.accessibility_name = title
	b.draw.connect(func(): draw_disc(b, color, b.size / 2.0, diameter))
	return b


static func close_button(action: Callable, diameter: float) -> Button:
	var b := popup_button("", DANGER, action, Vector2.ONE * diameter, 28, roundi(diameter * 0.45))
	b.accessibility_name = "Закрыть"
	b.draw.connect(func():
		var at := b.size / 2.0
		for d in [Vector2(1, 1), Vector2(1, -1)]:
			var delta: Vector2 = d * (diameter * 0.145)
			b.draw_line(at - delta, at + delta, Color.WHITE, 7, true))
	return b


# Текст с монетками: «@» в тексте заменяется нарисованной монеткой, как в счётчике монет,
# чтобы цена читалась как монеты, а не просто число. make_label(text) делает подпись в нужном стиле.
static func coin_text(text: String, font_size: int, make_label: Callable) -> VBoxContainer:
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for line in text.split("\n"):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", int(font_size * 0.22))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var parts := line.split("@")
		for i in parts.size():
			var part := parts[i].strip_edges()
			if part != "":
				var l: Label = make_label.call(part)
				l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(l)
			if i < parts.size() - 1:
				var coin := CoinIcon.make(font_size * 1.05)
				coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(coin)
		lines.add_child(row)
	return lines


static func header_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("112d60")
	style.set_corner_radius_all(28)
	style.content_margin_left = 5
	style.content_margin_right = 14
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


static func currency_chip(icon: Control, count: Label, shortcut := Callable()) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", header_style())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10 if shortcut.is_valid() else 5)
	panel.add_child(row)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	if shortcut.is_valid():
		var plus := Control.new()
		plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(plus)
		plus.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		plus.draw.connect(draw_currency_plus.bind(plus))
		var tap := Button.new()
		tap.name = "ShopShortcut" if icon is CoinIcon else "CrystalShortcut"
		tap.accessibility_name = "Пополнить монеты" if icon is CoinIcon else "Пополнить кристаллы"
		tap.flat = true
		for state in ["normal", "pressed", "hover"]:
			tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tap.pressed.connect(shortcut)
		tap.button_down.connect(func(): row.modulate = Color("cedcfb"))
		tap.button_up.connect(func(): row.modulate = Color.WHITE)
		panel.add_child(tap)
	return panel


static func draw_currency_plus(plus: Control) -> void:
	var center := (plus.size * 0.87).round()
	draw_plus_layer(plus, center, 8.0, Color("172e59"))
	draw_plus_layer(plus, center, 5.0, Color("96ff76"))


static func draw_plus_layer(canvas: Control, center: Vector2, width: float, color: Color) -> void:
	for arm in [Vector2(6, 0), Vector2(0, 6)]:
		canvas.draw_line(center - arm, center + arm, color, width, true)
		canvas.draw_circle(center - arm, width * 0.5, color, true, -1, true)
		canvas.draw_circle(center + arm, width * 0.5, color, true, -1, true)


static func header_balances(coin: CoinIcon, count: Label, shortcut := Callable()) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(currency_chip(coin, count, shortcut))
	var gem := Control.new()
	gem.custom_minimum_size = coin.custom_minimum_size
	gem.draw.connect(func(): draw_crystal(gem, gem.size / 2.0, gem.size.x))
	var amount := label(str(Progress.crystals()), count.get_theme_font_size("font_size"))
	amount.name = "CrystalAmount"
	row.add_child(currency_chip(gem, amount, shortcut))
	return row


static func refresh_crystals(balances: Control) -> void:
	var amount := balances.find_child("CrystalAmount", true, false) as Label
	amount.text = str(Progress.crystals())


static func crystal_amount(amount: int, font_size: int, icon_size: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crystal := Control.new()
	crystal.custom_minimum_size = Vector2.ONE * icon_size
	crystal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crystal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crystal.draw.connect(func(): draw_crystal(crystal, crystal.size / 2.0, icon_size))
	row.add_child(crystal)
	var count := label(str(amount), font_size)
	count.add_theme_color_override("font_outline_color", Color("142750"))
	count.add_theme_constant_override("outline_size", 6)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(count)
	return row



# Один крупный самоцвет: грани читаются даже рядом с мелкой ценой.
static func draw_crystal(c: CanvasItem, center: Vector2, diameter: float) -> void:
	c.draw_set_transform(center, 0, Vector2.ONE * diameter / 40.0)
	var left := Vector2(-17, -4)
	var right := Vector2(17, -4)
	var top_left := Vector2(-9, -14)
	var top_right := Vector2(9, -14)
	var tip := Vector2(0, 16)
	var a := Vector2(-8, -4)
	var b := Vector2(8, -4)
	smooth_polygon(c, PackedVector2Array([left, top_left, top_right, right, tip]), Color("10294c"), 5)
	smooth_polygon(c, PackedVector2Array([left, top_left, top_right, right, tip]), Color("009df5"), 0.8)
	smooth_polygon(c, PackedVector2Array([left, top_left, top_right, right]), Color("87edff"), 0.8)
	smooth_polygon(c, PackedVector2Array([a, b, tip]), Color("34d9ff"), 0.8)
	smooth_polygon(c, PackedVector2Array([b, right, tip]), Color("1766d6"), 0.8)
	smooth_polygon(c, PackedVector2Array([a, Vector2(0,-14), b]), Color("e0fcff"), 0.8)
	c.draw_line(Vector2(-12, -5), Vector2(-7, -11), Color.WHITE, 3, true)
	c.draw_set_transform(Vector2.ZERO)


const SPEED_ICON := preload("res://assets/speed_boost.png")


static func draw_stopwatch(canvas: CanvasItem, center: Vector2, size: float) -> void:
	var ink := Color("24203e")
	var gold := Color("ffbf30")
	var face := center + Vector2.DOWN * size * 0.06
	var crown := center + Vector2.UP * size * 0.39
	var cap := Vector2.RIGHT * size * 0.15
	canvas.draw_line(crown - cap, crown + cap, ink, size * 0.22, true)
	canvas.draw_line(crown - cap * 0.76, crown + cap * 0.76, gold, size * 0.10, true)
	canvas.draw_circle(face, size * 0.44, ink, true, -1, true)
	canvas.draw_circle(face, size * 0.37, gold, true, -1, true)
	canvas.draw_circle(face, size * 0.29, Color("fffbed"), true, -1, true)
	var hands := PackedVector2Array([face + Vector2.UP * size * 0.22, face, face + Vector2(0.16, 0.09) * size])
	canvas.draw_polyline(hands, ink, size * 0.085, true)
	canvas.draw_circle(face, size * 0.065, ink, true, -1, true)


static func draw_centered_icon(canvas: CanvasItem, texture: Texture2D, center: Vector2, width: float, tint := Color.WHITE) -> void:
	var size := Vector2(width, width)
	canvas.draw_texture_rect(texture, Rect2(center - size / 2.0, size), false, tint)


static func speed_button(action: Callable) -> Button:
	var control := button("", PURPLE, action, Vector2(148, 68), 30, 24)
	control.add_theme_font_override("font", number_font())
	control.draw.connect(func():
		var origin := Vector2(control.size.x / 2.0 - 45.0, control.size.y / 2.0 - 3.0)
		if control.button_pressed:
			origin.y += 4.0
		draw_centered_icon(control, SPEED_ICON, origin, 32.0))
	control.button_down.connect(control.queue_redraw)
	control.button_up.connect(control.queue_redraw)
	return control


static func update_speed_button(control: Button, fast: bool) -> void:
	control.text = "×2" if fast else "×1"
	control.accessibility_name = "Скорость " + control.text
	var color := Color("bd5818") if fast else Color("2865ad")
	for state in ["normal", "hover", "pressed"]:
		var shade := color
		if state == "hover":
			shade = color.lightened(0.1)
		elif state == "pressed":
			shade = color.darkened(0.1)
		var style := button_style(shade, state == "pressed", 24)
		style.content_margin_left = 48
		style.content_margin_right = 16
		style.set_border_width(SIDE_LEFT, 2)
		style.set_border_width(SIDE_TOP, 2)
		style.set_border_width(SIDE_RIGHT, 2)
		control.add_theme_stylebox_override(state, style)
	control.add_theme_color_override("font_outline_color", Color("17304a"))
	control.add_theme_constant_override("outline_size", 6)
	control.queue_redraw()


# Цена на кнопке: текст кнопки заменяется строкой с монеткой в том же стиле (размер, тень, обводка).
# Вызывать после того, как кнопке выставлены все цвета и обводка.
static func put_price(b: Button, text: String) -> void:
	var font_size := b.get_theme_font_size("font_size")
	var shadow := b.get_theme_color("font_shadow_color")
	var outline := b.get_theme_constant("outline_size")
	var outline_color := b.get_theme_color("font_outline_color")
	b.text = ""
	var row := coin_text(text, font_size, func(t: String) -> Label:
		var l := label(t, font_size)
		l.add_theme_color_override("font_shadow_color", shadow)
		l.add_theme_constant_override("shadow_offset_y", 3)
		if outline > 0:
			l.add_theme_color_override("font_outline_color", outline_color)
			l.add_theme_constant_override("outline_size", outline)
		return l)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.name = "Price"
	row.offset_bottom = -8  # тёмная «подошва» снизу кнопки не в счёт
	b.add_child(row)


# Короткий «тук» при нажатии любой кнопки. Один плеер на всю игру живёт в корне дерева,
# поэтому звук не обрывается, когда кнопка переключает сцену.
static func prepare_click(from: Node) -> void:
	if not is_instance_valid(click_player):
		click_player = AudioStreamPlayer.new()
		click_player.bus = preload("res://scripts/soundtrack.gd").EFFECTS
		click_player.stream = preload("res://sounds/button_press.wav")
		# В веб-сборке короткий щелчок идёт через тот же микшер, что и музыка.
		click_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		click_player.volume_db = -5.0
		click_player.pitch_scale = 0.85
		click_player.max_polyphony = 3
		click_player.process_mode = Node.PROCESS_MODE_ALWAYS
		from.get_tree().root.add_child(click_player)


static func play_click(from: Node) -> void:
	prepare_click(from)
	click_player.play()
	vibrate(12)


# Короткая вибрация телефона. В браузере работает на Android; на iPhone и компьютере
# браузер вибрацию не поддерживает, и вызов просто ничего не делает.
static func vibrate(ms: int) -> void:
	Input.vibrate_handheld(ms)


# Объёмная кнопка: тёмная «подошва» снизу, при нажатии кнопка опускается на неё.
static func button_style(color: Color, pressed: bool, radius := 26) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = color.darkened(0.43)
	style.set_border_width_all(3)
	style.shadow_color = Color("18133250")
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	style.set_corner_radius_all(radius)
	style.border_width_bottom = 3 if pressed else 10
	style.content_margin_top = 14 if pressed else 8
	style.content_margin_bottom = 8
	style.content_margin_left = 32
	style.content_margin_right = 32
	return style


# Карточка меню и паузы.
# Неподвижный фон сразу блокирует касания. Двигается только содержимое окна.
class PopupLayer extends ColorRect:
	var card := UI.card()
	var center := CenterContainer.new()
	var entrance: Tween

	func _init() -> void:
		hide()
		color = UI.POPUP_DIM
		set_anchors_preset(PRESET_FULL_RECT)
		add_child(center)
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		center.resized.connect(func(): center.pivot_offset = center.size / 2.0)
		center.add_child(card)

	func open() -> void:
		# Внутри уже открытого окна меняем страницу без повторного появления.
		if visible:
			return
		if entrance != null and entrance.is_valid():
			entrance.kill()
		center.pivot_offset = center.size / 2.0
		center.scale = Vector2.ONE * 0.93
		show()
		entrance = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		entrance.tween_property(center, "scale", Vector2.ONE, 0.17)


static func card() -> PanelContainer:
	var c := PanelContainer.new()
	c.custom_minimum_size.x = 660
	Finish.window(c)
	return c


static func surface(color: Color, radius: int, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func focus_ring() -> StyleBoxFlat:
	var style := surface(Color.TRANSPARENT, 15)
	style.set_border_width_all(3)
	style.border_color = ACCENT
	return style


# У всех окон общая с магазином кнопка. Недоступные строки остаются приглушёнными.
static func popup_button(text: String, color: Color, action: Callable, min_size := Vector2(380, 92),
		font_size := 34, radius := 16, click_sound := true) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = min_size
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_stylebox_override("focus", focus_ring())
	var fill := color
	if color in [GREEN, ACCEPT]:
		fill = Finish.GREEN
	elif color == PURPLE or color == INSET:
		fill = Color("1759b9")
	elif color == ORANGE:
		fill = ROW
	Finish.raised(button, fill, 25 if radius == 16 else radius)
	Finish.typeface(button, Color("093739") if fill == Finish.GREEN else Finish.EDGE, 6 if font_size >= 30 else 4)
	var disabled := surface(Color("29559c"), 22)
	disabled.border_color = Color("133474")
	disabled.set_border_width_all(3)
	button.add_theme_stylebox_override("disabled", disabled)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", SECONDARY)

	if click_sound:
		button.pressed.connect(play_click.bind(button))
	if action.is_valid():
		button.pressed.connect(action)
	return button
