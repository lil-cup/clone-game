extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.take_booster_gift("slot")
	for number in [8, 11, 14]:
		Game.level_index = number - 1
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		for i in 6:
			await process_frame
		var game := current_scene as Game
		assert(paused)
		if number in [11, 14]:
			var id := "pick" if number == 11 else "shuffle"
			var card := game.hud.get_child(-1) as CardScreen
			card.on_ok.call()
			card.free()
			assert(game.tutorial.booster == id and Progress.boosters(id) == 3)
			game.tutorial.skip()
		if number != 11:
			assert(game.tutorial.step == Tutorial.Step.INTRO)
			game.tutorial.advance()
			var found := false
			for col in game.columns:
				if number == 8 and col[1].hidden:
					var masked: Shooter = col[1]
					game.send_to_belt(col[0])
					assert(not masked.hidden)
					found = true
					break
				if number == 14 and not col[0].linked.is_empty():
					game.send_to_belt(col[0])
					assert(game.on_belt_count() == 2)
					found = true
					break
			assert(found)
		assert(not paused)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS знакомство с механиками 8, 11, 14")
	quit()
