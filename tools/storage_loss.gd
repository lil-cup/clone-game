extends "res://tools/decision_cost.gd"

# Диагностика вне игры. Выбор из допустимых нажатий без чтения цветов.
func trace_storage(board: Level, k: int, trial: int, mode: String) -> Array:
	var game := await start_match(board,0,k,trial)
	assert(not game.time_label and game.slots.size()==5 and game.belt_limit==5)
	var frame := 0
	var last := 0
	var escape_at := 0
	var full := 0
	var from_column := 0
	var from_reserve := 0
	var destroyed := 0
	var reached := false
	var both := 0
	var picked := 0
	while not game.finished and not game.board_cleared and frame < Spam.LIMIT:
		var filled := game.free_reserve_slots()==0
		if filled: reached = true
		if frame%Spam.TAP_FRAMES == 0:
			var escape := mode=="break5" and filled and frame-maxi(last,escape_at)>=3*FPS
			var opts := options_for(game,filled and mode in ["reserve5","break5"],escape)
			if opts:
				var stored := []
				var fresh := []
				for s in opts:
					if s.slot>=0: stored.append(s)
					else: fresh.append(s)
				var mixed := not stored.is_empty() and not fresh.is_empty()
				if mixed and mode=="mixed":
					opts = stored if rng.randi_range(0,1)==0 else fresh
				var chosen: Shooter = opts[rng.randi_range(0,opts.size()-1)]
				if escape and chosen.slot<0: escape_at=frame
				if filled:
					full+=1
					if chosen.slot<0: from_column+=1
					else: from_reserve+=1
					if mixed:
						both+=1
						if chosen.slot<0: picked+=1
				game.send_to_belt(chosen)
		await process_frame
		frame+=1
		if game.level.destroyed!=destroyed:
			last=frame
			destroyed=game.level.destroyed
	var outcome := "clear" if game.board_cleared else ("overflow" if game.finished else "limit")
	if outcome=="overflow": assert(game.free_reserve_slots()==0)
	var row := [k,mode,trial,outcome,frame,frame-last,reached,full,from_column,from_reserve,both,picked,game.free_reserve_slots()]
	if game.finished:
		await process_frame
		await process_frame
	return row


func run() -> void:
	Progress.test_config=ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	var job: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var n:=int(job.level)
	var packs:=Packs.new()
	packs.open_playable(n)
	assert(packs.signature(n)==job.signature)
	var data: Dictionary=packs._maps[n].duplicate(true)
	data.map=job.map
	var board:=Packs.new(func(_first):return {n:data}).open(n)
	board.campaign_layouts=restore_numbers(job.layouts)
	board.cache_lane_fronts()
	var k:=int(job.slot)
	for i in range(int(job.begin),int(job.end)):
		for mode in job.modes:
			print("obs ",JSON.stringify(await trace_storage(board,k,13000+i,mode)))
	if job.begin==0:
		for tempo in [18,22,24,32,38]:
			var game := await start_match(board,n,k,13000+tempo)
			var result := await measure_loaded(game,n,tempo)
			var row := result if result else last_outcome
			print("plan ",JSON.stringify([k,"plan",tempo,row.outcome,row.get("raw"),row.get("seconds_left")]))
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	if current_scene: unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS slots")
	quit()
