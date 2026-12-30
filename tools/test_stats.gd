extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func check_card(tag: String) -> void:
	for i in 5:
		await process_frame
	var card: Control = current_scene.settings_card
	assert(root.get_visible_rect().encloses(card.get_global_rect()), str(card.get_global_rect()))
	if OS.get_cmdline_user_args().has("capture") and tag != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../%s.png" % tag)


func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("campaign_completed", 40)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	for i in 12:
		await process_frame
	var menu := current_scene
	menu.show_settings()
	for i in 24:
		await process_frame
	var before := Progress.test_config.encode_to_text()
	menu.settings_page.rows.get_node("Статистика").pressed.emit()
	var stats = menu.settings_buttons.get_child(0)
	await check_card("summary")
	assert(stats.body.get_child(0).get_child(1).text == "20%")
	stats.tabs.get_child(1).pressed.emit()
	assert(stats.events.has([10, "Пробная скорость ×2"]))
	assert(stats.events.size() == 27 and stats.events.back()[0] == 200)
	for page in 3:
		stats.go(1, page)
		await check_card("events" if page == 0 else "")
	stats.tabs.get_child(2).pressed.emit()
	assert(stats.pages[2] == 4)
	await check_card("levels")
	stats.body.get_child(-1).get_child(1).pressed.emit()
	await check_card("ranges")
	stats.body.get_child(1).get_child(19).pressed.emit()
	assert(stats.pages[2] == 19)
	for page in 20:
		stats.go(2, page)
		await check_card("")
		for i in 10:
			var index := page * 10 + i
			var line = stats.body.get_child(i)
			assert(line.get_child(0).text.ends_with(Level.DIFFICULTY_NAMES[Level.display_difficulty(index)]))
			assert(line.get_child(1).text == ("Пройден" if index < 40 else ("Сейчас" if index == 40 else "Впереди")))
	for n in [0, 3, 8, 25, 138, 199, 200]:
		stats.done = n
		stats.show_tab(0)
		await check_card("")
	menu.settings_buttons.get_child(-1).pressed.emit()
	assert(menu.settings_page.is_visible_in_tree() and menu.settings_page.footer.visible)
	assert(before == Progress.test_config.encode_to_text())
	root.get_node("Soundtrack").stop()
	UI.click_player.stop()
	unload_current_scene()
	for i in 10:
		OS.delay_msec(15)
		await process_frame
	print("PASS статистика, открытия и 200 уровней")
	quit()
