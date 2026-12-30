extends SceneTree

const Entry := preload("res://scripts/entry.gd")


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://scenes/entry.tscn")
	await scene_changed
	var entry := current_scene as Entry
	for i in 3:
		await process_frame
	# Пока читают условия, поле уже подготовлено без старта попытки.
	assert(Shooter.blob_mesh != null and Conveyor.arrow_mesh != null)
	assert(Conveyor.strips.size() == 3 and not Entry.FieldWarmup.materials.is_empty())
	assert(not Progress.test_config.has_section("progress"))
	assert(not root.has_node("Soundtrack"))
	assert(root.find_children("*", "SubViewport", true, false).is_empty())
	entry.open_menu()
	await scene_changed
	await process_frame

	# Сразу после появления меню, затем из того же профиля после первого хода.
	var game := await play(0)
	assert(game.tutorial and game.tutorial.visible and paused)
	game.tutorial.bubble.next.pressed.emit()
	assert(not paused and game.tutorial.target != null)
	game.send_to_belt(game.tutorial.target)
	assert(game.on_belt_count() == 1 and Progress.read("guide_launch") == 1)
	game.go_to_menu()
	await scene_changed
	for i in 8:
		await process_frame
	game = await play(1)
	assert(not paused and not game.tutorial)
	game.send_to_belt(game.columns[0].front())
	assert(game.on_belt_count() == 1)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	await create_timer(0.20).timeout
	print("PASS первый кадр, обучение, первый ход и повторный вход")
	quit()


func play(attempt: int) -> Game:
	var play_button: Button
	for button: Button in current_scene.find_children("*", "Button", true, false):
		if button.text == "Играть":
			play_button = button
			break
	assert(play_button and not play_button.disabled)
	assert(Progress.read("campaign_layout_0") == attempt)
	var started := Time.get_ticks_usec()
	play_button.pressed.emit()
	await scene_changed
	var game := current_scene as Game
	assert(game and game.level.index == 0 and game.grid.blocks.size() > 0)
	assert(Progress.read("campaign_layout_0") == attempt + 1)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var elapsed := (Time.get_ticks_usec() - started) / 1000.0
		print("Запуск %d до первого кадра %.1f мс" % [attempt + 1, elapsed])
		await process_frame
	return game
