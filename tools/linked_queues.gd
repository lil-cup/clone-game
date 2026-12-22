extends "res://tools/reserve_queues.gd"


# Предварительный подбор по переданным мозаикам. Не открывает и не записывает пакеты.
# Механики и проверка D в сцене выполняются отдельно.
func draft(n: int, options: Array) -> Dictionary:
	assert(n >= 1 and n <= schedule.size())
	var plan := stage(n)
	var goal := Goals.profile(plan)
	var rows := Goals.select_map(goal,options)
	if rows.is_empty():
		return {}
	var board := Level.new()
	board.index = n-1
	board.column_count = plan.columns
	board.fill_map(rows)
	var layouts := build(board,plan)
	if layouts.is_empty():
		return {}
	return {"goal":goal, "map":rows.duplicate(), "layouts":layouts}


func distribute(board: Level, plan: Dictionary, attempt: int, prefer_edge := false, charge := 0) -> Array[Array]:
	var cols := super.distribute(board,plan,attempt,prefer_edge,charge)
	if cols.is_empty() or plan.link == 0:
		return cols
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.level*10000 + attempt + 30000000
	var lesson := Schedule.LINKS.has(plan.level)
	var first: int = Schedule.LINKS.find_key(plan.link)
	var near_front: bool = plan.level < first+6
	if not place(cols,plan.link,0,lesson,rng,near_front):
		return []
	if not lesson and plan.level > 50 and plan.tier in ["H","V"]:
		if not place(cols,2,1,false,rng):
			return []
	return cols if valid(cols) else []


# Place a group in two neighbouring rows. The seam may face either way.
static func place(cols: Array, size: int, id: int, lesson: bool, rng: RandomNumberGenerator, near_front := false) -> bool:
	if size < 2 or size > mini(Level.SLOTS,cols.size()):
		return false
	var candidates := []
	for start in range(cols.size()-size+1):
		var depth: int = cols[start].size()
		for row in (1 if lesson or near_front else depth):
			for seam in range(1,2 if lesson else size):
				for reverse in (1 if lesson else 2):
					var members := []
					for offset in size:
						var col: Array = cols[start+offset]
						var lower := (offset >= seam) != bool(reverse)
						var y := row + int(not lesson and lower)
						if y >= col.size() or col[y].hide or col[y].has("pair"):
							break
						members.append(col[y])
					if members.size() == size:
						candidates.append(members)
	while not candidates.is_empty():
		var group: Array = candidates.pop_at(rng.randi_range(0,candidates.size()-1))
		for i in size:
			group[i].merge({"pair":id,"group_size":size,"link_order":i})
		if valid(cols):
			return true
		for member in group:
			for field in ["pair","group_size","link_order"]:
				member.erase(field)
	return false


# A group is one node. Each queue contributes precedence constraints between
# nodes. Removing an available node can only uncover more nodes.
static func valid(cols: Array) -> bool:
	var groups := {}
	for lane in cols.size():
		for item in cols[lane]:
			if not item.has("pair"):
				continue
			var id: int = item.pair
			var size: int = item.get("group_size",0)
			if id < 0 or item.hide or size < 2 or size > mini(cols.size(),Level.SLOTS):
				return false
			if not groups.has(id):
				groups[id] = {"start":lane,"length":size,"count":0}
			var group: Dictionary = groups[id]
			if group.length != size or group.start+group.count != lane or item.get("link_order",-1) != group.count:
				return false
			group.count += 1
	var heads := []
	heads.resize(cols.size())
	heads.fill(0)
	while not groups.is_empty():
		var ready := {}
		for lane in cols.size():
			var col: Array = cols[lane]
			while heads[lane] < col.size() and not col[heads[lane]].has("pair"):
				heads[lane] += 1
			if heads[lane] < col.size():
				var id: int = col[heads[lane]].pair
				ready[id] = ready.get(id,0)+1
		var progress := false
		for id in ready:
			var group: Dictionary = groups[id]
			if ready[id] == group.length:
				for lane in range(group.start,group.start+group.length):
					heads[lane] += 1
				groups.erase(id)
				progress = true
		if not progress:
			return false
	return true
