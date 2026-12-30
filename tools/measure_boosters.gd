extends "res://tools/measure_scene.gd"

# Одинаковые варианты, один запуск каждые полсекунды. Для +1 места
# контроль full тоже заполняет ленту до игрового лимита.
const SAMPLE := [5, 11, 14, 20, 27, 36, 40, 41, 50, 52, 61, 81, 94, 101, 110, 117, 119, 138, 139, 159, 160, 171, 178, 179, 191, 194, 199, 200]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var start := 1 if args.is_empty() else int(args[0])
	var end := Level.count() if args.size() < 2 else int(args[1])
	for n in range(start, end + 1):
		if not args.has("all") and n not in SAMPLE:
			continue
		for variant in Level.Campaign.describe(n).variants:
			for mode in ["solo", "speed", "pick", "shuffle", "full", "slot"]:
				if args.has("shuffle_only") and mode != "shuffle":
					continue
				if mode in ["pick", "shuffle", "slot"] and n < Level.Campaign.unlock_at("extra_slot" if mode == "slot" else mode):
					continue
				await trial(n, variant, mode)
	if root.has_node("Soundtrack"):
		root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()


func trial(n: int, variant: int, mode: String) -> void:
	Progress.test_config = ConfigFile.new()
	if mode == "speed":
		# Сравниваем скорости на одной карте с уже купленным ускорением.
		Progress.write("speed_boost", 1)
		Progress.set_speed_boost_enabled(false)
	Progress.write("guide_skip", 1)
	Progress.write("campaign_layout_%d" % (n - 1), variant)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game: Game = current_scene
	assert(not paused and not game.speed_boost_active)
	used = false
	launches = 0
	if mode == "speed":
		game.toggle_speed()
		used = game.speed_boost_active
		assert(used == (not game.timed_round))
	if mode == "slot":
		game.booster_bar.use("slot")
		used = game.belt_limit == Game.MAX_ON_BELT + 1
	var peak := 0
	var riding := 0
	var frame := 0
	var tried := false
	while not game.finished and not game.board_cleared and frame < 300 * FPS:
		assert(is_equal_approx(game.get_process_delta_time(), 1.0 / FPS))
		var occupied := game.slots.size() - game.slots.count(null)
		peak = maxi(peak, occupied)
		if frame % 30 == 0:
			if mode == "shuffle" and not tried and occupied >= 3:
				tried = true
				seed(230000 + n * 10 + variant)
				game.booster_bar.use("shuffle")
				used = Progress.boosters(mode) < Progress.BOOSTER_GIFT_AMOUNT
			choose(game, occupied, mode == "pick", mode in ["full", "slot"])
		riding = maxi(riding, game.on_belt_count())
		await process_frame
		frame += 1
	if mode in ["pick", "shuffle", "slot"]:
		assert(Progress.boosters(mode) == Progress.BOOSTER_GIFT_AMOUNT - int(used))
	var outcome := "clear" if game.board_cleared else ("loss" if game.finished else "limit")
	print("boost,", n, ",", variant + 1, ",", mode, ",", int(used), ",", outcome, ",", frame, ",", launches, ",", peak, ",", riding, ",", game.level.blocks_left())
	if game.finished:
		for i in 4:
			await process_frame
