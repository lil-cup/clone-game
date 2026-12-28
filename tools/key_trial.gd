extends "res://tools/campaign_batch.gd"


func sample(job: Dictionary, _mode: String) -> void:
	var n := int(job.level)
	var packs := Packs.new()
	var source := packs.open_playable(n)
	assert(packs.signature(n)==job.signature)
	var origin: Vector2i = source.keys.keys()[0]
	var key: String = source.keys[origin]
	assert(origin==Vector2i(int(job.original[0]),int(job.original[1])))
	var builder := Builder.new()
	var board: Level
	var layouts: Array
	for opt in restore_numbers(job.options):
		var pos := Vector2i(opt.x,opt.y)
		board = source.copy_board()
		board.index = source.index
		board.column_count = source.column_count
		board.settings = source.settings
		board.name = source.name
		board.difficulty = source.difficulty
		board.keys.clear()
		board.vaults.clear()
		for y in 2:
			for x in 2:
				var p := origin+Vector2i(x,y)
				board.cells[p.y*board.size+p.x]=source.get_cell(pos.x+x,pos.y+y)
		if not board.add_vault(Rect2i(pos,Vector2i(2,2)),key): continue
		board.cache_lane_fronts()
		var edge := Balance.Builder.Access.targets(board)
		layouts = restore_numbers(job.layouts).duplicate(true)
		var good := true
		var chosen := []
		for entry in layouts:
			var cols: Array[Array]=[]
			cols.assign(entry.columns)
			for col in cols:
				for g in col:g.erase("lock")
			var ranked := []
			for i in cols.size():
				var g: Dictionary=cols[i][0]
				var demand: int=edge.get(g.color,0)
				var alternatives:=0
				for j in cols.size():
					if j!=i and cols[j][0].color==g.color:alternatives+=1
				ranked.append([float(mini(demand,g.ammo))/(1+alternatives*3),i,alternatives])
			ranked.sort_custom(func(a,b):return a[0]>b[0])
			var found:=false
			for r in ranked:
				cols[r[1]][0].lock=key
				for seed_index in 4:
					if builder.solved(board,cols,seed_index):
						entry.proof=seed_index
						found=true
						break
				if found:
					chosen.append(r)
					break
				cols[r[1]][0].erase("lock")
			if not found:
				good=false
				break
		if good:
			print("pick ",JSON.stringify([opt,chosen,layouts]))
			assert(Balance.Builder.demand(board)==Balance.Builder.demand(source))
			board.campaign_layouts=layouts
			await evaluate_keys(board,n,false)
			board.keys.clear()
			board.vaults.clear()
			for entry in layouts:
				for col in entry.columns:col[0].erase("lock")
			await evaluate_keys(board,n,true)
			return
	print("rejected no_proof")


func evaluate_keys(board: Level,n: int,control: bool) -> void:
	for slot in 4:
		for tempo_value in [21,27,39]:
			var game := await start_match(board,n,slot,11000+tempo_value)
			var result := await measure_loaded(game,n,tempo_value)
			var row := result if result else last_outcome
			print("control " if control else "run ",JSON.stringify([slot,"plan",tempo_value,row.outcome,row.get("raw"),null]))
		if control:continue
		for i in 5:
			for strategy in ["reserve5","break5","mixed","random"]:
				var attempt := await match_scene(board,slot,strategy,11000+i,Spam.TAP_FRAMES)
				print("run ",JSON.stringify([slot,strategy,i,attempt.outcome,attempt.frames,attempt.escapes]))
