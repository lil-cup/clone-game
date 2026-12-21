extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Progress.test_config = ConfigFile.new()
	Game.level_index = 10
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(Game.reserve_target(10) == 0 and game.hits_to_free == 1)
	var panda: Shooter = game.columns[0].pop_front()
	panda.column = -1
	panda.slot = 0
	panda.state = Shooter.State.IN_SLOT
	game.slots[0] = panda
	for i in 3:
		game.send_to_belt(game.columns[i][0])
	assert(game.on_belt_count() == 3)
	game.send_to_belt(panda)
	assert(game.on_belt_count() == 4 and game.free_reserve_slots() == 4)
	assert(game.return_marks.back().visible and game.return_marks.back().text == "1")
	assert(paused and game.tutorial.owns_pause)
	game.tutorial.advance()
	assert(not paused and Progress.read("guide_busy_reserve") == 1)
	for lane in game.level.size:
		var cell := game.level.first_block(0, lane)
		if cell.x >= 0:
			panda.color = game.level.get_cell(cell.x, cell.y)
			game.shoot(panda, Vector2i(0, lane))
			break
	assert(game.free_reserve_slots() == 5 and not game.return_marks.back().visible)
	print("PASS busy reserve, guide and release on hit")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		await process_frame
	quit()
