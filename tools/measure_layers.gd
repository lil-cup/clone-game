extends "res://tools/measure_mechanics_trials.gd"

const Layers = preload("res://tools/layer_balance.gd")
var layers := Layers.new()
var plan: Dictionary
var design: Dictionary


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2,3] or not args[0].is_valid_int() or int(args[0]) not in range(5) \
			or not args[1].is_valid_int():
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	plan = samples.plan_for(id)
	goal = Goals.profile(plan)
	var template := Layers.template_for(id)
	var designs := Layers.designs(template,goal)
	if int(args[1]) not in range(designs.size()):
		quit(1)
		return
	design = designs[int(args[1])]
	var board := Layers.mosaic(Trials.make_level(id),design.map)
	print("map ",JSON.stringify(design))
	if args.size() == 2 or args[2] in ["stairs","cross","invite"]:
		for slot in 4:
			var start := 0
			if args.size() == 3:
				if args[2] == "stairs": start = 100
				if args[2] == "cross": start = 300
			var pool := layers.layer_options(board,plan,goal,design.opening,slot,36 if start == 0 else 16,start)
			if args.size() == 3 and args[2] == "invite":
				for item in pool: item.n += 200
			print("pool ",JSON.stringify(pool))
	else:
		var ok := await tune_board(board,args[2])
		if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
		unload_current_scene()
		for i in 12:
			OS.delay_msec(15)
			await process_frame
		if not ok:
			push_error("Нет подходящей очереди")
			quit(1)
			return
	print("PASS ",id)
	quit()


# Только для отбора. Если в девяти активных пушках нет доступного цвета,
# через 10 секунд без единого попадания прекращаем пробу. В контроле
# все старты идут до штатного исхода или до 300 секунд.
func preview_spam(board: Level, slot: int, trial: int) -> bool:
	var game := await start_match(board,id,slot,trial)
	var previous_hits := 0
	var last := 0
	for frame in Spam.LIMIT:
		if game.finished or game.board_cleared: break
		if frame % Spam.TAP_FRAMES == 0:
			var busy := Level.SLOTS-game.free_reserve_slots()
			if game.level.destroyed > previous_hits:
				last = frame
				previous_hits = game.level.destroyed
			if frame-last >= FPS*10 and busy+game.on_belt_count() == Layers.POOL:
				var active := game.belt+game.pending+game.entering.keys()+game.slots
				var targets := sim.visible_counts(game.level)
				if not active.any(func(s): return s != null and targets.has(s.color)): break
			Spam.tap(game,busy == Level.SLOTS,rng)
		await process_frame
	if game.finished:
		await process_frame
		await process_frame
	return game.board_cleared


func test_option(board: Level, slot: int, option: Dictionary) -> Dictionary:
	var record := {"n":int(option.n),"slot":slot,"passed":false,"windows":[0,0,0],"peak":0,"errors":0}
	var cost := 0.18*float(option.cost)
	var plans := []
	for interval in [30,22,38,26,34]:
		var result := await planned(board,slot,2800,interval)
		if result.outcome != "clear":
			record.failure = [interval,result.outcome]
			return record
		plans.append(result)
		record.peak = maxi(record.peak,result.peak)
		for p in 3:
			record.windows[p] += int(result.windows[p] > 0)
		if goal.tier == "T":
			cost += 0.002*maxf(0.0,result.frames/60.0-Trials.CARDS[id].seconds*(1-goal.reserve))
	for event in plans[0].choices:
		var attempt := await planned(board,slot,2800,30,event)
		if attempt.outcome != "clear":
			record.failure = ["mistake",event.phase,attempt.outcome]
			return record
		record.errors += int(attempt.parked_wrong)
	var wins := 0
	for trial in range(2900,2908):
		wins += int(await preview_spam(board,slot,trial))
	record.wins = wins
	cost += Layers.deviation(goal,wins/8.0)
	cost += 0.01*(15-record.windows[0]-record.windows[1]-record.windows[2])
	cost += 0.02*(3-record.errors)
	record.cost = cost
	record.passed = true
	return record


func tune_board(board: Level, path: String) -> bool:
	var pools := []
	var same_map := false
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("map "):
			same_map = JSON.parse_string(line.substr(4)).map == design.map
		if line.begins_with("pool "):
			pools.append(JSON.parse_string(line.substr(5)))
	if not same_map or pools.size() != 4: return false
	var chosen := []
	board.campaign_layouts.resize(4)
	for slot in 4:
		var best := {}
		var passed := 0
		for option in pools[slot]:
			var entry := layers.candidate(board,plan,goal,design.opening,slot,int(option.n))
			if entry.is_empty() or not layers.validate(board,goal,entry,chosen): continue
			board.campaign_layouts[slot] = entry
			var record := await test_option(board,slot,option)
			print("try ",JSON.stringify(record))
			if not record.passed: continue
			if best.is_empty() or record.cost < best.cost:
				best = record
			passed += 1
			if passed >= 2 or (best.wins == 0 and goal.tier == "V"): break
		if best.is_empty(): return false
		var winner := layers.candidate(board,plan,goal,design.opening,slot,best.n)
		if not layers.validate(board,goal,winner,chosen): return false
		chosen.append(winner)
		board.campaign_layouts[slot] = winner
		print("choice ",JSON.stringify(best))
	return true
