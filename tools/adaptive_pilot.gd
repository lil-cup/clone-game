extends "res://tools/storage_pilot.gd"


# Тот же приоритет пяти ячеек. Через три секунды без попаданий
# пробуем случайную доступную колонку, не анализируя цвета.
func adaptive(board: Level, slots: Array) -> void:
	for slot in slots:
		for start in [500,7600]:
			for i in (20 if start == 500 else 5):
				var result := await match_scene(board,slot,"break5",start+i,Spam.TAP_FRAMES)
				print("adaptive ",JSON.stringify(result))



# Сдвигаем порядок зарядов около слабого или перегруженного участка.
# В первом случае раньше появляется отложенный цвет, во втором — полезный.
func local_edit(source: Dictionary, trace: Array, fix: Dictionary, key: int) -> Dictionary:
	var entry := source.duplicate(true)
	var random := random_for(key)
	var center := (float(fix.phase)+random.randf_range(-0.4,1.4))/10.0
	var at := trace.find_custom(func(h): return h.progress >= center)
	if at < 0: return {}
	var lane := random.randi_range(0,entry.columns.size()-1)
	for offset in (2 if fix.harder else 1):
		var col: Array = entry.columns[(lane+offset)%entry.columns.size()]
		var pos := maxi(entry.depth,floori(center*col.size()))
		if pos >= col.size()-1: continue
		var best := -INF
		var winner := pos
		for j in range(pos+1,col.size()):
			var gun: Dictionary = col[j]
			if gun.color == col[pos].color: continue
			var useful := minf(1.0,float(trace[at].edge.get(gun.color,0))/gun.ammo)
			var value := gain(trace,at,gun)-useful if fix.harder else useful
			if value > best:
				best = value
				winner = j
		for field in ["color","ammo"]:
			var v: Variant = col[pos][field]
			col[pos][field] = col[winner][field]
			col[winner][field] = v
	return entry


func correct(board: Level,slot: int,fix: Dictionary,round_id: int) -> Dictionary:
	var source: Dictionary = board.campaign_layouts[slot]
	var key: int = goal.level*100000+id*10000+slot*1000+810+round_id*30
	var seen := board.campaign_layouts.duplicate(true)
	var pool := []
	for i in 18:
		var trace := trace_art(board,source,key+i)
		var entry := local_edit(source,trace,fix,key+i)
		if not entry: continue
		if i%3==1: entry = redistribute(entry,key+i)
		if i%3==2: entry = Layers.arrange_chain(board,entry,key+i)
		if not entry or not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var route := await sample_route(board,slot,entry,27)
		if not route: continue
		var quick := quick_check(board,entry,slot,i)
		var cost: float = absf(route.d-fix.aim)+30*Phases.deviation(goal,quick.rate)+3*quick.buried
		pool.append({"entry":entry,"cost":cost})
		if pool.size()>=5: break
	pool.sort_custom(func(a,b): return a.cost<b.cost)
	for item in pool:
		if await sample_route(board,slot,item.entry,36):
			return item.entry
	return source



# Если локальная коррекция не помогла, меняем развилку в начале очереди.
# Сочетаем быстрый прогноз и адаптивный спам на отдельных стартах.
func branch_search(board: Level,slot: int,fix: Dictionary) -> Dictionary:
	var source: Dictionary = board.campaign_layouts[slot]
	var best := {}
	var accepted := 0
	for item in candidates(board,slot,7).slice(0,12):
		var route := await sample_route(board,slot,item.entry,27)
		if not route: continue
		if not await sample_route(board,slot,item.entry,36): continue
		board.campaign_layouts[slot] = item.entry
		var wins := 0
		for i in 3:
			var result := await match_scene(board,slot,"break5",6120+i,Spam.TAP_FRAMES)
			wins += int(result.outcome=="clear")
		var cost: float = absf(route.d-fix.aim)+12*wins+18*item.rate+5*item.buried
		if not best or cost<best.cost:
			best = {"entry":item.entry,"cost":cost}
		accepted += 1
		if accepted>=4 or cost<3: break
	board.campaign_layouts[slot] = source
	return best.get("entry",source)


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	var n := int(args[0])
	id = int(args[1])
	goal = Goals.profile(profile_for(n))
	var board := load_option(n,args[3])
	if not board:
		quit(1)
		return
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
	var slots := []
	for value in job.slots: slots.append(int(value))
	if job.has("variant"):
		var next := Joint.mosaic(board,job.variant)
		if not Goals.assess_map(goal,job.variant).fits:
			print("reject variant")
			await finish(2)
			return
		next.campaign_layouts = board.campaign_layouts.duplicate(true)
		board = next
		var checked := []
		for entry in board.campaign_layouts:
			if not layers.validate(board,goal,entry,checked):
				print("reject variant")
				await finish(2)
				return
			checked.append(entry)
	if job.has("fix"):
		for slot in slots:
			if not job.fix.has(str(slot)): continue
			if args[2]=="branch":
				board.campaign_layouts[slot] = await branch_search(board,slot,job.fix[str(slot)])
				continue
			board.campaign_layouts[slot] = await correct(board,slot,job.fix[str(slot)],int(job.get("round",0)))
		if not await test_card(board,false,slots):
			quit(1)
			return
	report_card(board)
	await adaptive(board,slots)
	print("PASS ",n," ",id)
	await finish(0)
