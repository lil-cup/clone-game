extends "res://tools/adaptive_pilot.gd"

const FRESH := [18,22,24,32,38]


func fresh(board: Level,slots: Array) -> void:
	for slot in slots:
		for i in 10:
			for mode in ["reserve5","break5"]:
				var attempt := await match_scene(board,slot,mode,9400+i,Spam.TAP_FRAMES)
				print("fresh ",JSON.stringify(attempt))
			if i < FRESH.size():
				var path := await planned(board,slot,9400+i,FRESH[i])
				print("fresh ",JSON.stringify(path))


# Четыре интервала с выявленными сбоями. Для новых стартов отведены
# другие интервалы и семена. Проверка не меняет правила игрового запаса.
const CHECK := [26,29,39,28]


# Сохраняем глубину и маски. Оставляем один видимый полезный запуск,
# в двух других колонках откладываем доступные цвета на несколько ходов.
func opening(board: Level,source: Dictionary,key: int) -> Dictionary:
	var entry := source.duplicate(true)
	var edge := Access.targets(board)
	var random := random_for(key)
	var lane := random.randi_range(0,entry.columns.size()-1)
	for i in entry.columns.size():
		var col: Array = entry.columns[i]
		var start: int = entry.depth-1
		for pos in range(start,mini(col.size(),start+random.randi_range(2,5))):
			var useful: bool = i==lane and pos<start+2
			var pool := []
			for j in range(pos,col.size()):
				var gun: Dictionary = col[j]
				if edge.has(gun.color)!=useful: continue
				if useful and edge[gun.color]<gun.ammo*Model.GOOD_FRACTION: continue
				pool.append(j)
			if not pool: continue
			var j: int = pool[random.randi_range(0,pool.size()-1)]
			for field in ["color","ammo"]:
				var old: Variant = col[pos][field]
				col[pos][field] = col[j][field]
				col[j][field] = old
	return entry


func tune(board: Level,slot: int,round_id: int,repair: bool) -> Dictionary:
	var source: Dictionary = board.campaign_layouts[slot]
	var key: int = 17000000+goal.level*10000+id*1000+slot*100+round_id*20
	var seen := board.campaign_layouts.duplicate(true)
	var pool := []
	for i in 16:
		var entry: Dictionary
		if round_id>=8:
			entry = opening(board,source,key+i)
		elif repair:
			entry = redistribute(source,key+i) if i%2==0 else offset_pairs(source,key+i)
		else:
			entry = Layers.cluster(board,source,key+i) if i%2==0 else Layers.arrange_chain(board,source,key+i)
		if not entry or not layers.validate(board,goal,entry,seen): continue
		seen.append(entry)
		var quick := quick_check(board,entry,slot,i)
		pool.append({"entry":entry,"cost":quick.rate+quick.buried})
	pool.sort_custom(func(a,b): return a.cost<b.cost)
	var winner := {}
	var count := 0
	for option in pool:
		var entry: Dictionary = option.entry
		var estimates := []
		for tempo in CHECK:
			var route := await sample_route(board,slot,entry,tempo)
			if not route: break
			estimates.append(route.d)
		if estimates.size()!=CHECK.size(): continue
		board.campaign_layouts[slot] = entry
		var wins := 0
		for i in 4:
			var test := await match_scene(board,slot,"break5",9100+i,Spam.TAP_FRAMES)
			wins += int(test.outcome=="clear")
		var cost: float = absf(Model.mean(estimates)-goal.d_target)+wins*(3 if repair else 14)+option.cost*8
		if not winner or cost<winner.cost: winner = {"entry":entry,"cost":cost}
		count += 1
		if count>=3 or cost<3: break
	board.campaign_layouts[slot] = source
	return winner.get("entry",source)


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
	if job.has("round"):
		for slot in slots:
			board.campaign_layouts[slot] = await tune(board,slot,int(job.round),job.repair)
		var checked := []
		for entry in board.campaign_layouts:
			if not layers.validate(board,goal,entry,checked):
				print("reject variant")
				await finish(2)
				return
			checked.append(entry)
		report_card(board)
		if not await test_card(board,false,slots):
			await finish(1)
			return
		await adaptive(board,slots)
	else:
		report_card(board)
		await fresh(board,slots)
	print("PASS ",n," ",id)
	await finish(0)
