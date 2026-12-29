extends Control

const Choice = preload("res://scripts/choice_trials.gd")
const Trials = preload("res://scripts/trials.gd")
const Soundtrack := preload("res://scripts/soundtrack.gd")

# Главный экран: дорожка уровней без прокрутки. Видно только текущий уровень
# и пару следующих — назад отмотать и заглянуть далеко вперёд нельзя.

const GAME_SCENE := preload("res://scenes/game.tscn")
const Wallpaper := preload("res://scripts/wallpaper.gd")
const BACKGROUND_EDGE := Color("095bd7")
const PATH := Color("ffc93a")
const PATH_EDGE := Color("b8720f")
const INSTALL_AFTER := 5
const PLAY := Color("ffbe2e")
const NODE_SIZE := 150.0
const CURRENT_SIZE := 190.0
const STEP := 210.0       # расстояние между уровнями по вертикали
const AHEAD := 3          # сколько следующих уровней видно
const CURRENT_AT := 0.83  # высота текущего уровня (доля высоты дорожки сверху)
const SETTINGS_COLOR := Color("5074cb")
const SHOP_FROM := 15
const SPEED_BOOST_PRICE := 200
const DailyRewards := preload("res://scripts/daily_rewards.gd")
const COIN_DROPS := 15    # на сколько монеток делится награда, пока летит в счётчик
const COIN_GAP := 0.085   # пауза между монетками в очереди, секунд

static var belt_ready := false
var completed := 0
var map: Control
var wallpaper := Wallpaper.DEFAULT
var background: Wallpaper
var header_top_inset := 0.0
var daily_rewards: DailyRewards
var wallpaper_pending := Wallpaper.DEFAULT
var wallpaper_grid: GridContainer
var wallpaper_confirm: Button
var buttons: Array[HexButton] = []
var badge: PanelContainer
var coins_shown := 0
var coins_label: Label
var coins_icon: CoinIcon
var coins_panel: HBoxContainer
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


func set_update_menu(active: bool) -> void:
	if OS.has_feature("web"):
		var updates := JavaScriptBridge.get_interface("gameUpdates")
		if updates != null:
			updates.setMenu(active)


func _exit_tree() -> void:
	set_update_menu(false)


# На первом запуске браузер может разрешить звук только после жеста.
func start_menu_music(event_is_startup := false) -> void:
	var music := Soundtrack.play(get_tree(), Soundtrack.MENU)
	if music.get_playback_position() <= 0.0 and not event_is_startup:
		music.play()
	elif music.get_playback_position() > 0.0:
		set_process_input(false)


func _input(event: InputEvent) -> void:
	if event.is_pressed() and (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey):
		start_menu_music()


func _ready() -> void:
	start_menu_music.call_deferred(true)
	UI.prepare_click.call_deferred(self)
	prepare_level()
	set_update_menu(true)
	completed = Progress.completed()
	var new_coins := Progress.take_coins_to_show()
	coins_shown = Progress.coins() - new_coins

	wallpaper = Wallpaper.current_id()
	background = Wallpaper.new()
	background.mouse_filter = MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.apply(wallpaper)
	add_child(background)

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
		var difficulty := Level.display_difficulty(completed)
		if Level.time_limit_for(completed) > 0:
			badge = make_badge("На время · " + UI.timer_text(Level.time_limit_for(completed)), UI.TIMED_LEVEL_COLOR)
		elif difficulty > 0:
			badge = make_badge(Level.DIFFICULTY_NAMES[difficulty], UI.DIFFICULTY_COLORS[difficulty])
		if badge:
			map.add_child(badge)

		var play := make_play_button()
		play.size_flags_horizontal = SIZE_SHRINK_CENTER
		layout.add_child(padded(play, 12, 12))
		# Самый первый запуск: рука подсказывает, куда жать.
		if completed == 0:
			var hand := PointerHand.make()
			hand.position = Vector2(262, 65)
			hand.scale = Vector2.ONE * 0.82
			play.add_child(hand)
	else:
		var done := UI.label("Все уровни пройдены!", 44)
		done.add_theme_color_override("font_outline_color", BACKGROUND_EDGE.darkened(0.4))
		done.add_theme_constant_override("outline_size", 12)
		done.set_anchors_and_offsets_preset(PRESET_CENTER)
		done.grow_horizontal = GROW_DIRECTION_BOTH
		done.grow_vertical = GROW_DIRECTION_BOTH
		map.add_child(done)

	if OS.has_feature("web") and completed >= INSTALL_AFTER:
		install_bridge = JavaScriptBridge.get_interface("gameInstall")
		if install_bridge != null:
			var install := UI.button("Скачать игру", UI.PURPLE, install_game, Vector2(280, 62), 30, 22)
			install.size_flags_horizontal = SIZE_SHRINK_CENTER
			install_row = padded(install, 0, 12)
			layout.add_child(install_row)
			install_offer_pending = completed == INSTALL_AFTER and Progress.read("install_offer_after_5") == 0
	if completed < Level.count():
		var bottom_space := Control.new()
		bottom_space.custom_minimum_size.y = 80
		layout.add_child(bottom_space)

	header_top_inset = UI.web_safe_vertical(get_viewport(), "top")

	lives_panel = make_lives_counter()
	lives_panel.z_index = 1
	add_child(lives_panel)
	var shop_button := make_shop_button()
	shop_button.z_index = 1
	add_child(shop_button)
	add_child(make_daily_button(shop_button.position))
	add_child(make_speed_button(shop_button.position))
	coins_panel = make_coins_counter()
	coins_panel.z_index = 1
	add_child(coins_panel)
	sparkles = Control.new()
	sparkles.set_anchors_preset(PRESET_FULL_RECT)
	sparkles.mouse_filter = MOUSE_FILTER_IGNORE
	sparkles.z_index = 1
	add_child(sparkles)
	var settings_button := make_settings_button()
	settings_button.z_index = 1
	add_child(settings_button)
	var center_y := UI.header_row_center(get_viewport())
	UI.center_header_counter(lives_panel, center_y)
	UI.center_header_counter(coins_panel, center_y)
	settings_button.position.y = center_y - 40.0
	make_settings_panel()
	if Trials.return_to_list:
		Trials.return_to_list = false
		if Trials.point == Choice.POINT:
			show_choice_trials(Trials.layout)
		elif Trials.point in [Trials.CHAPTER, Trials.PREVIEW]:
			show_settings()
		elif Trials.point:
			show_pilot(Trials.point, Trials.layout)
		else:
			show_trials()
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
	var align_balance := func(): coins_panel.position.x = lives_panel.position.x + lives_panel.size.x + 10
	lives_panel.resized.connect(align_balance)
	align_balance.call()
	layout_levels()
	if new_coins > 0:
		drop_coins(new_coins)


func make_play_button() -> Button:
	var button := UI.button("Играть", PLAY, start.bind(completed), Vector2(400, 124), 60, 34)
	button.add_theme_color_override("font_outline_color", Color("65341e"))
	button.add_theme_constant_override("outline_size", 12)
	button.add_theme_constant_override("shadow_offset_y", 0)
	button.add_theme_stylebox_override("normal", play_button_style(PLAY, false))
	button.add_theme_stylebox_override("hover", play_button_style(PLAY.lightened(0.10), false))
	button.add_theme_stylebox_override("pressed", play_button_style(PLAY.darkened(0.07), true))
	return button


func play_button_style(color: Color, pressed: bool) -> StyleBoxFlat:
	var style := UI.button_style(color, pressed, 34)
	style.border_color = Color("a96320")
	style.border_width_left = 3
	style.border_width_right = 3
	style.border_width_top = 3
	style.border_width_bottom = 5 if pressed else 13
	style.shadow_color = Color(0.06, 0.12, 0.31, 0.26)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style



func show_wallpapers() -> void:
	wallpaper_pending = wallpaper
	show_settings_card("Фоны", "", [
		["Подтвердить", UI.GREEN, confirm_wallpaper],
		["Назад", UI.PURPLE, show_settings],
	])
	wallpaper_confirm = settings_buttons.get_child(0) as Button
	for child in wallpaper_grid.get_children():
		wallpaper_grid.remove_child(child)
		child.queue_free()
	for index in Wallpaper.THEMES.size():
		wallpaper_grid.add_child(make_wallpaper_preview(index + 1))
	wallpaper_grid.show()
	update_wallpaper_selection()


func make_wallpaper_preview(id: int) -> Button:
	var tile := UI.button("", UI.PURPLE, preview_wallpaper.bind(id), Vector2(228, 144))
	tile.accessibility_name = Wallpaper.THEMES[id - 1].name
	var swatch := Wallpaper.new()
	swatch.portrait_only = true
	swatch.mouse_filter = MOUSE_FILTER_IGNORE
	swatch.position = Vector2(5, 5)
	swatch.size = Vector2(218, 102)
	swatch.clip_contents = true
	swatch.apply(id)
	tile.add_child(swatch)
	var caption := UI.label(Wallpaper.THEMES[id - 1].name, 20)
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	caption.position = Vector2(5, 108)
	caption.size = Vector2(218, 30)
	caption.clip_text = true
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tile.add_child(caption)
	var check := Control.new()
	check.position = Vector2(192, 72)
	check.mouse_filter = MOUSE_FILTER_IGNORE
	check.draw.connect(func():
		check.draw_circle(Vector2(15, 15), 15, ResultScreen.OUTLINE, true, -1.0, true)
		check.draw_circle(Vector2(15, 15), 12, Color("7ae3bc"), true, -1.0, true)
		check.draw_polyline(PackedVector2Array([Vector2(9, 15), Vector2(13, 19), Vector2(21, 11)]),
			Color("163d39"), 3, true))
	tile.add_child(check)
	return tile


func preview_wallpaper(id: int) -> void:
	wallpaper_pending = id
	update_wallpaper_selection()


func update_wallpaper_selection() -> void:
	wallpaper_confirm.disabled = wallpaper_pending == wallpaper
	for index in wallpaper_grid.get_child_count():
		var id := index + 1
		var tile := wallpaper_grid.get_child(index) as Button
		var caption := tile.get_child(1) as Label
		var check := tile.get_child(2) as Control
		check.visible = id == wallpaper
		var style := StyleBoxFlat.new()
		style.bg_color = Color("25213d")
		style.border_color = Color("7ae3bc") if id == wallpaper else Color("4b4778")
		if id == wallpaper_pending:
			style.border_color = Color("ffce59")
		style.set_border_width_all(4)
		style.set_corner_radius_all(10)
		for state in ["normal", "hover", "pressed"]:
			tile.add_theme_stylebox_override(state, style)
		var status := " · Активный" if id == wallpaper else (" · Выбран" if id == wallpaper_pending else "")
		tile.accessibility_name = caption.text + status
		caption.add_theme_color_override("font_color", Color("ffce59") if id == wallpaper_pending else Color.WHITE)


func confirm_wallpaper() -> void:
	wallpaper = wallpaper_pending
	Progress.write(Wallpaper.KEY, wallpaper)
	background.apply(wallpaper)
	settings_panel.hide()


func padded(control: Control, top: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	margin.add_child(control)
	return margin


func make_level_button(i: int) -> HexButton:
	var current := i == completed
	# Дальние уровни чуть темнее (не прозрачнее, чтобы сквозь них не просвечивала дорожка).
	var color: Color = UI.level_color(i)
	var fill := color.darkened(0.1 * (i - completed))
	var b := HexButton.make(str(i + 1), fill, CURRENT_SIZE if current else NODE_SIZE)
	b.timed = Level.time_limit_for(i) > 0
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
	# Верхний участок дорожки затухает сам, без слоя поверх интерфейса.
	for k in buttons.size():
		var from := point_at(k)
		var alpha := 1.0 - 0.25 * k
		if k + 1 == buttons.size():
			draw_path_end(from, Color(PATH_EDGE, alpha), 30.0)
			draw_path_end(from, Color(PATH, alpha), 18.0)
		else:
			var to := point_at(k + 1)
			map.draw_line(from, to, Color(PATH_EDGE, alpha), 30)
			map.draw_line(from, to, Color(PATH, alpha), 18)


func draw_path_end(from: Vector2, color: Color, width: float) -> void:
	if from.y <= 0.0:
		return
	var fade_end := minf(118.0, from.y)
	var left := from.x - width / 2.0
	var right := from.x + width / 2.0
	var clear := Color(color, 0)
	map.draw_polygon(PackedVector2Array([
		Vector2(left, 0), Vector2(right, 0), Vector2(right, fade_end), Vector2(left, fade_end),
	]), PackedColorArray([clear, clear, color, color]))
	if from.y > fade_end:
		map.draw_rect(Rect2(left, fade_end, width, from.y - fade_end), color)


# ---------- Жизни ----------

# Счётчик жизней в левом верхнем углу: сердце с числом и «Макс» или время до следующей.
func make_lives_counter() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.header_style())
	panel.position = Vector2(24, 32 + header_top_inset)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	panel.add_child(row)
	lives_heart = Control.new()
	lives_heart.custom_minimum_size = Vector2(50, 46)
	lives_heart.draw.connect(draw_lives_heart)
	row.add_child(lives_heart)
	lives_label = UI.label("", 28)
	lives_label.add_theme_color_override("font_outline_color", BACKGROUND_EDGE.darkened(0.5))
	lives_label.add_theme_constant_override("outline_size", 10)
	lives_label.custom_minimum_size.x = 78
	row.add_child(lives_label)
	update_lives()
	# Нажатие на счётчик предлагает купить жизнь.
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if Progress.lives() < Progress.MAX_LIVES:
				UI.play_click(self)
				offer_life())
	return panel


# У кончика обе дуги сходятся по горизонтали, без острого стыка обводки.
func lives_heart_shape() -> PackedVector2Array:
	var half := PackedVector2Array()
	var notch := Vector2(0, -13)
	var side := Vector2(21, -6)
	for i in 12:
		half.append(notch.bezier_interpolate(Vector2(7, -21), Vector2(21, -19), side, i / 12.0))
	for i in 12:
		half.append(side.bezier_interpolate(Vector2(21, 5), Vector2(5, 17), Vector2(0, 17), i / 12.0))
	var shape := half.duplicate()
	shape.append(Vector2(0, 17))
	for i in range(half.size() - 1, 0, -1):
		shape.append(half[i] * Vector2(-1, 1))
	return shape


func draw_lives_heart() -> void:
	var c := lives_heart.size / 2.0
	var shape := lives_heart_shape()
	lives_heart.draw_set_transform(c + Vector2.DOWN)
	UI.smooth_polygon(lives_heart, shape, Color("501739"), 4)
	lives_heart.draw_set_transform(c)
	UI.smooth_polygon(lives_heart, shape, Color("c31d4b"), 1)
	lives_heart.draw_set_transform(c + Vector2.UP, 0, Vector2(0.95, 0.91))
	UI.smooth_polygon(lives_heart, shape, Color("ff4266"), 1)
	lives_heart.draw_set_transform(c + Vector2(-12, -12), -0.5, Vector2(4, 2))
	lives_heart.draw_circle(Vector2.ZERO, 1, Color("ffe6ed"), true, -1, true)
	lives_heart.draw_set_transform(Vector2.ZERO)
	var font := UI.number_font()
	var at := c + Vector2(-30, 7)
	lives_heart.draw_string_outline(font, at, str(lives_shown), HORIZONTAL_ALIGNMENT_CENTER, 60, 25, 7, ResultScreen.OUTLINE)
	lives_heart.draw_string(font, at, str(lives_shown), HORIZONTAL_ALIGNMENT_CENTER, 60, 25, Color.WHITE)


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
func make_coins_counter() -> HBoxContainer:
	coins_icon = CoinIcon.make(46)
	coins_label = UI.label(str(coins_shown), 29)
	return UI.header_balances(coins_icon, coins_label, open_currency_shop)


func open_currency_shop() -> void:
	UI.play_click(self)
	if completed + 1 < SHOP_FROM:
		show_settings_card("Магазин", "Откроется на уровне %d" % SHOP_FROM,
			[["Понятно", UI.GREEN, settings_panel.hide]])
	else:
		show_shop()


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
		coin.z_index = 1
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
	coins_label.text = str(maxi(0, coins_shown))
	coin_sound.pitch_scale = randf_range(0.97, 1.03)
	coin_sound.play()
	var target := coins_icon.global_position + coins_icon.size / 2.0
	for n in 2:
		Sparkle.spawn(sparkles, target + Vector2.from_angle(randf() * TAU) * randf_range(25, 45), randf_range(14, 20))
	var t := coins_icon.create_tween()
	t.tween_property(coins_icon, "scale", Vector2.ONE * 1.25, 0.06)
	t.tween_property(coins_icon, "scale", Vector2.ONE, 0.12)


# ---------- Магазин ----------

func make_shop_button() -> Button:
	var locked := completed + 1 < SHOP_FROM
	var button := UI.button("", UI.PURPLE, show_shop, Vector2(154, 154))
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.disabled = locked
	var lives_size := lives_panel.get_combined_minimum_size()
	button.position = lives_panel.position + Vector2((lives_size.x - button.custom_minimum_size.x) / 2.0,
		lives_size.y + 90)
	button.tooltip_text = "Магазин закрыт" if locked else "Магазин"
	button.accessibility_name = button.tooltip_text

	for changed in [button.mouse_entered, button.mouse_exited, button.focus_entered,
			button.focus_exited, button.button_down, button.button_up]:
		changed.connect(button.queue_redraw)
	button.draw.connect(draw_menu_badge.bind(button))

	var icon := TextureRect.new()
	icon.texture = preload("res://assets/shop.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(124, 124)
	var icon_rest := Vector2(77, 77) - icon.size / 2.0
	icon.position = icon_rest
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	set_badge_icon_locked(icon, locked)
	button.add_child(icon)
	button.button_down.connect(func(): icon.position = icon_rest + Vector2(0, 3))
	button.button_up.connect(func(): icon.position = icon_rest)
	if locked:
		add_badge_lock(button, SHOP_FROM)
	return button


func make_daily_button(shop_position: Vector2) -> Button:
	var locked := completed + 1 < Progress.DAILY_REWARDS_FROM
	var button := UI.button("", UI.PURPLE, show_daily_rewards, Vector2(154, 154))
	button.name = "DailyRewardsButton"
	button.disabled = locked
	button.tooltip_text = "Ежедневные награды с 10-го уровня" if locked else "Ежедневные награды"
	button.accessibility_name = button.tooltip_text
	button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	button.grow_horizontal = GROW_DIRECTION_BEGIN
	button.offset_left = -shop_position.x - button.custom_minimum_size.x
	button.offset_right = -shop_position.x
	button.position.y = shop_position.y
	button.z_index = 1
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for changed in [button.mouse_entered, button.mouse_exited, button.focus_entered,
			button.focus_exited, button.button_down, button.button_up]:
		changed.connect(button.queue_redraw)
	button.draw.connect(draw_menu_badge.bind(button))

	var icon := TextureRect.new()
	icon.texture = load("res://assets/daily_calendar.webp")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(126, 126)
	var rest := Vector2(77, 75) - icon.size / 2.0
	icon.position = rest
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	set_badge_icon_locked(icon, locked)
	button.add_child(icon)
	button.button_down.connect(func(): icon.position = rest + Vector2(0, 3))
	button.button_up.connect(func(): icon.position = rest)
	if locked:
		add_badge_lock(button, Progress.DAILY_REWARDS_FROM)
	return button


func show_daily_rewards() -> void:
	if completed + 1 < Progress.DAILY_REWARDS_FROM:
		return
	if daily_rewards == null:
		daily_rewards = DailyRewards.new()
		daily_rewards.claimed.connect(func(amount: int):
			coins_shown += amount
			coins_label.text = str(maxi(0, coins_shown)))
		add_child(daily_rewards)
	daily_rewards.refresh()
	daily_rewards.show()


func set_badge_icon_locked(icon: TextureRect, locked: bool) -> void:
	var colors := ShaderMaterial.new()
	colors.shader = preload("res://assets/shop_color.gdshader")
	colors.set_shader_parameter("locked", locked)
	icon.material = colors


func add_badge_lock(button: Button, unlock_level: int) -> void:
	var caption := HBoxContainer.new()
	caption.position = Vector2(0, 60)
	caption.size = Vector2(154, 34)
	caption.alignment = BoxContainer.ALIGNMENT_CENTER
	caption.add_theme_constant_override("separation", 6)
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(caption)

	var lock_slot := Control.new()
	lock_slot.custom_minimum_size = Vector2(22, 34)
	lock_slot.mouse_filter = MOUSE_FILTER_IGNORE
	caption.add_child(lock_slot)
	var lock := Control.new()
	lock.position = Vector2(11, 17)
	lock.scale = Vector2.ONE * 0.48
	lock.mouse_filter = MOUSE_FILTER_IGNORE
	lock.draw.connect(BoosterBar.draw_lock.bind(lock))
	lock_slot.add_child(lock)

	var level_label := UI.label("Ур. %d" % unlock_level, 21)
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
	level_label.add_theme_constant_override("outline_size", 7)
	level_label.mouse_filter = MOUSE_FILTER_IGNORE
	caption.add_child(level_label)


func draw_menu_badge(button: Button) -> void:
	var color := Color("737780") if button.disabled else SETTINGS_COLOR
	if not button.disabled and (button.is_hovered() or button.has_focus()):
		color = color.lightened(0.12)
	UI.draw_disc(button, color, Vector2(77, 80), 128)


func make_speed_button(shop_position: Vector2) -> Button:
	var button := UI.button("", UI.PURPLE, show_speed_offer, Vector2(154, 154))
	button.name = "SpeedBoostButton"
	button.position = shop_position + Vector2(0, 166)
	button.z_index = 1
	button.tooltip_text = "Скорость ×2"
	button.accessibility_name = button.tooltip_text
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for changed in [button.mouse_entered, button.mouse_exited, button.focus_entered,
			button.focus_exited, button.button_down, button.button_up]:
		changed.connect(button.queue_redraw)
	button.draw.connect(draw_menu_badge.bind(button))

	var icon := TextureRect.new()
	icon.texture = preload("res://assets/speed_boost.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(146, 146)
	var icon_rest := Vector2(83, 75) - icon.size / 2.0
	icon.position = icon_rest
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(icon)
	button.button_down.connect(func(): icon.position = icon_rest + Vector2(0, 3))
	button.button_up.connect(func(): icon.position = icon_rest)

	var multiplier := UI.label("×2", 34)
	multiplier.position = Vector2(88, 8)
	multiplier.size = Vector2(62, 42)
	multiplier.mouse_filter = MOUSE_FILTER_IGNORE
	multiplier.add_theme_font_override("font", UI.number_font())
	multiplier.add_theme_color_override("font_color", Color("ffe181"))
	multiplier.add_theme_color_override("font_outline_color", ResultScreen.OUTLINE)
	multiplier.add_theme_constant_override("outline_size", 9)
	button.add_child(multiplier)
	return button


func show_speed_offer() -> void:
	var owned := Progress.can_use_speed_boost()
	var actions := [["Назад", UI.PURPLE, settings_panel.hide]]
	if not owned:
		actions.push_front(["", UI.GREEN, buy_speed_boost])
	var description := "Панды едут вдвое быстрее!\nМеняй скорость во время игры." if owned else "Панды едут вдвое быстрее\nс самого начала уровня."
	show_settings_card("Скорость ×2", description, actions)
	var preview := preload("res://scripts/speed_preview.gd").new()
	settings_buttons.add_child(preview)
	settings_buttons.move_child(preview, 0)
	if owned:
		preview.multiplier = 2 if Progress.speed_boost_enabled() else 1
		var selector := UI.speed_button(Callable())
		UI.update_speed_button(selector, preview.multiplier == 2)
		selector.pressed.connect(func():
			preview.multiplier = 1 if preview.multiplier == 2 else 2
			Progress.set_speed_boost_enabled(preview.multiplier == 2)
			UI.update_speed_button(selector, preview.multiplier == 2))
		settings_buttons.add_child(selector)
		settings_buttons.move_child(selector, 1)
	else:
		var purchase := settings_buttons.get_child(1) as Button
		var price := UI.crystal_amount(SPEED_BOOST_PRICE, 42, 48)
		price.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		price.offset_bottom = -8
		purchase.accessibility_name = "Купить за %d кристаллов" % SPEED_BOOST_PRICE
		purchase.add_child(price)


func buy_speed_boost() -> void:
	Progress.unlock_speed_boost()
	show_speed_offer()


func show_shop() -> void:
	if completed + 1 >= SHOP_FROM:
		get_tree().change_scene_to_file("res://scenes/shop.tscn")


# ---------- Настройки ----------

# Круглая кнопка с шестерёнкой в правом верхнем углу.
func make_settings_button() -> Button:
	var button := UI.round_button("Настройки", SETTINGS_COLOR, 88, show_settings)
	button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	button.grow_horizontal = GROW_DIRECTION_BEGIN
	button.position.x -= 24
	var gear := Control.new()
	gear.position = Vector2(44, 42)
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
	settings_panel.z_index = 3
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
	wallpaper_grid = GridContainer.new()
	wallpaper_grid.columns = 2
	wallpaper_grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	wallpaper_grid.add_theme_constant_override("h_separation", 12)
	wallpaper_grid.add_theme_constant_override("v_separation", 12)
	wallpaper_grid.hide()
	box.add_child(wallpaper_grid)
	settings_buttons = VBoxContainer.new()
	settings_buttons.add_theme_constant_override("separation", 14)
	box.add_child(settings_buttons)


func show_settings_card(title: String, text: String, actions: Array) -> void:
	wallpaper_grid.hide()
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
		settings_buttons.remove_child(b)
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
	# Нативная установка вызывается только по нажатию кнопки игроком.
	if mode != "ios" or not install_offer_pending or settings_panel.visible:
		return
	install_offer_pending = false
	Progress.write("install_offer_after_5", 1)
	show_ios_install()


func install_game() -> void:
	match install_bridge.mode():
		"prompt":
			settings_panel.hide()
			install_bridge.prompt()
		"ios":
			show_ios_install()


func show_ios_install() -> void:
	show_settings_card("Скачать игру", "", [["Позже", UI.PURPLE, settings_panel.hide]])
	settings_coins.show()
	var guide := VBoxContainer.new()
	guide.add_theme_constant_override("separation", 10)
	settings_coins.add_child(guide)
	var subtitle := UI.label("Играй без рамок браузера\nи не потеряй прогресс!", 23)
	subtitle.add_theme_color_override("font_color", Color("ced4f5"))
	guide.add_child(subtitle)
	add_safari_hint(guide)
	add_install_step(guide, 1, "Поделиться", "В меню Safari нажми")
	add_install_step(guide, 2, "На экран «Домой»", "Прокрути вниз и выбери")
	add_install_step(guide, 3, "Добавить", "Включи режим веб-приложения\nи нажми")


func add_safari_hint(guide: VBoxContainer) -> void:
	var bar := TextureRect.new()
	bar.name = "SafariHint"
	bar.texture = preload("res://assets/install/safari.png")
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.custom_minimum_size = Vector2(528, 188)
	bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	guide.add_child(bar)
	var arrow := TextureRect.new()
	arrow.texture = preload("res://assets/install/arrow.png")
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.size = bar.custom_minimum_size
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_child(arrow)
	bar.draw.connect(func():
		var pulse := -arrow.position.y / 10.0
		bar.draw_arc(Vector2(120, 120), 29 + 12 * pulse, 0, TAU, 48,
			Color("fff289", 1.0 - pulse), 4, true)
	)
	var motion := bar.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(arrow, "position:y", -10.0, 1.0)
	motion.tween_property(arrow, "position:y", 0.0, 1.0)
	bar.visibility_changed.connect(func():
		if not bar.is_visible_in_tree() and motion.is_valid():
			motion.kill()
	)
	arrow.item_rect_changed.connect(bar.queue_redraw)


func add_install_step(guide: VBoxContainer, step: int, action: String, hint: String) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("393961")
	style.set_corner_radius_all(20)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	guide.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var number := UI.label(str(step), 28)
	number.custom_minimum_size.x = 36
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_color_override("font_color", Color("c2baff"))
	row.add_child(number)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(copy)
	var caption := UI.label(hint, 23)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.add_theme_color_override("font_color", Color("d2d7f4"))
	copy.add_child(caption)
	var label := UI.label(action, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	copy.add_child(label)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(54, 54)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.draw.connect(draw_install_icon.bind(icon, step))
	row.add_child(icon)


func draw_install_icon(icon: Control, step: int) -> void:
	var ink := Color("87d9ff")
	if step == 3:
		icon.draw_polyline(PackedVector2Array([Vector2(7,28), Vector2(21,42), Vector2(48,12)]), Color("98f2ca"), 6, true)
		return
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = ink
	box.set_border_width_all(4)
	box.set_corner_radius_all(8)
	if step == 1:
		icon.draw_style_box(box, Rect2(7,18,40,34))
		icon.draw_rect(Rect2(18,17,18,6), Color("393961"))
		icon.draw_line(Vector2(27,34), Vector2(27,3), ink, 4, true)
		icon.draw_polyline(PackedVector2Array([Vector2(16,14), Vector2(27,3), Vector2(38,14)]), ink, 4, true)
	else:
		icon.draw_style_box(box, Rect2(5,5,44,44))
		icon.draw_line(Vector2(15,27), Vector2(39,27), ink, 4)
		icon.draw_line(Vector2(27,15), Vector2(27,39), ink, 4)


func repeat_tutorial(number := 1) -> void:
	Tutorial.begin_replay(number)
	start(number - 1)


func show_lessons(page := 0) -> void:
	var entries := Tutorial.replay_entries()
	var actions := []
	var offset := page * 3
	for i in range(offset, mini(offset + 3, entries.size())):
		var entry: Array = entries[i]
		actions.append([entry[1], UI.GREEN, repeat_tutorial.bind(entry[0])])
	if offset + 3 < entries.size():
		actions.append(["Ещё уроки", UI.PURPLE, show_lessons.bind(page + 1)])
	var back := show_settings if page == 0 else show_lessons.bind(page - 1)
	actions.append(["Назад", UI.PURPLE, back])
	show_settings_card("Обучение", "", actions)


# Замеры живут между сценами, только пока открыт отчёт или идёт запись.
func show_diagnostics() -> void:
	var probe := JavaScriptBridge.get_interface("pandaDiagnostics")
	if probe == null:
		return
	probe.open()
	var root := get_tree().root
	if root.has_node("WebDiagnosticTimer"):
		return
	var timer := Timer.new()
	timer.name = "WebDiagnosticTimer"
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.ignore_time_scale = true
	root.add_child(timer)
	timer.timeout.connect(sample_web_diagnostics.bind(timer, probe))
	timer.start(1.0)


static func sample_web_diagnostics(timer: Timer, probe: JavaScriptObject) -> void:
	if not probe.needed():
		timer.queue_free()
		return
	var scene := timer.get_tree().current_scene
	var level := Game.level_index + 1 if scene is Game else 0
	probe.sample(level, Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC))


func show_settings() -> void:
	var test_caption := "Тестовый уровень" if Progress.test_config == null else "Тестовый режим"
	var version := ""
	if OS.has_feature("web"):
		var updates := JavaScriptBridge.get_interface("gameUpdates")
		if updates != null and updates.build is String:
			version = "Сборка " + str(updates.build).left(8)
	var actions := [
		["Статистика", Color("3188de"), show_stats],
		["Фоны", Color("5381ed"), show_wallpapers],
		["Повторить обучение", UI.GREEN, show_lessons],
		["Сбросить прогресс", Color("cf6659"), confirm_reset],
		["Назад", UI.PURPLE, settings_panel.hide],
		[test_caption, Color("6765b0"), show_test_settings],
	]
	if OS.has_feature("web") and JavaScriptBridge.get_interface("pandaDiagnostics") != null:
		actions.insert(3, ["Диагностика", Color("21788c"), show_diagnostics])
	show_settings_card("Настройки", version, actions)
	for button in settings_buttons.get_children():
		button.custom_minimum_size.y = 76 if actions.size() == 7 else 90


func show_trials() -> void:
	var actions := []
	for id in Trials.CARDS.size():
		var entry: Dictionary = Trials.CARDS[id]
		var caption: String = entry.label
		if entry.seconds:
			caption += " · " + UI.timer_text(entry.seconds)
		actions.append([caption, Trials.color(id), start_trial.bind(id)])
	actions.append(["Назад", UI.PURPLE, show_settings])
	show_settings_card("Испытания", "Сложность уровня 120\nБез потери жизней и прогресса", actions)


func pilot_choices(values: Array, selected: int, on_select: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for i in values.size():
		var color := UI.GREEN if values[i] == selected else SETTINGS_COLOR
		var button := UI.button(str(values[i]), color, on_select.bind(values[i]), Vector2(102, 72), 30, 18)
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := button.get_theme_stylebox(state)
			style.content_margin_left = 8
			style.content_margin_right = 8
		row.add_child(button)
	return row




func show_pilot(point := 30, layout := 0) -> void:
	show_settings_card("25 тестовых уровней", "Без потери жизней и прогресса", [])
	var points := Trials.PILOT.keys()
	settings_buttons.add_child(UI.label("Уровень", 28))
	settings_buttons.add_child(pilot_choices(points, point, func(n): show_pilot(n, layout)))
	var variants := [1, 2, 3, 4]
	settings_buttons.add_child(UI.label("Расстановка пушек", 28))
	settings_buttons.add_child(pilot_choices(variants, layout + 1, func(n): show_pilot(point, n - 1)))
	for id in Trials.CARDS.size():
		var entry := Trials.card_for(id, point)
		var caption: String = Trials.CARDS[id].label
		if entry.seconds:
			caption += " · " + UI.timer_text(entry.seconds)
		caption += "\n" + entry.name
		settings_buttons.add_child(UI.button(caption, Trials.color(id),
			start_trial.bind(id, point, layout), Vector2(550, 92), 28))
	settings_buttons.add_child(UI.button("Назад", UI.PURPLE, show_settings))


func show_choice_trials(layout := 0) -> void:
	Choice.load_history()
	show_settings_card("Диагностика", "Жизни и прогресс сохраняются\nЖурнал хранится на устройстве", [])
	settings_buttons.add_child(UI.label("Расстановка пушек", 28))
	settings_buttons.add_child(pilot_choices([1, 2, 3, 4], layout+1, func(n): show_choice_trials(n-1)))
	for id in [3, 2, 0]:
		var entry: Dictionary = Choice.CARDS[id]
		var caption := "№%d · %s" % [entry.number, entry.name]
		settings_buttons.add_child(UI.button(caption, Trials.color(id),
			start_trial.bind(id, Choice.POINT, layout), Vector2(550, 92), 31))
	settings_buttons.add_child(UI.button("Результаты · %d" % Choice.history.size(), UI.GREEN,
		show_choice_results.bind(layout)))
	if not Choice.saved:
		settings_buttons.add_child(UI.label("Журнал доступен до закрытия игры", 26))
	settings_buttons.add_child(UI.button("Назад", UI.PURPLE, show_settings))


func show_choice_results(layout: int) -> void:
	var back := show_choice_trials.bind(layout)
	if Choice.history.is_empty():
		show_settings_card("Результаты", "Сыграйте хотя бы одну партию", [["Назад", UI.PURPLE, back]])
		return
	show_settings_card("Результаты", Choice.summary(), [])
	var report := TextEdit.new()
	report.custom_minimum_size = Vector2(540, 180)
	report.editable = false
	report.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	report.add_theme_font_size_override("font_size", 22)
	report.text = Choice.report()
	settings_buttons.add_child(report)
	var status := UI.label("Скопируйте отчёт и вставьте в чат", 26)
	settings_buttons.add_child(status)
	settings_buttons.add_child(UI.button("Скопировать отчёт", UI.GREEN, func():
		report.grab_focus()
		report.select_all()
		DisplayServer.clipboard_set(report.text)
		status.text = "Вставьте отчёт в чат" if not OS.has_feature("web") else "Если буфер пуст, скачайте файл"
	))
	if OS.has_feature("web"):
		settings_buttons.add_child(UI.button("Скачать JSON", Color("3188de"), func():
			JavaScriptBridge.download_buffer(report.text.to_utf8_buffer(), "panda-13-4-10.json", "application/json")
		))
	settings_buttons.add_child(UI.button("Очистить журнал", Color("cf6659"), func():
		show_settings_card("Очистить журнал?", "Будут удалены только результаты\nдиагностики этих трёх копий", [
			["Отмена", UI.PURPLE, show_choice_results.bind(layout)],
			["Удалить", Color("cf6659"), clear_choice_results.bind(layout)]])
	))
	settings_buttons.add_child(UI.button("Назад", UI.PURPLE, back))


func clear_choice_results(layout: int) -> void:
	Choice.history.clear()
	Choice.persist()
	show_choice_trials(layout)


func start_trial(id: int, point := 0, layout := 0) -> void:
	if Trials.active >= 0: return
	Trials.begin(id, point, layout)
	if point in [Trials.CHAPTER, Trials.PREVIEW]:
		start(Trials.card_for(id, point).number - 1)
		return
	start(Choice.CARDS[id].number - 1 if point == Choice.POINT else Trials.STAGE - 1)


func show_stats() -> void:
	show_settings_card("Статистика", "", [["К настройкам", UI.PURPLE, show_settings]])
	var stats := preload("res://scripts/stats.gd").new(completed, SHOP_FROM)
	settings_buttons.add_child(stats)
	settings_buttons.move_child(stats, 0)


func show_test_settings() -> void:
	var picker := UI.TestLevelPicker.new(clampi(completed + 1, 1, Level.count()))
	var actions := [["Играть", UI.GREEN, apply_test_level.bind(picker)]]
	if Progress.test_config != null:
		actions.append(["Выйти из теста", Color("cf6659"), stop_test_level])
	actions.append(["Назад", UI.PURPLE, show_settings])
	show_settings_card("Тестовый режим", "Уровни 1–%d" % Level.count(), actions)
	settings_buttons.add_child(picker)
	settings_buttons.move_child(picker, 0)
	picker.field.text_submitted.connect(func(_value: String): apply_test_level(picker))


func apply_test_level(picker: UI.TestLevelPicker) -> void:
	var number := picker.level_number()
	if number == 0:
		settings_text.text = "Введи номер от 1 до %d" % Level.count()
		picker.field.grab_focus()
		return
	Progress.start_test(number)
	start(number - 1)


func stop_test_level() -> void:
	Progress.stop_test()
	get_tree().reload_current_scene()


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
	if not settings_panel.visible or not Progress.buy_life():
		return
	# Монеты списываем и в счётчике (он может отставать от сохранения, пока «капают» новые).
	coins_shown -= Progress.LIFE_PRICE
	coins_label.text = str(maxi(0, coins_shown))
	update_lives()
	settings_panel.hide()
	if after.is_valid():
		after.call()


# По одной поверхности за кадр, чтобы не задерживать появление меню.
func prepare_level() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if completed < Level.count():
		Game.prepare_level(completed)
	if belt_ready:
		return
	for side in [0, 1, -1]:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var belt := Conveyor.new()
		belt.configure(Game.FIELD, 1)
		belt.prepare_strip(side)
		belt.free()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	Game.slot_meshes()
	RoundedBox.make(Board.BLOCK_SIZE, Board.BLOCK_RADIUS, 1)
	belt_ready = true


func start(i: int) -> void:
	if i >= Progress.FREE_LEVELS and Progress.lives() <= 0:
		offer_life("Нет жизней", start.bind(i))
		return
	set_update_menu(false)
	Game.level_index = i
	Soundtrack.play(get_tree(), Soundtrack.LEVEL)
	if get_tree().change_scene_to_packed(GAME_SCENE) != OK:
		Trials.close()
		Trials.return_to_list = false
		set_update_menu(true)
		Soundtrack.play(get_tree(), Soundtrack.MENU)
