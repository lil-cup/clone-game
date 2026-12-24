extends "res://tools/campaign_batch.gd"

# На уроках оставляем первый ряд. У скрытых пушек сохраняем позиции.
func change(source: Dictionary,n: int,key: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = key
	var entry := source.duplicate(true)
	var guns := []
	for col in entry.columns:
		for j in range(1 if n in [5,8] or (key%3==0 and key%1000<600) else 0,col.size()):
			guns.append(col[j])
	for i in range(1+key%guns.size()):
		var a: Dictionary = guns[random.randi_range(0,guns.size()-1)]
		var b: Dictionary = guns[random.randi_range(0,guns.size()-1)]
		if a.color==b.color: continue
		for field in ["color","ammo"]:
			var v: Variant = a[field]
			a[field]=b[field]
			b[field]=v
	if key%2:
		for a in guns:
			if a.ammo<15: continue
			for b in guns:
				if a.color==b.color and b.ammo<=29 and not is_same(a,b):
					a.ammo-=5
					b.ammo+=5
					break
	# На пчёлке все цвета открыты. Проверяем и серии одного цвета.
	if n==7 and key%1000>=600:
		var color: String = ["Y","N","T"][key%3]
		for col in entry.columns:
			if col[0].color==color: continue
			for other in entry.columns:
				for j in range(1,other.size()):
					if other[j].color==color:
						var temp: Dictionary = col[0]
						col[0]=other[j]
						other[j]=temp
						break
				if col[0].color==color: break
	entry.erase("attempt")
	return entry


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if args[0]=="index":
		check_index(args[1])
		return
	var deep := args.size()>2
	var n := int(args[0])
	var slot := int(args[1])
	assert(n>=4 and n<=10 and slot in range(4))
	var board := Packs.new().open_playable(n)
	board.cache_lane_fronts()
	board.campaign_layouts = board.campaign_layouts.duplicate(true)
	var current: Dictionary = board.campaign_layouts[slot]
	var builder := Builder.new()
	var seen := {}
	var aim: float = Goals.profile(Goals.Schedule.generate()[n-1]).d_target
	for item in board.campaign_layouts: seen[str(item.columns)]=true
	var accepted := 0
	for k in (350 if deep else 120):
		var entry := change(current,n,n*100000+slot*1000+k+(600 if args.size()>3 else (200 if deep else 0)))
		var cols: Array[Array] = []
		cols.assign(entry.columns)
		if seen.has(str(cols)): continue
		seen[str(cols)]=true
		if not builder.solved(board,cols,0): continue
		entry.proof=0
		board.campaign_layouts[slot]=entry
		var estimates := []
		var tempos: Array = INTERVALS if deep else [27,36]
		for tempo in tempos:
			var game := await start_match(board,n,slot,(12000 if deep else 14500)+tempo)
			var result := await measure_loaded(game,n,tempo)
			if not result: break
			estimates.append(result.raw)
		if estimates.size()!=tempos.size(): continue
		var value := Model.normalize(Model.mean(estimates),Balance.X31,Balance.X26)
		print("option ",JSON.stringify([value,entry]))
		accepted+=1
		if deep:
			if absf(value-aim)<1.5: break
		elif accepted>=40 or (accepted>=12 and absf(value-aim)<0.6): break
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",n," ",slot)
	quit()


func check_index(path: String) -> void:
	var batch: Array = restore_numbers(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var sim := preload("res://tools/queue_simulation.gd").new()
	var rng := RandomNumberGenerator.new()
	var packs := Packs.new()
	for r in batch:
		var board := packs.open_playable(r.level)
		for version in ["source","candidate"]:
			var wins := [0,0]
			for entry in r[version].layouts:
				var cols: Array[Array] = []
				cols.assign(entry.columns)
				for mode in [sim.RANDOM,sim.BEGINNER]:
					for seed_value in preload("res://tools/measure_players.gd").HOLDOUT_SEEDS:
						rng.seed = seed_value
						if sim.play(board,cols,mode,rng):
							wins[mode]+=1
			var count: int = r[version].layouts.size()*preload("res://tools/measure_players.gd").HOLDOUT_SEEDS.size()
			print("index ",JSON.stringify([r.level,version,wins,count]))
	print("PASS index")
	quit()
