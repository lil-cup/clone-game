extends SceneTree


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for fast in [false, true]:
		for size in [1, 2, 3]:
			await check_shift(fast, size)
		if not await check_overflow(fast):
			quit(1)
			return
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS reserve: single, pair, triple, rapid shifts, immediate release, returns 4/5, overflow 6, x1/x2")
	quit()


func load_game(fast: bool) -> Game:
	Progress.test_config = ConfigFile.new()
	Progress.write("speed_boost", 1)
	Progress.write("guide_skip", 1)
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
	return game


func check_overflow(fast: bool) -> bool:
	var game := await load_game(fast)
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


func check_shift(fast: bool, size: int) -> void:
	var game := await load_game(fast)
	var group: Array[Shooter] = []
	for i in size + 2:
		var s: Shooter = game.columns[i % game.columns.size()].pop_front()
		s.column = -1
		game.finish_lap(s)
		# В последний кадр полёта координаты уже обновлены, а callback ещё ждёт.
		s.landing.custom_step(Game.MOVE_TIME if i == size + 1 else Game.MOVE_TIME + 0.01)
		if i >= 2:
			s.link_order = group.size()
			if group: game.link(group.back(), s)
			group.append(s)
	for s in group:
		s.linked.assign(group.filter(func(other): return other != s))
	assert(group.back().state == Shooter.State.MOVING)
	game.send_to_belt(game.slots[0])
	for frame in 50:
		await process_frame
		if frame == 2:
			assert(group.back().position.x < game.slot_position(size + 1).x)
		if frame == 3:
			game.send_to_belt(game.slots[0])
		for i in size:
			var s := group[i]
			var index := i + int(frame < 3)
			assert(game.slots[index] == s and s.slot == index)
			if i:
				assert(is_equal_approx(s.position.x - group[i-1].position.x, Game.SLOT_STEP))
			if frame == 49:
				assert(s.state == Shooter.State.IN_SLOT)
				assert(s.position.is_equal_approx(game.slot_position(i)))
				assert(game.pick(game.slot_position(i)) == s)
	assert(game.free_reserve_slots() == Level.SLOTS - size)
	game.send_to_belt(group.back())
	assert(game.free_reserve_slots() == Level.SLOTS)
