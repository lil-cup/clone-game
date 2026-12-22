extends "res://tools/measure_phase_balance.gd"


func check_cost() -> void:
	var profile := {"tier":"M"}
	var blind := ["clear","clear","limit","limit","limit","limit","limit","limit"]
	var sample := {"rate":0.25}
	var plans := [{"outcome":"clear","windows":[2,1,1]}]
	var errors := [{"outcome":"clear","parked_wrong":true}]
	var score := Phases.grade(profile,sample,plans,errors,blind)
	assert(score.coverage == 3 and score.pressure == 1 and score.error == 0)
	var base := score.duplicate()
	base.cost += 0.1
	assert(Phases.eligible(profile,base,score))
	assert(not Phases.eligible(profile,score,score))
	for key in ["coverage","pressure","trials"]:
		var weak := score.duplicate()
		weak[key] = 0
		assert(not Phases.eligible(profile,base,weak))
	var easy := score.duplicate()
	easy.rate = 0.5
	assert(not Phases.eligible(profile,base,easy))
	errors[0].outcome = "overflow"
	assert(not Phases.eligible(profile,base,Phases.grade(profile,sample,plans,errors,blind)))
	plans[0].outcome = "timeout"
	assert(not Phases.eligible(profile,base,Phases.grade(profile,sample,plans,[],blind)))


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	check_cost()
	var gen := Phases.new()
	for i in 5:
		id = i
		var board := selected(previous())
		var plan := samples.plan_for(id)
		var saved := board.campaign_layouts.duplicate(true)
		var cells := board.cells.duplicate()
		var accepted := []
		for slot in 4:
			for step in Phases.BUDGET:
				var entry := gen.weave(board,plan,goal,slot,step)
				if entry.is_empty() or not gen.validate(board,goal,entry,accepted):
					continue
				var replay := gen.weave(board,plan,goal,slot,step)
				assert(entry.columns == replay.columns and entry.depth == saved[slot].depth)
				assert(Balance.Builder.balanced(Balance.Builder.demand(board),entry.columns,goal))
				if entry.depth == 3:
					var active := Balance.Builder.Access.targets(board)
					for col in entry.columns:
						assert(not col[2].hide and active.has(col[2].color))
				accepted.append(entry)
				break
		assert(accepted.size() == 4)
		var retry := Phases.rearrange(accepted[0],120100)
		assert(not retry.is_empty() and retry == Phases.rearrange(accepted[0],120100))
		assert(Balance.Builder.balanced(Balance.Builder.demand(board),retry.columns,goal))
		for c in retry.columns.size():
			var first: Array = accepted[0].columns[c]
			assert(first.slice(0,retry.depth) == retry.columns[c].slice(0,retry.depth))
			assert(first.map(func(p): return p.hide) == retry.columns[c].map(func(p): return p.hide))
		assert(board.campaign_layouts == saved and board.cells == cells and board.destroyed == 0)
	assert(Trials.CARDS == original)
	print("PASS этап 7, три отрезка, контроль каждой очереди, расход и сохранность")
	quit()
