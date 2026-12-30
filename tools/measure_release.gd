extends "res://tools/measure_scene.gd"

# Измеряем интервалы между кадрами с отрисовкой, без --fixed-fps.
func run() -> void:
	assert(DisplayServer.get_name() != "headless")
	Progress.test_config = ConfigFile.new()
	Progress.write("speed_boost", 1)
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	print("Размер окна ", DisplayServer.window_get_size())
	for n in [52, 138, 160, 171, 200]:
		for fast in [false, true]:
			Progress.set_speed_boost_enabled(fast)
			Game.level_index = n - 1
			Progress.write("campaign_layout_%d" % Game.level_index, 0)
			change_scene_to_file("res://scenes/game.tscn")
			await scene_changed
			var game := current_scene as Game
			assert(not paused and game.speed_boost_active == fast)
			var times := PackedInt64Array()
			var last := Time.get_ticks_usec()
			for frame in 150:
				if frame % 30 == 0:
					choose(game, game.slots.size() - game.slots.count(null), false)
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				if frame >= 30:
					times.append(now - last)
				last = now
			times.sort()
			print("render,", n, ",", 2 if fast else 1, ",", times[59], ",", times[113], ",", times[118])
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 20:
		await process_frame
	quit()
