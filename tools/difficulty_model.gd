extends RefCounted

# Баланс панд и связок. Вход — снимки сцены, прогноз меняет только копии поля.
const WEIGHTS := {"H": 0.25, "G": 0.20, "C": 0.15, "V": 0.15, "P": 0.10, "A": 0.10, "S": 0.05}
const PRESSURE := [0, 5, 15, 35, 70, 100]
const DEPTH := [0, 25, 55, 80, 100]
const BANDS := 10
const GOOD_FRACTION := 0.25
const CLOSE_TO_BEST := 0.80


static func tier(value: float) -> String:
	if value < 15: return "Обучающий"
	if value < 40: return "Обычный"
	if value < 60: return "Средний"
	if value < 80: return "Сложный"
	return "Очень сложный"


static func normalize(value: float, normal: float, hard: float) -> float:
	assert(hard > normal)
	return clampf(30.0 + 40.0 * (value - normal) / (hard - normal), 0.0, 100.0)


static func weighted(parts: Dictionary) -> float:
	var result := 0.0
	for key in WEIGHTS:
		result += WEIGHTS[key] * parts[key]
	return result


static func mean(values: Array) -> float:
	assert(not values.is_empty())
	var total := 0.0
	for v in values:
		total += v
	return total / values.size()


static func depth_score(costs: Array, ready_slot: bool) -> float:
	if costs.is_empty(): return 0.0
	if ready_slot: return 0.4 * mean(costs)
	var rest := costs.duplicate()
	rest.sort()
	var best: float = rest.pop_front()
	return best if rest.is_empty() else 0.6 * best + 0.4 * mean(rest)


static func useful(item: Dictionary, edge: Dictionary) -> bool:
	return item.ammo > 0 and not item.hidden and edge.get(item.color, 0) >= item.ammo * GOOD_FRACTION


# Сколько разных цветов осталось, даже если доступ к ним пока закрыт.
static func color_score(board: Level, edge: Dictionary) -> float:
	var remaining := {}
	for color in board.cells:
		if color != "":
			remaining[color] = true
	if board.pipe_extra:
		remaining[board.pipe_key] = true
	for key in board.barrier_cost():
		remaining[key] = true
	if remaining.is_empty(): return 0.0
	var reachable := 0
	for color in remaining:
		reachable += int(edge.has(color))
	return 100.0 * (1.0 - float(reachable) / remaining.size())


# Сколько запусков нужно, чтобы открыть полезную группу. Узел связки общий
# для всех колонок. Учитываем объединение зависимостей без повторного счёта.
static func depths(cols: Array, edge: Dictionary, board: Level = null) -> Array:
	var graph := {}
	var lanes := []
	for c in cols.size():
		var lane := []
		for i in cols[c].size():
			var item: Dictionary = cols[c][i]
			var key: int = item.get("pair",-1-c-i*cols.size())
			if not graph.has(key):
				graph[key] = {"needs":{}, "blocked":false, "good":false, "count":0,
					"size":item.get("group_size",2) if item.has("pair") else 1}
			var node: Dictionary = graph[key]
			node.count += 1
			if lane and lane.back() != key:
				node.needs[lane.back()] = true
			lane.append(key)
			var lock: String = item.get("lock","")
			if (board.is_locked(lock) if board else not lock.is_empty()) or item.get("waiting_key",false):
				node.blocked = true
			var unseen: bool = item.get("hidden",item.get("hide",false)) or (i > 0 and item.get("pipe",false))
			if not unseen and item.ammo > 0 and edge.get(item.color,0) >= item.ammo * GOOD_FRACTION:
				node.good = true
		lanes.append(lane)
	var result := []
	for lane in lanes:
		if lane.is_empty(): continue
		var depth := DEPTH.size()-1
		for key in lane:
			if not graph[key].good: continue
			var seen := {}
			var todo := [key]
			while todo and seen.size() <= depth:
				var k = todo.pop_back()
				if seen.has(k): continue
				var node: Dictionary = graph[k]
				if node.blocked or node.count != node.size or node.needs.has(key):
					seen.clear()
					break
				seen[k] = true
				todo.append_array(node.needs.keys())
			if todo.is_empty() and seen.has(key) and seen.size() <= depth:
				depth = seen.size()-1
			if depth == 0: break
		result.append(depth)
	return result


# В запасе только полностью вернувшиеся группы. Летящие в ячейку
# участники уже входят в occupied, но пока недоступны для запуска.
static func actions(sim, board: Level, cols: Array, slots: Array, free: int) -> Array:
	var result := []
	for action in sim.moves(cols,slots,{},board):
		if action.group.size() > free: continue
		if action.group.any(func(s): return s.hidden or s.get("waiting_key",false)): continue
		result.append(action)
	return result


# Оценка V на три последовательных запуска. Время одновременных
# выстрелов и фактические возвраты отдельно проверяет mechanic_replay.
static func route_value(sim, board: Level, cols: Array, slots: Array, action: Dictionary,
		occupied: int, step := 0) -> float:
	var copy := board.copy_board()
	var group: Array = action.group.duplicate(true)
	var before: int = sim.total_ammo(group)
	sim.fire_group(copy,group)
	var left: int = sim.total_ammo(group)
	var hits := before-left
	var parked: bool = action.slot >= 0
	if parked and hits == 0: return -INF
	var added := group.size() * (int(left > 0) - int(parked))
	if occupied + added > Level.SLOTS: return -INF
	var value := hits * pow(0.8,step) - added * (4.0 + occupied)
	if step == 2: return value
	var next_cols := cols.duplicate()
	var next_slots := slots.duplicate()
	if parked:
		next_slots.remove_at(action.slot)
	else:
		for c in action.columns:
			next_cols[c] = next_cols[c].slice(1)
	if left > 0:
		next_slots.append(group)
	var best := 0.0
	for move in actions(sim,copy,next_cols,next_slots,Game.MAX_ON_BELT):
		best = maxf(best,route_value(sim,copy,next_cols,next_slots,move,occupied+added,step+1))
	return value + best


static func choice_score(values: Array) -> float:
	if values.is_empty(): return 0.0
	if values.max() <= 0.0: return 100.0
	var threshold: float = values.max() * CLOSE_TO_BEST
	var viable := 0
	for value in values:
		viable += int(value >= threshold)
	return 100.0 * (1.0 - float(viable) / values.size())


static func snapshot(sim, board: Level, edge: Dictionary, cols: Array, slots: Array,
		occupied: int, free: int) -> Dictionary:
	var costs := depths(cols,edge,board).map(func(i): return DEPTH[i])
	var values := []
	var hidden := 0.0
	var weight := 0.0
	var ready_slot := false
	for action in actions(sim,board,cols,slots,free):
		if action.slot >= 0 and action.group.any(func(s): return useful(s,edge)):
			ready_slot = true
		values.append(route_value(sim,board,cols,slots,action,occupied))
	for lane in cols:
		for i in range(1,lane.size()):
			var w := 1.0 / (i*i)
			weight += w
			if lane[i].hidden: hidden += w
	return {"G":depth_score(costs,ready_slot),"C":color_score(board,edge),
		"V":choice_score(values),"S":100.0*hidden/maxf(weight,0.001)}


static func summarize(bands: Array, events: int, starts: int, pressured: int, frames: int) -> Dictionary:
	var parts := {}
	var scores := []
	for key in WEIGHTS: parts[key] = 0.0
	var planning := minf(100.0, 20.0 * events * 40.0 / starts)
	for band in bands:
		if band.frames == 0: continue
		var row: Dictionary = band.metrics.duplicate()
		row.H = PRESSURE[band.peak]
		row.A = 100.0 * band.left / band.ammo if band.ammo > 0 else 0.0
		row.P = planning
		for key in WEIGHTS: parts[key] += row[key]
		scores.append(weighted(row))
	for key in WEIGHTS: parts[key] /= scores.size()
	var highest := scores.duplicate()
	highest.sort()
	var peak := mean(highest.slice(-ceili(0.2 * highest.size())))
	var duration := 100.0 * pressured / frames
	var raw := 0.60 * mean(scores) + 0.30 * peak + 0.10 * duration
	return {"raw": raw, "parts": parts, "profile": scores, "peak": peak,
		"duration": duration, "events": events, "launches": starts}
