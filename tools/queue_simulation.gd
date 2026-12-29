extends RefCounted

enum { RANDOM, BEGINNER, PLANNER, EXPERIENCED }
var launches := 0
var peak := 0
var empty_launches := 0
var reason := ""
var lane_orders: Dictionary[int, Array] = {}


# Один запуск за ход: одиночная пушка или пара. В паре выстрелы чередуются
# по расстоянию между пушками. Обе занимают слоты, пока остался хотя бы один заряд.
func play(source: Level, start_columns: Array[Array], strategy: int, rng: RandomNumberGenerator) -> bool:
	launches = 0
	peak = 0
	empty_launches = 0
	reason = "clear"
	if not Level.valid_pipes(start_columns):
		reason = "invalid_pipe"
		return false
	var occupied := 0
	var level := source.copy_board()
	level.cache_lane_fronts()
	var columns := start_columns.map(func(c): return c.duplicate())
	var slots: Array = []
	var stalled := {}
	var targets := level.blocks_left()
	while level.destroyed < targets:
		var choices := moves(columns, slots, stalled, level)
		if choices.is_empty():
			reason = "stalled"
			return false
		var action: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
		if strategy != RANDOM:
			var edge := visible_counts(level) if strategy == EXPERIENCED else {}
			var best := -INF
			for candidate: Dictionary in choices:
				var score := move_score(level, columns, candidate, strategy, occupied, edge) + rng.randf_range(0.0, 3.0)
				if score > best:
					best = score
					action = candidate
		var group: Array = action.group
		var before := total_ammo(group)
		if action.slot >= 0:
			slots.remove_at(action.slot)
			occupied -= group.size()
		else:
			for col: int in action.columns:
				columns[col].pop_front()
		group = group.duplicate(true)
		fire_group(level, group)
		level.settle_block_pipe()
		var ammo := total_ammo(group)
		launches += 1
		empty_launches += int(ammo == before)
		if ammo < before:
			stalled.clear()
		elif action.slot >= 0:
			stalled[group_key(group)] = true
		if ammo > 0:
			slots.append(group)
			occupied += group.size()
			peak = maxi(peak, occupied)
			if occupied > Level.SLOTS:
				reason = "overflow"
				return false
	return true


func moves(columns: Array, slots: Array, stalled: Dictionary, board: Level = null) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for c in columns.size():
		if columns[c].is_empty():
			continue
		var s: Dictionary = columns[c][0]
		if board and board.is_locked(s.get("lock", "")):
			continue
		var pair: int = s.get("pair", -1)
		if pair < 0:
			options.append({"group": [s], "columns": [c], "slot": -1})
			continue
		var group := [s]
		var lanes := [c]
		for other in columns.size():
			var first := 1 if other == c else 0
			for tier in range(first, columns[other].size()):
				var member: Dictionary = columns[other][tier]
				if member.get("pair", -1) != pair or (board and board.is_locked(member.get("lock", ""))):
					break
				group.append(member)
				lanes.append(other)
		if group.size() == s.get("group_size", 2):
			if group.size() >= 3:
				order_link(group, s)
			options.append({"group": group, "columns": lanes, "slot": -1})
	for i in slots.size():
		var group: Array = slots[i]
		for first in group.size():
			var ordered := group.duplicate()
			if ordered.size() >= 3:
				order_link(ordered, group[first])
			else:
				ordered.push_front(ordered.pop_at(first))
			if not stalled.has(group_key(ordered)):
				options.append({"group": ordered, "columns": [], "slot": i})
	return options



func order_link(group: Array, selected: Dictionary) -> void:
	group.sort_custom(func(a, b): return a.link_order < b.link_order)
	if Shooter.reverse_link(group.size(), selected.link_order):
		group.reverse()


func group_key(group: Array) -> String:
	return str(group.map(func(s): return [s.color, s.ammo, s.get("pair", -1)]))


func move_score(level: Level, columns: Array, action: Dictionary, strategy: int, occupied := 0, edge := {}) -> float:
	if strategy == EXPERIENCED:
		var opens := 0
		for c: int in action.columns:
			if columns[c].size() > 1:
				var next: Dictionary = columns[c][1]
				if not next.get("pipe", false) and not next.hide and not next.has("pair"):
					opens += int(edge.has(next.color))
		return rate_visible(action.group, edge, action.slot >= 0, occupied, opens)
	var preview := level.copy_board()
	var group: Array = action.group.duplicate(true)
	var before := total_ammo(group)
	fire_group(preview, group)
	var after := total_ammo(group)
	var score := float(before - after)
	if strategy == BEGINNER:
		return 4.0 if score > 0 else 0.0
	if after == 0:
		score += 12.0 + group.size() * 4.0
	elif action.slot < 0:
		score -= 5.0 * group.size()
	for c: int in action.columns:
		if columns[c].size() > 1:
			var next: Dictionary = columns[c][1]
			if not next.get("pipe", false) and (not next.hide or next.has("pair")):
				score += minf(preview.simulate_lap(next.color, next.ammo), 8) * 0.35
	return score


func total_ammo(group: Array) -> int:
	var ammo := 0
	for s in group:
		ammo += s.ammo
	return ammo


func fire_group(level: Level, group: Array) -> void:
	if group.size() == 1:
		var s: Dictionary = group[0]
		s.ammo -= level.simulate_lap(s.color, s.ammo)
		return
	var key := level.size * 4 + group.size()
	if not lane_orders.has(key):
		lane_orders[key] = group_lane_order(level.size, group.size())
	for event: Vector3i in lane_orders[key]:
		var s: Dictionary = group[event.z]
		if s.ammo == 0:
			continue
		var cell := level.first_block(event.x, event.y)
		if level.hit(cell, s.color) != Level.Hit.MISS:
			s.ammo -= 1


func group_lane_order(size: int, riders: int) -> Array:
	var track := Conveyor.new()
	track.configure(Game.FIELD, size)
	var lane_width := Game.FIELD / size
	var events: Array = []
	for side in 4:
		for lane in size:
			for rider in riders:
				events.append([track.lane_start(side) + lane * lane_width + rider * Game.SPACING,
					Vector3i(side, lane, rider)])
	track.free()
	events.sort_custom(func(a, b): return a[0] < b[0])
	return events.map(func(event): return event[1])

# Угловой блок виден с двух сторон, но выбить его можно только один раз.
func visible_counts(board: Level) -> Dictionary:
	var seen := {}
	var counts := {}
	for side in 4:
		for lane in board.size:
			var cell := board.first_block(side, lane)
			if cell.x < 0 or seen.has(cell) or board.ice.has(cell) or board.glacier.has_point(cell):
				continue
			seen[cell] = true
			var color := board.get_cell(cell.x, cell.y)
			counts[color] = counts.get(color, 0) + 1
	return counts


func visible_hits(group: Array, edge: Dictionary) -> int:
	var available := edge.duplicate()
	var total := 0
	for member in group:
		var count: int = available.get(member.color, 0)
		var hits := mini(count, member.ammo)
		total += hits
		available[member.color] = count - hits
	return total


func rate_visible(group: Array, edge: Dictionary, parked: bool, occupied: int, opens: int) -> float:
	var hits := visible_hits(group, edge)
	return experienced_score(hits, total_ammo(group) - hits, group.size(), parked, occupied, opens)


func experienced_score(hits: int, left: int, members: int, parked: bool, occupied: int, opens: int) -> float:
	var pressure := 1.0 + float(occupied) / Level.SLOTS
	var score := float(hits) / members + 3.0 * opens
	if left == 0:
		return score + 10.0 + (6.0 * members * pressure if parked else 0.0)
	if hits == 0:
		score -= 20.0
	if not parked:
		score -= 4.0 * members * pressure
		if occupied + members > Level.SLOTS:
			score -= 100.0
	return score
