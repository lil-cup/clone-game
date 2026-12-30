extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	for number in [8, 10, 11, 13, 14, 15, 19, 20, 26, 27, 30, 40, 41, 50, 55, 60, 61, 65, 70, 80]:
		Game.level_index = number - 1
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		var game := current_scene as Game
		var before := game.time_left
		if number in [41, 61]:
			assert(game.time_label.text == {41: "2:30", 61: "1:55"}[number])
		if number == 40:
			assert(before == 0 and game.level.keys.size() == 1)
		for i in 6:
			await process_frame
		assert(game.booster_bar.buttons.has("pick") == (number >= 11))
		assert(game.booster_bar.buttons.has("shuffle") == (number >= 14))
		assert((game.time_label != null) == (number in [41, 61]))
		if number in [8, 14, 30, 40, 41, 50, 55, 65, 70]:
			assert(paused and game.time_left == before)
			var guide := game.tutorial
			assert(guide.bubble.get_rect().position.y > game.header.get_global_rect().end.y)
			assert(not guide.focus.has_area() or not guide.bubble.get_rect().intersects(guide.focus))
			if number == 65:
				assert(guide.focus.has_area())
			guide.advance()
			if number in [30, 40, 55, 70]:
				assert(guide.step == Tutorial.Step.PRACTICE and paused)
				guide.hit_area.pressed.emit()
			if number == 41:
				await process_frame
				await process_frame
			assert(not Tutorial.has_lesson(number - 1))
		assert(not paused)
		if number == 50:
			var trio := game.columns.filter(func(c): return c.front().linked.size() == 2)
			assert(trio.size() == 3)
			var middle: Shooter = trio[1].front()
			game.belt_limit = 2
			game.send_to_belt(middle)
			assert(game.on_belt_count() == 0)
			game.belt_limit = 3
			game.send_to_belt(middle)
			assert(game.on_belt_count() == 3 and game.pending[1] == middle)
		if number in [41, 61]:
			assert(before <= (150 if number == 41 else 115) and game.time_left < before)
			# Проверяем масштаб после пересчёта размеров при смене цифр.
			game.set_process(false)
			var center := game.time_label.get_global_rect().get_center()
			for fps in [30, 60]:
				var previous := 1.0
				for frame in range(15 * fps + 1):
					game.time_left = 15.0 - float(frame) / fps
					game.update_time_label()
					if frame % fps == 0:
						await process_frame
					var scale := game.time_label.scale.x
					assert(absf(scale - previous) < 0.55 / fps, str([fps, frame, previous, scale]))
					assert(game.time_label.get_global_rect().get_center().distance_to(center) < 0.1)
					previous = scale
			game.set_process(true)
			game.time_left = 14.6
			game.update_time_label()
			assert(game.time_label.scale.x > 1.1)
			assert(game.time_label.pivot_offset == game.time_label.size * 0.5)
			assert(game.time_label.get_global_rect().position.y >= game.header.get_child(1).get_global_rect().end.y)
			game.time_left = 14.2
			game.update_time_label()
			assert(game.time_label.scale.is_equal_approx(Vector2.ONE))
			game.time_left = 14.0
			game.update_time_label()
			assert(game.time_label.scale.x > 1.05)
			game.show_pause()
			var frozen_scale := game.time_label.scale
			var frozen := game.time_left
			for i in 4:
				await process_frame
			assert(game.time_left == frozen and game.time_label.scale == frozen_scale)
			game.resume()
			for i in 4:
				await process_frame
			assert(game.time_left < frozen)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS расписание подсказок, таймеров и бустеров")
	quit()
