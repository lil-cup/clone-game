extends SceneTree

const Access = preload("res://tools/block_access.gd")


func _initialize() -> void:
	quit(1)
	verify()


func board(rows: Array) -> Level:
	var level := Level.new()
	level.fill_map(rows)
	level.cache_lane_fronts()
	return level


# Сверяем каждую цель с реальным результатом выстрела на независимой копии.
func check(level: Level) -> Dictionary:
	var before := level.cells.duplicate()
	var state := Access.inspect(level)
	var actual := {}
	var seen := {}
	for side in 4:
		for lane in level.size:
			var p := level.first_block(side,lane)
			assert(p == level.scan_front(side,lane))
			if p.x < 0 or seen.has(p): continue
			seen[p] = true
			var key := level.get_cell(p.x,p.y)
			if level.copy_board().hit(p,key) != Level.Hit.MISS:
				actual[key] = actual.get(key,0)+1
	assert(actual == state.visible and actual == Access.targets(level))
	assert(level.cells == before)
	return state


func verify() -> void:
	var one := board(["R"])
	assert(check(one).visible == {"R":1} and check(one).sides.R == 15)
	assert(one.add_cover(Vector2i.ZERO,1))
	assert(check(one).guarded.R == 1)
	assert(one.hit(Vector2i.ZERO,"R") == Level.Hit.COVER)
	assert(check(one).guarded.is_empty())
	var b := board(["RRR","RBR","RRR"])
	assert(b.add_hidden(Vector2i(1,1)))
	assert(check(b).depth.B == 1 and not check(b).visible.has("B"))
	b.hit(Vector2i(1,2),"R")
	assert(check(b).visible.B == 1 and check(b).depth.B == 0)
	b = board(["RR","BB"])
	for side in 4:
		assert(b.add_wall(Vector2i(side,0),2))
	assert(check(b).visible.is_empty() and check(b).depth.is_empty())
	b = board(["RR","BB"])
	assert(b.add_ice(Vector2i.ZERO,1))
	assert(check(b).blocked.R == 1 and check(b).visible.R == 1)
	b.hit(Vector2i(0,1),"B")
	assert(check(b).blocked.is_empty() and check(b).visible.R == 2)
	b = board(["RRR","RRR","BBB"])
	assert(b.add_glacier(Rect2i(0,0,3,2),1))
	assert(check(b).blocked.R == 5 and not check(b).visible.has("R"))
	b.hit(Vector2i(0,2),"B")
	assert(check(b).visible.R == 5)
	b = board(["RR","BB"])
	assert(b.add_generator(Vector2i.ZERO,3))
	assert(check(b).remaining.R == 5 and check(b).visible.R == 2)
	assert(b.hit(Vector2i.ZERO,"R") == Level.Hit.REFILL)
	assert(check(b).remaining.R == 4)
	b = board(["RR","BB"])
	assert(b.add_gate(Rect2i(0,0,2,1),2))
	assert(check(b).guarded.R == 2)
	assert(b.hit(Vector2i.ZERO,"R") == Level.Hit.GATE)
	assert(check(b).guarded.R == 1)
	b = board(["RR","BB"])
	assert(b.add_plate(Rect2i(0,0,2,1),1))
	assert(check(b).guarded.R == 2)
	b = board(["RRR","RRR","BBB"])
	assert(b.add_egg_box(Rect2i(0,0,2,2),2))
	assert(check(b).guarded.R == 3)
	for i in 2: b.hit(Vector2i.ZERO,"R")
	assert(b.first_block(3,0).x == -1)
	check(b)
	# Цвет исчезает, хотя внутри остаётся вторая клетка. События между срезами важны.
	var trace := Access.new()
	b = board(["BRRRR","RRRRR","RRBRR","RRRRR","RRRRR"])
	trace.observe(b,0,0)
	b.hit(Vector2i.ZERO,"B")
	trace.observe(b,1,1)
	b.hit(Vector2i(2,0),"R")
	trace.observe(b,2,2)
	b.hit(Vector2i(2,1),"R")
	trace.observe(b,3,2)
	assert(trace.history.B.opens == [[0,0,0],[3,3,2]])
	assert(trace.history.B.closes == [[1,1,1]] and trace.history.B.frames == 1)
	assert(trace.samples.size() == 2)
	for step in 2:
		var frame := 0
		var probe := board(["RRR","BBB","RRR"])
		var route := Access.new()
		route.observe(probe,frame,0)
		for y in ([0,1,2] if step == 0 else [1,0,2]):
			for x in 3:
				probe.hit(Vector2i(x,y),probe.get_cell(x,y))
				frame += 1
				route.observe(probe,frame,frame)
		var report := route.report()
		assert(report.colors.B.frames == (6 if step == 0 else 3))
		assert(report.samples.size() == 9)
	print("PASS доступность, направления, защита, повторные открытия и порядок ходов")
	quit(0)
