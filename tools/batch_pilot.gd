extends "res://tools/calibrate_pilot.gd"

# Независимый от установленного пилота источник. Не вызываем pilot.prepare/outline.
func sources() -> void:
	for point in POINTS:
		for tier in 5:
			id = tier
			var art: Dictionary = Trials.CARDS[id] if point == Trials.STAGE else Gallery.card(MOTIFS[point][id][0])
			var board := Level.new()
			board.fill_map(art.map)
			print("source ",JSON.stringify([point,id,art.name,map_rows(board),Goals.profile(profile_for(point))]))


func choose_batch(board: Level, row: Dictionary, attempt: int) -> bool:
	var opening := opening_depths(map_rows(board))
	var times := []
	for slot in 4:
		var pool := []
		var seen := board.campaign_layouts.duplicate()
		for offset in 50:
			var step := (44 + 17*attempt + offset)%100 + (200 if id == 0 else 0)
			var entry := layers.candidate(board,row,goal,opening,slot,step)
			if not entry or not layers.validate(board,goal,entry,seen): continue
			seen.append(entry)
			var trial := await sample_route(board,slot,entry,27)
			if not trial: continue
			trial.merge(quick_check(board,entry,slot,step))
			trial.cost = absf(trial.d-goal.d_target) + 32*Phases.deviation(goal,trial.rate) + 3*trial.buried
			pool.append(trial)
			if pool.size() == 5: break
		pool.sort_custom(func(a,b): return a.cost < b.cost)
		var best := {}
		for item in pool:
			var slow := await sample_route(board,slot,item.entry,37)
			if not slow: continue
			board.campaign_layouts.append(item.entry)
			var wins := 0
			var blocked := 0
			for i in 3:
				var probe := await match_scene(board,slot,"reserve5",4300+i,Spam.TAP_FRAMES)
				if probe.outcome == "clear": wins += 1
				if probe.outcome == "limit" and not probe.active_useful and not probe.front_useful: blocked += 1
			board.campaign_layouts.pop_back()
			var cost := absf((item.d+slow.d)/2.0-goal.d_target) + 55*Phases.deviation(goal,wins/3.0) + 10*blocked
			print("probe ",JSON.stringify([slot,item.step,wins,blocked,cost]))
			if not best or cost < best.cost:
				best = {"entry":item.entry,"step":item.step,"cost":cost,"frames":maxi(item.frames,slow.frames)}
			if not blocked and Phases.deviation(goal,wins/3.0) <= 0.1: break
		if not best:
			print("reject slot ",slot)
			return false
		print("pick ",slot," ",best.step," ",best.frames)
		board.campaign_layouts.append(best.entry)
		times.append(best.frames)
	if id == 4:
		seconds = 5*ceili(times.max()/(FPS*(1.0-row.reserve)*5))
	return true


# Часть зарядов поздних цветов переносим в соседние колонки.
# Сохраняем один путь к ранним целям, глубину, маски и сумму зарядов.
func branches(board: Level, slot: int) -> Array:
	var pool := []
	var seen := board.campaign_layouts.duplicate()
	for k in 20:
		var entry: Dictionary = board.campaign_layouts[slot].duplicate(true)
		var cols: Array = entry.columns
		var rng_local := random_for(goal.level*100000 + id*10000 + slot*100+k)
		var path := Layers.sequence(board,cols,entry.depth,rng_local).duplicate(true)
		var start: int = entry.depth-1
		var lane := k%cols.size()
		var width := 2+(k/cols.size())%4
		for offset in cols.size():
			var col: Array = cols[(lane+offset)%cols.size()]
			for j in range(start,col.size()):
				var late: bool = offset != 0 and j < start+width
				var item: Dictionary = path.pop_back() if late else path.pop_front()
				col[j].color = item.color
				col[j].ammo = item.ammo
		if not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var trial := quick_check(board,entry,slot,k+2000)
		trial.cost = 40*Phases.deviation(goal,trial.rate)+4*trial.buried
		pool.append(trial)
	pool.sort_custom(func(a,b): return a.cost < b.cost)
	return pool


# При нестабильном пути пробуем ещё одну последовательность из того же семейства.
# Фиксируем глубину, меняем порядок пар зарядов в середине и конце пути.
func repair(board: Level, slot: int, step: int) -> bool:
	var original: Dictionary = board.campaign_layouts[slot]
	for k in 18:
		if step >= 0 and k != step-3000: continue
		var source := (slot^1) if k%2 == 0 else slot
		var entry: Dictionary = board.campaign_layouts[source].duplicate(true)
		if entry.depth != original.depth: continue
		var random := random_for(goal.level*100000 + id*10000 + slot*100+k)
		for col in entry.columns:
			if col.size() < entry.depth+2: continue
			var a := random.randi_range(maxi(entry.depth,col.size()/2),col.size()-2)
			var b := random.randi_range(a+1,col.size()-1)
			for key in ["color","ammo"]:
				var old: Variant = col[a][key]
				col[a][key] = col[b][key]
				col[b][key] = old
		if not layers.validate(board,goal,entry,board.campaign_layouts): continue
		if step < 0:
			var ok := true
			for tempo in [25,31,20,40,23]:
				if not await sample_route(board,slot,entry,tempo):
					ok = false
					break
			if not ok: continue
			print("revision ",slot," ",3000+k)
		board.campaign_layouts[slot] = entry
		return true
	return false


# Замена отдельной очереди на той же карте. При воспроизведении
# выбираем тот же номер шага, при поиске используем только пробные старты.
func refine(board: Level, row: Dictionary, slot: int, step: int) -> bool:
	if step == -3 or step >= 3000:
		return await repair(board,slot,step)
	var pool := branches(board,slot) if step == -2 or step >= 2000 else chains(board,row,slot,opening_depths(map_rows(board)))
	var previous: Dictionary = board.campaign_layouts[slot]
	var best := {}
	var count := 0
	for item in pool:
		if step >= 0 and item.step != step: continue
		var other := board.campaign_layouts.duplicate()
		other.remove_at(slot)
		if not layers.validate(board,goal,item.entry,other): continue
		if step >= 0:
			board.campaign_layouts[slot] = item.entry
			return true
		var fast := await sample_route(board,slot,item.entry,24)
		if not fast or not await sample_route(board,slot,item.entry,37): continue
		board.campaign_layouts[slot] = item.entry
		var wins := 0
		var stuck := 0
		for i in 3:
			var probe := await match_scene(board,slot,"reserve5",4310+i,Spam.TAP_FRAMES)
			if probe.outcome == "clear": wins += 1
			if probe.outcome == "limit" and not probe.active_useful and not probe.front_useful: stuck += 1
		board.campaign_layouts[slot] = previous
		var cost := 75*Phases.deviation(goal,wins/3.0) + 10*stuck + absf(fast.d-goal.d_target)
		if not best or cost < best.cost:
			best = {"entry":item.entry,"step":item.step,"cost":cost}
		count += 1
		if count >= 3 or (not stuck and wins <= (1 if id == 0 else 0)): break
	if not best: return false
	print("revision ",slot," ",best.step)
	board.campaign_layouts[slot] = best.entry
	return true


func generate_board(board: Level, row: Dictionary, job: Dictionary) -> bool:
	if not job.has("steps"):
		return await choose_batch(board,row,int(job.attempt))
	var opening := opening_depths(job.map)
	for slot in 4:
		var step := int(job.steps[slot])
		var entry := layers.candidate(board,row,goal,opening,slot,step)
		if not entry or not layers.validate(board,goal,entry,board.campaign_layouts):
			print("reject slot ",slot)
			return false
		board.campaign_layouts.append(entry)
	seconds = int(job.seconds)
	for slot in 4:
		var change := int(job.changes[slot])
		if change and not await refine(board,row,slot,change):
			print("reject revision ",slot)
			return false
	return true


func finish(code: int) -> void:
	if root.has_node("Soundtrack"):
		root.get_node("Soundtrack").stop()
	if current_scene:
		unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit(code)


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0] == "sources":
		sources()
		print("PASS sources")
		quit()
		return
	if args.size() != 4 or int(args[0]) not in POINTS or int(args[1]) not in range(5):
		quit(1)
		return
	var n := int(args[0])
	id = int(args[1])
	var row := profile_for(n)
	goal = Goals.profile(row)
	var board: Level
	var slots := [0,1,2,3]
	if args[2] == "generate":
		var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
		if not Goals.assess_map(goal,job.map).fits:
			print("reject target")
			quit(2)
			return
		board = Joint.mosaic(Trials.make_level(id,n),job.map)
		if board.name != job.name or not await generate_board(board,row,job):
			await finish(2)
			return
	elif args[2].get_slice("-",0) in ["refine","branch","repair"]:
		var mode: int = {"refine":-1,"branch":-2,"repair":-3}[args[2].get_slice("-",0)]
		board = load_option(n,args[3])
		slots = []
		for value in args[2].get_slice("-",1).split(","):
			var slot := int(value)
			if not board or slot not in range(4) or not await refine(board,row,slot,mode):
				print("reject slot ",slot)
				continue
			slots.append(slot)
	elif args[2] == "test":
		board = load_option(n,args[3])
	if not board:
		quit(1)
		return
	report_card(board)
	if args[2] != "generate":
		if not await test_card(board,false,slots):
			quit(1)
			return
		await holdout(board,slots)
	print("PASS ",n," ",id)
	await finish(0)
