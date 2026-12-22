extends SceneTree

const Balance = preload("res://tools/queue_balance.gd")
const Samples = preload("res://tools/trial_paths.gd")
const Goals = Balance.Goals
var samples := Samples.new()
var tuner := Balance.new()
var calls := 0


func _initialize() -> void:
	quit(1)
	verify()


func scored(raw: float, wins: int, failure := "") -> Dictionary:
	var parts := {"H":60.0,"G":20.0,"C":10.0,"V":40.0,"P":5.0,"A":10.0,"S":0.0}
	var runs := [{"outcome":"clear","frames":6000,"raw":raw,"parts":parts}]
	if not failure.is_empty():
		runs.append({"outcome":failure})
	var outcomes := []
	for i in 4:
		outcomes.append("clear" if i < wins else "limit")
	return Balance.metrics({"d_target":30.0,"d_min":27.0,"d_max":33.0},runs,outcomes,0)


func reject_worse(_board: Level, _entry: Dictionary, _slot: int) -> Dictionary:
	calls += 1
	return scored(Balance.X26,2) if calls == 1 else scored(Balance.X31,0,"overflow")


func verify() -> void:
	Progress.test_config = ConfigFile.new()
	var old := Samples.Trials.CARDS.duplicate(true)
	var goal := Goals.profile(samples.plan_for(0))
	var easy := scored(Balance.X31,4)
	var hard := scored(Balance.X26,0)
	assert(easy.d == 30 and hard.d == 70 and hard.driver == "H")
	assert(easy.parts.size() == 7 and Balance.reason(goal,easy) == "easy")
	assert(Balance.reason(goal,hard) == "reserve")
	assert(Balance.reason(goal,scored(Balance.X31,0,"timeout")) == "timer")
	var failed := Balance.metrics(goal,[{"outcome":"overflow"}],["limit"],0)
	assert(failed.d == -1 and failed.cost > hard.cost)
	var board := Samples.Trials.make_level(0)
	board.campaign_layouts = samples.builder.build(board,samples.plan_for(0))
	var first: Dictionary = board.campaign_layouts[0]
	var before: Array = first.columns.duplicate(true)
	var need := Balance.Builder.demand(board)
	var order := Balance.Builder.signature(before)
	var cols := before.duplicate(true)
	var hidden: Array = cols[0].map(func(p): return p.hide)
	Balance.shift(cols[0],1,2,0)
	assert(cols[0].map(func(p): return p.hide) == hidden)
	assert(Balance.Builder.balanced(need,cols,goal))
	cols = before.duplicate(true)
	var edit := Balance.split_charge(board,cols,0)
	assert(not edit.is_empty() and cols != before and Balance.Builder.signature(cols) == order)
	assert(Balance.Builder.balanced(need,cols,goal))
	assert(not Balance.reconcile(cols,{"N":1}))
	var result := await tuner.tune(board,goal,0,reject_worse)
	assert(calls > 1 and calls <= Balance.MAX_STEPS+1)
	assert(result.entry.columns == before and result.stop == "budget")
	assert(first.columns == before)
	var ok := func(_b,_e,_s): return scored(Balance.X31,0)
	result = await tuner.tune(board,goal,0,ok)
	assert(result.stop == "target" and result.log.size() == 1)
	var timed := Samples.Trials.make_level(4)
	var timed_goal := Goals.profile(samples.plan_for(4))
	timed.campaign_layouts = samples.builder.build(timed,samples.plan_for(4))
	var template := Samples.Templates.trial(4)
	var prev := timed.cells.duplicate()
	var corrected := await tuner.tune_regions(timed,timed_goal,template,[hard,hard,hard,hard],ok)
	assert(corrected.visible == 3 and corrected.target == 4 and corrected.log.size() == 3)
	assert(timed.cells == prev and Samples.Trials.CARDS == old)
	if corrected.selected >= 0:
		var changed: Level = corrected.board
		assert(Balance.Builder.Access.targets(changed).size() == 4)
		for entry in changed.campaign_layouts:
			assert(Balance.Builder.balanced(Balance.Builder.demand(changed),entry.columns,timed_goal))
	print("PASS этап 6, семь факторов, ограничение поиска, откат, границы, заряды и неизменность образцов")
	quit(0)
