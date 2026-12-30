extends SceneTree

const Entry := preload("res://scripts/entry.gd")
const FIRST_SCENE := "res://scenes/entry.tscn"
const MENU := "res://scenes/menu.tscn"


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func settle() -> void:
	for i in 12:
		await process_frame


func tap(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func check_fit(entry: Entry, size: Vector2i) -> void:
	root.size = size
	await settle()
	var rect := entry.card.get_global_rect()
	assert(root.get_visible_rect().encloses(rect), str(rect))
	assert(entry.scroll.get_h_scroll_bar().max_value <= entry.scroll.size.x)
	assert(entry.scroll.get_global_rect().end.y < entry.accept_button.global_position.y)
	assert(rect.encloses(entry.accept_button.get_global_rect()))
	var intro := entry.copy.get_child(0) as Label
	assert(intro.text == Entry.INTRO and intro.get_theme_font("font") == Entry.TEXT_FONT)
	assert(intro.get_line_count() == 5)
	assert(entry.copy.get_child(-1).text == Entry.NOTICE)
	for i in Entry.DOCUMENTS.size():
		var title := entry.copy.get_child(1).get_child(i) as Label
		assert(title.text == Entry.DOCUMENTS[i] and title.get_line_count() == 1)
		assert(title.get_theme_font("font") == intro.get_theme_font("font"))
		assert(title.get_theme_font_size("font_size") == intro.get_theme_font_size("font_size"))


func run() -> void:
	assert(ProjectSettings.get_setting("application/run/main_scene") == FIRST_SCENE)
	change_scene_to_file(FIRST_SCENE)
	await scene_changed
	var entry := current_scene as Entry
	assert(entry != null and entry.accept_button.text == "Принять и продолжить")
	assert(entry.find_children("*", "Button", true, false).size() == 1)
	assert(not root.has_node("Soundtrack"))
	for size in [Vector2i(320, 568), Vector2i(405, 820), Vector2i(390, 844), Vector2i(1280, 720)]:
		await check_fit(entry, size)
	await tap(Vector2(5, 5))
	await tap(entry.copy.get_child(1).get_global_rect().get_center())
	Input.action_press("ui_cancel")
	await process_frame
	Input.action_release("ui_cancel")
	assert(current_scene == entry and not Progress.test_config.has_section("progress"))

	# Прокручиваем текст над кнопкой, не подтверждая согласие.
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = entry.scroll.get_global_rect().get_center()
	wheel.pressed = true
	root.push_input(wheel, true)
	wheel.pressed = false
	root.push_input(wheel, true)
	await settle()
	assert(entry.scroll.scroll_vertical > 0 and not Progress.test_config.has_section("progress"))

	# Имитируем короткую область, оставшуюся под окном при больших системных отступах.
	var base := root.content_scale_size
	root.content_scale_size = Vector2i(720, 480)
	await check_fit(entry, Vector2i(720, 480))
	var fixed := entry.accept_button.get_global_rect()
	entry.scroll.scroll_vertical = 9999
	await settle()
	assert(entry.scroll.scroll_vertical > 0 and entry.accept_button.get_global_rect() == fixed)
	assert(entry.copy.get_global_rect().end.y <= entry.scroll.get_global_rect().end.y + 1)
	root.content_scale_size = base
	await check_fit(entry, Vector2i(405, 820))
	await tap(entry.accept_button.get_global_rect().get_center())
	await settle()
	assert(current_scene.scene_file_path == MENU and root.has_node("Soundtrack"))
	assert(Progress.read(Entry.CONSENT_KEY) == Entry.CONSENT_VERSION)

	# Повторный запуск с тем же сохранением и повторный запрос при смене условий.
	var saved := Progress.test_config.encode_to_text()
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(saved) == OK)
	change_scene_to_file(FIRST_SCENE)
	await settle()
	assert(current_scene.scene_file_path == MENU)
	Progress.write("campaign_completed", 27)
	Progress.write("coins_to_show", 12)
	Progress.write(Entry.CONSENT_KEY, Entry.CONSENT_VERSION - 1)
	change_scene_to_file(FIRST_SCENE)
	await settle()
	assert(current_scene is Entry and Progress.read("coins_to_show") == 12)
	assert(Progress.completed() == 27 and Progress.read(Entry.CONSENT_KEY) != Entry.CONSENT_VERSION)
	await tap(current_scene.accept_button.get_global_rect().get_center())
	await settle()
	assert(current_scene.scene_file_path == MENU and Progress.completed() == 27)
	assert(Progress.read(Entry.CONSENT_KEY) == Entry.CONSENT_VERSION)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 10:
		OS.delay_msec(15)
		await process_frame
	print("PASS согласие, прокрутка, первый и повторный вход, новая версия условий и сохранение прогресса")
	quit()
