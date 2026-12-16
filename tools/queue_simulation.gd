extends RefCounted

enum { RANDOM, BEGINNER, PLANNER }
var lane_orders: Dictionary[int, Array] = {}


# Один запуск за ход: одиночная пушка или пара. В паре выстрелы чередуются
# по расстоянию между пушками. Обе занимают слоты, пока остался хотя бы один заряд.
func play(source: Level, start_columns: Array[Array], strategy: int, rng: RandomNumberGenerator) -> bool:
	var level := Level.new()
	level.size = source.size
	level.cells = source.cells.duplicate()
	var columns := start_columns.map(func(c): return c.duplicate())
	var slots: Array = []
	var stalled := {}
	var remaining := level.blocks_left()
	while remaining > 0:
		var choices := moves(columns, slots, stalled)
		if choices.is_empty():
			return false
		var action: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
		if strategy != RANDOM:
			var best := -INF
			for candidate: Dictionary in choices:
				var score := move_score(level, columns, candidate, strategy) + rng.randf_range(0.0, 3.0)
				if score > best:
					best = score
					action = candidate
		var group: Array = action.group
		var before := total_ammo(group)
		if action.slot >= 0:
			slots.remove_at(action.slot)
		else:
			for col: int in action.columns:
				columns[col].pop_front()
		group = group.duplicate(true)
		fire_group(level, group)
		var ammo := total_ammo(group)
		if ammo < before:
			stalled.clear()
			remaining -= before - ammo
		elif action.slot >= 0:
			stalled[group_key(group)] = true
		if ammo > 0:
			slots.append(group)
			var occupied := 0
			for parked: Array in slots:
				occupied += parked.size()
			if occupied > Level.SLOTS:
				return false
	return true


func moves(columns: Array, slots: Array, stalled: Dictionary) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for c in columns.size():
		if columns[c].is_empty():
			continue
		var s: Dictionary = columns[c][0]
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
				if member.get("pair", -1) != pair:
					break
				group.append(member)
				lanes.append(other)
		if group.size() == s.get("group_size", 2):
			if group.size() == 3:
				order_triple(group, s)
			options.append({"group": group, "columns": lanes, "slot": -1})
	for i in slots.size():
		var group: Array = slots[i]
		for first in group.size():
			var ordered := group.duplicate()
			if ordered.size() == 3:
				order_triple(ordered, group[first])
			else:
				ordered.push_front(ordered.pop_at(first))
			if not stalled.has(group_key(ordered)):
				options.append({"group": ordered, "columns": [], "slot": i})
	return options



func order_triple(group: Array, selected: Dictionary) -> void:
	group.sort_custom(func(a, b): return a.link_order < b.link_order)
	if selected.link_order == 2:
		group.reverse()


func group_key(group: Array) -> String:
	return str(group.map(func(s): return [s.color, s.ammo, s.get("pair", -1)]))


func move_score(level: Level, columns: Array, action: Dictionary, strategy: int) -> float:
	var preview := Level.new()
	preview.size = level.size
	preview.cells = level.cells.duplicate()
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
			if not next.hide or next.has("pair"):
				score += minf(preview.simulate_lap(next.color, next.ammo), 8) * 0.35
	return score


func total_ammo(group: Array) -> int:
	var ammo := 0
	for s: Dictionary in group:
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
		if cell.x >= 0 and level.get_cell(cell.x, cell.y) == s.color:
			level.remove(cell)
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
