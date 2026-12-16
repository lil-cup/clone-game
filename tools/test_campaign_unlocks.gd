extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.take_booster_gift("slot")
	for number in [8, 14, 20]:
		Game.level_index = number - 1
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		for i in 6:
			await process_frame
		var game := current_scene as Game
		assert(paused)
		if number == 20:
			var card := game.hud.get_child(-1) as CardScreen
			card.on_ok.call()
			card.free()
			assert(game.tutorial.booster == "pick" and Progress.boosters("pick") == 3)
			game.tutorial.skip()
		else:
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
	await create_timer(0.35).timeout
	print("PASS знакомство с механиками 8, 14, 20")
	quit()
