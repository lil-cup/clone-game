extends "res://tools/batch_pilot.gd"

const Access = preload("res://tools/block_access.gd")
var search_bias := 0.0
const MOMENTS := {"E":1,"M":2,"H":3,"V":4,"T":2}


# Маршрут по рисунку без ограничений очереди. После каждого запуска
# пересчитываем уникальные цели с четырёх сторон. Прогноз не участвует в игре.
func trace_art(board: Level, entry: Dictionary, key: int) -> Array:
	var sim_board := board.copy_board()
	sim_board.cache_lane_fronts()
	var path := Layers.sequence(board,entry.columns,1,random_for(key))
	var history := []
	var total := board.blocks_left()
	for gun in path:
		var edge := Access.targets(sim_board)
		var progress := 1.0-float(sim_board.blocks_left())/total
		var used := sim_board.simulate_laps(gun.color,gun.ammo)
		if used:
			history.append({"color":gun.color,"edge":edge,"progress":progress})
	return history


# Отмечаем, после каких запусков цель становится выгоднее. Считаем
# отдачу относительно конкретного заряда, а не только наличие цвета.
func gain(history: Array, at: int, gun: Dictionary) -> float:
	var now := mini(gun.ammo,history[at].edge.get(gun.color,0))
	var best := 0.0
	for j in range(at+1,mini(history.size(),at+4)):
		var later := mini(gun.ammo,history[j].edge.get(gun.color,0))
		best = maxf(best,float(later-now)/gun.ammo * (1.0-0.1*(j-at-1)))
	return best


func schedule_guns(source: Dictionary, history: Array, key: int) -> Dictionary:
	var entry := source.duplicate(true)
	var random := random_for(key)
	var cols: Array = entry.columns
	var moments: int = MOMENTS[goal.tier]+(key%2)
	var edits := []
	for phase in moments:
		var center := (phase+random.randf_range(0.18,0.70))/moments
		var at := history.find_custom(func(h): return h.progress >= center)
		if at < 0 or at+1 >= history.size(): continue
		var first := random.randi_range(0,cols.size()-1)
		for offset in cols.size():
			var lane := (first+offset)%cols.size()
			var col: Array = cols[lane]
			var pos := maxi(entry.depth,floori(col.size()*center))
			if pos >= col.size()-1 or col[pos].hide: continue
			var winner := -1
			var best := 0.12
			# Одна колонка даёт раннюю цель, соседние предлагают отложенные.
			var useful := offset == 0 or (id == 0 and offset == 1)
			for j in range(pos+1,col.size()):
				var gun: Dictionary = col[j]
				if gun.color == col[pos].color: continue
				var now := minf(1.0,float(history[at].edge.get(gun.color,0))/gun.ammo)
				var delayed := gain(history,at,gun)
				var score := now if useful else delayed*(1.0-now)
				if score > best:
					best = score
					winner = j
			if winner < 0: continue
			for field in ["color","ammo"]:
				var old: Variant = col[pos][field]
				col[pos][field] = col[winner][field]
				col[winner][field] = old
			edits.append([phase,lane,pos,winner,history[at].color,col[pos].color,best])
	if edits.is_empty(): return {}
	return {"entry":entry,"edits":edits}


# Отдельные пики в десяти участках прохождения. Плато считается один раз.
func peaks(profile: Array) -> int:
	var count := 0
	var last := -2
	for k in profile.size():
		var left: float = profile[k-1] if k else 0.0
		var right: float = profile[k+1] if k+1 < profile.size() else 0.0
		if profile[k] >= left and profile[k] > right and profile[k] >= 0.8*Model.mean(profile) and k-last >= 2:
			count += 1
			last = k
	return count


func search_slot(board: Level, row: Dictionary, slot: int, batch: int) -> Dictionary:
	var source: Dictionary = board.campaign_layouts[slot]
	var key: int = goal.level*100000 + id*10000 + slot*1000 + batch*100
	var opening := opening_depths(map_rows(board))
	var seen := board.campaign_layouts.duplicate(true)
	var options := []
	for k in 40:
		var base := source
		if k%3 != 0:
			var step := (k+batch*29)%100 + (200 if id == 0 else 0)
			base = layers.candidate(board,row,goal,opening,slot,step)
		if not base: continue
		var trace := trace_art(board,base,key+k)
		var option := schedule_guns(base,trace,key+k)
		if not option or not layers.validate(board,goal,option.entry,seen): continue
		seen.append(option.entry)
		var game := await start_match(board,id,slot,4500,option.entry)
		var result := await measure_loaded(game,goal.level,27)
		if not result: continue
		var probe := quick_check(board,option.entry,slot,k)
		var d := Model.normalize(result.raw,Balance.X31,Balance.X26)
		var count := peaks(result.profile)
		var penalty := maxi(0,MOMENTS[goal.tier]-count)
		var aim: float = goal.d_target
		if batch in [4,5]:
			aim = clampf(aim+search_bias,0.0,100.0)
		if batch == 2:
			aim = clampf(aim+[-12,10,16,15,0][id],0.0,100.0)
		if batch == 3:
			# Страховка от случайного попадания в D на одном темпе.
			var second := await sample_route(board,slot,option.entry,33)
			if not second: continue
			d = 0.5*(d+second.d)
			var direction := -1 if id == 0 or (id == 4 and goal.level != 1500) else 1
			aim = clampf(aim+direction*14,0.0,100.0)
		var cost: float = absf(d-aim) + 35*Phases.deviation(goal,probe.rate) + 4*probe.buried + 3*penalty
		option.merge({"cost":cost,"k":k,"d":d,"peaks":count,"rate":probe.rate})
		options.append(option)
		if options.size() >= (8 if batch in [2,4] else 5): break
	options.sort_custom(func(a,b): return a.cost < b.cost)
	for option in options:
		if not await sample_route(board,slot,option.entry,37): continue
		var entry: Dictionary = option.entry
		option.erase("entry")
		print("choice ",slot," ",JSON.stringify(option))
		return entry
	print("keep ",slot)
	return source


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or int(args[0]) not in POINTS or int(args[1]) not in range(5):
		quit(1)
		return
	var n := int(args[0])
	id = int(args[1])
	var row := profile_for(n)
	goal = Goals.profile(row)
	var board := load_option(n,args[3])
	if not board:
		quit(1)
		return
	if args[2].begins_with("pick"):
		var batch := int(args[2].substr(4))
		var input: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
		search_bias = float(input.get("bias",0.0))
		if input.has("variant"):
			var next := Joint.mosaic(board,input.variant)
			if not Goals.assess_map(goal,input.variant).fits:
				quit(1)
				return
			next.campaign_layouts = board.campaign_layouts.duplicate(true)
			board = next
		var slots := []
		for slot in 4:
			if input.has("slots") and not input.slots.has(float(slot)): continue
			slots.append(slot)
			board.campaign_layouts[slot] = await search_slot(board,row,slot,batch)
		var checked := []
		for entry in board.campaign_layouts:
			if not layers.validate(board,goal,entry,checked):
				print("reject variant")
				await finish(2)
				return
			checked.append(entry)
		report_card(board)
		if not await test_card(board,false,slots):
			quit(1)
			return
	elif args[2] == "confirm":
		report_card(board)
		await holdout(board)
	else:
		quit(1)
		return
	print("PASS ",n," ",id)
	await finish(0)
