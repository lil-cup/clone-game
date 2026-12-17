extends SceneTree

# Запуск с --fixed-fps 60 или --fixed-fps 30 с аргументом -- 30. Проверяем игру без бустеров, до трёх панд или одна крупная связка.
# Интервал между попытками хода полсекунды. Это не прогноз результатов игроков.
var sim := preload("res://tools/queue_simulation.gd").new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var fps := Engine.physics_ticks_per_second if not OS.get_cmdline_user_args() else int(OS.get_cmdline_user_args()[0])
	assert(fps in [30, 60])
	var failures := 0
	var samples := PackedInt64Array()
	for n in Level.Campaign.SECONDS:
		for variant in 4:
			Progress.write("campaign_layout_%d" % (n - 1), variant)
			Game.level_index = n - 1
			change_scene_to_file("res://scenes/game.tscn")
			await scene_changed
			var game := current_scene as Game
			assert(not paused and not game.speed_boost_active)
			var frame := 0
			while not game.finished and not game.board_cleared and frame < 240 * fps:
				if frame % (fps / 2) == 0:
					choose(game)
				var start := Time.get_ticks_usec()
				await process_frame
				samples.append(Time.get_ticks_usec() - start)
				frame += 1
			if not game.board_cleared:
				failures += 1
			print("timer,", n, ",", variant + 1, ",", fps, ",", frame, ",", game.level.blocks_left(), ",", int(game.board_cleared))
			print(n, "/", variant, " осталось блоков ", game.level.blocks_left(), " секунд игры ", snappedf(float(frame) / fps, 0.1))
	samples.sort()
	print("Кадры без отрисовки, мкс, p50 p95 p99 ", samples[samples.size()/2], " ", samples[int(samples.size()*0.95)], " ", samples[int(samples.size()*0.99)])
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("Не пройдено вариантов ", failures)
	quit(int(failures > 0))

func choose(game: Game) -> void:
	var options := game.slots.filter(func(s): return s != null)
	for col in game.columns:
		if not col.is_empty():
			options.append(col[0])
	var best := -INF
	var selected: Shooter
	for s: Shooter in options:
		var team: Array[Shooter] = [s]
		team.append_array(s.linked)
		if team.size() + game.on_belt_count() > mini(game.belt_limit, maxi(3,team.size())) or not team.all(func(m): return game.can_go(m, team)):
			continue
		var copy := game.level.copy_board()
		var group := team.map(func(m): return {"color":m.color, "ammo":m.ammo})
		var before := sim.total_ammo(group)
		sim.fire_group(copy, group)
		var left := sim.total_ammo(group)
		if before == left and (s.slot >= 0 or game.on_belt_count() > 0):
			continue
		var score := float(before - left) / team.size() + (12 if left == 0 else 0) + (6 if s.slot >= 0 else 0)
		if score > best:
			best = score
			selected = s
	if selected:
		game.send_to_belt(selected)
