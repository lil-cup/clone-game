extends Control

# Главный экран: дорожка уровней без прокрутки. Видно только текущий уровень
# и пару следующих — назад отмотать и заглянуть далеко вперёд нельзя.

# Фон — яркий синий градиент от центра к краям, поверх бледные значки.
const BACKGROUND_TOP := Color("1321b5")
const BACKGROUND_CENTER := Color("0dc8f6")
const BACKGROUND_MIDDLE := Color("0798f0")
const BACKGROUND_EDGE := Color("095bd7")
const DOODLE := Color(1, 1, 1, 0.09)
const DOODLE_STEP := 170.0
const PATH := Color("ffc93a")
const PATH_EDGE := Color("b8720f")
const PLAY := Color("ffbe2e")
const NODE_SIZE := 150.0
const CURRENT_SIZE := 190.0
const STEP := 210.0       # расстояние между уровнями по вертикали
const AHEAD := 3          # сколько следующих уровней видно
const CURRENT_AT := 0.78  # высота текущего уровня (доля высоты дорожки сверху)
# Все обычные уровни одного цвета, выделяются только сложный и очень сложный (Level.CYCLE).
const DIFFICULTY_COLORS := [Color("2f80ff"), Color("8b3ff0"), Color("e5394f")]
const SETTINGS_COLOR := Color("17357a")
const SHOP_FROM := 15
const COIN_DROPS := 15    # на сколько монеток делится награда, пока летит в счётчик
const COIN_GAP := 0.085   # пауза между монетками в очереди, секунд

var completed := 0
var map: Control
var buttons: Array[HexButton] = []
var badge: PanelContainer
var coins_shown := 0
var coins_label: Label
var coins_icon: CoinIcon
var coins_panel: PanelContainer
var lives_panel: PanelContainer
var lives_heart: Control
var lives_label: Label
var lives_shown := -1
var sparkles: Control     # слой искорок под летящими монетками
var sparkle_wait := 0.0
var coin_sound: AudioStreamPlayer
var coins_burst_sound: AudioStreamPlayer
var settings_panel: ColorRect
var settings_buttons: VBoxContainer
var settings_title: Label
var install_bridge: JavaScriptObject
var install_row: MarginContainer
var install_offer_pending := false
var settings_text: Label
var settings_coins: VBoxContainer  # подпись с монетками вместо settings_text, когда в ней цена


func _ready() -> void:
	completed = Progress.completed()
	var new_coins := Progress.take_coins_to_show()
	coins_shown = Progress.coins() - new_coins

	var background := TextureRect.new()
	background.texture = radial_gradient()
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var doodles := Control.new()
	doodles.set_anchors_preset(PRESET_FULL_RECT)
	doodles.mouse_filter = MOUSE_FILTER_IGNORE
	doodles.draw.connect(func(): draw_doodles(doodles))
	add_child(doodles)

	var layout := VBoxContainer.new()
	layout.set_anchors_preset(PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)

	map = Control.new()
	map.size_flags_vertical = SIZE_EXPAND_FILL
	map.clip_contents = true
	map.draw.connect(draw_path)
	map.resized.connect(layout_levels)
	layout.add_child(map)

	if completed < Level.count():
		for i in range(completed, mini(completed + AHEAD + 1, Level.count())):
			var b := make_level_button(i)
			map.add_child(b)
			buttons.append(b)
		# На обычных уровнях плашку не показываем — подписываем только сложные.
		var difficulty := difficulty_of(completed)
		if difficulty > 0:
			badge = make_badge(Level.DIFFICULTY_NAMES[difficulty], DIFFICULTY_COLORS[difficulty])
			map.add_child(badge)

		var play := UI.button("Играть", PLAY, start.bind(completed), Vector2(400, 124), 64, 34)
		play.add_theme_color_override("font_outline_color", PLAY.darkened(0.6))
		play.add_theme_constant_override("outline_size", 16)
		play.add_theme_constant_override("shadow_offset_y", 0)
		play.size_flags_horizontal = SIZE_SHRINK_CENTER
		layout.add_child(padded(play, 12, 12))
		# Самый первый запуск: рука подсказывает, куда жать.
		if completed == 0:
			var hand := PointerHand.make()
			hand.position = Vector2(250, 92)
			play.add_child(hand)
	else:
		var done := UI.label("Все уровни пройдены!", 44)
		done.add_theme_color_override("font_outline_color", BACKGROUND_EDGE.darkened(0.4))
		done.add_theme_constant_override("outline_size", 12)
		done.set_anchors_and_offsets_preset(PRESET_CENTER)
		done.grow_horizontal = GROW_DIRECTION_BOTH
		done.grow_vertical = GROW_DIRECTION_BOTH
		map.add_child(done)

	if OS.has_feature("web") and completed > 0:
		install_bridge = JavaScriptBridge.get_interface("gameInstall")
		if install_bridge != null:
			var install := UI.button("Установить игру", UI.PURPLE, install_game, Vector2(280, 62), 30, 22)
			install.size_flags_horizontal = SIZE_SHRINK_CENTER
			install_row = padded(install, 0, 12)
			layout.add_child(install_row)
			install_offer_pending = completed == 1 and Progress.read("install_offer_shown") == 0
	if completed < Level.count():
		var bottom_space := Control.new()
		bottom_space.custom_minimum_size.y = 52
		layout.add_child(bottom_space)

	# Дорожка уходит в градиент, счётчики и кнопки рисуются поверх него.
	var top_shade := TextureRect.new()
	top_shade.texture = top_gradient()
	top_shade.stretch_mode = TextureRect.STRETCH_SCALE
	top_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	top_shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(top_shade)

	lives_panel = make_lives_counter()
	add_child(lives_panel)
	add_child(make_shop_button())
	coins_panel = make_coins_counter()
	add_child(coins_panel)
	sparkles = Control.new()
	sparkles.set_anchors_preset(PRESET_FULL_RECT)
	sparkles.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sparkles)
	add_child(make_settings_button())
	make_settings_panel()
	update_install_button()
	coin_sound = AudioStreamPlayer.new()
	coin_sound.stream = load("res://sounds/coin.wav")
	coin_sound.max_polyphony = 4
	coin_sound.volume_db = -18.0
	add_child(coin_sound)
	coins_burst_sound = AudioStreamPlayer.new()
	coins_burst_sound.stream = load("res://sounds/coins_burst.wav")
	coins_burst_sound.volume_db = -16.0
	add_child(coins_burst_sound)

	await get_tree().process_frame
	coins_panel.position.x = lives_panel.position.x + lives_panel.size.x + 16
	layout_levels()
	if new_coins > 0:
		drop_coins(new_coins)


func difficulty_of(i: int) -> int:
	return Level.difficulty_of(i)


func radial_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([BACKGROUND_CENTER, BACKGROUND_MIDDLE, BACKGROUND_EDGE])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.49)
	texture.fill_to = Vector2(1.15, 0.5)
	texture.width = 256
	texture.height = 256
	return texture


func top_gradient() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.11, 0.34])
	gradient.colors = PackedColorArray([BACKGROUND_TOP,
		Color(BACKGROUND_TOP, 0.65), Color(BACKGROUND_TOP, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	texture.width = 1
	texture.height = 256
	return texture


func padded(control: Control, top: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	margin.add_child(control)
	return margin


func make_level_button(i: int) -> HexButton:
	var current := i == completed
	# Дальние уровни чуть темнее (не прозрачнее, чтобы сквозь них не просвечивала дорожка).
	var fill: Color = DIFFICULTY_COLORS[difficulty_of(i)].darkened(0.1 * (i - completed))
	var b := HexButton.make(str(i + 1), fill, CURRENT_SIZE if current else NODE_SIZE)
	if current:
		b.pressed.connect(start.bind(i))
	else:
		b.disabled = true
	return b


# Плашка сложности под текущим уровнем.
func make_badge(text: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color.WHITE
	style.set_border_width_all(4)
	style.set_corner_radius_all(22)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 0
	style.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", style)
	var l := UI.label(text, 28)
	l.add_theme_color_override("font_outline_color", color.darkened(0.5))
	l.add_theme_constant_override("outline_size", 8)
	panel.add_child(l)
	return panel


# Позиция уровня на дорожке: k — сколько уровней вперёд от текущего.
func point_at(k: int) -> Vector2:
	return Vector2(map.size.x / 2.0, map.size.y * CURRENT_AT - k * STEP)


func layout_levels() -> void:
	for k in buttons.size():
		var b := buttons[k]
		b.size = b.custom_minimum_size
		b.pivot_offset = b.size / 2.0
		b.position = point_at(k) - b.size / 2.0
	if badge:
		badge.size = badge.get_combined_minimum_size()
		badge.position = point_at(0) + Vector2(-badge.size.x / 2.0, CURRENT_SIZE / 2.0 - 18)
	map.queue_redraw()

	# Текущий уровень «дышит», чтобы было видно, куда жать.
	if not buttons.is_empty() and not buttons[0].has_meta("pulse"):
		var b := buttons[0]
		b.set_meta("pulse", true)
		var t := b.create_tween().set_loops()
		t.tween_property(b, "grow", 1.06, 0.6).set_trans(Tween.TRANS_SINE)
		t.tween_property(b, "grow", 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func draw_path() -> void:
	if buttons.is_empty():
		return
	var current := point_at(0)
	# Мягкое свечение вокруг текущего уровня.
	for k in 6:
		map.draw_circle(current, CURRENT_SIZE * (0.62 + 0.09 * k), Color(1, 1, 1, 0.05), true, -1.0, true)
	# Золотая дорожка от уровня к уровню, выше — до края экрана, всё бледнее.
	var top := buttons.size()
	for k in top:
		var from := point_at(k)
		var to := point_at(k + 1) if k + 1 < top else Vector2(from.x, 0)
		var alpha := 1.0 - 0.25 * k
		map.draw_line(from, to, Color(PATH_EDGE, alpha), 30)
		map.draw_line(from, to, Color(PATH, alpha), 18)


# Бледные значки по фону: рожицы, звёздочки, кубики, колечки. Раскладка одна и та же
# при каждом запуске, но без ровной сетки.
func draw_doodles(canvas: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := ceili(canvas.size.x / DOODLE_STEP) + 1
	var rows := ceili(canvas.size.y / DOODLE_STEP) + 1
	for row in rows:
		for col in cols:
			var shift := DOODLE_STEP / 2.0 if row % 2 else 0.0
			var c := Vector2(col * DOODLE_STEP + shift, row * DOODLE_STEP)
			c += Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
			var r := rng.randf_range(24, 36)
			var turn := rng.randf_range(-0.5, 0.5)
			match (row * 3 + col) % 4:
				0:
					canvas.draw_arc(c, r, 0, TAU, 28, DOODLE, 5, true)
					for side in [-1, 1]:
						canvas.draw_circle(c + Vector2(side * r * 0.35, -r * 0.15).rotated(turn), r * 0.12, DOODLE, true, -1.0, true)
					canvas.draw_arc(c, r * 0.55, 0.3 + turn, PI - 0.3 + turn, 12, DOODLE, 5, true)
				1:
					var star := PackedVector2Array()
					for k in 11:
						var rr := r if k % 2 == 0 else r * 0.45
						star.append(c + Vector2.from_angle(turn - PI / 2.0 + PI * k / 5.0) * rr)
					canvas.draw_polyline(star, DOODLE, 5, true)
				2:
					var hex := PackedVector2Array()
					for k in 7:
						hex.append(c + Vector2.from_angle(turn - PI / 2.0 + TAU * k / 6.0) * r)
					canvas.draw_polyline(hex, DOODLE, 5, true)
					for k in [1, 3, 5]:
						canvas.draw_line(c, hex[k], DOODLE, 5, true)
				_:
					canvas.draw_arc(c, r * 0.8, 0, TAU, 24, DOODLE, 5, true)
					canvas.draw_arc(c, r * 0.35, 0, TAU, 16, DOODLE, 5, true)


# ---------- Жизни ----------

# Счётчик жизней в левом верхнем углу: сердце с числом и «Макс» или время до следующей.
func make_lives_counter() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.12, 0.35, 0.55)
	style.set_corner_radius_all(32)
	style.content_margin_left = 10
	style.content_margin_right = 26
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(24, 32)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	lives_heart = Control.new()
	lives_heart.custom_minimum_size = Vector2(60, 56)
	lives_heart.draw.connect(draw_lives_heart)
	row.add_child(lives_heart)
	lives_label = UI.label("", 34)
	lives_label.add_theme_color_override("font_outline_color", BACKGROUND_EDGE.darkened(0.5))
	lives_label.add_theme_constant_override("outline_size", 10)
	lives_label.custom_minimum_size.x = 100
	row.add_child(lives_label)
	update_lives()
	# Нажатие на счётчик предлагает купить жизнь.
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if Progress.lives() < Progress.MAX_LIVES:
				UI.play_click(self)
				offer_life())
	return panel


func draw_lives_heart() -> void:
	var c := lives_heart.size / 2.0
	UI.draw_heart(lives_heart, c - Vector2(0, 5), 50.0)
	var font := UI.number_font()
	var at := c + Vector2(-30, 7)
	lives_heart.draw_string_outline(font, at, str(lives_shown), HORIZONTAL_ALIGNMENT_CENTER, 60, 30, 10, ResultScreen.OUTLINE)
	lives_heart.draw_string(font, at, str(lives_shown), HORIZONTAL_ALIGNMENT_CENTER, 60, 30, Color.WHITE)


func update_lives() -> void:
	var lives := Progress.lives()
	if lives != lives_shown:
		lives_shown = lives
		lives_heart.queue_redraw()
	var wait := Progress.next_life_in()
	lives_label.text = "Макс" if lives >= Progress.MAX_LIVES else Progress.format_wait(wait)


# Таймер жизней обновляем раз в полсекунды: каждое обновление читает сохранение с диска.
var lives_wait := 0.0


func _process(delta: float) -> void:
	lives_wait -= delta
	if lives_wait <= 0.0:
		lives_wait = 0.5
		update_lives()
		update_install_button()


# ---------- Монеты ----------

# Счётчик монет в левом верхнем углу: тёмная плашка, монетка и число.
func make_coins_counter() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.12, 0.35, 0.55)
	style.set_corner_radius_all(32)
	style.content_margin_left = 10
	style.content_margin_right = 26
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(24, 32)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	coins_icon = CoinIcon.make(56)
	row.add_child(coins_icon)
	coins_label = UI.label(str(coins_shown), 38)
	coins_label.add_theme_color_override("font_outline_color", BACKGROUND_EDGE.darkened(0.5))
	coins_label.add_theme_constant_override("outline_size", 10)
	row.add_child(coins_label)
	return panel


# Награда высыпается кучкой монеток из текущего уровня, и они по одной,
# вращаясь и оставляя хвост искорок, улетают столбиком в счётчик.
func drop_coins(amount: int) -> void:
	var origin := map.global_position + (point_at(0) if not buttons.is_empty() else map.size / 2.0)
	var target := coins_icon.global_position + coins_icon.size / 2.0
	coins_burst_sound.play()
	for i in COIN_DROPS:
		# Последняя монетка добирает остаток, чтобы в сумме вышло ровно amount.
		var value := amount / COIN_DROPS + (amount % COIN_DROPS if i == COIN_DROPS - 1 else 0)
		var coin := CoinIcon.make(64)
		add_child(coin)
		coin.position = origin - coin.size / 2.0
		coin.scale = Vector2.ZERO
		coin.spin(randf_range(9.0, 13.0))
		var spot := origin + Vector2(randf_range(-60, 60), randf_range(-50, 30))
		var sway := randf_range(-70, 70)
		var t := coin.create_tween()
		t.tween_interval(i * 0.015)
		t.tween_property(coin, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(coin, "position", spot - coin.size / 2.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_interval(0.15 + i * (COIN_GAP - 0.015))
		t.tween_method(fly_coin.bind(coin, spot, target, sway), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(coin_arrived.bind(coin, value))


# Шаг полёта монетки: прямая к счётчику плюс плавный изгиб вбок, по пути сыплются искорки.
func fly_coin(k: float, coin: CoinIcon, from: Vector2, to: Vector2, sway: float) -> void:
	var pos := from.lerp(to, k) + Vector2(sway * sin(k * PI), 0)
	coin.position = pos - coin.size / 2.0
	coin.scale = Vector2.ONE * lerpf(1.0, 0.8, k)
	# Искорки сыплются не каждый кадр, а с общим ограничением на все монетки сразу,
	# иначе на быстром экране их набираются сотни и анимация подтормаживает.
	var now := Time.get_ticks_msec() / 1000.0
	if now >= sparkle_wait:
		sparkle_wait = now + 0.02
		Sparkle.spawn(sparkles, pos + Vector2(randf_range(-30, 30), randf_range(0, 40)), randf_range(12, 22))


func coin_arrived(coin: CoinIcon, value: int) -> void:
	coin.queue_free()
	coins_shown += value
	coins_label.text = str(coins_shown)
	coin_sound.pitch_scale = randf_range(0.97, 1.03)
	coin_sound.play()
	var target := coins_icon.global_position + coins_icon.size / 2.0
	for n in 2:
		Sparkle.spawn(self, target + Vector2.from_angle(randf() * TAU) * randf_range(25, 45), randf_range(14, 20))
	var t := coins_icon.create_tween()
	t.tween_property(coins_icon, "scale", Vector2.ONE * 1.25, 0.06)
	t.tween_property(coins_icon, "scale", Vector2.ONE, 0.12)


# ---------- Магазин ----------

func make_shop_button() -> Button:
	var locked := completed + 1 < SHOP_FROM
	var button := UI.button("", UI.PURPLE, show_shop, Vector2(208, 208))
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.disabled = locked
	button.mouse_entered.connect(button.queue_redraw)
	button.mouse_exited.connect(button.queue_redraw)
	button.focus_entered.connect(button.queue_redraw)
	button.focus_exited.connect(button.queue_redraw)
	button.button_down.connect(button.queue_redraw)
	button.button_up.connect(button.queue_redraw)
	button.draw.connect(func():
		var highlighted := not locked and (button.is_hovered() or button.has_focus())
		draw_shop(button, locked, highlighted))
	button.position = lives_panel.position + Vector2(0, lives_panel.get_combined_minimum_size().y + 22)
	button.tooltip_text = "Магазин с 15-го уровня" if locked else "Магазин"
	button.accessibility_name = button.tooltip_text

	if locked:
		var caption := HBoxContainer.new()
		caption.position = Vector2(0, 84)
		caption.size = Vector2(208, 40)
		caption.alignment = BoxContainer.ALIGNMENT_CENTER
		caption.add_theme_constant_override("separation", 7)
		caption.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(caption)

		var lock_slot := Control.new()
		lock_slot.custom_minimum_size = Vector2(27, 40)
		lock_slot.mouse_filter = MOUSE_FILTER_IGNORE
		caption.add_child(lock_slot)
		var lock := Control.new()
		lock.position = Vector2(13.5, 20)
		lock.scale = Vector2.ONE * 0.60
		lock.mouse_filter = MOUSE_FILTER_IGNORE
		lock.draw.connect(BoosterBar.draw_lock.bind(lock))
		lock_slot.add_child(lock)

		var level_label := UI.label("Ур. %d" % SHOP_FROM, 25)
		level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		level_label.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
		level_label.add_theme_constant_override("outline_size", 8)
		level_label.mouse_filter = MOUSE_FILTER_IGNORE
		caption.add_child(level_label)
	return button


func draw_shop(canvas: Button, locked: bool, highlighted: bool) -> void:
	var ink := ResultScreen.OUTLINE
	var ring := Color("878993") if locked else Color("bcaaff")
	var inset := Color("555761") if locked else Color("474394")
	if highlighted:
		ring = ring.lightened(0.18)
		inset = inset.lightened(0.12)
	var center := Vector2(104, 115)
	canvas.draw_circle(center + Vector2(0, 9), 83, ink, true, -1.0, true)
	canvas.draw_circle(center, 83, ink, true, -1.0, true)
	canvas.draw_circle(center, 78, ring, true, -1.0, true)
	canvas.draw_circle(center, 69, inset.darkened(0.25), true, -1.0, true)
	canvas.draw_circle(center + Vector2(0, 2), 64, inset, true, -1.0, true)
	canvas.draw_arc(center, 75, -2.85, -1.75, 18, ring.lightened(0.32), 3, true)

	# Крыша приподнята над ободком, боковая стенка и карниз дают витрине глубину.
	var rise := 3.0 if canvas.button_pressed else 0.0
	canvas.draw_set_transform(Vector2(102, 110 + rise), 0.0, Vector2.ONE * 2.9)
	var plaster := Color("9b9ba0") if locked else Color("ffe4bc")
	var side := PackedVector2Array([Vector2(19, -10), Vector2(33, -17), Vector2(33, 18), Vector2(19, 28)])
	UI.smooth_polygon(canvas, side, ink, 3.5)
	var side_face := PackedVector2Array([Vector2(22, -9), Vector2(31, -14), Vector2(31, 17), Vector2(22, 23)])
	UI.smooth_polygon(canvas, side_face, plaster.darkened(0.35), 1.0)

	var wall := StyleBoxFlat.new()
	wall.bg_color = plaster
	wall.border_color = ink
	wall.set_border_width_all(2)
	wall.set_corner_radius_all(3)
	canvas.draw_style_box(wall, Rect2(-28, -11, 51, 40))
	var glass := Color("666971") if locked else Color("389bbd")
	canvas.draw_rect(Rect2(-22, 4, 20, 15), ink)
	canvas.draw_rect(Rect2(-20, 6, 16, 11), glass)
	canvas.draw_line(Vector2(-17, 15), Vector2(-9, 7), Color(1, 1, 1, 0.48), 1.5, true)
	canvas.draw_rect(Rect2(4, 4, 13, 24), ink)
	canvas.draw_rect(Rect2(6, 6, 9, 20), glass.darkened(0.25))
	canvas.draw_circle(Vector2(13, 18), 1, plaster, true, -1.0, true)
	canvas.draw_line(Vector2(-27, 26), Vector2(20, 26), plaster.lightened(0.25), 2, true)

	var roof := PackedVector2Array([Vector2(-24, -23), Vector2(-14, -33), Vector2(27, -33),
		Vector2(35, -19), Vector2(27, -7), Vector2(-32, -7)])
	UI.smooth_polygon(canvas, roof, ink, 5)
	var stripe_dark := Color("777781") if locked else Color("bb4377")
	var stripe_light := Color("bcbcc2") if locked else Color("fff3d7")
	var roof_side := PackedVector2Array([Vector2(16, -24), Vector2(27, -32), Vector2(34, -19), Vector2(25, -8)])
	UI.smooth_polygon(canvas, roof_side, stripe_dark.darkened(0.28), 1.5)
	for i in 4:
		var x := -32.0 + i * 14.0
		var top := -23.0 + i * 10.0
		var color := stripe_dark if i % 2 == 0 else stripe_light
		var stripe := PackedVector2Array([Vector2(top, -23), Vector2(top + 10, -23),
			Vector2(x + 14, -7), Vector2(x, -7)])
		canvas.draw_colored_polygon(stripe, color)
		canvas.draw_circle(Vector2(x + 7, -7), 7, color.darkened(0.13), true, -1.0, true)
		canvas.draw_arc(Vector2(x + 7, -7), 5, -2.55, -1.3, 8, color.lightened(0.35), 1.4, true)
	canvas.draw_line(Vector2(-15, -31), Vector2(25, -31), stripe_dark.lightened(0.27), 2, true)
	canvas.draw_set_transform(Vector2.ZERO)


func show_shop() -> void:
	show_settings_card("Магазин", "", [["Назад", UI.PURPLE, settings_panel.hide]])


# ---------- Настройки ----------

# Круглая кнопка с шестерёнкой в правом верхнем углу.
func make_settings_button() -> Button:
	var button := UI.button("", SETTINGS_COLOR, show_settings, Vector2(88, 88), 36, 44)
	button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	button.grow_horizontal = GROW_DIRECTION_BEGIN
	button.position = Vector2(button.position.x - 24, 22)
	var gear := Control.new()
	gear.position = Vector2(44, 40)
	gear.mouse_filter = MOUSE_FILTER_IGNORE
	gear.draw.connect(func(): draw_gear(gear, SETTINGS_COLOR))
	button.add_child(gear)
	return button


func draw_gear(canvas: Control, hole: Color) -> void:
	var teeth := 8
	for k in teeth:
		var angle := TAU * k / teeth
		var dir := Vector2.from_angle(angle)
		var side := dir.orthogonal() * 5.0
		var points := PackedVector2Array([dir * 12 - side, dir * 22 - side, dir * 22 + side, dir * 12 + side])
		UI.smooth_polygon(canvas, points, Color.WHITE, 1.5)
	canvas.draw_circle(Vector2.ZERO, 16, Color.WHITE, true, -1.0, true)
	canvas.draw_circle(Vector2.ZERO, 7, hole, true, -1.0, true)


# Затемнение и карточка по центру, как пауза в игре.
func make_settings_panel() -> void:
	settings_panel = ColorRect.new()
	settings_panel.color = Color(0, 0, 0, 0.65)
	settings_panel.set_anchors_preset(PRESET_FULL_RECT)
	settings_panel.hide()
	add_child(settings_panel)

	var card := UI.card()
	card.set_anchors_and_offsets_preset(PRESET_CENTER)
	card.grow_horizontal = GROW_DIRECTION_BOTH
	card.grow_vertical = GROW_DIRECTION_BOTH
	settings_panel.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	card.add_child(box)
	settings_title = UI.label("", 56)
	box.add_child(settings_title)
	settings_text = UI.label("", 30)
	box.add_child(settings_text)
	settings_coins = VBoxContainer.new()
	box.add_child(settings_coins)
	settings_buttons = VBoxContainer.new()
	settings_buttons.add_theme_constant_override("separation", 14)
	box.add_child(settings_buttons)


func show_settings_card(title: String, text: String, actions: Array) -> void:
	settings_title.text = title
	# Текст с ценой («@» — монетка) собирается из подписей и монеток, обычный — одной подписью.
	for row in settings_coins.get_children():
		row.queue_free()
	var with_coins := "@" in text
	settings_text.text = "" if with_coins else text
	settings_text.visible = text != "" and not with_coins
	settings_coins.visible = with_coins
	if with_coins:
		settings_coins.add_child(UI.coin_text(text, 30, func(t: String) -> Label: return UI.label(t, 30)))
	for b in settings_buttons.get_children():
		b.queue_free()
	for a in actions:
		var b := UI.button(a[0], a[1], a[2])
		if "@" in a[0]:
			UI.put_price(b, a[0])
		settings_buttons.add_child(b)
	if not settings_panel.visible:
		settings_panel.show()
		settings_panel.modulate.a = 0.0
		settings_panel.create_tween().tween_property(settings_panel, "modulate:a", 1.0, 0.3)


func update_install_button() -> void:
	if install_row == null:
		return
	update_install_offer(str(install_bridge.mode()))


func update_install_offer(mode: String) -> void:
	install_row.visible = mode != ""
	if not install_row.visible or not install_offer_pending or settings_panel.visible:
		return
	install_offer_pending = false
	Progress.write("install_offer_shown", 1)
	if mode == "ios":
		show_ios_install()
	else:
		show_settings_card("Установить игру",
			"Добавь игру на главный экран,\nчтобы потом легко её найти.",
			[["Установить", UI.GREEN, install_game], ["Позже", UI.PURPLE, settings_panel.hide]])


func install_game() -> void:
	match install_bridge.mode():
		"prompt":
			settings_panel.hide()
			install_bridge.prompt()
		"ios":
			show_ios_install()


func show_ios_install() -> void:
	show_settings_card("Установить игру",
		"Добавь игру на экран «Домой»,\nчтобы потом легко её найти.\nВ Safari нажми «Поделиться»\nи выбери «На экран Домой».\nВключи «Открывать как\nвеб-приложение» и нажми «Добавить».",
		[["Понятно", UI.PURPLE, settings_panel.hide]])


func show_settings() -> void:
	show_settings_card("Настройки", "", [
		["Сбросить прогресс", UI.ORANGE, confirm_reset],
		["Назад", UI.PURPLE, settings_panel.hide],
	])


func confirm_reset() -> void:
	show_settings_card("Сбросить?", "Все пройденные уровни\nснова станут закрыты", [
		["Да, сбросить", UI.ORANGE, reset_progress],
		["Отмена", UI.PURPLE, show_settings],
	])


func reset_progress() -> void:
	Progress.reset()
	get_tree().reload_current_scene()


# Карточка покупки жизни. after — что сделать после покупки (из «Нет жизней» — сразу играть).
func offer_life(title := "Ещё жизнь", after := Callable()) -> void:
	var text := "Новая жизнь через " + Progress.format_wait(Progress.next_life_in())
	var actions := []
	if Progress.coins() >= Progress.LIFE_PRICE:
		actions.append(["Купить за %d @" % Progress.LIFE_PRICE, UI.GREEN, buy_life.bind(after)])
	else:
		text += "\nили купи за %d @\nпока их %d @" % [Progress.LIFE_PRICE, Progress.coins()]
	actions.append(["Назад", UI.PURPLE, settings_panel.hide])
	show_settings_card(title, text, actions)


func buy_life(after: Callable) -> void:
	if not Progress.buy_life():
		return
	# Монеты списываем и в счётчике (он может отставать от сохранения, пока «капают» новые).
	coins_shown -= Progress.LIFE_PRICE
	coins_label.text = str(coins_shown)
	update_lives()
	settings_panel.hide()
	if after.is_valid():
		after.call()


func start(i: int) -> void:
	if i >= Progress.FREE_LEVELS and Progress.lives() <= 0:
		offer_life("Нет жизней", start.bind(i))
		return
	Game.level_index = i
	get_tree().change_scene_to_file("res://scenes/game.tscn")
