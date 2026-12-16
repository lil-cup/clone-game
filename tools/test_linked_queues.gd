extends SceneTree

const Linked = preload("res://tools/linked_queues.gd")
var builder := Linked.new()


func member(id: int, order: int) -> Dictionary:
	return {"pair":id,"link_order":order,"group_size":2,"hide":false}


func _initialize() -> void:
	var a := member(0,0)
	var b := member(0,1)
	var c := member(1,0)
	var d := member(1,1)
	assert(not Linked.valid([[a,c],[d,b],[]]))
	assert(Linked.valid([[a,c],[b,d],[]]))
	assert(not Linked.valid([[a],[],[b]]))
	assert(not Linked.valid([[a,b],[],[]]))
	assert(not Linked.valid([[a],[],[]]))
	for size in range(2,6):
		var cols: Array[Array] = []
		for i in size:
			cols.append([])
			for j in 6:
				cols[i].append({"color":"R","ammo":10,"hide":false})
		var rng := RandomNumberGenerator.new()
		rng.seed = size
		assert(Linked.place(cols,size,0,false,rng))
		assert(Linked.valid(cols))
		var moves := builder.solver.sim.moves(cols,[],{})
		assert(moves.all(func(m): return m.group.size() == 1))
		for col in cols:
			while not col.front().has("pair"):
				col.pop_front()
		moves = builder.solver.sim.moves(cols,[],{})
		assert(moves.size() == size)
		assert(moves.all(func(m): return m.group.size() == size))
		var board := Level.new()
		var rows := []
		for y in size:
			rows.append("R".repeat(10))
		board.fill_map(rows)
		var fronts: Array[Array] = []
		for col in cols:
			fronts.append([col.front()])
		assert(builder.solved(board,fronts,0))
	check_schedule()
	print("PASS sizes 2–5, staggered fronts, crossed queues")
	quit()


# Exercise the schedule without pretending future maps are playable.
func check_schedule() -> void:
	var rng := RandomNumberGenerator.new()
	for plan in builder.schedule:
		if not plan.link:
			continue
		var cols: Array[Array] = []
		for i in plan.columns:
			cols.append([])
			for j in 8:
				cols[i].append({"hide":false})
		var lesson := Linked.Schedule.LINKS.has(plan.level)
		rng.seed = plan.level
		assert(Linked.place(cols,plan.link,0,lesson,rng))
		var depths := []
		for col in cols:
			for i in col.size():
				if col[i].has("pair"):
					depths.append(i)
		assert(depths.size() == plan.link)
		if lesson:
			assert(depths.max() == 0)
		else:
			assert(depths.max()-depths.min() == 1)
			assert(Linked.place(cols,2,1,false,rng))
		assert(Linked.valid(cols))
