extends RefCounted

const Emitter = preload("res://scripts/generator_emitter.gd")

var field: Level
var ports: Array[Emitter] = []
var reserved := {}
var visible: Array[String] = []
var grid: Board
var dirty := false


# Сначала валидируем все корпуса и все цели, чтобы при отказе не съесть часть мозаики.
func configure(level: Level, specs: Array) -> bool:
	if field != null or specs.is_empty() or level.pipe_extra > 0 or not level.pipe_bodies.is_empty():
		return false
	var bodies: Dictionary[Vector2i, bool] = {}
	var regions: Array[Rect2i] = []
	var presets: Array[Emitter] = []
	for spec in specs:
		if not spec is Array or spec.size() != 4 or not spec[0] is int or not spec[1] is int or not spec[2] is int or spec[2] not in [4, 6] or not Level.COLORS.has(spec[3]):
			return false
		var area := Rect2i(Vector2i(spec[0], spec[1]), Vector2i.ONE * int(spec[2]))
		if not Rect2i(0, 0, level.size, level.size).encloses(area):
			return false
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x, y)
				if bodies.has(cell) or level.occupied_by_device(cell) or level.covers.has(cell) or level.keys.has(cell):
					return false
				bodies[cell] = true
		regions.append(area)
	for i in specs.size():
		var key: String = specs[i][3]
		var targets: Array[Vector2i] = []
		for y in level.size:
			for x in level.size:
				var cell := Vector2i(x, y)
				if not bodies.has(cell) and level.get_cell(x, y) == key and level.free_block(cell):
					targets.append(cell)
		if targets.is_empty():
			return false
		presets.append(Emitter.new(level, regions[i], key, targets))
	ports = presets
	field = level
	field.pipe_bodies = bodies
	for port in ports:
		port.source = {"key":port.key,"area":port.area,"left":port.stock,"targets":port.targets}
		field.sources.append(port.source)
	for cell in bodies:
		field.cells[cell.y * field.size + cell.x] = ""
	field.pipe_extra = ports.size() * Level.PIPE_CAPACITY
	field.cache_lane_fronts()
	visible = field.cells.duplicate()
	for port in ports:
		port.bind(null, visible, reserved)
	return true


func load_field(level: Level, view: Board = null) -> void:
	field = level
	grid = view
	visible = level.cells.duplicate()
	for source in level.sources:
		var port := Emitter.new(level,source.area,source.key,source.targets)
		port.source = source
		port.stock = source.left
		port.bind(grid,visible,reserved)
		ports.append(port)


func attach(view: Board) -> void:
	grid = view
	grid.build_level(field, float(field.size))
	for port in ports:
		port.bind(grid, visible, reserved)


# Удар вызывается по прилёте выстрела после логического удаления в Level.hit().
func impact(cell: Vector2i) -> void:
	assert(field.get_cell(cell.x, cell.y) == "")
	visible[cell.y * field.size + cell.x] = ""
	dirty = true
	if grid and grid.blocks.has(cell):
		grid.remove_block(cell)


func commit() -> void:
	if dirty:
		dirty = false
		for port in ports:
			if port.stock > 0:
				port.discover()
	for port in ports:
		if port.stock > 0:
			port.try_launch()
	# Зарезервированная клетка больше не участвует в чужих очередях.
	if ports.size() > 1:
		for cell in reserved:
			for port in ports:
				port.pending.erase(cell)


# Общая шкала событий, чтобы длинный кадр не дал первой трубе монополию на свободные клетки.
func advance(delta: float) -> void:
	while delta > 0.0:
		var step := delta
		for port in ports:
			if port.delay > 0.0:
				step = minf(step, port.delay)
		delta -= step
		for port in ports:
			port.delay = maxf(0.0, port.delay - step)
			for i in range(port.flights.size() - 1, -1, -1):
				var flight := port.flights[i]
				flight.age += step
				if flight.age >= flight.duration:
					port.flights.remove_at(i)
					port.land(flight)
				elif grid:
					port.pose(flight, flight.age / flight.duration)
		commit()
