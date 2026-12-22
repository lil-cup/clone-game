extends "res://tools/reserve_balance.gd"

# Офлайн-подбор для мозаик и одиночных пушек. Одна геометрия на все очереди.
const MAPS_TO_TRY := 2
const ATTEMPTS := 12
const DRAWS := 8


# Шаблон проверяет силуэт, защищённые детали и допустимые целые полосы.
# При отборе разрешаем отступить от ориентира по открытому краю.
# Приоритет у последовательного открытия цветов, затем у меньшей правки.
static func maps(template: RefCounted, goal: Dictionary) -> Array:
	var pool := []
	template.expand(goal,template.source,0,pool)
	for option in pool:
		var breadth := 0.0
		for layer in option.opening.values():
			breadth += 1.0/(1+layer)
		option.rank = breadth + 0.08*option.error + 0.001*option.changed
	pool.sort_custom(func(a,b):
		if a.rank == b.rank: return str(a.map) < str(b.map)
		return a.rank < b.rank)
	var result := []
	var orders := []
	for option in pool:
		if option.opening in orders:
			continue
		orders.append(option.opening)
		result.append(option)
		if result.size() == MAPS_TO_TRY:
			break
	return result


static func mosaic(source: Level, rows: Array) -> Level:
	var board := Level.new()
	board.fill_map(rows)
	board.cache_lane_fronts()
	board.index = source.index
	board.column_count = source.column_count
	board.name = source.name
	board.settings = source.settings.duplicate(true)
	board.difficulty = source.difficulty
	return board


# Прячем начало пути за зарядами следующих слоёв. Часть поздних цветов
# выводим в соседние колонки. Длина серии задаёт, как быстро придётся
# переключить колонку. Остатки патронов проверяются на новом поле.
func layout(board: Level, plan: Dictionary, goal: Dictionary, slot: int, step: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = goal.level*100000 + slot*1000 + step
	var path := builder.route(board,goal,random)
	if path.size() < goal.pandas_min or path.size() > goal.pandas_max:
		return {}
	var depth := Builder.depth_for(goal,slot)
	var edge := Builder.Access.targets(board)
	var cols: Array[Array] = []
	var order := []
	for lane in goal.columns:
		cols.append([])
		order.insert(random.randi_range(0,order.size()),lane)
	var total := path.size()
	for row in depth-1:
		for lane in order:
			var first := 0
			while first < path.size() and edge.has(path[first].color):
				first += 1
			if first == path.size():
				return {}
			# В основной колонке один из ближайших следующих цветов.
			var last := mini(path.size()-1,first+3) if lane == order[0] else path.size()-1
			if depth >= 3:
				last = mini(first+1,path.size()-1)
			var pos := random.randi_range(first,last)
			while edge.has(path[pos].color):
				pos -= 1
			cols[lane].append(path.pop_at(pos))
	# Если до цели два пустых хода, просмотр на шаг вперёд ещё
	# не помогает. Даём каждой колонке полезную третью позицию.
	if depth >= 3:
		for lane in order:
			var pos := 0
			while pos < path.size() and not edge.has(path[pos].color):
				pos += 1
			if pos == path.size():
				return {}
			cols[lane].append(path.pop_at(pos))
	var shift := step%5
	for row in shift:
		for lane in order.slice(1):
			if cols[lane].size() >= total/goal.columns-1 or path.size() <= goal.columns:
				continue
			var pos := path.size()-1
			while pos > 0 and edge.has(path[pos].color):
				pos -= 1
			if pos > 0:
				cols[lane].append(path.pop_at(pos))
	var batch := random.randi_range(4,12)
	while path:
		for lane in order:
			var capacity: int = total/goal.columns + int(lane < total%goal.columns)
			for i in mini(path.size(),mini(batch,capacity-cols[lane].size())):
				cols[lane].append(path.pop_front())
	builder.mark_hidden(cols,plan,random)
	for lane in order:
		var col: Array = cols[lane]
		if col[depth-1].hide:
			for j in range(depth,col.size()):
				if not col[j].hide:
					col[j].hide = true
					col[depth-1].hide = false
					break
			if col[depth-1].hide:
				return {}
		if depth < 3:
			break
	return {"columns":cols,"depth":depth,"attempt":step}


func proposals(board: Level, plan: Dictionary, goal: Dictionary, slot: int) -> Array:
	var options := []
	var band: Array = BANDS[goal.tier]
	var seen := {}
	for step in ATTEMPTS:
		var entry := layout(board,plan,goal,slot,step)
		if entry.is_empty() or not validate(board,goal,entry,[]):
			continue
		var signature := Builder.signature(entry.columns)
		if seen.has(signature):
			continue
		seen[signature] = true
		var clear := 0
		var buried := 0
		for j in DRAWS:
			var result := probe(board,entry.columns,1100+j)
			clear += int(result == "clear")
			buried += int(result == "buried")
		var error := absf(float(clear)/DRAWS - (band[0]+band[1])*0.5)
		options.append({"entry":entry,"estimate":error + float(buried)/DRAWS,"step":step})
	options.sort_custom(func(a,b):
		if a.estimate == b.estimate: return a.step < b.step
		return a.estimate < b.estimate)
	return options


func draft(source: Level, template: RefCounted, plan: Dictionary) -> Array:
	var goal := Goals.profile(plan)
	var choices := []
	for option in maps(template,goal):
		var board := mosaic(source,option.map)
		var groups := []
		var cost := 0.0
		for slot in goal.layouts:
			var group := proposals(board,plan,goal,slot)
			if group.is_empty():
				break
			groups.append(group)
			cost += group[0].estimate
		if groups.size() == goal.layouts:
			choices.append({"board":board,"groups":groups,"cost":cost,"option":option})
	choices.sort_custom(func(a,b): return a.cost < b.cost if a.cost != b.cost else a.option.rank < b.option.rank)
	return choices


# Нельзя оставить часть очередей от другого рисунка. Если вариант не
# проходит проверку целиком, пробуем следующую карту или исходный набор.
func choose(source: Level, template: RefCounted, plan: Dictionary, check: Callable) -> Dictionary:
	var candidates := draft(source,template,plan)
	var goal := Goals.profile(plan)
	var log := []
	var initial := 0.0
	for slot in goal.layouts:
		var baseline: Dictionary = await check.call(source,slot)
		initial += baseline.cost
		log.append({"slot":slot,"source":true,"score":baseline})
	for candidate in candidates:
		var board: Level = candidate.board
		var cost := 0.0
		var accepted := []
		for slot in goal.layouts:
			var best := {}
			var passed := 0
			for option in candidate.groups[slot].slice(0,6):
				if not validate(board,goal,option.entry,accepted):
					continue
				# У одиночной очереди Level поворачивает колонки. Сохраняем
				# номер варианта и его старт, проверяем ровно одну очередь.
				board.campaign_layouts.resize(goal.layouts)
				board.campaign_layouts.fill(option.entry)
				var score: Dictionary = await check.call(board,slot)
				log.append({"changed":candidate.option.changed,"slot":slot,"step":option.step,"score":score})
				if score.failed:
					continue
				passed += 1
				if best.is_empty() or score.cost < best.cost:
					best = {"entry":option.entry,"cost":score.cost}
				if passed == 2 or (score.cost <= 0.10 and score.recovered):
					break
			if best.is_empty():
				break
			accepted.append(best.entry)
			cost += best.cost
		# При равенстве пробуем новый рисунок в контрольном эксперименте.
		# Порядок сложения одинаковых штрафов не должен влиять на выбор.
		if accepted.size() == goal.layouts and competitive(cost,initial):
			board.campaign_layouts = accepted
			return {"board":board,"changed":candidate.option.changed,"cost":cost,"initial":initial,"log":log}
	return {"board":source,"changed":0,"cost":initial,"initial":initial,"log":log}


static func competitive(cost: float, initial: float) -> bool:
	return snappedf(cost,0.000001) <= snappedf(initial,0.000001)
