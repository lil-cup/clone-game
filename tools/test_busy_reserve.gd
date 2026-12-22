extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for fast in [false, true]:
		if not await check_overflow(fast):
			quit(1)
			return
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS reserve: immediate release, returns 4/5, overflow 6, x1/x2")
	quit()


func check_overflow(fast: bool) -> bool:
	Progress.test_config = ConfigFile.new()
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Progress.set_speed_boost_enabled(fast)
	Game.level_index = 25
	Game.prepare_level(Game.level_index)
	# Белый закрыт ободком компаса. Ни одна панда не потратит заряд.
	# Тестовая очередь не зависит от перестановок в файлах кампании.
	var columns := []
	for c in 4:
		var col := []
		for i in 4:
			col.append({"color": "W", "ammo": 12, "hide": false})
		columns.append(col)
	Game.prepared_level.campaign_layouts = [{"columns": columns}]
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(not paused and game.speed_boost_active == fast)
	assert(game.level.copy_board().simulate_lap("W", 12) == 0)
	for i in 5:
		game.send_to_belt(game.columns[i % 4][0])
	for frame in 1200:
		await process_frame
		if game.slots.all(func(s): return s != null and s.state == Shooter.State.IN_SLOT):
			break
	assert(not game.finished and game.free_reserve_slots() == 0)
	# Три новых панды возвращаются раньше двух повторно запущенных.
	for i in 3:
		game.send_to_belt(game.columns[i][0])
	game.send_to_belt(game.slots[1])
	assert(game.free_reserve_slots() == 1 and not paused)
	game.send_to_belt(game.slots[0])
	assert(game.free_reserve_slots() == 2 and not game.reserve_alert_active)
	assert(game.on_belt_count() == 5 and not paused)
	var seen_four := false
	var seen_five := false
	for frame in 1200:
		await process_frame
		var free := game.free_reserve_slots()
		assert(free == game.slots.count(null))
		if game.finished: break
		if free == 1:
			seen_four = true
			assert(game.reserve_alert_active)
		if free == 0:
			seen_five = true
			assert(game.reserve_alert_active)
	assert(seen_four and seen_five and game.finished and not game.board_cleared)
	assert(game.on_belt_count() == 2 and game.free_reserve_slots() == 0)
	for i in 5:
		var panda: Shooter = game.slots[i]
		assert(panda.slot == i and panda.state == Shooter.State.IN_SLOT)
		assert(panda.position.is_equal_approx(game.slot_position(i)))
	# Экран результата инициализирует раскладку на следующем кадре.
	for frame in 3:
		await process_frame
	return true
