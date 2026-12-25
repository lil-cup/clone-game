extends "res://tools/test_pilot_menu.gd"

const Choice = preload("res://scripts/choice_trials.gd")
const Spam = preload("res://tools/measure_spam.gd")


func run() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	Choice.path = "user://test-choice-%d.json" % OS.get_process_id()
	var profile := Progress.test_config
	Progress.write("campaign_completed", 40)
	Progress.write("coins", 135)
	Progress.write("campaign_layout_35", 2)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	await process_frame
	var saved := profile.encode_to_text()
	current_scene.show_settings()
	current_scene.settings_text.text = "Сборка 12345678"
	current_scene.settings_text.show()
	await check_panel()
	press(current_scene.settings_buttons, "Диагностика · 33, 36, 39")
	await check_panel()
	var snapshots: Array = JSON.parse_string(FileAccess.get_file_as_string("res://docs/mosaic-trial.json"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 13410
	for id in [3, 2, 0]:
		var card: Dictionary = Choice.CARDS[id]
		var expected: Dictionary = snapshots[[3,2,0].find(id)].candidate
		assert(card.map == expected.map)
		assert(JSON.parse_string(JSON.stringify(card.layouts)) == expected.layouts)
		for k in 4:
			press(current_scene.settings_buttons.get_child(1), str(k+1))
			await check_panel()
			press(current_scene.settings_buttons, "№%d · %s" % [card.number,card.name])
			await scene_changed
			var game := current_scene as Game
			assert(game.scene_file_path == "res://scenes/game.tscn")
			assert(Trials.point == Choice.POINT and game.level.index == card.number-1)
			assert(game.level.plates.size() == (12 if id == 2 else 0))
			check_game(card,k)
			assert(Progress.test_config != profile)
			if k == 0:
				assert(Spam.tap(game,false,rng))
				game.show_pause()
				press(game.result_buttons, "Заново")
				await scene_changed
				game = current_scene
				check_game(card,k)
				assert(Choice.history.back().outcome == "retry")
			var frame := 0
			var actual := 0
			var full := 0
			var new_when_full := 0
			while not game.finished and not game.board_cleared and frame < 18000:
				if frame%6==0:
					var available := game.belt_limit-game.on_belt_count()
					var can_choose := game.free_reserve_slots()==0 and game.slots.any(
						func(s): return s and Spam.can_launch(game,s,available)) and game.columns.any(
						func(col): return col and Spam.can_launch(game,col[0],available))
					if Spam.tap(game,false,rng):
						actual += 1
						if can_choose:
							full += 1
							new_when_full += int(game.free_reserve_slots()==0)
				await process_frame
				frame+=1
				if k == 1 and frame == 60: break
			if game.board_cleared:
				for i in 60: await process_frame
			if not game.finished: game.show_pause()
			press(game.result_buttons, "К диагностике")
			await scene_changed
			await check_panel()
			var last: Dictionary = Choice.history.back()
			assert(last.level == card.number and last.layout == k+1 and last.launches > 0)
			assert(last.full_column <= last.full_both and last.full_both <= last.both)
			assert(last.launches == actual and last.full_both == full and last.full_column == new_when_full)
			assert(Trials.active == -1 and current_scene.settings_title.text == "Диагностика")
			assert(Progress.test_config == profile and profile.encode_to_text() == saved)
			print("card ",card.number," ",k+1," ",last)
	assert(Choice.history.size()==15)
	var report := Choice.report()
	Choice.loaded = false
	Choice.history = []
	assert(Choice.report()==report)
	press(current_scene.settings_buttons, "Результаты · 15")
	await check_panel()
	assert(current_scene.settings_buttons.get_child(0).text == report)
	# Проверяем высоту карточки с дополнительной кнопкой веб-версии.
	current_scene.settings_buttons.add_child(UI.button("Скачать JSON", UI.GREEN, func(): pass))
	await check_panel()
	press(current_scene.settings_buttons, "Очистить журнал")
	press(current_scene.settings_buttons, "Отмена")
	assert(Choice.history.size()==15)
	press(current_scene.settings_buttons, "Очистить журнал")
	press(current_scene.settings_buttons, "Удалить")
	assert(Choice.history.is_empty())
	press(current_scene.settings_buttons, "Назад")
	press(current_scene.settings_buttons, "25 тестовых уровней")
	await check_panel()
	assert(profile.encode_to_text() == saved)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Choice.path))
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS choice menu")
	quit()
