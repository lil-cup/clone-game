extends SceneTree

const Trials = preload("res://scripts/trials.gd")
const POINTS := [30, 120, 500, 1500, 3000]


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func check_panel() -> void:
	for i in 5:
		await process_frame
	var panel: Control = current_scene.settings_panel.get_child(0)
	assert(panel.is_visible_in_tree())
	assert(panel.size.x <= 720 and panel.size.y <= 1280, str(panel.size))
	assert(root.get_visible_rect().encloses(panel.get_global_rect()), str(panel.get_global_rect()))


func press(box: Control, text: String) -> void:
	for button in box.get_children():
		if button is Button and button.text == text:
			button.pressed.emit()
			return
	assert(false, "Нет кнопки " + text)


func check_game(card: Dictionary, slot: int) -> void:
	var game := current_scene as Game
	assert(game and game.level.name == card.name and not paused)
	assert((game.time_label != null) == (card.seconds > 0) and game.time_left == card.seconds)
	var cols: Array = card.layouts[slot].columns
	assert(game.columns.size() == cols.size())
	for c in cols.size():
		assert(game.columns[c].size() == cols[c].size())
		for j in cols[c].size():
			var gun: Shooter = game.columns[c][j]
			var item: Dictionary = cols[c][j]
			assert(gun.color == item.color and gun.ammo == item.ammo and gun.hideable == item.hide)


func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	var profile := Progress.test_config
	Progress.write("campaign_completed", 40)
	Progress.write("coins", 135)
	Progress.write("campaign_layout_119", 2)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	await process_frame
	current_scene.show_settings()
	await check_panel()
	for button in current_scene.settings_buttons.get_children():
		if button is Button:
			assert(button.text not in ["Испытания · 120", "25 тестовых уровней", "Диагностика · 33, 36, 39"])
	# Архивные испытания по-прежнему проверяем напрямую.
	var saved := profile.encode_to_text()
	current_scene.show_pilot()
	assert(Trials.PILOT.keys() == POINTS)
	for point in POINTS:
		var cards: Array = Trials.PILOT[point]
		assert(cards.size() == 5)
		press(current_scene.settings_buttons.get_child(1), str(point))
		for slot in 4:
			press(current_scene.settings_buttons.get_child(3), str(slot + 1))
			await check_panel()
			for id in cards.size():
				var card: Dictionary = cards[id]
				assert(card.layouts.size() == 4)
				var button: Button = current_scene.settings_buttons.get_child(4 + id)
				assert(button.text.ends_with(card.name))
				button.pressed.emit()
				await scene_changed
				assert(Trials.active == id and Trials.point == point and Trials.layout == slot)
				assert(Progress.test_config != profile)
				check_game(card, slot)
				if id == 0:
					current_scene.show_pause()
					press(current_scene.result_buttons, "Заново")
					await scene_changed
					check_game(card, slot)
				if id < 2:
					current_scene.show_result(id == 0)
				else:
					current_scene.show_pause()
				press(current_scene.result_buttons, "К испытаниям")
				await scene_changed
				await check_panel()
				assert(Trials.active == -1 and current_scene.settings_title.text == "25 тестовых уровней")
				assert(Progress.test_config == profile and profile.encode_to_text() == saved)
		print("PASS ", point)
	press(current_scene.settings_buttons, "Назад")
	current_scene.show_trials()
	current_scene.settings_buttons.get_child(0).pressed.emit()
	await scene_changed
	assert(Trials.point == 0)
	check_game(Trials.CARDS[0], 0)
	current_scene.show_pause()
	press(current_scene.result_buttons, "К испытаниям")
	await scene_changed
	await check_panel()
	assert(current_scene.settings_title.text == "Испытания")
	assert(Progress.test_config == profile and profile.encode_to_text() == saved)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS 25 cards / 100 layouts / 20 retries / legacy / profile")
	quit()
