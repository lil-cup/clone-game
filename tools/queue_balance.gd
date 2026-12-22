extends RefCounted

const Builder = preload("res://tools/path_queues.gd")
const Goals = Builder.Goals
const Model = Goals.Model
const MAX_STEPS := 12
const X31 := 16.1665013130758
const X26 := 29.7359713440213
var builder := Builder.new()


# D считаем только на пройденных попытках. Поражения учитываются отдельно.
static func metrics(goal: Dictionary, runs: Array, spam: Array, seconds: int) -> Dictionary:
	var parts := {}
	var raws := []
	var failures := []
	var time_cost := 0.0
	for run in runs:
		if run.outcome != "clear":
			failures.append(run.outcome)
			continue
		raws.append(run.raw)
		for key in Model.WEIGHTS:
			parts[key] = parts.get(key,0.0) + run.parts[key]
		if seconds > 0:
			time_cost += maxf(0.0,run.frames/60.0-seconds*(1.0-goal.reserve))
	var d := -1.0
	var driver := ""
	var weight := -1.0
	if not raws.is_empty():
		d = Model.normalize(Model.mean(raws),X31,X26)
		for key in parts:
			parts[key] /= raws.size()
			var contribution: float = parts[key]*Model.WEIGHTS[key]
			if contribution > weight:
				weight = contribution
				driver = key
	var wins := spam.count("clear")
	var error := absf(d-goal.d_target)
	var cost := failures.size()*1000.0 + error + 50.0*wins/maxi(1,spam.size()) + time_cost/runs.size()
	return {"d":d,"parts":parts,"driver":driver,"failures":failures,"spam":wins,
		"time_cost":time_cost,"cost":cost,"within":d >= goal.d_min and d <= goal.d_max}


static func reason(goal: Dictionary, score: Dictionary) -> String:
	if "timeout" in score.failures or score.time_cost > 0:
		return "timer"
	if score.failures or (score.d > goal.d_max and score.driver in ["H","A"]):
		return "reserve"
	if score.spam > 0 or score.d < goal.d_min:
		return "easy"
	return "access" if score.driver == "C" else "choice"


# Передвигаем один участок одной колонки. Видимость по позициям сохраняется.
static func shift(col: Array, first: int, length: int, to: int) -> void:
	var hidden := col.map(func(p): return p.hide)
	var section := col.slice(first,first+length)
	for i in length:
		col.remove_at(first)
	for i in length:
		col.insert(to+i,section[i])
	for i in col.size():
		col[i].hide = hidden[i]


# Остатки первого круга прогнозируем на копии. Переносим часть заряда
# между двумя пандами одного цвета, не меняя их порядок и общий расход.
static func split_charge(board: Level, cols: Array, index: int) -> Dictionary:
	var pairs := []
	var seen := {}
	var sim := board.copy_board()
	sim.cache_lane_fronts()
	for row in board.blocks_left():
		var found := false
		for c in cols.size():
			if row >= cols[c].size():
				continue
			found = true
			var item: Dictionary = cols[c][row]
			if seen.has(item.color):
				var prev: Dictionary = seen[item.color]
				if prev.amount > 0:
					pairs.append({"a":prev.at,"b":[c,row],"amount":prev.amount})
			var used := sim.simulate_lap(item.color,item.ammo)
			seen[item.color] = {"at":[c,row],"amount":item.ammo-maxi(used,Level.MIN_AMMO)}
		if not found:
			break
	if pairs.is_empty():
		return {}
	pairs.sort_custom(func(a,b): return a.amount > b.amount)
	var step: Dictionary = pairs[index%pairs.size()]
	cols[step.a[0]][step.a[1]].ammo -= step.amount
	cols[step.b[0]][step.b[1]].ammo += step.amount
	step.kind = "charge"
	return step


static func propose(board: Level, cols: Array, depth: int, cause: String, k: int) -> Dictionary:
	if k%4 == 2 or (k == 0 and cause in ["timer","reserve"]):
		return split_charge(board,cols,k/4)
	var c := (k + k/cols.size()) % cols.size()
	var col: Array = cols[c]
	var start := depth-1
	var room := col.size()-start
	if room < 3:
		return {}
	var length := mini(room-1,2+(k%4))
	var first := col.size()-length
	var to := start + mini(room-length-1,k%3)
	if cause in ["timer","reserve","access"] and k%2 == 0:
		length = 1
		first = start
		to = start+room/2
	shift(col,first,length,to)
	return {"kind":"order","column":c,"from":first,"length":length,"to":to}


func validate(board: Level, goal: Dictionary, entry: Dictionary, others: Array) -> bool:
	var cols: Array[Array] = []
	cols.assign(entry.columns)
	if not Builder.balanced(Builder.demand(board),cols,goal):
		return false
	var edge := Builder.Access.targets(board)
	var good := false
	for col in cols:
		if col.size() < entry.depth:
			return false
		for j in entry.depth-1:
			if edge.has(col[j].color):
				return false
		var item: Dictionary = col[entry.depth-1]
		if not item.hide and edge.get(item.color,0) >= item.ammo*Model.GOOD_FRACTION:
			good = true
	if not good:
		return false
	for other in others:
		if Builder.signature(other.columns) == Builder.signature(cols):
			return false
	for proof in 3:
		if builder.solved(board,cols,proof):
			entry.proof = proof
			return true
	return false


func tune(board: Level, goal: Dictionary, slot: int, evaluate: Callable) -> Dictionary:
	var others := board.campaign_layouts.duplicate()
	var best: Dictionary = others.pop_at(slot).duplicate(true)
	var score: Dictionary = await evaluate.call(board,best,slot)
	var log := [{"initial":score}]
	var choices := [{"entry":best,"step":-1,"score":score}]
	var stop := "budget"
	for k in MAX_STEPS:
		if score.within and score.failures.is_empty() and not score.spam and score.time_cost == 0:
			stop = "target"
			break
		var cause := reason(goal,score)
		var trial := best.duplicate(true)
		var change := propose(board,trial.columns,trial.depth,cause,k)
		var row := {"step":k,"cause":cause,"change":change,"accepted":false}
		log.append(row)
		if change.is_empty() or not validate(board,goal,trial,others):
			row.rejected = "invalid_or_no_proof"
			continue
		var result: Dictionary = await evaluate.call(board,trial,slot)
		row.result = result
		if result.failures.is_empty():
			choices.append({"entry":trial,"step":k,"score":result})
		if result.cost < score.cost and result.failures.is_empty():
			score = result
			best = trial
			row.accepted = true
	if not score.failures.is_empty():
		stop = "no_reliable_solution"
	elif score.within and not score.spam and score.time_cost == 0:
		stop = "target"
	return {"entry":best,"log":log,"stop":stop,"score":score,"choices":choices}


# При сдвиге границы меняется число клеток. Компенсируем только разницу
# в расходе, без изменения порядка, видимости или числа панд.
static func reconcile(cols: Array, need: Dictionary) -> bool:
	var groups := {}
	for col in cols:
		for item in col:
			if not groups.has(item.color):
				groups[item.color] = []
			groups[item.color].append(item)
	if groups.size() != need.size() or not groups.has_all(need.keys()):
		return false
	for key in groups:
		var items: Array = groups[key]
		if need[key] < items.size()*Level.MIN_AMMO:
			return false
		var delta: int = need[key]
		for item in items:
			delta -= item.ammo
		for i in absi(delta):
			var pick: Dictionary = items[0]
			for item in items:
				if (item.ammo-pick.ammo)*signi(delta) < 0:
					pick = item
			pick.ammo += signi(delta)
	return true


# Граница общая для четырёх очередей. Проверяем всю карту до замены.
func region_candidate(board: Level, rows: Array, goal: Dictionary) -> Level:
	var candidate := Level.new()
	candidate.fill_map(rows)
	candidate.cache_lane_fronts()
	candidate.index = board.index
	candidate.column_count = board.column_count
	candidate.name = board.name
	candidate.settings = board.settings.duplicate(true)
	candidate.difficulty = board.difficulty
	var need := Builder.demand(candidate)
	for original in board.campaign_layouts:
		var entry: Dictionary = original.duplicate(true)
		if not reconcile(entry.columns,need) or not validate(candidate,goal,entry,candidate.campaign_layouts):
			return null
		candidate.campaign_layouts.append(entry)
	return candidate


func tune_regions(board: Level, goal: Dictionary, template: RefCounted, scores: Array,
		evaluate: Callable) -> Dictionary:
	var fit := Goals.assess_map(goal,template.source)
	var best := board
	var best_cost := 0.0
	for score in scores:
		best_cost += score.cost
	var log := []
	var selected := -1
	if fit.visible < fit.target:
		var options: Array = template.generate(goal)
		for index in options.size():
			var option: Dictionary = options[index]
			var row := {"index":index,"visible":option.targets.size(),"initial":best_cost,"accepted":false}
			log.append(row)
			if option.error >= fit.error or template.assess(goal,option.map).is_empty():
				row.rejected = "access"
				continue
			var trial := region_candidate(board,option.map,goal)
			if trial == null:
				row.rejected = "charges_depth_or_proof"
				continue
			var cost := 0.0
			row.results = []
			for i in trial.campaign_layouts.size():
				var score: Dictionary = await evaluate.call(trial,trial.campaign_layouts[i],i)
				row.results.append(score)
				cost += score.cost
				if not score.failures.is_empty():
					row.rejected = "no_reliable_solution"
					break
			if not row.has("rejected") and cost < best_cost:
				best_cost = cost
				best = trial
				selected = index
				row.accepted = true
	return {"board":best,"log":log,"selected":selected,"visible":fit.visible,"target":fit.target}


# Новая выборка для перепроверки исходной очереди и трёх лучших правок.
func select(board: Level, goal: Dictionary, slot: int, choices: Array, verify: Callable) -> Dictionary:
	var others := board.campaign_layouts.duplicate()
	others.remove_at(slot)
	var initial: Dictionary = choices.pop_front()
	choices.sort_custom(func(a,b): return a.score.cost < b.score.cost)
	var best := {}
	var log := []
	var seen := {}
	for candidate in [initial]+choices:
		var entry: Dictionary = candidate.entry
		var signature := str(entry.columns)
		if seen.has(signature) or not validate(board,goal,entry,others):
			continue
		seen[signature] = true
		var check: Dictionary = await verify.call(board,entry,slot)
		var cost: float = (candidate.score.cost + check.cost)*0.5
		# Не позволяем большой ошибке D потеряться за выигрышем против спама.
		var deviation := absf((candidate.score.d+check.d)*0.5-goal.d_target)
		cost += maxf(0.0,deviation-6.0)
		log.append({"step":candidate.step,"score":check,"cost":cost})
		if best.is_empty() or cost < best.cost:
			best = {"entry":entry,"step":candidate.step,"score":check,"cost":cost}
		if log.size() == 4:
			break
	assert(not best.is_empty())
	best.log = log
	best.stop = "verified" if best.score.failures.is_empty() else "no_stable_option"
	return best
