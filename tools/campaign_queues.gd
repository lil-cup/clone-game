extends RefCounted

const Campaign = preload("res://scripts/campaign.gd")
const Simulation = preload("res://tools/queue_simulation.gd")
const TRIALS := 4
const MAX_CANDIDATES := 32
var sim := Simulation.new()
var hidden_from: int = Campaign.LESSONS.find_key("hidden")
var pair_from: int = Campaign.LESSONS.find_key("pair")
var triple_from: int = Campaign.LESSONS.find_key("triple")
var deep_queue_from: int = Campaign.LESSONS.find_key("deep_queue")
var first_timer: int = Campaign.LESSONS.find_key("timer")


# Все расчёты проходят до экспорта. Неполный комплект не публикуем.
func build(level: Level, attempts: Array = []) -> Array:
	var stage := Campaign.describe(level.index + 1)
	var candidates := []
	var seen := {}
	for attempt in (range(MAX_CANDIDATES) if attempts.is_empty() else attempts):
		var rng := RandomNumberGenerator.new()
		rng.seed = stage.number * 10000 + attempt
		var columns := distribute(level, rng)
		if columns.is_empty() or seen.has(str(columns)):
			continue
		seen[str(columns)] = true
		var entry := evaluate(level, columns)
		if entry.is_empty():
			continue
		candidates.append(entry)
		if candidates.size() >= stage.variants * 2:
			break
	if candidates.size() < stage.variants:
		return []
	candidates.sort_custom(func(a, b): return a.error < b.error)
	return candidates.slice(0, stage.variants)


func solved(level: Level, columns: Array[Array], proof: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = proof
	return sim.play(level, columns, Simulation.PLANNER, rng)


func evaluate(level: Level, columns: Array[Array]) -> Dictionary:
	var proof := -1
	for trial in TRIALS:
		if solved(level, columns, trial):
			proof = trial
			break
	if proof < 0:
		return {}
	var wins := [0, 0]
	for strategy in [Simulation.RANDOM, Simulation.BEGINNER]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 781
		for trial in TRIALS:
			wins[strategy] += int(sim.play(level, columns, strategy, rng))
	var estimate: float = (wins[0] + 2.0 * wins[1]) / (3 * TRIALS)
	return {"columns": columns, "proof": proof, "wins": wins,
		"error": absf(estimate - level.settings.target)}


func group_sizes(level: Level, count: int, rng: RandomNumberGenerator) -> Array:
	var number := level.index + 1
	var sizes := []
	if number < pair_from or number == first_timer:
		return sizes
	if number == 80:
		return [3, 2]
	if number == deep_queue_from:
		return []
	var limits: Array = level.settings.links
	var links := rng.randi_range(limits[0], limits[1])
	if number in [pair_from, triple_from, 60]:
		links = 1
	var triple := number == triple_from or (number > triple_from and number != 60 and rng.randf() < 0.35)
	if triple:
		links = maxi(1, links)
	# Сохраняем место для одиночных панд и открытого первого ряда.
	var room := count - level.column_count
	for i in links:
		var length := 3 if triple and i == 0 else 2
		if room < length:
			break
		sizes.append(length)
		room -= length
	return sizes


func distribute(level: Level, rng: RandomNumberGenerator) -> Array[Array]:
	var pandas := level.generate_shooters(rng)
	for panda in pandas:
		if panda.ammo < level.settings.min_ammo:
			return []
	var sizes := group_sizes(level, pandas.size(), rng)
	var number := level.index + 1
	if pandas.size() < level.column_count or (number in [pair_from, triple_from] and sizes.is_empty()):
		return []
	var columns: Array[Array] = []
	for c in level.column_count:
		columns.append([])
	var singles := pandas.size()
	for length in sizes:
		singles -= length
	for i in singles:
		sizes.insert(rng.randi_range(0, sizes.size()), 1)
	# При первом знакомстве связка видна сразу, а скрытая панда — за одним ходом.
	if number in [pair_from, triple_from]:
		var first := 3 if number == triple_from else 2
		sizes.erase(first)
		sizes.push_front(first)
	var index := 0
	var eligible := []
	for length in sizes:
		var start := choose_start(columns, length, rng)
		for offset in length:
			var col := columns[start + offset]
			var item := pandas[index + offset]
			item.hide = false
			if length > 1:
				item.pair = index
				item.group_size = length
				item.link_order = offset
			elif col.size() >= (2 if number == deep_queue_from else 1) and (number != hidden_from or col.size() == 1):
				eligible.append(item)
			col.append(item)
		index += length
	for col in columns:
		if col.is_empty():
			return []
	if number == deep_queue_from:
		if columns.any(func(c): return c.size() < 7) or not columns.any(func(c): return c[0].color != c[1].color):
			return []
	if number >= hidden_from and number != first_timer:
		if eligible.is_empty() and number == hidden_from:
			return []
		var limits: Array = level.settings.hidden
		var hidden := roundi(eligible.size() * rng.randf_range(limits[0], limits[1]))
		if number == hidden_from:
			hidden = 1
		elif number in [60, 80]:
			hidden = mini(eligible.size(), clampi(hidden, 1, 3))
		for i in hidden:
			eligible.pop_at(rng.randi_range(0, eligible.size() - 1)).hide = true
	return columns


# Связанные панды занимают соседние колонки и идут подряд в порядке решения.
func choose_start(columns: Array[Array], length: int, rng: RandomNumberGenerator) -> int:
	var best := INF
	var start := 0
	for c in range(columns.size() - length + 1):
		var cost := rng.randf()
		for offset in length:
			cost += columns[c + offset].size()
		if cost < best:
			best = cost
			start = c
	return start
