extends "res://tools/phase_balance.gd"

const Templates = preload("res://tools/region_templates.gd")
# Число волн открытия, полезные пушки на старте. T оцениваем по времени.
const TARGET := {"E":[1,2,2,3],"M":[2,3,1,2],"H":[3,4,0,1],"V":[4,5,0,1],"T":[1,5,0,5]}


# Полосы от границы к центру. Меняем только разрешённые цвета целиком
# внутри масок, силуэт и рисунок за пределами масок защищены.
static func template_for(id: int) -> RefCounted:
	var rules := []
	match id:
		0:
			rules = [
				Templates.band(Rect2i(1,1,33,16),"OY",["YOO","YOY","OYO"]),
				Templates.band(Rect2i(2,23,31,3),"TW",["TW","WT"]),
				Templates.band(Rect2i(4,29,27,5),"BVT",["VBV","VTT","BVT"])]
		1:
			rules = [
				Templates.band(Rect2i(1,4,35,5),"PYT",["PPY","PYY","PTT"]),
				Templates.band(Rect2i(1,9,35,8),"PTB",["PTTB","PPTB","PTBB"]),
				Templates.band(Rect2i(3,28,31,7),"PBS",["PPSB","PSSB","PBB"])]
		2:
			rules = [
				Templates.band(Rect2i(0,0,35,10),"VBT",["VVBTT","VBBBT","VVBBT"]),
				Templates.band(Rect2i(0,10,35,13),"VBT",["VVBTT","VBBBT","VVTBB"]),
				Templates.band(Rect2i(0,23,35,12),"VBT",["VVBTT","VBBBT","VVBBT"])]
		3:
			rules = [
				Templates.band(Rect2i(0,0,35,10),"PTVBM",["PTVVBM","PTVBBM","PTVVB"]),
				Templates.band(Rect2i(0,10,35,15),"PTVBM",["PTVVBMM","PTVVBBM","PTVBBBM"]),
				Templates.band(Rect2i(0,25,35,10),"PTVBM",["PTVVBM","PTVBBM","PTVVB"])]
		4:
			rules = [
				Templates.band(Rect2i(0,11,33,13),"RYB",["RRYB","RYBB","RRBY","YRBB"]),
				Templates.band(Rect2i(0,24,33,8),"RYB",["RRYB","RYBB","RRBY","YRBB"])]
	return Templates.Regions.new(Templates.Trials.CARDS[id].map,rules)


# Считаем волны по доле снятого поля, а не по числу рядов пикселей.
# При подборе снимаем край равномерно, в отчёте используем реальный путь.
static func waves(first: Dictionary, total: int) -> int:
	var bands := {}
	for amount in first.values():
		if amount >= 0:
			bands[mini(4,5*int(amount)/total)] = true
	return bands.size()


static func designs(template: RefCounted, goal: Dictionary) -> Array:
	var pool := []
	template.expand(goal,template.source,0,pool)
	var start := {}
	var index := 0
	for layer in template.layers.values():
		if not start.has(layer): start[layer] = index
		index += 1
	var target: Array = TARGET[goal.tier]
	for option in pool:
		var first := {}
		for key in option.opening:
			first[key] = start[option.opening[key]]
		var count := waves(first,index)
		option.waves = count
		var distance := absi(count-clampi(count,target[0],target[1]))
		var delay := 0.0
		for color in first:
			delay += float(first[color])*option.counts[color]/(index*index)
		option.cost = distance + 0.12*option.error + 0.001*option.changed
		option.cost += delay if goal.tier == "E" else -2.0*delay
	pool.sort_custom(func(a,b):
		if a.cost == b.cost: return str(a.map) < str(b.map)
		return a.cost < b.cost)
	return pool


static func useful_front(board: Level, cols: Array) -> int:
	var edge := Builder.Access.targets(board)
	var count := 0
	for col in cols:
		count += int(edge.get(col[0].color,0) >= col[0].ammo*Model.GOOD_FRACTION)
	return count


# Разносим по колонкам заряды внутреннего слоя. Первую подсказку
# оставляем видимой. Меняются только пары цвет/заряд, маска скрытия остаётся.
static func stagger(entry: Dictionary, order: Dictionary, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lanes: Array = entry.columns
	var start := rng.randi_range(0,lanes.size()-1)
	for offset in range(1,lanes.size()):
		var col: Array = lanes[(start+offset)%lanes.size()]
		var mid := col.size()/2
		for i in [entry.depth,mid]:
			if i >= col.size()-1: continue
			var best: int = i
			for j in range(i+1,col.size()):
				if order[col[j].color] > order[col[best].color]:
					best = j
			var item: Dictionary = col[i]
			col[i] = col[best]
			col[best] = item
			var mask: bool = item.hide
			item.hide = col[i].hide
			col[i].hide = mask


func candidate(board: Level, plan: Dictionary, goal: Dictionary, opening: Dictionary, slot: int, n: int) -> Dictionary:
	# Повторное использование запасного кандидата другой очереди этой же
	# мозаики. Требуются та же глубина и обычная проверка уникальности.
	if n >= 400:
		var source := (n-400)/100
		if source >= goal.layouts or Builder.depth_for(goal,slot) != Builder.depth_for(goal,source):
			return {}
		return candidate(board,plan,goal,opening,source,n%100)
	if n >= 300: return interleave(board,plan,goal,opening,slot,n)
	if n >= 200:
		var base := candidate(board,plan,goal,opening,slot,n-200)
		if not base.is_empty(): invite(base,Builder.Access.targets(board))
		return base
	if n >= 100: return staircase(board,plan,goal,opening,slot,n)
	var step := n+40
	var entry := weave(board,plan,goal,slot,step) if n%3 != 1 else layout(board,plan,goal,slot,step)
	if entry.is_empty(): return {}
	if n%3 == 2:
		stagger(entry,opening,goal.level*10000+slot*1000+n)
	return entry


func layer_options(board: Level, plan: Dictionary, goal: Dictionary, opening: Dictionary, slot: int, budget: int, start := 0) -> Array:
	var pool := []
	var target: Array = TARGET[goal.tier]
	var depth := Builder.depth_for(goal,slot)
	var edge := Builder.Access.targets(board)
	for n in range(start,start+budget):
		var entry := candidate(board,plan,goal,opening,slot,n)
		if entry.is_empty() or not validate(board,goal,entry,[]): continue
		var front := useful_front(board,entry.columns)
		var pilot := Pilot.new()
		pilot.total = board.blocks_left()
		var rng := RandomNumberGenerator.new()
		rng.seed = 2820
		if not pilot.play(board,entry.columns,Pilot.EXPERIENCED,rng): continue
		var rate := 0.0
		var buried := 0
		for trial in 8:
			var result := probe(board,entry.columns,2600+trial)
			rate += float(result == "clear")/8
			buried += int(result == "buried")
		var cost := deviation(goal,rate) + buried*0.06
		cost += 0.12*absi(front-clampi(front,target[2],target[3]))
		cost += 0.05*pilot.windows.count(0)
		if goal.tier in ["H","V"]:
			cost += 0.07*int(pilot.windows[2] == 0) + 0.02*rate
		var clues := 0
		for col in entry.columns:
			var item: Dictionary = col[depth-1]
			if not item.hide and edge.get(item.color,0) >= item.ammo*Model.GOOD_FRACTION:
				clues += 1
		if depth > 1 and clues == 0: continue
		pool.append({"n":n,"cost":cost,"front":front,"clues":clues,"windows":pilot.windows,
			"rate":rate,"depth":depth,"peak":pilot.peak})
	pool.sort_custom(func(a,b):
		if a.cost == b.cost: return a.n < b.n
		return a.cost < b.cost)
	return pool


# Для рисунка с одним внешним цветом: перед первым слоем часть второго.
# Следующую полосу открывает соседняя колонка. Дальше чередуем
# участки разных размеров, чтобы не было единственной колонки до финала.
func staircase(board: Level, plan: Dictionary, goal: Dictionary, order: Dictionary, slot: int, n: int) -> Dictionary:
	var keys := order.keys()
	keys.sort_custom(func(a,b): return order[a] < order[b])
	if keys.size() < 3 or order[keys[1]] == 0: return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.level*100000 + slot*1000 + n
	var depth := Builder.depth_for(goal,slot)
	var cols: Array[Array] = []
	var lanes := []
	for c in goal.columns:
		cols.append([])
		lanes.insert(rng.randi_range(0,lanes.size()),c)
	if depth == 3 and n%2 == 0:
		lanes.erase(0)
		lanes.push_front(0)
	var stock := Builder.demand(board)
	var path := []
	for key in keys:
		var count := maxi(1,roundi(float(stock[key])/rng.randi_range(13,23)))
		count = mini(count,stock[key]/Level.MIN_AMMO)
		if count < 1: return {}
		for j in count:
			path.append({"color":key,"ammo":int(stock[key])/count+int(j < int(stock[key])%count),"hide":false})
	var size := path.size()
	for i in depth-1:
		var k := path.find_custom(func(p): return p.color != keys[0])
		if k < 0: return {}
		cols[lanes[0]].append(path.pop_at(k))
	var cursor := 0
	while path:
		var c: int = lanes[cursor%lanes.size()]
		var room: int = size/cols.size()+int(c < size%cols.size())-cols[c].size()
		var batch := rng.randi_range(2,5)
		if cursor == 0: batch = room-rng.randi_range(0,2)
		for j in mini(mini(room,batch),path.size()):
			cols[c].append(path.pop_front())
		cursor += 1
		if cursor > size*2: return {}
	builder.mark_hidden(cols,plan,rng)
	var lane: Array = cols[lanes[0]]
	for i in range(1,depth):
		if not lane[i].hide: continue
		var replacement := -1
		for j in range(depth,lane.size()):
			if not lane[j].hide:
				replacement = j
				break
		if replacement < 0: return {}
		lane[i].hide = false
		lane[replacement].hide = true
	return {"columns":cols,"depth":depth,"attempt":n}


# Дать второй доступный ход на лёгком уровне, если он ещё глубже в колонке.
static func invite(entry: Dictionary, edge: Dictionary) -> void:
	var visible := 0
	var choices := []
	for col in entry.columns:
		for i in col.size():
			var item: Dictionary = col[i]
			if edge.get(item.color,0) < item.ammo*Model.GOOD_FRACTION: continue
			if i == 0:
				visible += 1
			elif not item.hide:
				choices.append([col,i])
				break
			if i == 0: break
	for choice in choices:
		if visible >= 2: break
		choice[0].push_front(choice[0].pop_at(choice[1]))
		visible += 1


# Нельзя оценивать трудность только по спаму. В начале и в середине
# маршрута меняем местами заряд внешней полосы и внутренний цвет.
# Второй путь остаётся видимым за первой преградой.
func interleave(board: Level, plan: Dictionary, goal: Dictionary, order: Dictionary, slot: int, n: int) -> Dictionary:
	var entry := staircase(board,plan,goal,order,slot,n-200)
	if entry.is_empty(): return {}
	var cols: Array = entry.columns
	var edge := Builder.Access.targets(board)
	var lane := cols.find_custom(func(c): return edge.has(c[entry.depth-1].color))
	if lane < 0: return {}
	var path: Array = cols[lane]
	var rng := RandomNumberGenerator.new()
	rng.seed = slot*10000 + n
	var steps := [0,entry.depth+1]
	if entry.depth == 3 and n%2 == 0: steps.append(1)
	for i in steps:
		if i >= path.size(): return {}
		var side: Array = cols[(lane+rng.randi_range(1,cols.size()-1))%cols.size()]
		var choices := []
		for j in range(side.size()/2,side.size()):
			if order[side[j].color] > 4: choices.append(j)
		if choices.is_empty(): return {}
		var k: int = choices[rng.randi_range(0,choices.size()-1)]
		var tmp: Dictionary = path[i]
		var mask: bool = tmp.hide
		path[i] = side[k]
		side[k] = tmp
		tmp.hide = path[i].hide
		path[i].hide = mask
	# Открывающий заряд нельзя спрятать в самом хвосте.
	for side in cols:
		if side == path: continue
		for i in range(side.size()/2,side.size()):
			if order[side[i].color] <= 1:
				var pos := rng.randi_range(1,mini(3,side.size()-1))
				var item: Dictionary = side[i]
				side[i] = side[pos]
				side[pos] = item
				var mask: bool = item.hide
				item.hide = side[i].hide
				side[i].hide = mask
	entry.attempt = n
	return entry
