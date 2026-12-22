extends RefCounted

# Баланс одиночных панд. Вход — снимки сцены, прогноз меняет только копии поля.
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
	return not item.hidden and edge.get(item.color, 0) >= item.ammo * GOOD_FRACTION


# Сколько разных цветов осталось, даже если доступ к ним пока закрыт.
static func color_score(board: Level, edge: Dictionary) -> float:
	var remaining := {}
	for color in board.cells:
		if color != "":
			remaining[color] = true
	if remaining.is_empty(): return 0.0
	var reachable := 0
	for color in remaining:
		reachable += int(edge.has(color))
	return 100.0 * (1.0 - float(reachable) / remaining.size())


# Прогноз на три последовательных запуска. После каждого можно сменить
# колонку или взять панду из запаса. Скрытый цвет заранее не используем.
# Считаем потраченные заряды с дисконтом и стоимость новых занятых мест.
static func route_value(board: Level, cols: Array, slots: Array, move: int,
		occupied: int, step: int = 0) -> float:
	var parked := move >= cols.size()
	var item: Dictionary
	if parked:
		item = slots[move - cols.size()]
	else:
		if cols[move].is_empty(): return -INF
		item = cols[move][0]
		if item.hidden or board.is_locked(item.lock): return -INF
	var copy := board.copy_board()
	var hits := copy.simulate_lap(item.color, item.ammo)
	if parked and hits == 0: return -INF
	var left: int = item.ammo - hits
	var added := int(left > 0) - int(parked)
	if occupied + added > Level.SLOTS: return -INF
	var value := hits * pow(0.8, step) - added * (4.0 + occupied)
	if step == 2: return value
	var next_cols := cols.duplicate()
	var next_slots := slots.duplicate()
	if parked:
		next_slots.remove_at(move - cols.size())
	else:
		next_cols[move] = cols[move].slice(1)
	if left > 0:
		next_slots.append({"color": item.color, "ammo": left})
	var best := 0.0
	for k in next_cols.size() + next_slots.size():
		var future := route_value(copy, next_cols, next_slots, k, occupied + added, step + 1)
		best = maxf(best, future)
	return value + best


static func choice_score(values: Array) -> float:
	if values.is_empty(): return 0.0
	if values.max() <= 0.0: return 100.0
	var threshold: float = values.max() * CLOSE_TO_BEST
	var viable := 0
	for value in values:
		viable += int(value >= threshold)
	return 100.0 * (1.0 - float(viable) / values.size())


static func snapshot(board: Level, edge: Dictionary, cols: Array, slots: Array, occupied: int) -> Dictionary:
	var costs := []
	var values := []
	var hidden := 0.0
	var weight := 0.0
	var ready_slot := false
	for i in slots.size():
		ready_slot = ready_slot or useful(slots[i], edge)
		values.append(route_value(board, cols, slots, cols.size() + i, occupied))
	for c in cols.size():
		var lane: Array = cols[c]
		if lane.is_empty(): continue
		var locked := board.is_locked(lane[0].lock)
		var depth := 4
		for i in lane.size():
			if i > 0:
				var w: float = 1.0 / (i * i)
				weight += w
				if lane[i].hidden: hidden += w
			if not locked and useful(lane[i], edge):
				depth = mini(depth, i)
		costs.append(DEPTH[depth])
		if not locked:
			values.append(route_value(board, cols, slots, c, occupied))
	return {"G": depth_score(costs, ready_slot), "C": color_score(board, edge),
		"V": choice_score(values), "S": 100.0 * hidden / maxf(weight, 0.001)}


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
