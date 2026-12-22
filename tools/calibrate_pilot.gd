extends "res://tools/pilot.gd"

# Независимые от подбора и основных замеров старты. Не входят в расчёт D.
const EXTRA := [21,26,29,34,39]
const EXTRA_SEED := 7600


func original(row: Dictionary) -> Level:
	if row.level == Trials.STAGE:
		var board := reference()
		goal = Goals.profile(row)
		seconds = Trials.CARDS[id].seconds
		return board
	return await prepare(row,false)


func holdout(board: Level, slots := [0,1,2,3]) -> void:
	for slot in slots:
		for i in EXTRA.size():
			var run := await planned(board,slot,EXTRA_SEED+i,EXTRA[i])
			print("extra ",JSON.stringify(run))
			if EXTRA[i] == 26:
				# По одной первой ошибке в каждой трети для подтверждённого маршрута.
				if run.outcome == "clear":
					for event in run.choices:
						var attempt := await planned(board,slot,EXTRA_SEED+i,EXTRA[i],event)
						print("mistake ",JSON.stringify(attempt))
			var spam := await match_scene(board,slot,"reserve5",EXTRA_SEED+i,Spam.TAP_FRAMES)
			print("extra ",JSON.stringify(spam))


func map_rows(board: Level) -> Array:
	var rows := []
	for y in board.size:
		var line := ""
		for x in board.size:
			var key := board.get_cell(x,y)
			line += "." if key.is_empty() else key
		rows.append(line)
	return rows


# Вторая версия силуэта. Отделяем часть внутренней полосы от цвета рамки,
# сохраняя край, пустоты, детали и достаточный остаток для каждой пушки.
func inner_layer(board: Level) -> Array:
	var rows := map_rows(board)
	var depths := Layers.Templates.Regions.peel(rows)
	var counts: Dictionary = Goals.Art.measure(rows).counts
	var visible := Balance.Builder.Access.targets(board)
	var accents := {"B":"VT","V":"BP","T":"BD","O":"YR","Y":"OW","R":"MO","M":"RS",
		"S":"MP","G":"HD","D":"HT","H":"DG","P":"VS","W":"TB","N":"VP"}
	var best := []
	var most := 0
	for key in visible:
		for accent in accents[key]:
			if not counts.has(accent) and counts.size() >= goal.colors_max: continue
			for from in [2,3,4]:
				var cells := []
				for p in depths:
					if depths[p] >= from and depths[p] < from+2 and rows[p.y][p.x] == key:
						cells.append(p)
				if cells.size() < Level.MIN_AMMO or counts[key]-cells.size() < Level.MIN_AMMO:
					continue
				var merit := cells.size() + (0 if counts.has(accent) else 25)
				if merit <= most: continue
				var candidate := rows.duplicate()
				for p in cells: candidate[p.y][p.x] = accent
				if Goals.assess_map(goal,candidate).fits:
					best = candidate
					most = merit
	return best


func sample_route(board: Level, slot: int, entry: Dictionary, tempo: int) -> Dictionary:
	var game := await start_match(board,id,slot,4200,entry)
	var result := await measure_loaded(game,goal.level,tempo)
	if result.is_empty():
		assert(not last_outcome.is_empty() and last_outcome.outcome != "clear")
		return {}
	return {"d":Model.normalize(result.raw,Balance.X31,Balance.X26),"frames":result.frames}


func quick_check(board: Level, entry: Dictionary, slot: int, step: int) -> Dictionary:
	var quick := []
	for i in 6:
		quick.append(Layers.probe(board,entry.columns,3200+i))
	return {"origin":slot,"entry":entry,"step":step,"rate":quick.count("clear")/6.0,
		"buried":quick.count("buried")}


func screen(board: Level, row: Dictionary, design: int, slot: int, opening: Dictionary) -> Array:
	var pool := []
	var seen := []
	var first := 200 if id == 0 else 0
	for step in range(-1,30):
		var entry: Dictionary
		if step < 0:
			if design != 0: continue
			entry = board.campaign_layouts[slot].duplicate(true)
		else:
			var n := 12+step+design*32+first
			entry = layers.candidate(board,row,goal,opening,slot,n)
		if entry.is_empty() or not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var trial := await sample_route(board,slot,entry,27)
		if trial.is_empty(): continue
		trial.merge(quick_check(board,entry,slot,step))
		trial.cost = absf(trial.d-goal.d_target) + 22*Phases.deviation(goal,trial.rate) + 3*trial.buried
		trial.cost += 0.8*absi(Layers.useful_front(board,entry.columns)-Layers.TARGET[goal.tier][2])
		pool.append(trial)
		if pool.size() >= 5: break
	pool.sort_custom(func(a,b): return a.cost < b.cost)
	return pool


# Собираем серии из одного реального пути. На границах серий оставляем
# часть следующего слоя в соседних колонках. Глубину и маски не меняем.
func chains(board: Level, row: Dictionary, slot: int, first_layers: Dictionary) -> Array:
	var pool := []
	var seen := []
	var source: Dictionary = board.campaign_layouts[slot]
	for step in 24:
		var key: int = row.level*100000 + id*10000 + slot*100 + step
		var entry: Dictionary
		if step%3 == 0:
			entry = Layers.arrange_chain(board,source,key)
		else:
			entry = layers.layout(board,row,goal,slot,90+step)
			if entry.is_empty(): continue
			var start: int = entry.depth-1
			var path := Layers.sequence(board,entry.columns,entry.depth,random_for(key)).duplicate(true)
			var lanes := range(entry.columns.size())
			var offset := step%lanes.size()
			lanes = lanes.slice(offset) + lanes.slice(0,offset)
			var cursor := 0
			for c in lanes:
				var lane: Array = entry.columns[c]
				for i in range(start,lane.size()):
					lane[i].color = path[cursor].color
					lane[i].ammo = path[cursor].ammo
					cursor += 1
			if step%2 == 0:
				Layers.stagger(entry,first_layers,key)
		if not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var trial := quick_check(board,entry,slot,step+1000)
		trial.cost = 40*Phases.deviation(goal,trial.rate)+3*trial.buried
		pool.append(trial)
	pool.sort_custom(func(a,b): return a.cost < b.cost)
	return pool


func random_for(key: int) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = key
	return random


func opening_depths(rows: Array) -> Dictionary:
	var opening := {}
	var depths := Layers.Templates.Regions.peel(rows)
	for p in depths:
		var key: String = rows[p.y][p.x]
		if not opening.has(key): opening[key] = depths[p]
	return opening


func train(source: Level, row: Dictionary, long_runs: bool) -> void:
	seconds = 0
	for design in (1 if long_runs else 2):
		var board := source
		var rows := []
		if design == 1:
			rows = inner_layer(source)
			if not rows: continue
			board = Joint.mosaic(source,rows)
		else:
			rows = map_rows(board)
		var opening := opening_depths(rows)
		print("design ",JSON.stringify([design,rows]))
		for slot in 4:
			var pool := chains(board,row,slot,opening) if long_runs else await screen(board,row,design,slot,opening)
			var done := 0
			for item in pool:
				if long_runs:
					var trial := await sample_route(board,slot,item.entry,27)
					if not trial: continue
					item.merge(trial)
				var slow := await sample_route(board,slot,item.entry,37)
				if slow.is_empty(): continue
				item.slow = slow
				# При подборе проверяем другие старты. Таймер выставляется после выбора.
				var probe_board := Joint.mosaic(board,rows)
				probe_board.campaign_layouts = [item.entry,item.entry,item.entry,item.entry]
				var probes := []
				for k in 4:
					var test := await match_scene(probe_board,slot,"reserve5",4300+k,Spam.TAP_FRAMES)
					probes.append([test.outcome,test.frames,test.outcome == "limit" and not test.active_useful and not test.front_useful])
				item.probes = probes
				item.design = design
				print("option ",JSON.stringify(item))
				done += 1
				if done >= 2: break
			print("screen ",design," ",slot," ",pool.size()," ",done)


# Повторное чтение только собственных журналов подбора. JSON хранит числа как float.
func recovery_checks(source: Level, path: String) -> void:
	var file := FileAccess.open(path,FileAccess.READ)
	var board: Level
	var count := 0
	seconds = 0
	var complete := false
	while file and not file.eof_reached():
		var line := file.get_line()
		if line.begins_with("design "):
			var design: Array = JSON.parse_string(line.substr(7))
			board = Joint.mosaic(source,design[1])
		elif line.begins_with("option "):
			var item: Dictionary = JSON.parse_string(line.substr(7))
			var entry: Dictionary = item.entry
			entry.depth = int(entry.depth)
			for col in entry.columns:
				for gun in col: gun.ammo = int(gun.ammo)
			assert(tuner.validate(board,goal,entry,[]))
			board.campaign_layouts = [entry,entry,entry,entry]
			var slot := int(item.origin)
			var fast := await planned(board,slot,4201,24)
			var result := {"option":count,"fast":fast.outcome,"frames":fast.frames,
				"windows":fast.windows,"recovered":null,"phase":null}
			if fast.outcome == "clear" and fast.choices:
				# Проверяем последнюю треть с доступной ошибкой. Профиль остальных
				# третей проверяется на независимых стартах после фиксации.
				var event: Dictionary = fast.choices.back()
				var mistake_run := await planned(board,slot,4201,24,event)
				result.recovered = mistake_run.outcome == "clear"
				result.phase = event.phase
			print("recovery ",JSON.stringify(result))
			count += 1
		elif line == "PASS %d %d" % [goal.level,id]:
			complete = true
	assert(complete and count > 0)


# Для проверки запасных очередей используем неизменные номера слотов,
# таймер и мозаики. Путь задаётся явно, в игру эти файлы не загружаются.
func reserve_test(board: Level, path: String) -> bool:
	var backup: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var slots := []
	for key in backup:
		var slot := int(key)
		var entry: Dictionary = backup[key]
		if entry.has("candidate"):
			var depths := opening_depths(map_rows(board))
			entry = layers.candidate(board,profile_for(goal.level),goal,depths,slot,int(entry.candidate))
			if entry.is_empty(): return false
		for col in entry.columns:
			for gun in col: gun.ammo = int(gun.ammo)
		entry.depth = int(entry.depth)
		var prior := board.campaign_layouts.duplicate()
		prior.remove_at(slot)
		if not layers.validate(board,goal,entry,prior): return false
		board.campaign_layouts[slot] = entry
		slots.append(slot)
	report_card(board)
	return await test_card(board,false,slots)


# Прогон выбранного набора до его подключения к настройкам.
func load_option(n: int, path: String) -> Level:
	var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if card.get("layouts",[]).size() != 4 or not Goals.assess_map(goal,card.map).fits:
		return null
	var board := Joint.mosaic(Trials.make_level(id,n),card.map)
	if board.name != card.name or board.column_count != goal.columns: return null
	seconds = int(card.seconds)
	for entry in card.layouts:
		for col in entry.columns:
			for gun in col: gun.ammo = int(gun.ammo)
		entry.depth = int(entry.depth)
		if not layers.validate(board,goal,entry,board.campaign_layouts):
			return null
		board.campaign_layouts.append(entry)
	return board


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [3,4] or not args[0].is_valid_int() or int(args[0]) not in POINTS \
			or not args[1].is_valid_int() or int(args[1]) not in range(5) \
			or args[2] not in ["before","after","test","train","chains","audit","backup","option"] \
			or (args[2] in ["audit","backup","option"]) != (args.size() == 4):
		push_error("calibrate_pilot.gd -- <номер> <0..4> <train|chains|audit|backup|option|before|test|after> [файл]")
		quit(1)
		return
	var n := int(args[0])
	id = int(args[1])
	Progress.test_config = ConfigFile.new()
	var row := profile_for(n)
	goal = Goals.profile(row)
	var board: Level
	if args[2] in ["before","train","chains","audit","backup"]:
		board = await original(row)
	elif args[2] == "option":
		board = load_option(n,args[3])
	else:
		board = Trials.make_level(id,n)
		seconds = Trials.card_for(id,n).seconds
	if not board:
		quit(1)
		return
	if args[2] != "backup":
		report_card(board)
	if args[2] == "backup":
		if not await reserve_test(board,args[3]):
			quit(1)
			return
	elif args[2] == "audit":
		await recovery_checks(board,args[3])
	elif args[2] in ["train","chains"]:
		await train(board,row,args[2] == "chains")
	elif args[2] in ["test","option"]:
		if not await test_card(board,false):
			quit(1)
			return
	else:
		await holdout(board)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",n," ",id)
	quit()
