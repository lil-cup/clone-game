extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")


func _initialize() -> void:
	run.call_deferred()


func open_board(board: Level) -> Game:
	paused = false
	board.cache_lane_fronts()
	Game.level_index = board.index
	Game.prepared_level = board
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for i in 8:
		await process_frame
	return current_scene as Game


func example(key: String) -> Level:
	var board := Level.new()
	var rows := []
	for i in 12:
		rows.append("....RRRR...." if i in [4,5,6,7] else "............")
	board.fill_map(rows)
	board.column_count = 5
	var cell := Vector2i(4,4)
	var cols := [[{"color":"R","ammo":18,"hide":false}], [], [], [], []]
	match key:
		"durability": assert(board.add_cover(cell, 2))
		"keys":
			assert(board.add_key(cell, "Y"))
			cols[1].append({"color":"R","ammo":1,"hide":false,"lock":"Y"})
		"gates": assert(board.add_gate(Rect2i(4,4,3,1),2))
		"generators": assert(board.add_generator(cell, 2))
		"hidden_blocks": assert(board.add_hidden(Vector2i(5,5)))
		"snake": assert(board.add_snake([cell, cell + Vector2i.RIGHT]))
		"walls": assert(board.add_wall(Vector2i(0,4), 3))
		"egg_boxes": assert(board.add_egg_box(Rect2i(4,4,2,2)))
		"pipes": cols[0].append({"color":"R","ammo":2,"pipe":true})
		"ice": assert(board.add_ice(cell, 2))
		"quad", "quint":
			for i in (4 if key == "quad" else 5):
				cols[i] = [{"color":"R","ammo":3,"hide":false,"pair":1}]
	board.campaign_layouts = [{"columns":cols}]
	board.revised_through = 200
	# Отдельная сцена с действующим таймером для проверки паузы на каждом уроке.
	board.index = 40
	return board


func migration() -> void:
	assert(Campaign.unlock_at("shuffle", 0) == 30 and Campaign.unlock_at("shuffle", 40) == 14)
	assert(Campaign.unlock_at("pick") == 11 and Campaign.unlock_at("extra_slot") == 5)
	assert(Campaign.lesson_at(14) == "pair" and Campaign.lesson_at(20) == "" and Campaign.lesson_at(27) == "")
	assert(Tutorial.replay_entries().slice(1, 5) == [[5, "5 · Место на ленте"], [8, "8 · Кто под вопросом?"], [11, "11 · Выбор панды"], [14, "14 · Перемешивание и пары"]])
	assert(Campaign.lesson_at(30, 40) == "durability" and Campaign.lesson_at(40, 40) == "keys")
	assert(Campaign.lesson_at(41, 80) == "timer" and Campaign.lesson_at(50, 80) == "triple")
	assert(Campaign.lesson_at(65, 80) == "deep_queue")
	var table := FileAccess.open("res://docs/schedule-3000.csv", FileAccess.READ)
	table.get_csv_line()
	for number in range(1, 201):
		var row := table.get_csv_line()
		assert(Campaign.NEW_LESSONS.has(number) == (not row[6].is_empty()), str([number, row[6]]))
	var old := ConfigFile.new()
	old.set_value("progress", "campaign_completed", 37)
	old.set_value("progress", "coins", 417)
	old.set_value("progress", "crystals", 6)
	for kind in BoosterBar.KINDS:
		old.set_value("progress", Progress.booster_key("booster_gift", kind.id), 1)
		old.set_value("progress", Progress.booster_key("boosters", kind.id), 0 if kind.id == "shuffle" else 2)
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(old.encode_to_text()) == OK)
	for number in [11, 20, 27, 30]:
		var board := example("durability")
		board.index = number - 1
		var game := await open_board(board)
		assert(game.booster_bar.buttons.has("shuffle") == (number >= 14) and game.booster_bar.next_gift() == "")
		for kind in BoosterBar.KINDS:
			Progress.take_booster_gift(kind.id)
			assert(Progress.boosters(kind.id) == (0 if kind.id == "shuffle" else 2))
		if number == 30:
			assert(game.tutorial.intro_key == "guide_durability")
			game.tutorial.skip()
	assert(Progress.coins() == 417 and Progress.crystals() == 6 and Progress.completed() == 37)
	Progress.test_config.erase_section_key("progress", "booster_gift_shuffle")
	var fresh := example("")
	fresh.index = 13
	var game := await open_board(fresh)
	var gift := game.hud.get_child(-1) as CardScreen
	assert(paused and gift != null and game.booster_bar.next_gift() == "shuffle")
	gift.on_ok.call()
	gift.free()
	assert(game.tutorial.step == Tutorial.Step.BOOST)
	game.tutorial.skip()
	Progress.take_booster_gift("shuffle")
	assert(Progress.boosters("shuffle") == 3 and paused and game.tutorial.intro_key == "guide_pair")
	game.tutorial.advance()
	assert(not paused)
	var profile := Progress.test_config
	var before := profile.encode_to_text()
	Tutorial.begin_replay(14)
	var replay := Game.campaign_maps.open_playable(14)
	game = await open_board(replay)
	assert(game.booster_bar.next_gift() == "shuffle")
	Tutorial.end_replay()
	assert(Progress.test_config == profile and profile.encode_to_text() == before)
	paused = false
	print("PASS gift migration")


func run() -> void:
	root.size = Vector2i(405,820)
	await migration()
	for key in Tutorial.PRACTICE:
		assert(Campaign.NEW_LESSONS.find_key(key) != null)
		Progress.test_config = ConfigFile.new()
		for kind in BoosterBar.KINDS:
			Progress.take_booster_gift(kind.id)
		var game := await open_board(example(key))
		var guide := game.tutorial
		if key != "timer":
			guide.clear()
			guide.intro(key, Tutorial.MESSAGES[key][0], Tutorial.MESSAGES[key][1])
		for viewport in [Vector2i(320,568), Vector2i(1280,720), Vector2i(405,820)]:
			root.size = viewport
			for i in 7:
				await process_frame
			assert(paused and game.time_left == 150 and guide.focus.has_area(), key)
			assert(not guide.bubble.get_rect().intersects(guide.focus), str([key,viewport,guide.bubble.get_rect(),guide.focus]))
			assert(guide.bubble.position.y > game.header.get_global_rect().end.y, key)
			assert(guide.bubble.get_rect().end.y < game.booster_bar.global_position.y, key)
		guide.advance()
		for i in 6:
			await process_frame
		assert(paused and guide.step == Tutorial.Step.PRACTICE and game.time_left == 150, key)
		assert(not guide.focus.intersects(guide.bubble.get_rect()) and guide.hit_area.visible)
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = guide.focus.get_center()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			root.push_input(event, true)
		assert(not paused and game.on_belt_count() > 0 and Progress.read("guide_" + key) == 1, key)
		await process_frame
		await process_frame
		assert(game.time_left < 150)
		print("PASS ", key)
	var menu_profile := Progress.test_config
	Progress.write("guide_skip", 1)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	for i in 5:
		await process_frame
	current_scene.show_lessons(2)
	for i in 6:
		await process_frame
	assert(current_scene.settings_buttons.get_child(0).text.begins_with("40"))
	current_scene.settings_buttons.get_child(0).pressed.emit()
	await scene_changed
	await process_frame
	assert(Tutorial.replaying and Game.level_index == 39 and current_scene.tutorial.owns_pause)
	current_scene.tutorial.skip()
	current_scene.go_to_menu()
	await scene_changed
	# Меню отложенно готовит звук нажатия. Не освобождаем его до обработки вызова.
	await process_frame
	assert(Progress.test_config == menu_profile and Progress.read("guide_skip") == 1)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 20:
		OS.delay_msec(15)
		await process_frame
	print("PASS lesson migration and replay")
	quit()
