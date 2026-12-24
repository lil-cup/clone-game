extends "res://tools/decision_pilot.gd"

# Эксперимент только в тестовой сцене. Второй ошибочный запуск должен
# быть следующим запуском после первого, иначе отмечаем пропуск.
var double_try := false
var second_sent := false


func decide(game: Game, occupied: int, mode: String, branch: int) -> void:
	if double_try and not fork.is_empty() and launches == fork.move+1 and not second_sent:
		var targets := Access.targets(game.level)
		for col in game.columns:
			if col and not targets.has(col[0].color) and Spam.can_launch(game,col[0],game.belt_limit-game.on_belt_count()):
				second_sent = true
				game.send_to_belt(col[0])
				return
	super.decide(game,occupied,mode,branch)


func audit(board: Level) -> void:
	for slot in 4:
		for seed_id in range(8700,8703):
			for mode in ["reserve5","break5"]:
				var result := await match_scene(board,slot,mode,seed_id,Spam.TAP_FRAMES)
				print("audit ",JSON.stringify(result))
		var normal := await planned(board,slot,8750,28)
		print("audit ",JSON.stringify(normal))
		if normal.outcome == "clear" and normal.choices:
			var first: Dictionary = normal.choices[0]
			var single := await planned(board,slot,8750,28,first)
			print("audit ",JSON.stringify(single))
			second_sent = false
			double_try = true
			var twice := await planned(board,slot,8750,28,first)
			double_try = false
			twice.mode = "double" if second_sent else "skipped"
			print("audit ",JSON.stringify(twice))


# Сохраняем число, глубину и маски пушек. Берём начало из той же
# группы глубины, меняем порядок пар зарядов в нескольких колонках.
func offset_pairs(source: Dictionary, key: int) -> Dictionary:
	var random := random_for(key)
	var entry := source.duplicate(true)
	for col in entry.columns:
		if col.size() <= entry.depth+1: continue
		var first := random.randi_range(entry.depth,col.size()-2)
		var second := random.randi_range(first+1,col.size()-1)
		for field in ["color","ammo"]:
			var old: Variant = col[first][field]
			col[first][field] = col[second][field]
			col[second][field] = old
	return entry


func candidates(board: Level, slot: int, round_id: int) -> Array:
	var pool := []
	var seen := board.campaign_layouts.duplicate()
	var original: Dictionary = seen[slot]
	var opening := opening_depths(map_rows(board))
	var row := profile_for(goal.level)
	var donors := seen.filter(func(x): return x.depth == original.depth)
	for k in 28:
		var step := k+round_id*30
		var key: int = goal.level*100000 + id*10000 + slot*1000 + 500 + step
		var donor: Dictionary = donors[(k/4+slot+round_id)%donors.size()]
		var entry: Dictionary
		match k%4:
			0: entry = offset_pairs(donor,key)
			1: entry = Layers.arrange_chain(board,donor,key)
			2: entry = layers.candidate(board,row,goal,opening,slot,(step+13)%100)
			3: entry = Layers.cluster(board,original,key)
		if not entry or not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var item := quick_check(board,entry,slot,step)
		item.cost = Phases.deviation(goal,item.rate)+0.4*item.buried
		pool.append(item)
	pool.sort_custom(func(a,b): return a.cost < b.cost if a.cost != b.cost else a.step < b.step)
	return pool


# Одинаковая пробная ошибка и две проверки темпа для старой и новой очереди.
# Старты не пересекаются с основными и дополнительными сериями.
func resilience(board: Level, slot: int) -> Dictionary:
	var check := {"slot":slot,"failures":0,"errors":0,"recovered":0,"full":0}
	for tempo in [21,34]:
		var path := await planned(board,slot,4810,tempo)
		if path.outcome != "clear":
			check.failures += 1
			continue
		check.full += int(path.peak >= Level.SLOTS)
		if path.choices:
			var event: Dictionary = path.choices[0] if tempo == 21 else path.choices.back()
			var recovery := await planned(board,slot,4810,tempo,event)
			check.errors += 1
			check.recovered += int(recovery.outcome == "clear")
	return check


func tune_slot(board: Level, slot: int, round_id: int) -> Dictionary:
	var prior: Dictionary = board.campaign_layouts[slot]
	var base := await resilience(board,slot)
	print("prior ",JSON.stringify(base))
	var winner := {}
	var count := 0
	for item in candidates(board,slot,round_id).slice(0,10):
		var route := await sample_route(board,slot,item.entry,27)
		if not route: continue
		board.campaign_layouts[slot] = item.entry
		var stat := await resilience(board,slot)
		if stat.failures: continue
		var wins := 0
		var blocked := 0
		var long_cycle := 0
		for i in 3:
			var test := await match_scene(board,slot,"reserve5",4820+i,Spam.TAP_FRAMES)
			wins += int(test.outcome == "clear")
			if test.outcome == "limit":
				blocked += int(not test.active_useful and not test.front_useful)
				long_cycle += int(test.no_new >= FPS*30 and test.tail >= FPS*30)
		var cost := absf(route.d-goal.d_target)+40*Phases.deviation(goal,wins/3.0)
		cost += 18*blocked+2*long_cycle+10*(stat.errors-stat.recovered)+stat.full
		if not winner or cost < winner.cost:
			stat.merge({"cost":cost,"wins":wins,"blocked":blocked,"step":item.step})
			winner = {"entry":item.entry,"cost":cost,"stat":stat}
		count += 1
		if count == 3 or cost <= 5: break
	board.campaign_layouts[slot] = prior
	print("proposed ",JSON.stringify(winner.get("stat",base)))
	return winner.get("entry",prior)


func propose(board: Level, job: Dictionary, round_id: int) -> bool:
	var original := board.campaign_layouts.duplicate()
	var selected := original.duplicate()
	var slots := []
	for value in job.slots:
		var slot := int(value)
		selected[slot] = await tune_slot(board,slot,round_id)
		slots.append(slot)
	var checked := []
	for slot in 4:
		if not layers.validate(board,goal,selected[slot],checked):
			selected[slot] = original[slot]
			if not layers.validate(board,goal,selected[slot],checked): return false
		checked.append(selected[slot])
	board.campaign_layouts = selected
	report_card(board)
	return await test_card(board,false,slots)


# Если на одном из темпов переполняется запас, пробуем освободить
# место раньше. Снимаем несколько патронов с первой пушки данного
# цвета и передаём более поздней. Маски и полный боезапас сохраняются.
func redistribute(source: Dictionary, key: int) -> Dictionary:
	var random := random_for(key)
	var entry := source.duplicate(true)
	var cols: Array = entry.columns
	var changed := 0
	for k in 50:
		var col: Array = cols[random.randi_range(0,cols.size()-1)]
		var index := random.randi_range(0,col.size()/2)
		var early: Dictionary = col[index]
		if early.ammo <= Level.MIN_AMMO: continue
		var later := []
		for other in cols:
			for j in range(index+1,other.size()):
				if other[j].color == early.color: later.append(other[j])
		if not later: continue
		var next: Dictionary = later[random.randi_range(0,later.size()-1)]
		var transfer := mini(early.ammo-Level.MIN_AMMO,random.randi_range(1,5))
		early.ammo -= transfer
		next.ammo += transfer
		changed += 1
		if changed >= 1+key%3: return entry
	return entry if changed else {}


func retest(board: Level, slot: int, batch: int) -> bool:
	var original: Dictionary = board.campaign_layouts[slot]
	var others := board.campaign_layouts.duplicate()
	others.remove_at(slot)
	var old := await resilience(board,slot)
	print("prior ",JSON.stringify(old))
	var best := {}
	for k in 20:
		var key: int = goal.level*100000 + id*10000 + slot*1000 + batch*20 + k
		var entry := redistribute(original,key)
		if not entry or not layers.validate(board,goal,entry,others): continue
		board.campaign_layouts[slot] = entry
		var stat := await resilience(board,slot)
		if stat.failures or stat.recovered < stat.errors: continue
		var proof := await sample_route(board,slot,entry,27)
		if not proof: continue
		best = stat
		break
	if not best:
		board.campaign_layouts[slot] = original
		best = old
	print("proposed ",JSON.stringify(best))
	report_card(board)
	return await test_card(board,false,[slot])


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
	if args[2] == "probe":
		var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
		for item in job.pool:
			var slot := int(item.slot)
			var original: Dictionary = board.campaign_layouts[slot]
			for col in item.entry.columns:
				for gun in col: gun.ammo = int(gun.ammo)
			item.entry.depth = int(item.entry.depth)
			board.campaign_layouts[slot] = item.entry
			var stat := await resilience(board,slot)
			print("probe ",JSON.stringify([item.token,stat]))
			board.campaign_layouts[slot] = original
	elif args[2] in ["tune0","tune1","tune2"]:
		var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
		if not await propose(board,job,int(args[2].right(1))):
			await finish(1)
			return
	elif args[2].begins_with("adjust"):
		var request: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
		if not await retest(board,int(request.slots[0]),int(args[2].right(1))):
			await finish(1)
			return
	elif args[2] == "audit":
		report_card(board)
		await audit(board)
	elif args[2] == "confirm":
		report_card(board)
		await holdout(board)
		await audit(board)
	else:
		quit(1)
		return
	print("PASS ",n," ",id)
	await finish(0)
