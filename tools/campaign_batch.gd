extends "res://tools/measure_strategies.gd"

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")
const ROUNDS := {"quick": [5,11000,[27]], "main": [20,12000,INTERVALS],
	"final": [50,13000,[18,22,24,32,38]]}


# Таймер кампании уже установлен самой сценой.
func enable_timer(game: Game, _id: int) -> void:
	assert((game.time_label != null) == (Level.time_limit_for(game.level.index)>0))


func inventory() -> void:
	var packs := Packs.new()
	var palette := {}
	for color in Level.COLORS: palette[color] = Level.COLORS[color].to_html(false)
	print("palette ",JSON.stringify(palette))
	var plans := Goals.Schedule.generate()
	for n in range(1,Level.count()+1):
		var board := packs.open_playable(n)
		assert(board!=null)
		var data: Dictionary = packs._maps[n]
		var art := Goals.assess_map(Goals.profile(plans[n-1]),data.map)
		print("card ",JSON.stringify({"level":n,"name":board.name,"map":data.map,
			"layouts":board.campaign_layouts,"columns":board.column_count,"stage":Level.Campaign.describe(n),
			"goal":Goals.profile(plans[n-1]),"signature":packs.signature(n),"fits":art.fits,
			"mechanics":data.keys().filter(func(k): return k not in ["name","columns","map"])}))


func restore_numbers(item: Variant) -> Variant:
	if item is Dictionary:
		for key in item: item[key] = restore_numbers(item[key])
	elif item is Array:
		for i in item.size(): item[i] = restore_numbers(item[i])
	elif item is float and item==floor(item):
		return int(item)
	return item


func sample(job: Dictionary,mode: String) -> void:
	var n := int(job.level)
	var packs := Packs.new()
	var board := packs.open_playable(n)
	assert(board!=null and packs.signature(n)==job.signature)
	if job.map!=packs._maps[n].map:
		var data: Dictionary = packs._maps[n].duplicate(true)
		data.map = job.map
		board = Packs.new(func(_first): return {n:data}).open(n)
		if not board:
			print("rejected geometry")
			return
	var layouts: Array = restore_numbers(job.layouts)
	assert(layouts.size()==Level.Campaign.describe(n).variants)
	board.campaign_layouts = layouts
	board.cache_lane_fronts()
	var builder := Builder.new()
	var edge_colors := Balance.Builder.Access.targets(board)
	for slot in layouts.size():
		var entry: Dictionary = layouts[slot]
		var cols: Array[Array] = []
		cols.assign(entry.columns)
		if not Level.valid_pipes(cols) or not board.valid_locks(cols):
			print("rejected locks")
			return
		var proof := int(entry.proof)
		if not builder.solved(board,cols,proof):
			proof = -1
			for i in 4:
				if builder.solved(board,cols,i):
					proof = i
					break
		if proof<0:
			print("rejected proof")
			return
		var depth := 999
		var ammo := {}
		for col in cols:
			for j in col.size():
				var gun: Dictionary = col[j]
				ammo[gun.color] = ammo.get(gun.color,0)+gun.ammo
				if edge_colors.has(gun.color): depth = mini(depth,j+1)
		print("checked ",JSON.stringify([slot,proof,ammo==Balance.Builder.demand(board),depth]))
	if mode=="proof": return
	if mode == "no_plan":
		# Входной пакет проходит ту же проверку решения и зарядов, что и пять основных стратегий.
		for index in job.slots:
			var slot := int(index)
			for pace in job.intervals:
				var interval := int(pace)
				assert(interval > 0)
				for strategy in ["random", "reserve5", "sight", "first_edge"]:
					# Выбор первой подходящей детерминирован. Не считаем копии за независимые старты.
					var seeds := 1 if strategy == "first_edge" else int(job.repeats)
					for i in seeds:
						var seed_id := int(job.seed) + i
						var result := await match_scene(board, slot, strategy, seed_id, interval)
						print("run ", JSON.stringify([slot, strategy, interval, seed_id, result.outcome, result.frames, result.launches]))
		return
	var spec: Array = ROUNDS[mode]
	for slot in layouts.size():
		if not job.slots.has(float(slot)): continue
		for tempo in spec[2]:
			var game := await start_match(board,n,slot,spec[1]+tempo)
			var result := await measure_loaded(game,n,tempo)
			var row := result if result else last_outcome
			assert(row.has("outcome"))
			print("run ",JSON.stringify([slot,"plan",tempo,row.outcome,row.get("raw"),row.get("seconds_left")]))
		for i in spec[0]:
			for strategy in ["reserve5","break5","mixed","random"]:
				var attempt := await match_scene(board,slot,strategy,spec[1]+i,Spam.TAP_FRAMES)
				print("run ",JSON.stringify([slot,strategy,i,attempt.outcome,attempt.frames,attempt.escapes]))


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if args[0]=="inventory":
		inventory()
	else:
		var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		await sample(job,args[0])
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	if current_scene: unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",args[0])
	quit()
