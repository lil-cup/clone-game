extends "res://tools/measure_joint_rescue.gd"

# Минимальный набор предложений для проверки отката целой карты без
# повторения долгого перебора. Сами рисунки и очереди проверяем отдельно.
class FixedDraft extends Joint:
	var options := []
	func draft(_source: Level, _template: RefCounted, _plan: Dictionary) -> Array:
		return options


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var originals := Trials.CARDS.duplicate(true)
	var joint := FixedDraft.new()
	assert(Joint.competitive(0.1+0.2,0.3) and Joint.competitive(0.3,0.1+0.2))
	assert(not Joint.competitive(0.31,0.3))
	for i in 5:
		id = i
		var board := previous()
		var saved := board.campaign_layouts.duplicate(true)
		var cells := board.cells.duplicate()
		var template := Samples.Templates.trial(i)
		var plan := samples.plan_for(i)
		var maps := Joint.maps(template,goal).filter(func(o): return o.changed == CELLS_CHANGED[i])
		assert(not maps.is_empty())
		for option in maps:
			assert(template.assess(goal,option.map).changed == option.changed)
			var candidate := Joint.mosaic(board,option.map)
			assert(candidate.blocks_left() == board.blocks_left() and candidate.cells != cells)
			var groups := []
			var accepted := []
			for slot in 4:
				var step: int = CHOSEN[i][slot]
				var pick := joint.layout(candidate,plan,goal,slot,step)
				assert(not pick.is_empty() and joint.validate(candidate,goal,pick,accepted))
				var replay := joint.layout(candidate,plan,goal,slot,step)
				assert(pick.columns == replay.columns and pick.depth == saved[slot].depth)
				if pick.depth == 3:
					var visible := Balance.Builder.Access.targets(candidate)
					for col in pick.columns:
						assert(not col[2].hide and visible.has(col[2].color))
				accepted.append(pick)
				groups.append([{"entry":pick,"step":step}])
			joint.options = [{"board":candidate,"option":option,"groups":groups}]
			var fail_last := func(b,s):
				return {"cost":float(b == board),"failed":b != board and s == 3,"recovered":true}
			var rollback := await joint.choose(board,template,plan,fail_last)
			assert(rollback.board == board and rollback.changed == 0)
			var improve := func(b,_s):
				return {"cost":float(b == board),"failed":false,"recovered":true}
			var result := await joint.choose(board,template,plan,improve)
			assert(result.board == candidate and result.changed == option.changed)
			assert(candidate.campaign_layouts == accepted)
			break
		assert(saved == board.campaign_layouts and cells == board.cells and board.destroyed == 0)
		assert(not joint.options.is_empty())
		joint.options.clear()
	assert(originals == Trials.CARDS)
	print("PASS этап 7, пять шаблонов, совместный выбор, откат, воспроизводимость и сохранность")
	quit()
