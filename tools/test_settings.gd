extends SceneTree

const Soundtrack := preload("res://scripts/soundtrack.gd")
const Wallpaper := preload("res://scripts/wallpaper.gd")


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func settle() -> void:
	for frame in 12:
		await process_frame


func check_fit(menu: Node) -> void:
	var panel: UI.PopupLayer = menu.settings_panel
	if panel.entrance.is_running():
		await panel.entrance.finished
	await settle()
	var rect: Rect2 = menu.settings_card.get_global_rect()
	assert(root.get_visible_rect().encloses(rect), str(rect))
	if menu.settings_page != null:
		var list: ScrollContainer = menu.settings_page.list
		assert(list.get_global_rect().size.y > 0)
		assert(list.get_h_scroll_bar().max_value <= list.size.x)
		var bar := list.get_v_scroll_bar()
		var right: float = menu.settings_page.rows.get_global_rect().end.x
		if bar.visible:
			assert(is_equal_approx(bar.global_position.x - right, 12.0))
		else:
			assert(is_equal_approx(list.get_global_rect().end.x, right))
		if menu.settings_page.footer:
			assert(rect.encloses(menu.settings_page.footer.get_global_rect()))


func tap(target: Control, ratio: float) -> void:
	var pos := target.global_position + target.size * Vector2(ratio, 0.5)
	for state in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = state
		root.push_input(event, true)
		await process_frame


# Начинаем прокрутку прямо на кнопке. После движения она не должна сработать.
func swipe(button: Button) -> void:
	var previous := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var pos := button.get_global_rect().get_center()
	for i in 12:
		var event: InputEventMouse
		if i == 0 or i == 11:
			var touch := InputEventMouseButton.new()
			touch.button_index = MOUSE_BUTTON_LEFT
			touch.pressed = i == 0
			event = touch
		else:
			var drag := InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.relative = Vector2(0, -18)
			pos += drag.relative
			event = drag
		event.position = pos
		root.push_input(event, true)
		await process_frame
	Input.emulate_touch_from_mouse = previous


func run() -> void:
	Progress.write("campaign_completed", 27)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	await settle()
	var menu := current_scene
	var gear: Button = menu.get_node("SettingsButton")
	assert(gear.get_node("LeadingIcon").size == Vector2(40, 40))
	await tap(gear, 0.5)
	var panel: UI.PopupLayer = menu.settings_panel
	assert(panel.visible and panel.modulate == Color.WHITE)
	panel.hide()
	menu.show_settings()
	assert(panel.center.scale.x < 1.0)
	var previous_scale := panel.center.scale.x
	while panel.entrance.is_running():
		await process_frame
		assert(panel.modulate == Color.WHITE and panel.center.modulate == Color.WHITE)
		assert(panel.card.modulate == Color.WHITE and panel.color == UI.POPUP_DIM)
		assert(panel.center.scale.x >= previous_scale and panel.center.scale.x <= 1.0)
		previous_scale = panel.center.scale.x
	assert(panel.center.scale == Vector2.ONE)
	var page = menu.settings_page
	var music: HSlider = page.find_child("Music", true, false)
	var effects: HSlider = page.find_child("Effects", true, false)
	var music_bus := AudioServer.get_bus_index(Soundtrack.MUSIC)
	var effects_bus := AudioServer.get_bus_index(Soundtrack.EFFECTS)
	assert(music_bus > 0 and effects_bus > 0 and music.value == 100 and effects.value == 100)
	assert(Soundtrack.player.bus == Soundtrack.MUSIC and UI.click_player.bus == Soundtrack.EFFECTS)
	assert(menu.coin_sound.bus == Soundtrack.EFFECTS and menu.coins_burst_sound.bus == Soundtrack.EFFECTS)
	assert(page.rows.get_child_count() == 8 and page.rows.get_child(0).text == "Фоны")
	var colors := [UI.ROW, UI.ROW, UI.ROW, UI.DANGER]
	assert(page.rows.get_child(3).text == "Сбросить прогресс")
	for i in 8:
		var row: Button = page.rows.get_child(i)
		assert(row.disabled == (i >= 4))
		assert(row.has_node("Chevron") == (i < 3))
		var icon := row.get_node("LeadingIcon") as Control
		assert(icon.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		var style := row.get_theme_stylebox("disabled" if row.disabled else "normal")
		assert(icon.get_rect().end.x + 12 <= style.content_margin_left)
		assert(icon.self_modulate == (UI.SECONDARY if row.disabled else Color.WHITE))
		if row.disabled:
			var hint := row.get_child(-1) as Label
			assert(hint.text == "Пока недоступно" and hint.position.x == style.content_margin_left)
		if i < colors.size():
			assert(row.get_theme_stylebox("normal").bg_color == colors[i])
	var version: String = ProjectSettings.get_setting("application/config/version")
	assert(version.split(".").size() == 3)
	for component in version.split("."):
		assert(component.is_valid_int())
	assert(page.footer.text == "Тестовая сборка " + version)
	for viewport in [Vector2i(320,568), Vector2i(405,820), Vector2i(390,844), Vector2i(1280,720)]:
		root.size = viewport
		await check_fit(menu)
		var footer: Rect2 = page.footer.get_global_rect()
		page.list.scroll_vertical = 9999
		await settle()
		assert(page.list.get_global_rect().encloses(page.rows.get_child(-1).get_global_rect()))
		assert(page.footer.get_global_rect() == footer)
		page.list.scroll_vertical = 0

	await settle()
	await swipe(page.rows.get_child(1))
	await settle()
	assert(menu.settings_page == page and page.list.scroll_vertical > 0)
	page.list.scroll_vertical = 0
	await settle()
	await tap(music, 0.5)
	assert(Progress.volume(Progress.MUSIC_VOLUME) == 50)
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(music_bus), 0.5))
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(effects_bus), 1.0))
	await tap(effects, 0.01)
	assert(Progress.volume(Progress.EFFECTS_VOLUME) == 0)
	assert(AudioServer.is_bus_mute(effects_bus) and not AudioServer.is_bus_mute(music_bus))
	await tap(page.rows.get_child(0), 0.075)
	await check_fit(menu)
	page = menu.settings_page
	assert(page.tiles.size() == Wallpaper.THEMES.size() and page.apply_button.disabled)
	for i in page.tiles.size():
		page.tiles[i].pressed.emit()
		assert(page.pending == i + 1 and page.tiles[i].get_node("Selected").visible)
		assert(Wallpaper.current_id() == Wallpaper.DEFAULT)
	page.get_child(-1).pressed.emit()
	await check_fit(menu)
	assert(menu.wallpaper == Wallpaper.DEFAULT)
	assert(menu.settings_page.find_child("Effects", true, false).value == 0)
	menu.show_wallpapers()
	await settle()
	menu.settings_page.tiles[1].pressed.emit()
	menu.settings_page.apply_button.pressed.emit()
	assert(menu.background.theme_id == 2 and Wallpaper.current_id() == 2 and not menu.settings_panel.visible)
	menu.show_settings()
	await check_fit(menu)
	var reset: Button = menu.settings_page.rows.get_node("Сбросить прогресс")
	menu.settings_page.list.ensure_control_visible(reset)
	await settle()
	assert(menu.settings_page.list.get_global_rect().encloses(reset.get_global_rect()))
	await tap(reset, 0.075)
	await check_fit(menu)
	assert(menu.settings_title.text == "Сбросить?")
	assert(Progress.completed() == 27)
	assert(menu.settings_buttons.get_child(0).get_theme_stylebox("normal").bg_color == UI.DANGER)
	menu.settings_buttons.get_child(-1).pressed.emit()
	assert(Progress.completed() == 27 and menu.settings_page.visible)
	await check_fit(menu)
	var developer: Button = menu.settings_page.rows.get_node("Для разработчика")
	menu.settings_page.list.ensure_control_visible(developer)
	await settle()
	await tap(developer, 0.5)
	await check_fit(menu)
	for title in ["Тестовый режим", "Диагностика"]:
		assert(menu.settings_title.text == "Для разработчика")
		assert(menu.settings_buttons.get_child_count() == 3)
		var target: Button = menu.settings_buttons.get_node(title)
		assert(target.has_node("LeadingIcon") and target.has_node("Chevron"))
		await tap(target, 0.5)
		await check_fit(menu)
		assert(menu.settings_title.text == title)
		if title == "Диагностика":
			assert(menu.settings_text.text.get_slice("\n", 0) == "Тестовая сборка " + version)
		await tap(menu.settings_buttons.get_child(-1), 0.5)
		await check_fit(menu)
	assert(menu.settings_title.text == "Для разработчика")
	await tap(menu.settings_buttons.get_child(-1), 0.5)
	await check_fit(menu)
	assert(menu.settings_page.visible and Progress.completed() == 27)
	for action in [menu.show_ios_install, menu.show_lessons, menu.show_test_settings, menu.show_speed_offer, menu.offer_life]:
		action.call()
		await check_fit(menu)
	menu.show_settings()
	await settle()
	await tap(menu.settings_page.find_child("Close", true, false), 0.5)
	assert(not menu.settings_panel.visible)
	menu.start(0)
	await scene_changed
	var game := current_scene as Game
	assert(game.pop_sound.bus == Soundtrack.EFFECTS and game.launch_sound.bus == Soundtrack.EFFECTS)
	assert(AudioServer.is_bus_mute(effects_bus))
	assert(is_equal_approx(AudioServer.get_bus_volume_linear(music_bus), 0.5))
	Soundtrack.player.stop()
	UI.click_player.stop()
	unload_current_scene()
	for i in 10:
		OS.delay_msec(15)
		await process_frame
	print("PASS настройки, звук, прокрутка, фоны, возврат, раздел разработчика и окна меню")
	quit()
