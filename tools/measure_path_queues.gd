extends "res://tools/measure_difficulty.gd"

# Godot --headless --fixed-fps 60 -s tools/measure_path_queues.gd -- old 0
const Spam = preload("res://tools/measure_spam.gd")
const Trials = preload("res://scripts/trials.gd")
var rng := RandomNumberGenerator.new()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["old","new","A","B","C"] or not args[1].is_valid_int() or int(args[1]) not in range(5):
		push_error("Ожидается серия old, new, A, B или C и номер испытания 0–4")
		quit(1)
		return
	var series := args[0]
	var id := int(args[1])
	var full := args.has("full")
	Progress.test_config = ConfigFile.new()
	var board := await preload("res://tools/trial_paths.gd").new().sample(id,series,verify_scene)
	if board.campaign_layouts.size() != 4:
		push_error("Нет комплекта для %s %d" % [series,id])
		quit(1)
		return
	print("series,id,layout,mode,trial,interval,outcome,frames,launches,peak,remaining")
	for i in board.campaign_layouts.size():
		var layout: Dictionary = board.campaign_layouts[i]
		print("layout ",i+1," ",layout.get("attempt",-1)," ",layout.get("depth",-1)," ",layout.proof)
		for mode in ["spam","reserve","smart"]:
			var repeats := 20 if full and mode != "smart" else INTERVALS.size()
			for t in repeats:
				var interval: int = INTERVALS[t] if mode == "smart" else Spam.TAP_FRAMES
				var trial := t+100 if full and mode != "smart" else t
				var result := await play(board,id,i,mode,trial,interval)
				print(",".join([series,id,i+1,mode,trial+1,interval]+result))
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",series," ",id)
	quit()


# Два дополнительных темпа, не входящих в итоговую выборку.
func verify_scene(entry: Dictionary, board: Level, id: int) -> float:
	for interval in [28,36]:
		var result := await play(board,id,0,"smart",0,interval,entry)
		if result[0] != "clear":
			return INF
	# Только отдельные старты для отбора. Контрольные попытки здесь не участвуют.
	var wins := 0
	for t in 3:
		var result := await play(board,id,0,"spam" if t == 0 else "reserve",t+10,Spam.TAP_FRAMES,entry)
		wins += int(result[0] == "clear")
	return wins


func start_match(board: Level, id: int, layout: int, trial: int, entry := {}) -> Game:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip",1)
	Progress.write("campaign_layout_%d" % board.index,layout if entry.is_empty() else 0)
	Progress.set_speed_boost_enabled(false)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	rng.seed = 310019 + id*100 + layout + trial*100000
	var copy := prepare_copy(board,entry)
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(game.level == copy and not paused and not game.speed_boost_active)
	assert(is_equal_approx(game.get_process_delta_time(),1.0/FPS))
	enable_timer(game,id)
	return game


func play(board: Level, id: int, layout: int, mode: String, trial: int, interval: int, entry := {}) -> Array:
	var game := await start_match(board,id,layout,trial,entry)
	var frame := 0
	var peak := 0
	launches = 0
	used = false
	while not game.finished and not game.board_cleared and frame < Spam.LIMIT:
		var occupied := Level.SLOTS - game.free_reserve_slots()
		peak = maxi(occupied,peak)
		if frame % interval == 0:
			if mode == "smart":
				choose(game,occupied,false)
			elif Spam.tap(game,mode == "reserve" and occupied >= 3,rng):
				launches += 1
		await process_frame
		frame += 1
	var outcome := "limit"
	if game.board_cleared:
		outcome = "clear"
	elif game.finished:
		outcome = "timeout" if game.time_label and game.time_left <= 0 else "overflow"
	assert(not used)
	var result := [outcome,frame,launches,peak,game.level.blocks_left()]
	if game.finished:
		await process_frame
		await process_frame
	return result


func prepare_copy(board: Level, entry: Dictionary) -> Level:
	Game.level_index = board.index
	var copy := board.copy_board()
	copy.index = board.index
	copy.name = board.name
	copy.column_count = board.column_count
	copy.settings = board.settings
	copy.difficulty = board.difficulty
	copy.campaign_layouts = board.campaign_layouts if entry.is_empty() else [entry]
	copy.cache_lane_fronts()
	Game.prepared_level = copy
	return copy


func enable_timer(game: Game, id: int) -> void:
	# У номера кампании 120 нет таймера. Активируем штатный отсчёт испытания.
	if Trials.CARDS[id].seconds > 0:
		game.time_left = Trials.CARDS[id].seconds
		game.time_label = Label.new()
		game.add_child(game.time_label)
