extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	Game.level_index = 0
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for index in Level.count():
		assert(current_scene.level.index == index)
		var game := current_scene as Game
		assert(game.header.get_child(0).get_theme_color("font_color") != Color.WHITE)
		var view := game.get_viewport().get_visible_rect()
		for col in game.columns:
			var point := game.camera.unproject_position(col.front().position)
			assert(view.has_point(point))
			assert(point.y < game.booster_bar.global_position.y)
		assert(current_scene.columns.size() == current_scene.level.column_count)
		if index in [4, 19, 26]:
			assert(paused)
			for panel in current_scene.hud.get_children():
				if panel is CardScreen:
					panel.on_ok.call()
			assert(Progress.boosters("slot") == 3)
		assert(not paused and game.tutorial == null)
		assert(current_scene.booster_bar.buttons.has("slot") == (index >= 4))
		assert(game.booster_bar.buttons.has("pick") == (index >= 19))
		assert(game.booster_bar.buttons.has("shuffle") == (index >= 26))
		assert((game.time_label != null) == (index in [40, 60, 80, 100, 118, 138, 158, 178, 198]))
		assert(game.level.difficulty == Level.difficulty_of(index))
		current_scene.show_result(true)
		var result := game.result_panel.get_parent().get_child(-1) as ResultScreen
		assert(result != null and result.amount.text == "40")
		var gems: int = preload("res://scripts/campaign.gd").describe(index + 1).crystals
		assert((result.gem_reward != null) == (gems > 0))
		if gems:
			assert(result.gem_reward.get_child(1).text == str(gems))
		if index in [23, 28, 60]:
			await create_timer(1.0).timeout
			assert(result.gem_reward.get_rect().end.x <= result.stage.size.x)
			assert(not result.amount.get_rect().intersects(result.gem_reward.get_rect()))
		var previous: WeakRef = weakref(game)
		current_scene.claim_reward()
		game.claim_reward()
		await scene_changed
		await process_frame
		await process_frame
		assert(previous.get_ref() == null, "Осталась сцена уровня %d" % (index + 1))
		assert(Progress.completed() == index + 1)
		var next_number := index + 2
		if next_number in [41, 61, 81, 101, 119, 139, 159, 179, 199]:
			assert(current_scene.badge.get_child(0).text == "На время · " + {41:"2:30", 61:"1:55", 81:"2:00", 101:"2:00", 119:"1:40", 139:"2:10", 159:"1:50", 179:"1:48", 199:"2:30"}[next_number])
		if next_number in [17, 22, 28, 32, 35, 37, 45, 48, 52, 54, 57, 63, 68, 72, 79, 84, 87, 89, 97, 103, 106, 107, 112, 116, 124, 129, 131, 133, 135, 146, 155, 157, 168, 170, 172, 175, 182, 191]:
			assert(current_scene.badge != null)
			assert(current_scene.badge.get_child(0).text == "Средний")
			assert(current_scene.buttons[0].color != Color("2f80ff"))
		elif next_number in [16, 21]:
			assert(current_scene.buttons[0].color == Color("2f80ff"))
			assert(current_scene.buttons[1].color != Color("2f80ff").darkened(0.1))
		if index + 1 < Level.count():
			current_scene.start(index + 1)
			await scene_changed
	assert(Progress.coins() == 8000 and Progress.crystals() == 78)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	# --fixed-fps ускоряет игровые таймеры, а аудиопоток работает в реальном времени.
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS переходы по всей кампании")
	quit()
