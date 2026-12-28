extends "res://tools/campaign_batch.gd"


func start_match(board: Level, id: int, layout: int, trial: int, entry := {}) -> Game:
	rng.seed = 310019 + id * 100 + layout + trial * 100000
	Game.level_index = board.index
	Trials.layout = layout
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(game.level.index == board.index and not game.speed_boost_active)
	assert((game.time_label != null) == (Trials.CHAPTER_CARDS[Trials.active].seconds > 0))
	return game


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var idx := int(args[0])
	Progress.test_config = ConfigFile.new()
	Trials.begin(idx, Trials.CHAPTER)
	var board := Trials.make_level(idx, Trials.CHAPTER)
	var n := board.index + 1
	for slot in 4:
		if args.size() > 1 and str(slot) not in args[1].split(","):
			continue
		for tempo_value in [21,27,39]:
			var game := await start_match(board,n,slot,11000+tempo_value)
			var result := await measure_loaded(game,n,tempo_value)
			var row := result if result else last_outcome
			print("run ",JSON.stringify([slot,"plan",tempo_value,row.outcome,row.get("raw"),null]))

		for i in 5:
			for strategy in ["reserve5","break5","mixed","random"]:
				var attempt := await match_scene(board,slot,strategy,11000+i,Spam.TAP_FRAMES)
				print("run ",JSON.stringify([slot,strategy,i,attempt.outcome,attempt.frames,attempt.escapes]))
	Trials.close()
	print("PASS")
	quit()
