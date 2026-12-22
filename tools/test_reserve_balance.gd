extends "res://tools/measure_reserve_balance.gd"


# Выбор по журналу этапа 7. Проверяем, что номера предложений
# по-прежнему восстанавливают допустимые и разные очереди.
const PICKS := [[-1,19,7,30],[13,16,8,12],[13,7,8,7],[-1,-1,14,5],[8,7,8,14]]


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var originals := Trials.CARDS.duplicate(true)
	var clear := {"outcome":"clear","tail":0}
	var blocked := {"outcome":"limit","tail":600,"active_useful":false,"front_useful":false}
	var ready := blocked.duplicate()
	ready.front_useful = true
	var profile := {"tier":"M"}
	var good := Reserve.score_scene(profile,[clear],[ready,ready,ready,clear])
	assert(good.cost == 0 and good.buried == 0)
	assert(Reserve.score_scene(profile,[clear],[ready,ready,blocked,clear]).cost > good.cost)
	assert(Reserve.score_scene(profile,[clear],[clear,clear]).cost > good.cost)
	assert(Reserve.score_scene(profile,[blocked],[]).failed == 1)
	assert(Reserve.POOL == 9)
	for i in 5:
		id = i
		var board := stage_six()
		var saved := board.campaign_layouts.duplicate(true)
		var cells := board.cells.duplicate()
		var accepted := []
		for slot in 4:
			var source: Dictionary = board.campaign_layouts[slot]
			var seed_value: int = goal.level*10000 + slot*100
			for arrange in [Reserve.arrange_chain,Reserve.cluster]:
				var entry: Dictionary = arrange.call(board,source,seed_value)
				assert(entry == arrange.call(board,source,seed_value))
				assert(Balance.Builder.balanced(Balance.Builder.demand(board),entry.columns,goal))
				assert(entry.depth == source.depth)
				for c in source.columns.size():
					var mask: Array = source.columns[c].map(func(p): return p.hide)
					assert(mask == entry.columns[c].map(func(p): return p.hide))
				var copy := entry.duplicate(true)
				var result := Reserve.probe(board,entry.columns,900)
				assert(result in ["buried","front","clear"] and copy == entry)
			var step: int = PICKS[i][slot]
			var pick := source.duplicate(true)
			if step >= Reserve.CANDIDATES:
				pick = Reserve.cluster(board,source,seed_value+step)
			elif step >= 0:
				pick = Reserve.arrange_chain(board,source,seed_value+step)
			assert(tuner.validate(board,goal,pick,accepted))
			accepted.append(pick)
		assert(saved == board.campaign_layouts and board.cells == cells and board.destroyed == 0)
	assert(originals == Trials.CARDS)
	print("PASS этап 7, проверка запаса, зарядов, глубины и сохранности образцов")
	quit()
