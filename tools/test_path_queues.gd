extends SceneTree

const Samples = preload("res://tools/trial_paths.gd")
const Builder = Samples.Builder
const Trials = Samples.Trials
var samples := Samples.new()


func _initialize() -> void:
	quit(1)
	verify()


func verify() -> void:
	Progress.test_config = ConfigFile.new()
	var builder := samples.builder
	var packs := Builder.Maps.new()
	var checked := 0
	for n in range(1,Level.count()+1):
		var board := packs.open_playable(n)
		var goal := Builder.Goals.profile(builder.stage(n))
		var need := Builder.demand(board)
		for entry in board.campaign_layouts:
			assert(Builder.balanced(need,entry.columns,goal),str(n))
			checked += 1
		if n <= 3:
			assert(builder.build(board,builder.stage(n)) == board.campaign_layouts)
	assert(checked == 791)
	var original: Array = Trials.CARDS.duplicate(true)
	var count := 0
	for id in 5:
		var plan := samples.plan_for(id)
		var goal := Builder.Goals.profile(plan)
		for series in ["new","A","B","C"]:
			var board := await samples.sample(id,series)
			var need := Builder.demand(board)
			var edge := Builder.Access.targets(board)
			var seen := {}
			assert(board.campaign_layouts.size() == 4,str([series,id]))
			for i in 4:
				var entry: Dictionary = board.campaign_layouts[i]
				var cols: Array[Array] = entry.columns
				var order := Builder.signature(cols)
				assert(not seen.has(order))
				seen[order] = true
				assert(Builder.balanced(need,cols,goal))
				assert(builder.solved(board,cols,entry.proof))
				var depth := Builder.depth_for(goal,i)
				var useful := 0
				for col in cols:
					var sim := board.copy_board()
					for k in depth-1:
						assert(sim.simulate_lap(col[k].color,col[k].ammo) == 0)
					var item: Dictionary = col[depth-1]
					if not item.hide and edge.get(item.color,0) >= item.ammo*Builder.Goals.Model.GOOD_FRACTION:
						assert(sim.simulate_lap(item.color,item.ammo) > 0)
						useful += 1
				assert(useful > 0 and entry.depth == depth)
				count += 1
			if series == "new":
				assert(board.campaign_layouts == builder.build(board,plan))
				var wrong := board.campaign_layouts[0].columns.duplicate(true) as Array
				wrong[0][0].ammo += 1
				assert(not Builder.balanced(need,wrong,goal))
	assert(original == Trials.CARDS and count == 80)
	var draft := builder.draft(204,[Trials.CARDS[2].map])
	assert(draft.layouts.size() == 4)
	print("PASS 791 очередей, уроки 1–3, 80 новых раскладок, заряды, глубина и решения")
	quit(0)
