extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func open_level(index: int) -> Game:
	paused = false
	Game.level_index = index
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for i in 5:
		await process_frame
	return current_scene as Game

func run() -> void:
	root.size = Vector2i(405, 820)
	Progress.test_config = ConfigFile.new()
	var game := await open_level(0)
	assert(paused and game.tutorial != null)
	var guide := game.tutorial
	assert(guide.step == Tutorial.Step.GOAL)
	for viewport in [Vector2i(320, 568), Vector2i(390, 844), Vector2i(1280, 720), Vector2i(405, 820)]:
		root.size = viewport
		for i in 6:
			await process_frame
		assert(not guide.bubble.get_rect().intersects(guide.focus))
		assert(guide.bubble.get_rect().end.y < game.booster_bar.global_position.y)
		assert(guide.bubble.position.y > game.header.get_global_rect().end.y)
	guide.advance()
	game.send_to_belt(guide.target)
	assert(not paused and guide.step == Tutorial.Step.QUEUE)
	assert(Progress.read("guide_launch") == 1)
	game = await open_level(0)
	assert(not paused)
	game = await open_level(1)
	guide = game.tutorial
	assert(paused and guide.charging != null)
	assert(guide.bubble.get_rect().position.y > game.header.get_global_rect().end.y)
	assert(not guide.bubble.get_rect().intersects(guide.focus))
	guide.advance()
	assert(not paused and Progress.read("guide_charges") == 1)
	game = await open_level(2)
	guide = game.tutorial
	assert(guide.target != null and guide.target.color == "W")
	var panda := guide.target
	game.send_to_belt(panda)
	for i in 1200:
		if paused:
			break
		await process_frame
	assert(paused and panda.ammo == 10 and guide.step == Tutorial.Step.RESERVE)
	assert(not guide.bubble.get_rect().intersects(guide.focus))
	guide.advance()
	assert(not paused and Progress.read("guide_reserve") == 1)
	if guide.step != Tutorial.Step.RETRY:
		game.send_to_belt(game.columns[0].front())
		for i in 600:
			if guide.step == Tutorial.Step.RETRY:
				break
			await process_frame
	assert(guide.step == Tutorial.Step.RETRY and guide.target == panda)
	game.send_to_belt(panda)
	assert(guide.target == null and panda.slot < 0)
	game = await open_level(3)
	assert(not paused and game.tutorial == null)
	game = await open_level(4)
	assert(paused)
	var gift := game.hud.get_child(-1) as CardScreen
	gift.on_ok.call()
	gift.free()
	assert(game.tutorial.step == Tutorial.Step.BOOST)
	game.tutorial.skip()
	assert(not paused and Progress.boosters("slot") == 3)
	Progress.write("guide_launch", 0)
	game = await open_level(0)
	game.tutorial.skip()
	game = await open_level(1)
	assert(not paused and game.tutorial == null)
	var saved := Progress.test_config
	game.go_to_menu()
	await scene_changed
	await process_frame
	await process_frame
	current_scene.repeat_tutorial()
	for i in 3:
		await scene_changed
		await process_frame
		game = current_scene
		assert(Game.level_index == i and game.tutorial != null)
		game.tutorial.clear()
		game.show_result(true)
		var button := game.result_buttons.get_child(0) as Button
		assert(button.text == ("Дальше" if i < 2 else "В меню"))
		button.pressed.emit()
	await scene_changed
	assert(Progress.test_config == saved and Progress.read("guide_skip") == 1)
	await process_frame
	await process_frame
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS уроки кампании, резерв, пропуск, повтор")
	quit()
