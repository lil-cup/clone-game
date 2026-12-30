extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func load_round(n: int) -> Game:
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	return current_scene as Game


func check_locked(game: Game, fast: bool) -> void:
	var bar := game.booster_bar
	assert(game.timed_round and not game.speed_boost_active)
	assert(bar.speed_button.disabled and bar.disc_color(bar.speed_button) == BoosterBar.LOCKED)
	bar.speed_button.pressed.emit()
	game.toggle_speed()
	assert(not game.speed_boost_active and Progress.speed_boost_enabled() == fast)
	assert(game.target_belt_speed() == Game.SPEED * (2 if game.endgame() else 1))
	if not game.endgame():
		assert(game.belt_speed == Game.SPEED)


# Проверяем и движение ленты, и показание кнопки после плавного разгона.
func check_finish(game: Game, fast: bool) -> void:
	var bar := game.booster_bar
	var dt := 1.0 / 60.0
	var frames := ceili((Game.ENDGAME_BOOST - 1.0) * Game.SPEED / Game.ACCELERATION / dt) + 2
	assert(bar.speed_multiplier_text() == "×1")
	var start_time := game.time_left
	game._process(dt)
	assert(game.belt_speed > Game.SPEED and game.belt_speed < Game.SPEED * Game.ENDGAME_BOOST)
	for i in frames - 1:
		game._process(dt)
	assert(is_equal_approx(start_time - game.time_left, frames * dt))
	assert(game.belt_speed == Game.SPEED * Game.ENDGAME_BOOST)
	var before := game.conveyor.scroll_offset
	game._process(dt)
	var distance := fposmod(game.conveyor.scroll_offset - before, game.conveyor.length)
	assert(is_equal_approx(distance, Game.SPEED * Game.ENDGAME_BOOST * dt * Conveyor.CHEVRON_SPEED))
	assert(bar.speed_multiplier_text() == "×2")
	assert("×2" in bar.speed_button.accessibility_name)
	check_locked(game, fast)
	assert(Progress.has_speed_boost() and game.belt_speed == Game.SPEED * Game.ENDGAME_BOOST)


func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	Progress.write("speed_boost", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var timers := []
	for n in range(1,201):
		if Level.time_limit_for(n-1) > 0:
			timers.append(n)
	assert(timers.size() > 0)
	for fast in [true,false]:
		Progress.set_speed_boost_enabled(fast)
		for n in timers:
			var game := await load_round(n)
			check_locked(game, fast)
			game.show_pause()
			assert(paused)
			game.resume()
			check_locked(game, fast)
			if n == timers[0]:
				game.restart()
				await scene_changed
				game = current_scene as Game
				check_locked(game, fast)
			game.columns.clear()
			game.pipe_stock = 6
			assert(not game.endgame())
			check_locked(game, fast)
			game._process(1.0 / 60.0)
			assert(game.belt_speed == Game.SPEED)
			assert("×1" in game.booster_bar.speed_button.accessibility_name)
			game.pipe_stock = 5
			assert(game.endgame())
			check_locked(game, fast)
			check_finish(game, fast)
			game.time_left = 0.0
			check_locked(game, fast)
			var normal := await load_round(26)
			assert(not normal.timed_round and not normal.booster_bar.speed_button.disabled)
			assert(normal.speed_boost_active == fast)
			assert(normal.belt_speed == Game.SPEED * (2 if fast else 1))
			normal.toggle_speed()
			assert(normal.speed_boost_active != fast)
			normal.toggle_speed()
			normal.columns.clear()
			normal.pipe_stock = 0
			assert(normal.target_belt_speed() == Game.SPEED * Game.ENDGAME_BOOST)
	print("PASS timer speed x1/x2 ", timers)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	# Аудиопотоку нужно реальное время для остановки при --fixed-fps.
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
