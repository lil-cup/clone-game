extends RefCounted

const Gallery = preload("res://tools/gallery.gd")
const Schedule = preload("res://tools/schedule.gd")
const Solver = preload("res://tools/campaign_queues.gd")
const HIDDEN := {"E":0.12,"M":0.20,"H":0.28,"V":0.35,"T":0.12}
# Per-map calibration before introducing linked groups.
const EDGE := [20,42,44,49,55,63,65,69,72,76,79]
const CHARGE := {9:29,14:14,15:14,35:31,56:32,62:17,63:29,72:26,74:30,78:17}
var schedule := Schedule.generate()
var solver := Solver.new()


func stage(n: int) -> Dictionary:
	return schedule[n-1]


func board_for(plan: Dictionary) -> Level:
	var card := Gallery.card(plan.level)
	var board := Level.new()
	board.index = plan.level-1
	board.column_count = plan.columns
	board.name = card.name
	board.fill_map(card.map)
	return board


func solved(board: Level, columns: Array[Array], proof: int) -> bool:
	return solver.solved(board,columns,proof)


func build(board: Level, plan: Dictionary) -> Array:
	var result := []
	var seen := {}
	for attempt in 64:
		var columns := distribute(board,plan,attempt)
		if columns.is_empty():
			continue
		var order := columns.map(func(col): return col.map(func(p): return p.color))
		if seen.has(str(order)):
			continue
		for proof in 3:
			if solved(board,columns,proof):
				result.append({"columns":columns,"attempt":attempt,"proof":proof})
				seen[str(order)] = true
				break
		if result.size() == plan.layouts:
			return result
	push_error("No complete queue set for level %d" % plan.level)
	return []


func distribute(board: Level, plan: Dictionary, attempt: int, prefer_edge := false, charge := 0) -> Array[Array]:
	var n: int = plan.level
	var rng := RandomNumberGenerator.new()
	rng.seed = n*10000 + attempt
	var low := 6 if n <= 20 else (15 if n <= 50 else (20 if n <= 100 else 25))
	var high := 34 if n <= 20 else (42 if n <= 50 else (55 if n <= 100 else 70))
	if n == 65:
		low = 7*board.column_count
	var blocks := board.blocks_left()
	var target := clampi(roundi(blocks/23.0), low+2, high-4)
	var gentle := n in EDGE or prefer_edge
	if gentle or n in CHARGE:
		var amount: int = charge if charge > 0 else CHARGE.get(n,20)
		target = clampi(roundi(float(blocks)/amount),low,high-2)
	var cap := maxi(11,roundi(float(blocks)/target)+rng.randi_range(-2,2))
	board.settings = {"min_ammo":Level.MIN_AMMO,"caps":[maxi(10,cap-3),cap,cap+3],
		"spread":lerpf(0.85,0.42,plan.index/100.0)}
	var pandas := by_edge(board,cap,rng) if gentle else board.generate_shooters(rng)
	if pandas.size() < low or pandas.size() > high:
		return []
	var columns: Array[Array] = []
	for c in board.column_count:
		columns.append([])
	for panda in pandas:
		if panda.ammo < Level.MIN_AMMO:
			return []
		var shortest := solver.choose_start(columns,1,rng)
		panda.hide = false
		columns[shortest].append(panda)
	if n == 65 and not columns.any(func(c): return c[0].color != c[1].color):
		return []
	mark_hidden(columns,plan,rng)
	return columns


func mark_hidden(columns: Array[Array], plan: Dictionary, rng: RandomNumberGenerator) -> void:
	var n: int = plan.level
	if n < 8 or n == 41:
		return
	var pool := []
	for col in columns:
		for i in range(2 if n == 65 else 1,col.size()):
			if n != 8 or i == 1:
				pool.append(col[i])
	var rate: float = HIDDEN[plan.tier]
	if plan.recovery:
		rate *= 0.5
	var count := maxi(1,roundi(pool.size()*rate))
	if n == 8:
		count = 1
	elif plan.tier == "T":
		count = mini(count,3)
	for i in mini(count,pool.size()):
		pool.pop_at(rng.randi_range(0,pool.size()-1)).hide = true


# Size each charge against accessible cells to reduce early returns.
func by_edge(board: Level, cap: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	var result: Array[Dictionary] = []
	while true:
		var edge := solver.sim.visible_counts(sim)
		if edge.is_empty():
			break
		var best := 0.0
		var color := ""
		for key in edge:
			var score := mini(edge[key],cap)*rng.randf_range(0.75,1.25)
			if score > best:
				best = score
				color = key
		var ammo := board.tail_safe_ammo(sim,color,mini(edge[color],cap))
		result.append({"color":color,"ammo":sim.simulate_laps(color,ammo)})
	return board.merge_small(result)
