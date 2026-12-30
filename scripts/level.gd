class_name Level
extends RefCounted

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

const MEDIUM_BADGE := 3
const DIFFICULTY_NAMES := ["Обычный", "Сложный", "Очень сложный", "Средний"]
const COLUMNS := 4
const SLOTS := 5
const MIN_AMMO := 10
const Campaign = preload("res://scripts/campaign.gd")

var index := 0
var revised_through := Campaign.REVISED_THROUGH
var size := 0
enum Hit { MISS, COVER, BLOCK, GATE, REFILL, SNAKE, BARRIER }

# Ключ стены — сторона ленты и номер линии по ходу движения.
var walls: Dictionary[Vector2i, bool] = {}
# 0 подгоняет бруски под длину стены. Явный размер задаётся в клетках.
var wall_section := 0
var egg_cells: Dictionary[Vector2i, Rect2i] = {}
var egg_counts: Dictionary[Rect2i, int] = {}
var ice: Dictionary[Vector2i, int] = {}
var melted: Array[Vector2i] = []
var hidden_blocks: Dictionary[Vector2i, bool] = {}
var revealed: Array[Vector2i] = []
# Путь от гнезда до головы. Сегменты уже входят в число целей мозаики.
var second_snake: Array[Vector2i] = []
var snake: Array[Vector2i] = []

# Шлагбаум лежит за пределами мозаики. Индекс стороны идёт по ходу ленты.
const BARRIER_SIDES := ["bottom", "right", "top", "left"]
var barrier_keys: Array[String] = []
# Смещение отсчитывается от левого или верхнего края, независимо от направления втягивания.
var barrier_offsets: Array[int] = []
var barrier_spans: Array[int] = []
var barrier_lengths: Array[int] = []
var barrier_reversed: Array[bool] = []
var gate_hits: Dictionary[Rect2i, int] = {}
var outlets: Dictionary[Vector2i, Rect2i] = {}
var glacier := Rect2i()
var gates: Dictionary[Rect2i, int] = {}
var generators: Dictionary[Vector2i, int] = {}

# Труба на поле восстанавливает блоки. Рощи в очереди панд работают независимо от неё.
const PIPE_SIDE := 6
const PIPE_CAPACITY := 8
# Корпуса независимых генераторов на стенде.
var sources: Array[Dictionary] = []
var pipe_bodies: Dictionary[Vector2i, bool] = {}
var pipe_area := Rect2i()
var pipe_key := ""
var pipe_extra := 0  # запас и выпущенные, но ещё не приземлившиеся кубики
var pipe_targets: Array[Vector2i] = []

var covers: Dictionary[Vector2i, int] = {}
var keys: Dictionary[Vector2i, String] = {}
# Одна цель на прямоугольник. В covers остаются только дополнительные заряды.
var plates: Dictionary[Vector2i, Rect2i] = {}
var dents: Dictionary[Vector2i, int] = {}
var vaults: Dictionary[Vector2i, Rect2i] = {}
var freed: Array[Vector2i] = []
var destroyed := 0
var lane_fronts: Array[Vector2i] = []
var cells: Array[String] = []  # "" = пусто, иначе буква цвета
var shaded_blocks := true
var background_lighting: Array = []
var name := ""
var difficulty := 0
var color_order := COLORS.keys()
var settings: Dictionary
var column_count := COLUMNS
var campaign_layouts: Array = []
var attempt_layout := 1  # Номер расстановки на доске, начиная с единицы.


func lesson_id() -> String:
	return Campaign.lesson_at(index + 1, revised_through)


static func count() -> int:
	return Campaign.ACTIVE_COUNT


func attempt_columns() -> Array[Array]:
	assert(not campaign_layouts.is_empty(), "Сначала подготовь раскладки кампании")
	var rotate := campaign_layouts.size() == 1
	var turn := Progress.take_layout_variant(index, column_count if rotate else campaign_layouts.size())
	attempt_layout = 1 if rotate else turn + 1
	var queue: Array[Array] = []
	queue.assign(campaign_layouts[0 if rotate else turn].columns.duplicate(true))
	if rotate:
		for shift in turn:
			queue.push_back(queue.pop_front())
	return queue


static func display_difficulty(index: int) -> int:
	var tier: String = Campaign.describe(index + 1).difficulty
	return MEDIUM_BADGE if tier == "M" else Campaign.TIERS[tier]


static func difficulty_of(index: int) -> int:
	return Campaign.TIERS[Campaign.describe(index + 1).difficulty]


static func time_limit_for(index: int) -> int:
	return Campaign.SECONDS.get(index + 1, 0)


func fill_map(rows: Array) -> void:
	var width: int = rows[0].length()
	size = maxi(width, rows.size())
	var left := floori((size - width) * 0.5)
	var top := floori((size - rows.size()) * 0.5)
	walls.clear()
	wall_section = 0
	egg_cells.clear()
	egg_counts.clear()
	ice.clear()
	melted.clear()
	hidden_blocks.clear()
	revealed.clear()
	snake.clear()
	second_snake.clear()
	barrier_keys.clear()
	barrier_offsets.clear()
	barrier_spans.clear()
	barrier_lengths.clear()
	barrier_reversed.clear()
	gate_hits.clear()
	outlets.clear()
	glacier = Rect2i()
	gates.clear()
	generators.clear()
	pipe_area = Rect2i()
	pipe_bodies.clear()
	sources.clear()
	pipe_key = ""
	pipe_extra = 0
	pipe_targets = []
	plates.clear()
	dents.clear()
	vaults.clear()
	freed.clear()
	covers.clear()
	keys.clear()
	destroyed = 0
	lane_fronts.clear()
	cells.resize(size * size)
	cells.fill("")
	for y in rows.size():
		var line: String = rows[y]
		for x in width:
			if line[x] != ".":
				cells[(y + top) * size + left + x] = line[x]


func get_cell(col: int, row: int) -> String:
	if col >= size:
		var side := col - size
		return barrier_keys[side] if side < 4 and barrier_blocks(side, row) else ""
	return cells[row * size + col]


# Независимое поле для прогноза хода. Счётчик разрушений начинается с нуля.
func copy_board() -> Level:
	var board := Level.new()
	board.size = size
	board.cells = cells.duplicate()
	board.lane_fronts = lane_fronts.duplicate()
	board.covers = covers.duplicate()
	board.keys = keys.duplicate()
	board.plates = plates.duplicate()
	board.dents = dents.duplicate()
	board.vaults = vaults.duplicate()
	board.walls = walls.duplicate()
	board.wall_section = wall_section
	board.egg_cells = egg_cells.duplicate()
	board.egg_counts = egg_counts.duplicate()
	board.ice = ice.duplicate()
	board.hidden_blocks = hidden_blocks.duplicate()
	board.second_snake = second_snake.duplicate()
	board.snake = snake.duplicate()
	if not barrier_keys.is_empty():
		board.barrier_keys = barrier_keys.duplicate()
		board.barrier_offsets = barrier_offsets.duplicate()
		board.barrier_spans = barrier_spans.duplicate()
		board.barrier_lengths = barrier_lengths.duplicate()
		board.barrier_reversed = barrier_reversed.duplicate()
	board.gate_hits = gate_hits.duplicate()
	board.outlets = outlets.duplicate()
	board.glacier = glacier
	board.gates = gates.duplicate()
	board.generators = generators.duplicate()
	board.pipe_area = pipe_area
	board.pipe_bodies = pipe_bodies.duplicate()
	for source in sources:
		board.sources.append(source.duplicate())
	board.pipe_key = pipe_key
	board.pipe_extra = pipe_extra
	board.pipe_targets = pipe_targets  # исходные координаты после загрузки не меняются
	return board


func set_barriers(specs: Array) -> bool:
	if specs.is_empty() or specs.size() > 4 or size < 3 or not gates.is_empty():
		return false
	var seen := {}
	for spec in specs:
		if not spec is Dictionary or not spec.get("reverse", false) is bool:
			return false
		if not spec.get("offset", 0) is int or not spec.get("length", size) is int:
			return false
		var offset: int = spec.get("offset", 0)
		var length: int = spec.get("length", size)
		if offset < 0 or length < 3 or length > size or offset > size - length:
			return false
		var side := BARRIER_SIDES.find(spec.get("side"))
		if side < 0 or seen.has(side) or not COLORS.has(spec.get("key")):
			return false
		seen[side] = true
	for wall in walls:
		if seen.has(wall.x):
			return false
	barrier_keys = ["", "", "", ""]
	barrier_offsets = [0, 0, 0, 0]
	barrier_spans = [0, 0, 0, 0]
	barrier_lengths = [0, 0, 0, 0]
	barrier_reversed = [false, false, false, false]
	for spec in specs:
		var side := BARRIER_SIDES.find(spec.side)
		barrier_keys[side] = spec.key
		barrier_offsets[side] = spec.get("offset", 0)
		barrier_spans[side] = spec.get("length", size)
		barrier_lengths[side] = barrier_spans[side]
		barrier_reversed[side] = spec.get("reverse", false)
	return true


# Справа и сверху лента движется против оси мозаики.
func barrier_lane(side: int, lane: int) -> int:
	return size - 1 - lane if side == 1 or side == 2 else lane


func barrier_blocks(side: int, lane: int) -> bool:
	if barrier_lengths.is_empty() or barrier_lengths[side] == 0 or lane < 0 or lane >= size:
		return false
	var pos := barrier_lane(side, lane) - barrier_offsets[side]
	var distance := barrier_spans[side] - 1 - pos if barrier_reversed[side] else pos
	return distance >= 0 and distance < barrier_lengths[side]


func barrier_cost() -> Dictionary:
	var result := {}
	for side in barrier_lengths.size():
		if barrier_lengths[side] > 0:
			var key := barrier_keys[side]
			result[key] = result.get(key, 0) + barrier_lengths[side]
	return result


# Привод у дальнего конца полосы. Освобождённые линии сразу доступны.
static func gate_open_lanes(span: Rect2i, left: int, total: int) -> int:
	return floori(float(span.get_area()) * (total - left) / total)


func gate_at(cell: Vector2i) -> Rect2i:
	for span in gates:
		if span.has_point(cell):
			var offset := cell - span.position
			if offset.x + offset.y >= gate_open_lanes(span, gates[span], gate_hits[span]):
				return span
	return Rect2i()


func occupied_by_device(cell: Vector2i) -> bool:
	return pipe_bodies.has(cell) or pipe_area.has_point(cell) or plates.has(cell) or outlets.has(cell) or generators.has(cell) or gate_at(cell).has_area() or hidden_blocks.has(cell) \
		or snake.has(cell) or second_snake.has(cell) or egg_cells.has(cell) or ice.has(cell) or glacier.has_point(cell)


func free_block(cell: Vector2i) -> bool:
	return Rect2i(0, 0, size, size).has_point(cell) and get_cell(cell.x, cell.y) != "" \
		and not covers.has(cell) and not keys.has(cell) and not occupied_by_device(cell)


# Один счётчик на всю перекладину. Цвет общий, поэтому расход зарядов однозначен.
func add_gate(span: Rect2i, hits: int) -> bool:
	if not barrier_keys.is_empty():
		return false
	if hits < 1 or hits > 99 or not span.has_area() or not Rect2i(0, 0, size, size).encloses(span):
		return false
	if mini(span.size.x, span.size.y) != 1 or span.get_area() < 2:
		return false
	var color := get_cell(span.position.x, span.position.y)
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			if not free_block(Vector2i(x, y)) or get_cell(x, y) != color:
				return false
	gate_hits[span] = hits
	gates[span] = hits
	return true


func add_block_pipe(origin: Vector2i, key: String) -> bool:
	var area := Rect2i(origin, Vector2i.ONE * PIPE_SIDE)
	if pipe_extra > 0 or not COLORS.has(key) or not Rect2i(0, 0, size, size).encloses(area):
		return false
	var targets: Array[Vector2i] = []
	for y in size:
		for x in size:
			var cell := Vector2i(x, y)
			if area.has_point(cell):
				if occupied_by_device(cell) or covers.has(cell) or keys.has(cell):
					return false
			elif get_cell(x, y) == key and free_block(cell):
				targets.append(cell)
	if targets.is_empty():
		return false
	for y in range(origin.y, area.end.y):
		for x in range(origin.x, area.end.x):
			cells[y * size + x] = ""
	pipe_targets = targets
	pipe_area = area
	pipe_key = key
	pipe_extra = PIPE_CAPACITY
	lane_fronts.clear()
	return true


# До попадания снаряда удалённый логически блок ещё закрывает трубу.
# Передаём снимок видимых кубиков либо состояние пошагового расчёта.
func block_pipe_open(visible: Array[String]) -> bool:
	return pipe_open_at(visible, pipe_area)


func pipe_open_at(visible: Array[String], pipe_area: Rect2i) -> bool:
	if not pipe_area.has_area():
		return false
	for side in 4:
		var step: Vector2i = [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT][side]
		for offset in pipe_area.size.x:
			var x := pipe_area.position.x + offset
			var y := pipe_area.position.y + offset
			var lane: int = [x, size - 1 - y, size - 1 - x, y][side]
			if walls.has(Vector2i(side, lane)):
				continue
			var cell: Vector2i = [Vector2i(x, size - 1), Vector2i(size - 1, y),
					Vector2i(x, 0), Vector2i(0, y)][side]
			while not pipe_area.has_point(cell):
				if visible[cell.y * size + cell.x] != "" or egg_cells.has(cell) or pipe_bodies.has(cell):
					break
				cell += step
			if pipe_area.has_point(cell):
				return true
	return false


func restore_pipe_block(cell: Vector2i) -> void:
	assert(pipe_extra > 0 and get_cell(cell.x, cell.y) == "" and cell in pipe_targets)
	restore_pipe_color(cell, pipe_key)


func restore_pipe_color(cell: Vector2i, key: String) -> void:
	assert(pipe_extra > 0 and not pipe_bodies.has(cell) and get_cell(cell.x, cell.y) == "")
	cells[cell.y * size + cell.x] = key
	pipe_extra -= 1
	rescan_front(0, cell.x)
	rescan_front(1, size - 1 - cell.y)
	rescan_front(2, size - 1 - cell.x)
	rescan_front(3, cell.y)


func clear_pipe_area() -> void:
	pipe_area = Rect2i()
	cache_lane_fronts()


# В пошаговом решателе между ходами посадки завершаются сразу.
# В игровой сцене и покадровой проверке время каждого полёта считает BlockPipe.
func pipe_cost() -> Dictionary:
	var cost := {}
	if sources.is_empty():
		if pipe_extra > 0:
			cost[pipe_key] = pipe_extra
		return cost
	for source in sources:
		if source.left > 0:
			cost[source.key] = cost.get(source.key, 0) + source.left
	return cost


func remove_pipe_body(area: Rect2i) -> void:
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			pipe_bodies.erase(Vector2i(x,y))
	cache_lane_fronts()


func settle_block_pipe() -> void:
	if not sources.is_empty():
		var more := true
		while more:
			more = false
			for source in sources:
				if source.left <= 0 or not pipe_open_at(cells,source.area):
					continue
				for target: Vector2i in source.targets:
					if get_cell(target.x,target.y) == "":
						restore_pipe_color(target,source.key)
						source.left -= 1
						if source.left == 0:
							remove_pipe_body(source.area)
						more = true
						break
		return
	if pipe_extra == 0:
		return
	for cell in pipe_targets:
		if get_cell(cell.x, cell.y) != "":
			continue
		if not block_pipe_open(cells):
			return
		restore_pipe_block(cell)
		if pipe_extra == 0:
			clear_pipe_area()
			return


func add_dispenser(span: Rect2i, stock: int) -> bool:
	if span.size not in [Vector2i(2, 2), Vector2i(3, 3)] or not free_block(span.position):
		return false
	var color := get_cell(span.position.x, span.position.y)
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			if not free_block(Vector2i(x, y)) or get_cell(x, y) != color:
				return false
	if not add_generator(span.position, stock):
		return false
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			outlets[Vector2i(x, y)] = span
	return true


func add_generator(cell: Vector2i, stock: int) -> bool:
	if stock < 1 or stock > 99 or not free_block(cell):
		return false
	generators[cell] = stock
	return true


func add_wall(start: Vector2i, length: int) -> bool:
	if start.x < 0 or start.x >= 4 or start.y < 0 or length < 1 or length > size - start.y:
		return false
	if wall_section > 0 and length % wall_section != 0:
		return false
	if not barrier_keys.is_empty() and not barrier_keys[start.x].is_empty():
		return false
	for i in length:
		if walls.has(start + Vector2i(0, i)):
			return false
	for i in length:
		walls[start + Vector2i(0, i)] = true
	if not lane_fronts.is_empty():
		cache_lane_fronts()
	return true


func add_egg_box(box: Rect2i, hits := 1) -> bool:
	if hits not in [1, 2, 3]:
		return false
	if box.size not in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3)]:
		return false
	if not Rect2i(0, 0, size, size).encloses(box):
		return false
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if not free_block(Vector2i(x, y)):
				return false
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			egg_cells[Vector2i(x, y)] = box
			if hits > 1:
				covers[Vector2i(x, y)] = hits - 1
	egg_counts[box] = box.get_area()
	return true


# До генерации очереди исключаем тупики геометрии. Замки и порядок панд
# проверяются отдельно на готовой раскладке.
func reachable_geometry() -> bool:
	if walls.is_empty() and egg_counts.is_empty() and ice.is_empty() and sources.is_empty():
		return true
	var probe := copy_board()
	probe.cache_lane_fronts()
	while probe.blocks_left() > 0:
		var shots := 0
		for color in COLORS:
			shots += probe.simulate_lap(color, size * 4)
		probe.settle_block_pipe()
		if shots == 0:
			return false
	return true


const NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


# Единый ледник получает один удар за разрушенную снаружи клетку.
func add_glacier(area: Rect2i, hits: int) -> bool:
	if not area.has_area() or not Rect2i(0, 0, size, size).encloses(area) or not ice.is_empty():
		return false
	if hits < 1 or hits > blocks_left() - area.get_area():
		return false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if not free_block(Vector2i(x, y)):
				return false
	glacier = area
	ice[area.position] = hits
	return true


func add_ice(cell: Vector2i, layers: int) -> bool:
	if glacier.has_area() or layers < 1 or layers > 4 or not free_block(cell):
		return false
	var available := 0
	for direction: Vector2i in NEIGHBORS:
		var neighbor := cell + direction
		if Rect2i(0, 0, size, size).has_point(neighbor) and get_cell(neighbor.x, neighbor.y) != "":
			available += 1
	if available < layers:
		return false
	ice[cell] = layers
	return true


# Учитываем только окончательно освобождённые клетки. Снятие защиты
# и восполнение генератора не дают повторно растопить лёд с одной стороны.
func melt_neighbors(cell: Vector2i) -> void:
	if glacier.has_area():
		var origin := glacier.position
		melted.append(origin)
		ice[origin] -= 1
		if ice[origin] == 0:
			ice.erase(origin)
			glacier = Rect2i()
		return
	for direction: Vector2i in NEIGHBORS:
		var neighbor := cell + direction
		if ice.has(neighbor):
			melted.append(neighbor)
			ice[neighbor] -= 1
			if ice[neighbor] == 0:
				ice.erase(neighbor)


func add_hidden(cell: Vector2i) -> bool:
	if not free_block(cell):
		return false
	# Маска допустима только внутри рисунка, до первого прямого выстрела.
	if cell == first_block(0, cell.x) or cell == first_block(1, size - 1 - cell.y) \
			or cell == first_block(2, size - 1 - cell.x) or cell == first_block(3, cell.y):
		return false
	hidden_blocks[cell] = true
	return true


func add_snake(path: Array, second := false) -> bool:
	var destination := second_snake if second else snake
	if not destination.is_empty() or path.size() < 2:
		return false
	var seen := {}
	var color := ""
	var previous := Vector2i.ZERO
	for cell in path:
		if not cell is Vector2i or seen.has(cell) or not free_block(cell):
			return false
		if not seen.is_empty() and (previous.distance_squared_to(cell) != 1 or get_cell(cell.x, cell.y) != color):
			return false
		seen[cell] = true
		previous = cell
		color = get_cell(cell.x, cell.y)
	destination.assign(path)
	return true


func add_plate(span: Rect2i, bonus: int) -> bool:
	if not span.has_area() or span.get_area() < 2 or not Rect2i(0, 0, size, size).encloses(span):
		return false
	var color := get_cell(span.position.x, span.position.y)
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			if not free_block(Vector2i(x, y)) or get_cell(x, y) != color:
				return false
	if bonus < 1 or span.get_area() + bonus > 20:
		return false
	covers[span.position] = bonus
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			plates[Vector2i(x, y)] = span
	return true


func add_vault(span: Rect2i, id: String) -> bool:
	if span.size != Vector2i(2, 2) or not COLORS.has(id) or is_locked(id):
		return false
	for y in range(span.position.y - 1, span.end.y + 1):
		for x in range(span.position.x - 1, span.end.x + 1):
			if not free_block(Vector2i(x, y)):
				return false
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			cells[y * size + x] = ""
	keys[span.position] = id
	vaults[span.position] = span
	return true


# Достаточно открыть одну из двух линий к любой стороне ключа.
func check_keys(cell: Vector2i) -> void:
	for origin in vaults.keys():
		var span := vaults[origin]
		var step := Vector2i.ZERO
		if cell.x >= origin.x and cell.x < span.end.x:
			step.y = -1 if cell.y < origin.y else 1
		elif cell.y >= origin.y and cell.y < span.end.y:
			step.x = -1 if cell.x < origin.x else 1
		else:
			continue
		var point := cell.clamp(origin, span.end - Vector2i.ONE) + step
		while Rect2i(0, 0, size, size).has_point(point) and get_cell(point.x, point.y) == "":
			point += step
		if not Rect2i(0, 0, size, size).has_point(point):
			freed.append(origin)
			keys.erase(origin)
			vaults.erase(origin)


func add_key(cell: Vector2i, id: String) -> bool:
	if occupied_by_device(cell) or not COLORS.has(id) or keys.has(cell) or is_locked(id):
		return false
	if not Rect2i(0, 0, size, size).has_point(cell) or get_cell(cell.x, cell.y) == "":
		return false
	keys[cell] = id
	return true


func is_locked(id: String) -> bool:
	return not id.is_empty() and keys.find_key(id) != null


# Запас рощи хранится в конце обычной очереди. Это сохраняет порядок
# решения и общий расход зарядов в игре и симуляторе.
static func valid_pipes(columns: Array) -> bool:
	for column in columns:
		var inside := false
		for item in column:
			if not item is Dictionary or not item.get("pipe", false) is bool:
				return false
			if not item.get("pipe", false):
				if inside:
					return false
				continue
			inside = true
			if item.has("pair") or item.has("lock") or item.get("hide", false) != false:
				return false
			if not COLORS.has(item.get("color")) or not item.get("ammo") is int or item.ammo <= 0:
				return false
	return true


func valid_locks(columns: Array) -> bool:
	var locks := {}
	for column in columns:
		for item in column:
			if item.has("lock"):
				if not item.lock is String or not is_locked(item.lock):
					return false
				locks[item.lock] = true
	return locks.size() == keys.size()


func add_cover(cell: Vector2i, layers := 1) -> bool:
	if occupied_by_device(cell) or layers not in [1, 2]:
		return false
	if not Rect2i(0, 0, size, size).has_point(cell) or covers.has(cell):
		return false
	if get_cell(cell.x, cell.y) == "":
		return false
	covers[cell] = layers
	return true


# Решение принимается при выстреле. Анимация позже воспроизводит результат.
func hit(cell: Vector2i, color: String) -> Hit:
	freed.clear()
	if not melted.is_empty():
		melted.clear()
	if not revealed.is_empty():
		revealed.clear()
	if cell.x < 0 or color == "" or get_cell(cell.x, cell.y) != color or hidden_blocks.has(cell) or ice.has(cell) or glacier.has_point(cell):
		return Hit.MISS
	if cell.x >= size:
		var side := cell.x - size
		barrier_lengths[side] -= 1
		destroyed += 1
		if not hidden_blocks.is_empty():
			var tip := barrier_lengths[side]
			var opened := barrier_spans[side] - 1 - tip if barrier_reversed[side] else tip
			reveal_front(side, barrier_lane(side, barrier_offsets[side] + opened))
		return Hit.BARRIER
	if not second_snake.is_empty() and second_snake.has(cell):
		remove(second_snake.pop_back())
		return Hit.SNAKE
	if not snake.is_empty() and snake.has(cell):
		remove(snake.pop_back())
		return Hit.SNAKE
	if not gates.is_empty():
		var span := gate_at(cell)
		if span.has_area():
			gates[span] -= 1
			if gates[span] == 0:
				gates.erase(span)
			return Hit.GATE
	var source := cell
	if outlets.has(cell):
		source = outlets[cell].position
	if generators.has(source):
		# Замена того же цвета сохраняет фронты всех четырёх направлений.
		generators[source] -= 1
		if generators[source] == 0:
			generators.erase(source)
		destroyed += 1
		return Hit.REFILL
	if plates.has(cell):
		var span := plates[cell]
		var anchor := span.position
		if covers.has(anchor):
			covers[anchor] -= 1
			if covers[anchor] == 0:
				covers.erase(anchor)
			return Hit.COVER
		dents[anchor] = dents.get(anchor, 0) + 1
		if dents[anchor] < span.get_area():
			return Hit.COVER
		dents.erase(anchor)
		for y in range(anchor.y, span.end.y):
			for x in range(anchor.x, span.end.x):
				plates.erase(Vector2i(x, y))
				remove(Vector2i(x, y))
		return Hit.BLOCK
	if covers.has(cell):
		covers[cell] -= 1
		if covers[cell] == 0:
			covers.erase(cell)
		return Hit.COVER
	remove(cell)
	return Hit.BLOCK


func remove(cell: Vector2i) -> void:
	if not keys.is_empty():
		if keys.erase(cell):
			freed.append(cell)
	destroyed += 1
	cells[cell.y * size + cell.x] = ""
	if not vaults.is_empty():
		check_keys(cell)
	if not ice.is_empty():
		melt_neighbors(cell)
	if egg_cells.has(cell):
		break_egg(egg_cells[cell])
		return
	if not lane_fronts.is_empty():
		refresh_lane(0, cell.x, cell, Vector2i.UP)
		refresh_lane(1, size - 1 - cell.y, cell, Vector2i.LEFT)
		refresh_lane(2, size - 1 - cell.x, cell, Vector2i.DOWN)
		refresh_lane(3, cell.y, cell, Vector2i.RIGHT)
	if not hidden_blocks.is_empty():
		# При отступлении меняются линии головы, а не места попадания.
		reveal_front(0, cell.x)
		reveal_front(1, size - 1 - cell.y)
		reveal_front(2, size - 1 - cell.x)
		reveal_front(3, cell.y)


func break_egg(box: Rect2i) -> void:
	egg_counts[box] -= 1
	# Пока остались яйца, пустые гнёзда останавливают луч без расхода заряда.
	if egg_counts[box] == 0:
		egg_counts.erase(box)
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				egg_cells.erase(Vector2i(x, y))
	# Снятие коробки может открыть несколько рядов сразу с обеих сторон.
	for x in range(box.position.x, box.end.x):
		rescan_front(0, x)
		rescan_front(2, size - 1 - x)
	for y in range(box.position.y, box.end.y):
		rescan_front(1, size - 1 - y)
		rescan_front(3, y)


func rescan_front(side: int, lane: int) -> void:
	if not lane_fronts.is_empty():
		lane_fronts[side * size + lane] = scan_front(side, lane)
	if not hidden_blocks.is_empty():
		reveal_front(side, lane)


func reveal_front(side: int, lane: int) -> void:
	var cell := first_block(side, lane)
	if hidden_blocks.erase(cell):
		revealed.append(cell)


# Симулятор раскладок использует исходный поиск; кэш включается для игрового поля.
func cache_lane_fronts() -> void:
	lane_fronts.clear()
	var fronts: Array[Vector2i] = []
	for side in 4:
		for lane in size:
			# Кэш хранит блок за шлагбаумом, даже когда линия пока закрыта.
			fronts.append(scan_front(side, lane))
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
		if pipe_bodies.has(candidate) or pipe_area.has_point(candidate) or egg_cells.has(candidate):
			break
		candidate += direction
	lane_fronts[index] = Vector2i(-1, -1)


func blocks_left() -> int:
	var total := cells.size() - cells.count("") + pipe_extra
	for length in barrier_lengths:
		total += length
	for cell in generators:
		total += generators[cell]
	return total


# Первый блок, в который попадёт выстрел с дорожки.
# side: 0 низ, 1 право, 2 верх, 3 лево (по ходу ленты), lane: номер полосы на этой стороне.
func first_block(side: int, lane: int) -> Vector2i:
	# У внешней цели x кодирует сторону, y — линию выстрела.
	if not barrier_lengths.is_empty() and barrier_blocks(side, lane):
		return Vector2i(size + side, lane)
	if not lane_fronts.is_empty():
		return lane_fronts[side * size + lane]
	return scan_front(side, lane)


func scan_front(side: int, lane: int) -> Vector2i:
	if not walls.is_empty() and walls.has(Vector2i(side, lane)):
		return Vector2i(-1, -1)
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
		if pipe_bodies.has(cell) or pipe_area.has_point(cell) or egg_cells.has(cell):
			break
		cell += dir
	return Vector2i(-1, -1)


# Один круг стрелка по ленте. Возвращает сколько зарядов он потратил.
func simulate_lap(color: String, ammo: int) -> int:
	var shots := 0
	for side in 4:
		for lane in size:
			if shots == ammo:
				return shots
			var cell := first_block(side, lane)
			if hit(cell, color) != Hit.MISS:
				shots += 1
	return shots


# Несколько кругов одного стрелка подряд (между кругами он ждёт в слоте), пока не кончатся
# патроны или круг не пройдёт впустую. Возвращает, сколько зарядов он потратил за все круги.
func simulate_laps(color: String, ammo: int) -> int:
	var shots := 0
	while shots < ammo:
		var n := simulate_lap(color, ammo - shots)
		settle_block_pipe()
		if n == 0:
			break
		shots += n
	return shots


# Подбирает стрелков так, чтобы, запуская их по очереди, уровень проходился полностью.
# Заряды учитывают и сами блоки, и защиту того же цвета.
func generate_shooters(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var sim := copy_board()
	var result: Array[Dictionary] = []
	var caps: Array = settings.caps

	while sim.blocks_left() > 0:
		var cap: int = caps[rng.randi() % caps.size()]
		var gains := {}
		var best := 0
		for color in color_order:
			if not sim.cells.has(color) and not sim.barrier_cost().has(color):
				continue
			var test := sim.copy_board()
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
	var rest := sim.cells.count(color) - ammo + int(sim.barrier_cost().get(color, 0))
	rest += int(sim.pipe_cost().get(color,0))
	for span in sim.gates:
		if sim.get_cell(span.end.x - 1, span.end.y - 1) == color:
			rest += sim.gates[span]
	for cell in sim.generators:
		if sim.get_cell(cell.x, cell.y) == color:
			rest += sim.generators[cell]
	for cell in sim.covers:
		if sim.get_cell(cell.x, cell.y) == color:
			rest += sim.covers[cell]
	for cell in sim.dents:
		if sim.get_cell(cell.x, cell.y) == color:
			rest -= sim.dents[cell]
	if rest == 0 or rest >= min_ammo:
		return ammo
	var test := sim.copy_board()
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
