extends SceneTree

# Godot --headless --fixed-fps 60 -s tools/measure_spam.gd -- 1 200 1
# Аргументы: первый и последний уровни, число повторов на раскладку.
const FPS := 60
const TAP_FRAMES := 6
const LIMIT := 300 * FPS
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args.size() > 0 else 1
	var last := int(args[1]) if args.size() > 1 else Level.count()
	var repeats := int(args[2]) if args.size() > 2 else 1
	assert(first >= 1 and last >= first and last <= Level.count() and repeats > 0)
	print("spam,level,layout,trial,mode,speed,outcome,frames,taps,launches,peak,remaining")
	for n in range(first, last + 1):
		for layout in preload("res://scripts/campaign.gd").describe(n).variants:
			for trial in repeats:
				for mode in ["random", "reserve"]:
					for speed in [1, 2]:
						await attempt(n, layout, trial, mode, speed)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()


func attempt(n: int, layout: int, trial: int, mode: String, speed: int) -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("speed_boost", 1)
	Progress.write("guide_skip", 1)
	Progress.write("campaign_layout_%d" % (n - 1), layout)
	Progress.set_speed_boost_enabled(speed == 2)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	# Одинаковый старт генератора для обеих скоростей и обеих стратегий.
	rng.seed = 41017 + n * 100 + layout + trial * 100000
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(not paused and game.level.index == n - 1 and game.speed_boost_active == (speed == 2))
	assert(is_equal_approx(game.get_process_delta_time(), 1.0 / FPS), "Укажи --fixed-fps 60")
	var frame := 0
	var taps := 0
	var launches := 0
	var peak := 0
	while not game.finished and not game.board_cleared and frame < LIMIT:
		var occupied := game.slots.size() - game.slots.count(null)
		peak = maxi(peak, occupied)
		if frame % TAP_FRAMES == 0:
			taps += 1
			if tap(game, mode == "reserve" and occupied >= 3, rng):
				launches += 1
		await process_frame
		frame += 1
	var outcome := "limit"
	if game.board_cleared:
		outcome = "clear"
	elif game.finished:
		outcome = "timeout" if game.time_label and game.time_left <= 0 else "overflow"
	print("spam,",n,",",layout+1,",",trial+1,",",mode,",",speed,",",outcome,",",frame,",",taps,",",launches,",",peak,",",game.level.blocks_left())
	if game.finished:
		await process_frame
		await process_frame


# Выбор без доступа к цвету, зарядам и мозаике. Занятая лента пропускает нажатие.
static func tap(game: Game, prefer_slots: bool, random: RandomNumberGenerator, mixed := false) -> bool:
	var free := game.belt_limit - game.on_belt_count()
	if free <= 0:
		return false
	var options: Array[Shooter] = []
	for s in game.slots:
		if s and can_launch(game, s, free):
			options.append(s)
	var stored := options.size()
	if options.is_empty() or not prefer_slots:
		for col in game.columns:
			if not col.is_empty() and can_launch(game, col[0], free):
				options.append(col[0])
	if options.is_empty():
		return false
	var first := 0
	var last := options.size() - 1
	if mixed and stored > 0 and stored <= last:
		if random.randi_range(0, 1) == 0:
			last = stored - 1
		else:
			first = stored
	game.send_to_belt(options[random.randi_range(first, last)])
	return true


static func can_launch(game: Game, panda: Shooter, free: int) -> bool:
	var group := game.launch_order(panda)
	for member in group:
		if not game.can_go(member, group):
			return false
	return group.size() <= free
