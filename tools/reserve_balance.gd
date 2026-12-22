extends "res://tools/queue_balance.gd"

# Офлайн-подбор для одиночных пушек. Цели для пяти образцов №120.
const BANDS := {"E":[0.30,0.40],"M":[0.15,0.25],"H":[0.05,0.10],"V":[0.0,0.05],"T":[0.10,0.20]}
# Когда перед запуском свободно одно место на ленте и заполнен запас,
# приоритет запаса перестаёт впускать новые цвета.
const POOL := Level.SLOTS + Game.MAX_ON_BELT - 1
const SAMPLES := 10
const CANDIDATES := 24


# Сначала находим последовательность нужных цветов. На каждом шаге
# пересчитываем край после выстрелов, используем реальные заряды очереди.
static func sequence(board: Level, cols: Array, depth: int, random: RandomNumberGenerator) -> Array:
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	var pool := []
	for col in cols:
		pool.append_array(col.slice(depth-1))
	var path := []
	for step in pool.size():
		var edge := Builder.Access.targets(sim)
		var best := -1
		var high := 0.0
		for i in pool.size():
			var item: Dictionary = pool[i]
			var hits := mini(item.ammo,edge.get(item.color,0))
			var score := (hits+10*int(hits == item.ammo))*random.randf_range(0.7,1.3)
			if score > high:
				best = i
				high = score
		if best < 0:
			path.append_array(pool)
			break
		var pick: Dictionary = pool.pop_at(best)
		sim.simulate_laps(pick.color,pick.ammo)
		path.append(pick)
	return path


# Меняем местами целые заряды. Скрытые позиции, длины колонок и
# обязательные пустые запуски перед первым полезным остаются на месте.
static func arrange_chain(board: Level, source: Dictionary, seed_value: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var entry := source.duplicate(true)
	var cols: Array = entry.columns
	var start: int = entry.depth-1
	var path := sequence(board,cols,entry.depth,random).duplicate(true)
	var lanes := []
	for i in cols.size():
		if cols[i].size() > start:
			lanes.insert(random.randi_range(0,lanes.size()),i)
	if lanes.is_empty() or path.is_empty():
		return {}
	# Длинные серии в одной колонке требуют выбора нужной ветки.
	# При коротких сериях нужные цвета чаще открываются параллельно.
	var batch := random.randi_range(3,13)
	var cursor := 0
	var rows := []
	rows.resize(cols.size())
	rows.fill(start)
	while lanes:
		var lane: int = lanes.pop_front()
		var col: Array = cols[lane]
		for i in mini(batch,col.size()-rows[lane]):
			var item: Dictionary = col[rows[lane]]
			item.color = path[cursor].color
			item.ammo = path[cursor].ammo
			cursor += 1
			rows[lane] += 1
		if rows[lane] < col.size():
			lanes.append(lane)
	if random.randf() < 0.5:
		split_charge(board,cols,random.randi_range(0,3))
	return entry


# Если серии не помогли, оставляем цвет в одной колонке на несколько
# ходов. Приоритет получает предыдущая колонка цвета, пока в ней есть
# место. У первой полезной пушки сохраняем открытую позицию.
static func cluster(board: Level, source: Dictionary, seed_value: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var entry := source.duplicate(true)
	var cols: Array = entry.columns
	var start: int = entry.depth-1
	var path := sequence(board,cols,entry.depth,random).duplicate(true)
	var rows := []
	rows.resize(cols.size())
	rows.fill(start)
	var previous := {}
	for item in path:
		var best := -1
		var highest := -INF
		for i in cols.size():
			if rows[i] >= cols[i].size() or (previous.is_empty() and cols[i][start].hide):
				continue
			var score: float = random.randf_range(0.0,2.0) - rows[i]
			if previous.get(item.color,-1) == i:
				score += 12.0
			if score > highest:
				highest = score
				best = i
		if best < 0:
			return {}
		var target: Dictionary = cols[best][rows[best]]
		target.color = item.color
		target.ammo = item.ammo
		previous[item.color] = best
		rows[best] += 1
	return entry


# Быстрый фильтр. До насыщения объединяем ленту и запас. Возвращаем
# недострелянный остаток и снова проверяем его после открытия других цветов.
# Считаем только остановки, где цвет можно взять с вершины колонки.
static func probe(board: Level, cols: Array, seed_value: int) -> String:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	var queues := cols.duplicate(true)
	var active := []
	while sim.blocks_left() > 0:
		while active.size() < POOL and queues:
			var c := random.randi_range(0,queues.size()-1)
			active.append(queues[c].pop_front())
			if queues[c].is_empty():
				queues.remove_at(c)
		var hits := 0
		var visible := Builder.Access.targets(sim)
		for i in range(active.size()-1,-1,-1):
			var item: Dictionary = active[i]
			if not visible.has(item.color):
				continue
			var used := sim.simulate_laps(item.color,item.ammo)
			hits += used
			item.ammo -= used
			if item.ammo == 0:
				active.remove_at(i)
		if hits == 0:
			return "front" if queues.any(func(q): return visible.has(q[0].color)) else "buried"
	return "clear"


func shortlist(board: Level, goal: Dictionary, slot: int, fallback := false) -> Array:
	var others := board.campaign_layouts.duplicate()
	var source: Dictionary = others.pop_at(slot)
	var seen := {}
	var options := []
	for k in range(CANDIDATES, CANDIDATES+12) if fallback else range(CANDIDATES):
		var seed_value: int = goal.level*10000+slot*100+k
		var entry := cluster(board,source,seed_value) if fallback else arrange_chain(board,source,seed_value)
		if entry.is_empty() or not validate(board,goal,entry,others):
			continue
		var signature := Builder.signature(entry.columns)
		if seen.has(signature):
			continue
		seen[signature] = true
		var results := []
		for i in SAMPLES:
			results.append(probe(board,entry.columns,900+i))
		var band: Array = BANDS[goal.tier]
		var rate := float(results.count("clear"))/SAMPLES
		var cost := absf(rate-(band[0]+band[1])*0.5) + 2.0*results.count("buried")/SAMPLES
		options.append({"step":k,"entry":entry,"cost":cost,"clear":results.count("clear"),"buried":results.count("buried")})
	options.sort_custom(func(a,b): return a.cost < b.cost if a.cost != b.cost else a.step < b.step)
	return options.slice(0,2 if fallback else 4)


# На сцене проверяем и исходный вариант. Если все кандидаты провалили
# планирование, сохраняем исходный вариант и явно сообщаем об этом.
static func score_scene(goal: Dictionary, plans: Array, blind: Array) -> Dictionary:
	var failed := plans.filter(func(r): return r.outcome != "clear").size()
	var wins := blind.filter(func(r): return r.outcome == "clear").size()
	var buried := blind.filter(func(r): return r.tail >= 180 and not r.get("active_useful",true) and not r.front_useful).size()
	var band: Array = BANDS[goal.tier]
	var rate := float(wins)/maxi(1,blind.size())
	var error := absf(rate-clampf(rate,band[0],band[1]))
	return {"failed":failed,"wins":wins,"buried":buried,"count":blind.size(),
		"cost":failed*1000.0 + error + 2.0*buried/maxi(1,blind.size())}


func refine(board: Level, goal: Dictionary, slot: int, evaluate_scene: Callable) -> Dictionary:
	var options := shortlist(board,goal,slot)
	options.push_front({"step":-1,"entry":board.campaign_layouts[slot].duplicate(true)})
	var best := {}
	var log := []
	for phase in 2:
		if phase == 1:
			if best.score.step >= 0 or best.score.cost == 0:
				break
			options = shortlist(board,goal,slot,true)
		for option in options:
			var result: Dictionary = await evaluate_scene.call(board,option.entry,slot)
			result.step = option.step
			log.append(result)
			if best.is_empty() or (not result.failed and result.cost < best.score.cost):
				best = {"entry":option.entry,"score":result}
	best.log = log
	return best
