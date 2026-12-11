class_name Level
extends RefCounted

# Палитра блоков и пушек совпадает с PALETTE в tools/make_levels.py.
const COLORS := {
	"W": Color("ffffff"),
	"N": Color("404349"),
	"G": Color("55f62d"),
	"D": Color("2a9a88"),
	"B": Color("00a4ff"),
	"Y": Color("ffee3a"),
	"R": Color("da1314"),
	"S": Color("ffbaff"),
	"O": Color("ff9800"),
	"V": Color("1352ff"),
	"T": Color("40f4ff"),
	"P": Color("a33aff"),
	"M": Color("bf5c77"),
	"H": Color("058a00"),
}

# После четырёх обучающих уровней в каждом цикле из девяти уровней идут
# пять обычных, три сложных и одно очень сложное.
const CYCLE := 9
const HARD_AT := 5
const VERY_HARD_AT := 8
const DIFFICULTY_NAMES := ["Обычный", "Сложный", "Очень сложный"]
const HARD_LINKS := [0, 2, 4]       # сколько пар добавить к обычному набору (см. twist())
const MAX_HIDDEN := [0.20, 0.30, 0.40]  # большая часть очереди видна для планирования

const COLUMNS := 4
const MOSAIC_FROM := 39
const TIMED_INTERVAL := 10
const FULL_SECRET_LEVELS := [48, 68]
const EXTRA_SECRET_LEVELS := [43, 54, 63, 74]
const TIME_LIMIT := 120

# С какого уровня (с нуля) появляются связанные стрелки: пара уезжает на ленту только вместе.
const LINKS_FROM := 3

# Особенности уровня, чтобы уровни отличались не только картинкой:
# hidden — какая доля стрелков позади первого в колонке скрывает цвет (0 — никто, 1 — все),
# links  — сколько связанных пар.
# Первые уровни знакомят с особенностями по одной, дальше наборы идут по кругу,
# а пар с каждым десятком уровней становится больше.
const INTRO_TWISTS := [
	{"hidden": 0.0, "links": 0},  # 1 — обучение
	{"hidden": 1.0, "links": 0},  # 2 — новинка: скрытые
	{"hidden": 0.5, "links": 0},  # 3 — первый бустер
	{"hidden": 0.0, "links": 2},  # 4 — новинка: связанные
]
const TWISTS := [
	{"hidden": 0.5, "links": 2},
	{"hidden": 1.0, "links": 0},
	{"hidden": 0.0, "links": 4},
	{"hidden": 1.0, "links": 3},
	{"hidden": 0.3, "links": 1},
	{"hidden": 0.7, "links": 5},
]

# Мест для стрелков, вернувшихся с патронами. Одинаково на всех уровнях.
const SLOTS := 5

# Меньше стольких патронов у стрелка не бывает. Калибровка отбрасывает раскладки, где это не так,
# а в картах каждого цвета хотя бы столько блоков (tools/make_levels.py).
const MIN_AMMO := 10

# Настройки по сложности уровня: обычный, сложный, очень сложный (см. CYCLE).
# Размер поля задаётся в tools/make_levels.py.
# caps    — сколько патронов может быть у стрелка (больше = чаще возвращается в слот, сложнее)
# spread  — насколько «неоптимальные» цвета допускаются: 1.0 = всегда лучший цвет, 0.3 = почти любой
# shuffle — 0: колонки идут строго в порядке решения, 1: стрелки раскиданы по колонкам случайно
#           (порядок внутри колонки всё равно правильный, поэтому решение всегда есть)
# min_ammo — меньше скольких патронов стрелков не делаем (см. MIN_AMMO)
# target  — какую долю игр должен выигрывать бот, жмущий наугад (подбирается tools/calibrate_levels.gd)
const DIFFICULTIES := [
	{"caps": [20, 30, 40], "spread": 0.4, "shuffle": 1.0, "min_ammo": MIN_AMMO, "target": 0.50},
	{"caps": [25, 40, 50], "spread": 0.25, "shuffle": 1.0, "min_ammo": MIN_AMMO, "target": 0.35},
	{"caps": [40, 60, 80], "spread": 0.1, "shuffle": 1.0, "min_ammo": MIN_AMMO, "target": 0.22},
]

var index := 0
var size := 0
var lane_fronts: Array[Vector2i] = []
var cells: Array[String] = []  # "" = пусто, иначе буква цвета
var background_lighting: Array = []
var name := ""
var difficulty := 0
var color_order := COLORS.keys()
var settings: Dictionary
var column_count := COLUMNS


static func count() -> int:
	return Levels.LIST.size()


# Сид раскладки стрелков, подобранный калибровкой под нужную сложность.
static func seed_for(index: int) -> int:
	if index < LevelSeeds.VARIANTS.size() and not LevelSeeds.VARIANTS[index].is_empty():
		return LevelSeeds.VARIANTS[index][0]
	return 1000 + index


func attempt_columns() -> Array[Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(index)
	if index < 3:
		# В обучении меняем расположение целых колонок, сохраняя их содержимое.
		var shift := Progress.take_layout_variant(index, COLUMNS)
		var columns := make_columns(rng)
		for i in shift:
			columns.push_back(columns.pop_front())
		return columns

	var prepared: Array = preload("res://scripts/level_layouts.gd").DATA.get(index, [])
	if not prepared.is_empty():
		var selection := Progress.take_layout_variant(index, prepared.size())
		var columns: Array[Array] = []
		columns.assign(prepared[selection].duplicate(true))
		return columns

	if index < LevelSeeds.VARIANTS.size():
		var seeds: Array = LevelSeeds.VARIANTS[index]
		if seeds.size() > 1:
			rng.seed = seeds[Progress.take_layout_variant(index, seeds.size())]
	return make_columns(rng)


# 0 — обычный, 1 — сложный, 2 — очень сложный.
static func difficulty_of(index: int) -> int:
	if index >= MOSAIC_FROM:
		var step := posmod(index - (MOSAIC_FROM + 1), TIMED_INTERVAL)
		return [0, 0, 1, 0, 0, 1, 0, 2, 0, 2][step]
	if index < INTRO_TWISTS.size():
		return 0
	var stage := (index - INTRO_TWISTS.size()) % CYCLE
	return int(stage >= HARD_AT) + int(stage >= VERY_HARD_AT)


static func load_map(index: int) -> Level:
	var level := Level.new()
	var data: Dictionary = Levels.LIST[index]
	var map: Array = data.map
	level.name = data.name
	level.background_lighting = data.get("lighting", [])
	level.color_order = data.get("color_order", level.color_order)
	level.index = index
	level.difficulty = difficulty_of(index)
	level.settings = DIFFICULTIES[level.difficulty]
	if index >= MOSAIC_FROM:
		level.settings = level.settings.duplicate()
		level.settings.caps = [13, 17, 22] if time_limit_for(index) == 0 else [16, 20, 25]
		level.settings.min_ammo = 7
		if posmod(index - (MOSAIC_FROM + 1), 10) in [0, 2, 5, 7]:
			level.column_count = 3
		if index == 77:
			# Широкая очередь усложняет выбор на «Оригами» с её компактным силуэтом.
			level.column_count = COLUMNS
			level.settings.caps = [10, 14, 18]
	level.size = map.size()
	for row in level.size:
		var line: String = map[row]
		for col in level.size:
			level.cells.append("" if line[col] == "." else line[col])
	return level


static func time_limit_for(index: int) -> int:
	return TIME_LIMIT if (index + 1) % TIMED_INTERVAL == 0 else 0


func get_cell(col: int, row: int) -> String:
	return cells[row * size + col]


func remove(cell: Vector2i) -> void:
	cells[cell.y * size + cell.x] = ""
	if lane_fronts.is_empty():
		return
	refresh_lane(0, cell.x, cell, Vector2i.UP)
	refresh_lane(1, size - 1 - cell.y, cell, Vector2i.LEFT)
	refresh_lane(2, size - 1 - cell.x, cell, Vector2i.DOWN)
	refresh_lane(3, cell.y, cell, Vector2i.RIGHT)


# Симулятор раскладок использует исходный поиск; кэш включается для игрового поля.
func cache_lane_fronts() -> void:
	lane_fronts.clear()
	var fronts: Array[Vector2i] = []
	for side in 4:
		for lane in size:
			fronts.append(first_block(side, lane))
	lane_fronts = fronts


func refresh_lane(side: int, lane: int, removed: Vector2i, direction: Vector2i) -> void:
	var index := side * size + lane
	if lane_fronts[index] != removed:
		return
	var candidate := removed + direction
	while candidate.x >= 0 and candidate.x < size and candidate.y >= 0 and candidate.y < size:
		if get_cell(candidate.x, candidate.y) != "":
			lane_fronts[index] = candidate
			return
		candidate += direction
	lane_fronts[index] = Vector2i(-1, -1)


func blocks_left() -> int:
	return cells.size() - cells.count("")


# Первый блок, в который попадёт выстрел с дорожки.
# side: 0 низ, 1 право, 2 верх, 3 лево (по ходу ленты), lane: номер полосы на этой стороне.
func first_block(side: int, lane: int) -> Vector2i:
	if not lane_fronts.is_empty():
		return lane_fronts[side * size + lane]
	var cell: Vector2i
	var dir: Vector2i
	match side:
		0:
			cell = Vector2i(lane, size - 1)
			dir = Vector2i.UP
		1:
			cell = Vector2i(size - 1, size - 1 - lane)
			dir = Vector2i.LEFT
		2:
			cell = Vector2i(size - 1 - lane, 0)
			dir = Vector2i.DOWN
		_:
			cell = Vector2i(0, lane)
			dir = Vector2i.RIGHT
	for step in size:
		if get_cell(cell.x, cell.y) != "":
			return cell
		cell += dir
	return Vector2i(-1, -1)


# Один круг стрелка по ленте. Возвращает сколько блоков он выбил.
func simulate_lap(color: String, ammo: int) -> int:
	var shots := 0
	for side in 4:
		for lane in size:
			if shots == ammo:
				return shots
			var cell := first_block(side, lane)
			if cell.x >= 0 and get_cell(cell.x, cell.y) == color:
				remove(cell)
				shots += 1
	return shots


# Несколько кругов одного стрелка подряд (между кругами он ждёт в слоте), пока не кончатся
# патроны или круг не пройдёт впустую. Возвращает, сколько блоков он выбил за все круги.
func simulate_laps(color: String, ammo: int) -> int:
	var shots := 0
	while shots < ammo:
		var n := simulate_lap(color, ammo - shots)
		if n == 0:
			break
		shots += n
	return shots


# Подбирает стрелков так, чтобы, запуская их по очереди, уровень проходился полностью.
# Сумма патронов каждого цвета точно равна числу блоков этого цвета.
func generate_shooters(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var sim := Level.new()
	sim.size = size
	sim.cells = cells.duplicate()
	var result: Array[Dictionary] = []
	var caps: Array = settings.caps

	while sim.blocks_left() > 0:
		var cap: int = caps[rng.randi() % caps.size()]
		var gains := {}
		var best := 0
		for color in color_order:
			if not sim.cells.has(color):
				continue
			var test := Level.new()
			test.size = size
			test.cells = sim.cells.duplicate()
			var n := test.simulate_laps(color, cap)
			if n > 0:
				gains[color] = n
				best = maxi(best, n)

		# Случайный цвет из тех, что дают хороший выстрел, чтобы уровни были разными.
		# Но не слишком мелкий: стрелки с 1–2 патронами только раздражают.
		var limit := mini(maxi(ceili(best * settings.spread), settings.min_ammo), best)
		var options: Array = gains.keys().filter(func(c): return gains[c] >= limit)
		var color: String = options[rng.randi() % options.size()]
		var ammo := tail_safe_ammo(sim, color, gains[color])
		result.append({"color": color, "ammo": sim.simulate_laps(color, ammo)})

	return merge_small(result)


# Сколько патронов дать стрелку, чтобы блоков его цвета на поле не осталось меньше min_ammo:
# из такого хвоста потом получится только мелкий стрелок. Либо добираем хвост сразу,
# либо стреляем меньше и оставляем хвост побольше.
func tail_safe_ammo(sim: Level, color: String, ammo: int) -> int:
	var min_ammo: int = settings.min_ammo
	var rest := sim.cells.count(color) - ammo
	if rest == 0 or rest >= min_ammo:
		return ammo
	var test := Level.new()
	test.size = size
	test.cells = sim.cells.duplicate()
	if test.simulate_laps(color, ammo + rest) == ammo + rest:
		return ammo + rest
	var less := ammo - (min_ammo - rest)
	return less if less >= min_ammo else ammo


# Сколько стрелков одновременно может ждать в слоте свой остаток (слотов всего SLOTS).
const MAX_WAITING := 2


# Мелкий стрелок (остаток цвета) отдаёт патроны предыдущему стрелку того же цвета.
# Тот после своих кругов ждёт в слоте и добирает остаток, когда до него дойдёт очередь.
# Если предыдущего нет — наоборот, забирает патроны следующего стрелка своего цвета и ждёт его очереди.
func merge_small(list: Array[Dictionary]) -> Array[Dictionary]:
	var waiting: Array[Vector2i] = []  # от какого до какого шага решения стрелок ждёт в слоте
	# Сначала бережём слоты для игрока, потом разрешаем занять ожидающими все слоты.
	for limit in [MAX_WAITING, SLOTS]:
		var i := 0
		while i < list.size():
			if list[i].ammo >= settings.min_ammo:
				i += 1
				continue
			var j := i - 1
			while j >= 0 and list[j].color != list[i].color:
				j -= 1
			var k := i + 1
			while k < list.size() and list[k].color != list[i].color:
				k += 1
			var from := -1
			var to := -1
			if j >= 0 and busy(waiting, j, i) < limit:
				from = j
				to = i
			elif k < list.size() and busy(waiting, i, k) < limit:
				from = i
				to = k
			if from < 0:
				i += 1
				continue
			list[from].ammo += list[to].ammo
			list.remove_at(to)
			# Номера шагов после to сдвинулись на один.
			for w in waiting.size():
				if waiting[w].y > to:
					waiting[w].y -= 1
			waiting.append(Vector2i(from, to))
			# Слитый стрелок мог остаться мелким — проверяем его ещё раз.
			i = from
	return list


# Сколько стрелков ждут в слотах между шагами from и to.
static func busy(waiting: Array[Vector2i], from: int, to: int) -> int:
	return waiting.filter(func(w): return w.x < to and w.y > from).size()


# Раскладывает стрелков по колонкам, сохраняя порядок генерации внутри каждой.
# Готовые варианты отбираются по прохождению с пятью запасными слотами.
func make_columns(rng: RandomNumberGenerator) -> Array[Array]:
	var list := generate_shooters(rng)
	if index >= MOSAIC_FROM:
		return mosaic_columns(list, rng)
	# На «Вишне» сдвигаем пушки относительно порядка генерации:
	# сначала нужно расчистить доступ к нужным цветам.
	if index == 33:
		for i in list.size():
			var other := rng.randi_range(i, mini(i + 6, list.size() - 1))
			var shooter := list[i]
			list[i] = list[other]
			list[other] = shooter
	var twist := twist()
	add_links(list, rng, twist.links)
	var columns: Array[Array] = []
	for c in COLUMNS:
		columns.append([])
	var prev := -1  # колонка предыдущего стрелка
	for i in list.size():
		var c := i % COLUMNS
		if rng.randf() < settings.shuffle:
			# Случайная колонка, но не даём одной колонке сильно вырасти.
			var shortest: int = columns.map(func(col): return col.size()).min()
			var options := range(COLUMNS).filter(func(k): return columns[k].size() <= shortest + 1)
			c = options[rng.randi() % options.size()]
		# Второй из связанной пары — в соседнюю колонку: в той же он стоял бы за первым и пара
		# не ушла бы, а через колонку трубка тянулась бы поверх чужих стрелков.
		if linked_to_previous(list, i):
			var near := [prev - 1, prev + 1].filter(func(k): return k >= 0 and k < COLUMNS)
			c = near[rng.randi() % near.size()]
		columns[c].append(list[i])
		prev = c
	# Кто из стрелков прячет цвет — отдельным генератором, чтобы не сдвигать раскладку.
	var hide_rng := RandomNumberGenerator.new()
	hide_rng.seed = rng.seed + 7919
	for item in list:
		item.hide = hide_rng.randf() < twist.hidden
	return columns



func mosaic_columns(list: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Array]:
	var columns: Array[Array] = []
	for c in column_count:
		columns.append([])
	var i := 0
	var group_id := 0
	var style := posmod(index - (MOSAIC_FROM + 1), 10)
	var triple_at := rng.randi_range(3, 5) if style in [3, 4, 7, 9] else -1
	var pair_at := 2 if style in [1, 4, 5, 6, 8, 9] else -1
	var hidden: float = [0.0, 0.18, 0.26, 0.12, 0.26, 0.0, 0.32, 0.0, 0.18, 0.25][style]
	var full_secret := index + 1 in FULL_SECRET_LEVELS
	if full_secret:
		# У связки цвет виден по трубке, поэтому в закрытой очереди оставляем одиночных пушек.
		triple_at = -1
		pair_at = -1
	elif index + 1 in EXTRA_SECRET_LEVELS:
		hidden = 0.72
	while i < list.size():
		var length := 1
		var vertical := false
		if i == triple_at and i + 2 < list.size():
			length = 3
		elif (i == pair_at or (pair_at >= 0 and i > 7 and i % 5 == 2)) and i + 1 < list.size():
			length = 2
			vertical = style in [4, 8] and i == pair_at
		var shortest: int = columns.map(func(col): return col.size()).min()
		var start := rng.randi_range(0, column_count - length) if length > 1 and not vertical else -1
		if start < 0:
			var allowed := range(column_count).filter(func(c): return columns[c].size() <= shortest + 1)
			start = allowed[rng.randi_range(0, allowed.size() - 1)]
		for offset in length:
			var item := list[i + offset]
			var column := start if vertical else start + offset
			var tier := columns[column].size()
			var early := tier in [1, 2] and i < list.size() / 2.0
			item.hide = length == 1 and rng.randf() < hidden and early
			if full_secret:
				item.hide = tier > 0
			if length > 1:
				item.pair = group_id
				item.group_size = length
				item.link_order = offset
			columns[column].append(item)
		i += length
		group_id += 1
	return columns


# Связывает несколько пар соседних по решению стрелков. Соседние — значит, когда приходит
# очередь первого, второй тоже уже стоит впереди своей колонки, и пара может уехать вместе.
func add_links(list: Array[Dictionary], rng: RandomNumberGenerator, want: int) -> void:
	var pairs := 0
	var i := 1  # самого первого стрелка не связываем — пусть начало будет простым
	while i < list.size() - 1 and pairs < want:
		if rng.randf() < 0.35:
			list[i].pair = pairs
			list[i + 1].pair = pairs
			pairs += 1
			i += 2
		else:
			i += 1


func twist() -> Dictionary:
	if index < INTRO_TWISTS.size():
		return INTRO_TWISTS[index]
	var k := index - INTRO_TWISTS.size()
	var t: Dictionary = TWISTS[k % TWISTS.size()].duplicate()
	if t.links > 0:
		t.links += k / 10
	t.links += HARD_LINKS[difficulty]
	t.hidden = minf(t.hidden, MAX_HIDDEN[difficulty])
	return t


static func linked_to_previous(list: Array, i: int) -> bool:
	return i > 0 and list[i].has("pair") and list[i - 1].get("pair", -1) == list[i].pair
