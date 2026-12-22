extends "res://tools/joint_balance.gd"

# Одиночные пушки на мозаике без устройств. Карту фиксируем до подбора.
const BUDGET := 24
const PROBES := 8
const FINALISTS := 4


# Короткий прогноз по последовательным кругам. В каждой трети нужны
# доступные цели и возможность ошибиться при выборе из колонок.
class Pilot extends "res://tools/queue_simulation.gd":
	var total := 0
	var windows := [0,0,0]

	func moves(columns: Array, slots: Array, stalled: Dictionary, board: Level = null) -> Array[Dictionary]:
		var options := super.moves(columns,slots,stalled,board)
		if slots.size() < Level.SLOTS:
			var edge := visible_counts(board)
			var useful := false
			var empty := false
			for action in options:
				if edge.has(action.group[0].color):
					useful = true
				elif action.slot < 0:
					empty = true
			if useful and empty:
				windows[mini(2,3*board.destroyed/total)] += 1
		return options


static func phase_count(windows: Array) -> int:
	return windows.size()-windows.count(0)


static func deviation(goal: Dictionary, rate: float) -> float:
	var band: Array = BANDS[goal.tier]
	return absf(rate-clampf(rate,band[0],band[1]))


# Пока у края есть другие цели, откладываем один цвет. Так часть
# внутренних цветов можно открыть позже, не изменяя сами блоки.
static func defer_color(board: Level, path: Array[Dictionary], random: RandomNumberGenerator) -> Array[Dictionary]:
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	var need := Builder.demand(board)
	var colors := need.keys()
	colors.sort_custom(func(a,b): return need[a] > need[b])
	var key: String = colors[random.randi_range(0,mini(3,colors.size()-1))]
	var ordered: Array[Dictionary] = []
	while path:
		var edge := Builder.Access.targets(sim)
		var best := -1
		var highest := 0.0
		for i in path.size():
			var item: Dictionary = path[i]
			var score := float(mini(item.ammo,edge.get(item.color,0)))
			if item.color == key:
				score *= 0.01
			if score > highest:
				highest = score
				best = i
		if best < 0:
			ordered.append_array(path)
			break
		var pick: Dictionary = path.pop_at(best)
		sim.simulate_laps(pick.color,pick.ammo)
		ordered.append(pick)
	return ordered


# Каждый отрезок пути начинается с пересчёта видимых целей. Сдвигаем
# вперёд пушку, нужную за следующим слоем, и оставляем путь через другую
# колонку. Делим часть зарядов на два запуска без изменения расхода.
func weave(board: Level, plan: Dictionary, goal: Dictionary, slot: int, step: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = plan.level*100000 + slot*1000 + 100 + step
	var path := builder.route(board,goal,random)
	if path.size() < goal.pandas_min or path.size() > goal.pandas_max:
		return {}
	if step%2 == 0:
		path = defer_color(board,path,random)
	var depth := Builder.depth_for(goal,slot)
	var edge := Builder.Access.targets(board)
	var order := []
	var cols: Array[Array] = []
	for c in goal.columns:
		order.insert(random.randi_range(0,order.size()),c)
		cols.append([])
	for row in depth-1:
		for c in order:
			var from_end: bool = c != order[0] and random.randf() < 0.55
			var pos := path.size()-1 if from_end else 0
			while pos >= 0 and pos < path.size() and edge.has(path[pos].color):
				pos += -1 if from_end else 1
			if pos < 0 or pos >= path.size():
				return {}
			cols[c].append(path.pop_at(pos))
	if depth == 3:
		for c in order:
			var pos := path.find_custom(func(p): return edge.has(p.color))
			if pos < 0:
				return {}
			cols[c].append(path.pop_at(pos))
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	# Учитываем уже размещённые пушки в порядке их открытия.
	for row in cols[0].size():
		for c in order:
			var item: Dictionary = cols[c][row]
			sim.simulate_laps(item.color,item.ammo)
	var count := path.size()+cols.size()*cols[0].size()
	for j in range(path.size()-1,-1,-1):
		if count < goal.pandas_max and path[j].ammo >= Level.MIN_AMMO*2 and random.randf() < 0.45:
			path[j].ammo -= Level.MIN_AMMO
			path.insert(j+1,{"color":path[j].color,"ammo":Level.MIN_AMMO,"hide":false})
			count += 1
	var batch := random.randi_range(4,11)
	var cursor := 0
	for phase in 3:
		var front := Builder.Access.targets(sim)
		var future := []
		for i in range(path.size()-1,0,-1):
			if not front.has(path[i].color):
				future.append(i)
		var width := random.randi_range(1,3) if phase == 0 else 1
		for i in mini(future.size(),width*(cols.size()-1)):
			var lane: int = order[(cursor+1+i%(cols.size()-1))%cols.size()]
			if cols[lane].size() < count/cols.size():
				cols[lane].append(path.pop_at(future[i]))
		# Бюджет отрезка пропорционален оставшемуся заряду.
		var remaining := 0
		for item in path:
			remaining += item.ammo
		var budget := ceili(float(remaining)/(3-phase))
		while path and budget > 0:
			var lane: int = order[cursor]
			cursor = (cursor+1)%cols.size()
			var room: int = count/cols.size()+int(lane < count%cols.size())-cols[lane].size()
			for i in mini(room,batch):
				if path.is_empty() or budget <= 0:
					break
				var item: Dictionary = path.pop_front()
				cols[lane].append(item)
				sim.simulate_laps(item.color,item.ammo)
				budget -= item.ammo
	assert(path.is_empty())
	builder.mark_hidden(cols,plan,random)
	for c in order:
		if cols[c].size() < depth:
			return {}
		var first: Dictionary = cols[c][depth-1]
		if first.hide and edge.has(first.color):
			for i in range(depth,cols[c].size()):
				if not cols[c][i].hide:
					cols[c][i].hide = true
					first.hide = false
					break
			if first.hide:
				return {}
	return {"columns":cols,"depth":depth,"attempt":step+100}


func estimate(board: Level, goal: Dictionary, entry: Dictionary) -> Dictionary:
	var pilot := Pilot.new()
	pilot.total = board.blocks_left()
	var random := RandomNumberGenerator.new()
	random.seed = 1900
	var cleared := pilot.play(board,entry.columns,Pilot.EXPERIENCED,random)
	var won := 0
	var buried := 0
	for trial in PROBES:
		var outcome := probe(board,entry.columns,1800+trial)
		won += int(outcome == "clear")
		buried += int(outcome == "buried")
	var rate := float(won)/PROBES
	var cost := deviation(goal,rate) + float(buried)/PROBES + 0.12*pilot.windows.count(0)
	if not cleared:
		cost += 0.25
	return {"rate":rate,"cost":cost,"windows":pilot.windows,"buried":buried}


func finalists(board: Level, plan: Dictionary, goal: Dictionary, slot: int) -> Array:
	var others := board.campaign_layouts.duplicate()
	var original: Dictionary = others.pop_at(slot)
	var seen := {Builder.signature(original.columns):true}
	var options := []
	for step in BUDGET:
		var pick := weave(board,plan,goal,slot,step)
		if pick.is_empty() or not validate(board,goal,pick,others):
			continue
		var signature := Builder.signature(pick.columns)
		if seen.has(signature):
			continue
		seen[signature] = true
		options.append({"entry":pick,"step":step,"sample":estimate(board,goal,pick)})
	options.sort_custom(func(a,b):
		if a.sample.cost == b.sample.cost: return a.step < b.step
		return a.sample.cost < b.sample.cost)
	options = options.slice(0,FINALISTS)
	options.push_front({"entry":original,"step":-1,"sample":estimate(board,goal,original)})
	return options


# Сравнение ведётся внутри одной очереди. Победы на соседних вариантах
# не могут компенсировать проигрыш планировщика или высокую долю спама.
static func grade(goal: Dictionary, sample: Dictionary, plans: Array, mistakes: Array, blind: Array) -> Dictionary:
	var failed := plans.any(func(r): return r.outcome != "clear")
	var losses := mistakes.filter(func(r): return r.outcome != "clear").size()
	var pressure := mistakes.filter(func(r): return r.parked_wrong and r.outcome == "clear").size()
	var coverage := 0
	for run in plans:
		coverage += phase_count(run.windows)
	var rate := float(blind.count("clear"))/maxi(1,blind.size())
	var error := 0.75*deviation(goal,rate) + 0.25*deviation(goal,sample.rate)
	var cost := 100.0*int(failed) + error + 0.035*(9-coverage) + 0.05*(3-pressure) + losses*0.25
	return {"failed":failed,"losses":losses,"pressure":pressure,"coverage":coverage,"rate":rate,
		"error":error,"cost":cost,"trials":blind.size(),"probe":sample.rate}


static func eligible(goal: Dictionary, base: Dictionary, score: Dictionary) -> bool:
	if score.failed or score.losses > 0 or score.trials == 0:
		return false
	if score.coverage < base.coverage or score.pressure < base.pressure:
		return false
	var ceiling: float = BANDS[goal.tier][1]
	return score.rate <= maxf(ceiling,base.rate) and score.cost < base.cost-0.000001


func refine_slot(board: Level, plan: Dictionary, goal: Dictionary, slot: int, check: Callable) -> Dictionary:
	var saved: Dictionary = board.campaign_layouts[slot]
	var options := finalists(board,plan,goal,slot)
	var log := []
	var best := {}
	var base := {}
	var passed := 0
	for option in options:
		board.campaign_layouts[slot] = option.entry
		var score: Dictionary = await check.call(board,slot,option.sample,base)
		board.campaign_layouts[slot] = saved
		log.append({"step":option.step,"score":score})
		if option.step == -1:
			base = score
		else:
			if not eligible(goal,base,score):
				continue
			passed += 1
		if best.is_empty() or score.cost < best.score.cost:
			best = {"entry":option.entry,"step":option.step,"score":score}
		if passed >= 2 or (passed == 1 and score.coverage == 9 and score.error == 0):
			break
	best.log = log
	best.slot = slot+1
	best.in_band = deviation(goal,best.score.rate) == 0 and not best.score.failed
	return best


# Запасной проход только для очередей, где не удалось снизить слишком
# высокий результат спама. Используем очереди первого прохода на том же
# поле с той же глубиной. Меняем порядок у двух границ по сумме зарядов.
static func rearrange(source: Dictionary, key: int) -> Dictionary:
	var entry := source.duplicate(true)
	var random := RandomNumberGenerator.new()
	random.seed = key
	var changes := 0
	for col in entry.columns:
		var total := 0
		for item in col:
			total += item.ammo
		for phase in [1,2]:
			var amount := 0
			var pos := 0
			while pos < col.size() and 3*amount < phase*total:
				amount += col[pos].ammo
				pos += 1
			pos = maxi(pos,entry.depth)
			if pos+1 >= col.size():
				continue
			var next := random.randi_range(pos+1,mini(col.size()-1,pos+3))
			if col[pos].color != col[next].color:
				shift(col,next,1,pos)
				changes += 1
	return entry if changes >= 2 else {}


func retry_slot(board: Level, goal: Dictionary, slot: int, templates: Array, pick: Dictionary, check: Callable) -> Dictionary:
	if pick.step != -1 or pick.score.rate <= BANDS[goal.tier][1]:
		return pick
	var others := board.campaign_layouts.duplicate()
	var saved: Dictionary = others.pop_at(slot)
	var seen := {Builder.signature(saved.columns):true}
	var options := []
	for lane in templates.size():
		if templates[lane].depth != saved.depth:
			continue
		for trial in 3:
			var step := 100 + 10*lane + trial
			var entry := rearrange(templates[lane],goal.level*10000+slot*1000+step)
			if entry.is_empty() or not validate(board,goal,entry,others):
				continue
			var signature := Builder.signature(entry.columns)
			if seen.has(signature):
				continue
			seen[signature] = true
			options.append({"entry":entry,"step":step,"sample":estimate(board,goal,entry)})
	options.sort_custom(func(a,b):
		if a.sample.cost == b.sample.cost: return a.step < b.step
		return a.sample.cost < b.sample.cost)
	for option in options.slice(0,FINALISTS):
		board.campaign_layouts[slot] = option.entry
		var score: Dictionary = await check.call(board,slot,option.sample,pick.score)
		board.campaign_layouts[slot] = saved
		pick.log.append({"step":option.step,"score":score})
		if eligible(goal,pick.score,score):
			pick.entry = option.entry
			pick.step = option.step
			pick.score = score
			pick.in_band = deviation(goal,score.rate) == 0
			break
	return pick
