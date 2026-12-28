extends SceneTree

const Goals = preload("res://tools/generation_plan.gd")
const Builder = preload("res://tools/linked_queues.gd")


func _initialize() -> void:
	quit(1)
	check()


func check() -> void:
	var csv := FileAccess.open("res://docs/generation-101-200-next.csv", FileAccess.READ)
	var active := Goals.Schedule.generate()
	var builder := Builder.new()
	builder.use_next_chapter()
	var plan := builder.schedule
	assert(plan.size() == 3000 and plan == Goals.Schedule.next_chapter())
	var totals := [0, 0, 0]
	var timed := []
	var five := 0
	var tested := 0
	for i in plan.size():
		var row: Dictionary = plan[i]
		var old: Dictionary = active[i]
		if i < 100 or i >= 200:
			assert(old == row)
			continue
		var goal := Goals.profile(row)
		if i == 100:
			assert(csv.get_line() == ",".join(goal.keys()))
		assert(csv.get_line() == ",".join(goal.values()))
		var width: int = row.columns
		totals[width - 3] += 1
		assert(row.link == old.link and row.link <= width)
		assert(row.lesson == old.lesson and row.recovery == old.recovery and row.layouts == 4)
		assert(width != plan[i-1].columns or width != plan[i-2].columns)
		five += int(width == 5)
		if row.level % 10 == 0:
			assert(five == 1)
			five = 0
		assert(row.reserve == old.reserve and row.timed == (old.tier == "T"))
		if row.timed:
			timed.append(row.level)
			assert(row.tier == "H" and goal.d_min >= 60 and goal.d_target >= 73)
			assert(Goals.timer_seconds(goal, [[50],[60],[80],[70]]) == 5 * ceili(16.0/(1.0-row.reserve)))
			assert(Goals.timer_seconds(goal, [[50],[60],[],[70]]) == 0)
		else:
			assert(row.tier == old.tier and goal.d_target == Goals.profile(old).d_target)
			assert(Goals.timer_seconds(goal, [[50],[60],[80],[70]]) == 0)
		assert(goal.min_rows == (8 if width == 5 else 7))
		assert(goal.pandas_min == {3:25,4:28,5:40}[width])
		var columns := []
		for j in width:
			var lane := []
			lane.resize(goal.preferred_min)
			columns.append(lane)
		assert(Goals.depth_ok(goal,columns))
		columns[0].resize(goal.min_rows - 1)
		columns[1].resize(goal.preferred_min + 4)
		assert(not Goals.depth_ok(goal,columns))
		# Независимое поле проверяет только контракт генератора, не D или игровой баланс.
		var board := Level.new()
		board.index = i
		board.column_count = width
		var rows := []
		for y in 30:
			var line := ""
			for x in 30:
				line += "RYGBVP"[int(x/5 + y/5) % 6]
			rows.append(line)
		if width == 5:
			board.fill_map(rows.slice(0,20))
			assert(builder.distribute(board,row,0).is_empty())
		board.fill_map(rows)
		var count := 0
		for attempt in 80:
			var candidate := builder.distribute(board,row,attempt)
			if candidate.is_empty():
				continue
			assert(Goals.depth_ok(goal,candidate) and Builder.valid(candidate))
			count += 1
			if count == 4:
				break
		assert(count == 4,str(row.level))
		tested += count
	assert(totals == [35,55,10])
	assert(timed == [101,119,139,159,179,199])
	print("PASS ", totals, " ", timed, " ", tested)
	quit()
