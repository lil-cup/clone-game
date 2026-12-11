# Подбирает набор раскладок на уровень и сравнивает два способа игры без бустеров.
# Godot --headless --path . -s tools/calibrate_levels.gd -- 4 5 ... 40
# Добавь --report для независимой проверки без перезаписи или --refine для расширенного поиска.
extends SceneTree

const VARIANTS := 4
const SEARCH_GAMES := 12
const REPORT_GAMES := 32
const MAX_CANDIDATES := 28
const PLANNING_FROM := 19  # с 20-го уровня нужен осмысленный выбор
const LATE_RANDOM_GAMES := 48

var lane_orders: Dictionary[int, Array] = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--bake" in args:
		bake_layouts()
		return
	var report := "--report" in args
	var refine := "--refine" in args
	var only := Array(args).filter(func(arg): return arg.is_valid_int()).map(func(arg): return int(arg) - 1)
	var variants: Array = []
	for index in Level.count():
		var level := Level.load_map(index)
		var seeds: Array = LevelSeeds.VARIANTS[index].duplicate() if index < LevelSeeds.VARIANTS.size() else []
		if index < 3 or report:
			if only.is_empty() or index in only:
				measure(level, [Level.seed_for(index)] if seeds.is_empty() else seeds)
		elif only.is_empty() or index in only:
			if index >= PLANNING_FROM:
				seeds = select_planning_variants(level, seeds, refine)
			else:
				seeds = select_variants(level, refine)
			if seeds.size() != VARIANTS:
				push_error("Не удалось подобрать четыре раскладки для уровня %d" % (index + 1))
				quit(1)
				return
		variants.append(seeds)
	if not report:
		var file := FileAccess.open("res://scripts/level_seeds.gd", FileAccess.WRITE)
		if not file:
			quit(1)
			return
		file.store_string("# Сгенерировано tools/calibrate_levels.gd — не редактируй руками.\n")
		file.store_string("class_name LevelSeeds\n\nconst VARIANTS := [\n")
		for index in variants.size():
			var seeds: Array = variants[index]
			file.store_string("\t%s,  # %d\n" % [str(seeds), index + 1])
		file.store_string("]\n")
	quit()



# Готовые очереди исключают перебор выстрелов при открытии позднего уровня.
func bake_layouts() -> void:
	var file := FileAccess.open("res://scripts/level_layouts.gd", FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string("# Сгенерировано tools/calibrate_levels.gd -- --bake.\nextends RefCounted\n\nconst DATA := {\n")
	for index in range(Level.MOSAIC_FROM, Level.count()):
		var level := Level.load_map(index)
		var seeds: Array = LevelSeeds.VARIANTS[index]
		file.store_string("\t%d: [\n" % index)
		for seed_value in seeds:
			file.store_string("\t\t%s,\n" % JSON.stringify(columns_for(level, seed_value)))
		file.store_string("\t],\n")
	file.store_string("}\n")
	quit()


func select_variants(level: Level, refine: bool) -> Array:
	var candidates: Array[Dictionary] = []
	var layouts := {}
	var candidate_limit := MAX_CANDIDATES * (2 if refine else 1)
	for k in candidate_limit * 3:
		var offset := 200 if refine else 0
		var seed_value := Level.seed_for(level.index) if k == 0 else 10000 + level.index * 1000 + offset + k
		var columns := columns_for(level, seed_value)
		if columns.any(func(col): return col.any(func(s): return s.ammo < Level.MIN_AMMO)):
			continue
		var signature := str(columns)
		if layouts.has(signature):
			continue
		layouts[signature] = true
		var planner := rate(level, columns, true, 12 if refine else 6, 12)
		if planner <= 0.0:
			continue
		var random := rate(level, columns, false, SEARCH_GAMES, 12)
		var score: float = absf(random - level.settings.target) + (1.0 - planner) * (1.5 if refine else 0.65)
		candidates.append({"seed": seed_value, "score": score})
		if candidates.size() >= candidate_limit:
			break
	candidates.sort_custom(func(a, b): return a.score < b.score)
	var selected := candidates.slice(0, VARIANTS).map(func(a): return a.seed)
	print("Level %d: %s" % [level.index + 1, str(selected)])
	return selected


# Сначала проверяем текущие раскладки, затем ищем замену только тем,
# где случайные ходы слишком часто приводят к победе.
func select_planning_variants(level: Level, existing: Array, refine: bool) -> Array:
	var candidates := [] if refine else existing.duplicate()
	var base := 50000 + level.index * 1000 + (100000 if refine else 0)
	for k in 1000:
		candidates.append(base + k)
	var selected: Array = []
	var layouts := {}
	for seed_value in candidates:
		var columns := columns_for(level, seed_value)
		var min_ammo: int = level.settings.min_ammo
		if columns.any(func(col): return col.any(func(shooter): return shooter.ammo < min_ammo)):
			continue
		var mosaic := level.index >= Level.MOSAIC_FROM
		if mosaic and not mosaic_has_dependencies(level, columns):
			continue
		var signature := str(columns)
		if layouts.has(signature):
			continue
		layouts[signature] = true
		if mosaic:
			var random_rate := rate(level, columns, false, 16, 2813)
			var maximum: float = [0.625, 0.3125, 0.125][level.difficulty]
			if random_rate > maximum:
				continue
		elif not low_random_win_rate(level, columns):
			continue
		if rate(level, columns, true, 12, 961) < 0.58:
			continue
		selected.append(seed_value)
		if selected.size() == VARIANTS:
			break
	print("Level %d: %s" % [level.index + 1, str(selected)])
	return selected



func mosaic_has_dependencies(level: Level, columns: Array[Array]) -> bool:
	var front_colors := {}
	var count := 0
	for col in columns:
		count += col.size()
		if not col.is_empty():
			front_colors[col[0].color] = true
	if count < 12:
		return false
	for col in columns:
		for tier in range(1, mini(col.size(), 5)):
			var item: Dictionary = col[tier]
			if front_colors.has(item.color):
				continue
			var preview := Level.new()
			preview.size = level.size
			preview.cells = level.cells.duplicate()
			if preview.simulate_lap(item.color, item.ammo) >= 4:
				return true
	return false


func low_random_win_rate(level: Level, columns: Array[Array]) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2813
	var wins := 0
	for game in LATE_RANDOM_GAMES:
		if play(level, columns, false, rng):
			wins += 1
			if wins > 1:
				return false
	return true


func measure(level: Level, seeds: Array) -> void:
	var random := 0.0
	var planner := 0.0
	for seed_value in seeds:
		var columns := columns_for(level, seed_value)
		random += rate(level, columns, false, REPORT_GAMES, 881)
		planner += rate(level, columns, true, REPORT_GAMES, 1771)
	print("%d,%d,%d,%.1f,%.1f" % [
		level.index + 1, level.difficulty, seeds.size(),
		100.0 * random / seeds.size(), 100.0 * planner / seeds.size()])


func columns_for(level: Level, seed_value: int) -> Array[Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return level.make_columns(rng)


func rate(level: Level, columns: Array[Array], planner: bool, games: int, bot_seed: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = bot_seed
	var wins := 0
	for g in games:
		wins += int(play(level, columns, planner, rng))
	return float(wins) / games


# Один запуск за ход: одиночная пушка или пара. В паре выстрелы чередуются
# по расстоянию между пушками. Обе занимают слоты, пока остался хотя бы один заряд.
func play(source: Level, start_columns: Array[Array], planner: bool, rng: RandomNumberGenerator) -> bool:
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
		if planner:
			var best := -INF
			for candidate: Dictionary in choices:
				var score := move_score(level, columns, candidate) + rng.randf_range(0.0, 3.0)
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


func move_score(level: Level, columns: Array, action: Dictionary) -> float:
	var preview := Level.new()
	preview.size = level.size
	preview.cells = level.cells.duplicate()
	var group: Array = action.group.duplicate(true)
	var before := total_ammo(group)
	fire_group(preview, group)
	var after := total_ammo(group)
	var score := float(before - after)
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
	var center := Game.FIELD / 2.0 + track.gap + track.road_width / 2.0
	var side_length := 2.0 * (center - track.corner_radius) + PI / 2.0 * track.corner_radius
	track.free()
	var lane_width := Game.FIELD / size
	var events: Array = []
	for side in 4:
		for lane in size:
			for rider in riders:
				events.append([side * side_length + lane * lane_width + rider * Game.SPACING,
					Vector3i(side, lane, rider)])
	events.sort_custom(func(a, b): return a[0] < b[0])
	return events.map(func(event): return event[1])
