extends "res://tools/linked_queues.gd"

# Офлайн-подбор. Унаследованный draft вызывает этот build только на копии карты.
const Access = preload("res://tools/block_access.gd")
const Maps = preload("res://scripts/campaign_maps.gd")
const MAX_PATHS := 160


static func demand(board: Level) -> Dictionary:
	var need := Access.stock(board)
	for cell in board.covers:
		need[board.get_cell(cell.x,cell.y)] += board.covers[cell]
	for span in board.gates:
		need[board.get_cell(span.position.x,span.position.y)] += board.gates[span]
	for cell in board.dents:
		need[board.get_cell(cell.x,cell.y)] -= board.dents[cell]
	return need


static func balanced(need: Dictionary, columns: Array, goal: Dictionary) -> bool:
	var totals := {}
	var count := 0
	if columns.size() != goal.columns:
		return false
	for col in columns:
		if col.is_empty() or col[0].hide:
			return false
		for item in col:
			if item.ammo < Level.MIN_AMMO or not Level.COLORS.has(item.color):
				return false
			totals[item.color] = totals.get(item.color,0) + item.ammo
			count += 1
	return totals == need and count >= goal.pandas_min and count <= goal.pandas_max


# До каждого запуска заново считаем фронт. Заряд равен фактическому расходу,
# в том числе если за несколько кругов открылись новые клетки или пришлось сбивать защиту.
func route(board: Level, goal: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	sim.settings = {"min_ammo":Level.MIN_AMMO}
	var path: Array[Dictionary] = []
	var total := 0
	for amount in demand(board).values():
		total += amount
	var target := clampi(roundi(total/rng.randf_range(19,25)),goal.pandas_min,goal.pandas_max)
	var cap := maxi(Level.MIN_AMMO,roundi(float(total)/target))
	while sim.blocks_left() > 0:
		var edge := Access.targets(sim)
		var key := ""
		var best := 0.0
		for color in edge:
			var score := mini(cap,edge[color])*rng.randf_range(0.65,1.35)
			if score > best:
				best = score
				key = color
		if key.is_empty():
			return []
		var limit := maxi(Level.MIN_AMMO,cap+rng.randi_range(-3,3))
		var amount := sim.tail_safe_ammo(sim,key,clampi(edge[key],Level.MIN_AMMO,limit))
		var used := sim.simulate_laps(key,amount)
		if used == 0:
			return []
		path.append({"color":key,"ammo":used,"hide":false})
	return sim.merge_small(path)


# Дробное значение глубины распределяем по четырём очередям.
static func depth_for(goal: Dictionary, variant: int) -> int:
	var depth := clampf(goal.first_depth,1,3)
	var deep := roundi((depth-floorf(depth))*goal.layouts)
	return floori(depth) + int(variant < deep)


# Поднимаем целые панды без доступа к краю. Чтобы взять первую полезную,
# достаточно освободить одну колонку за 0, 1 или 2 запуска без попаданий.
func arrange(path: Array[Dictionary], plan: Dictionary, edge: Dictionary, depth: int,
		rng: RandomNumberGenerator) -> Array[Array]:
	var cols: Array[Array] = []
	for c in plan.columns:
		cols.append([])
	for item in path:
		cols[solver.choose_start(cols,1,rng)].append(item)
	# Чем выше цель, тем дальше можно отложить заряды уже открытого цвета.
	# Проверяем решаемость после перестановок, а не только на исходном пути.
	var radius := clampi(roundi(plan.index/18.0),1,5)
	var spread := rng.randi_range(maxi(1,radius-2),radius+1)
	for col in cols:
		for i in range(col.size()-1,0,-1):
			var j := rng.randi_range(maxi(0,i-spread),i)
			var item: Dictionary = col[j]
			col[j] = col[i]
			col[i] = item
		for i in depth-1:
			var j: int = i
			while j < col.size() and edge.has(col[j].color):
				j += 1
			if j == col.size():
				return []
			col.insert(i,col.pop_at(j))
	mark_hidden(cols,plan,rng)
	var good := 0
	for col in cols:
		if col.size() < depth:
			return []
		var item: Dictionary = col[depth-1]
		if edge.get(item.color,0) < item.ammo * Goals.Model.GOOD_FRACTION:
			continue
		if item.hide:
			for j in range(depth,col.size()):
				if not col[j].hide:
					col[j].hide = true
					item.hide = false
					break
		if not item.hide:
			good += 1
	if good == 0:
		return []
	return cols


func build(board: Level, plan: Dictionary) -> Array:
	var goal := Goals.profile(plan)
	var need := demand(board)
	if plan.level <= 3 or not board.keys.is_empty():
		# Уроки и индивидуальные замки можно взять только вместе с исходным полем.
		var lesson := Maps.new().open_playable(plan.level)
		if lesson == null or lesson.size != board.size or lesson.cells != board.cells or lesson.keys != board.keys:
			return []
		for entry in lesson.campaign_layouts:
			var cols: Array[Array] = []
			cols.assign(entry.columns)
			if not balanced(need,cols,goal) or not board.valid_locks(cols) or not solved(board,cols,entry.proof):
				return []
		return lesson.campaign_layouts.duplicate(true)
	if plan.link or not plan.lesson.is_empty():
		var copy := board.copy_board()
		copy.index = board.index
		copy.column_count = board.column_count
		var special := super.build(copy,plan)
		for entry in special:
			if not balanced(need,entry.columns,goal) or not valid(entry.columns):
				return []
		return special
	var result := []
	for i in plan.layouts:
		var entry := next_layout(board,plan,result,0)
		if entry.is_empty():
			return []
		result.append(entry)
	return result


# Можно запросить следующий путь, если проверка в сцене отвергла предыдущий.
func next_layout(board: Level, plan: Dictionary, accepted: Array, start: int) -> Dictionary:
	var goal := Goals.profile(plan)
	var need := demand(board)
	var edge := Access.targets(board)
	var depth := depth_for(goal,accepted.size())
	var seen := {}
	for entry in accepted:
		seen[signature(entry.columns)] = true
		start = maxi(start,entry.attempt+1)
	for attempt in range(start,MAX_PATHS):
		var rng := RandomNumberGenerator.new()
		rng.seed = plan.level*10000 + attempt
		var path := route(board,goal,rng)
		if path.size() < goal.pandas_min or path.size() > goal.pandas_max:
			continue
		var cols := arrange(path,plan,edge,depth,rng)
		if not balanced(need,cols,goal) or seen.has(signature(cols)):
			continue
		if depth == 1 and accepted.is_empty() and edge.size() > 1:
			var starts := {}
			for col in cols:
				if edge.get(col[0].color,0) >= col[0].ammo * Goals.Model.GOOD_FRACTION:
					starts[col[0].color] = true
			if starts.size() < 2 and attempt < MAX_PATHS/2:
				continue
		for proof in 3:
			if solved(board,cols,proof):
				return {"columns":cols,"attempt":attempt,"proof":proof,"depth":depth}
	return {}


static func signature(cols: Array) -> String:
	return str(cols.map(func(col): return col.map(func(p): return p.color)))


# Для одиночных очередей сравниваем до пяти прошедших сцену кандидатов на место.
# Проверка получает одну запись и возвращает INF при поражении, иначе число побед спама.
func build_checked(board: Level, plan: Dictionary, check: Callable) -> Array:
	if plan.level <= 3 or plan.link or not plan.lesson.is_empty() or not board.keys.is_empty():
		return build(board,plan)
	var accepted := []
	var start := 0
	while accepted.size() < plan.layouts:
		var best := {}
		var best_score := INF
		var tested := 0
		while tested < 5:
			var entry := next_layout(board,plan,accepted,start)
			if entry.is_empty():
				break
			start = entry.attempt+1
			var score: float = await check.call(entry)
			if not is_finite(score):
				continue
			tested += 1
			if score < best_score:
				best_score = score
				best = entry
			if score == 0:
				break
		if best.is_empty():
			return []
		accepted.append(best)
	return accepted
