extends RefCounted

# Измеряет доступность на игровом поле, не меняя доску и не подсказывая боту.
const BANDS := preload("res://tools/difficulty_model.gd").BANDS
var total := 0
var previous := -1
var pipe_extra_seen := -1
var pipe_area_seen := Rect2i()
var bodies_seen := -1
var last_frame := 0
var edge := {}
var history := {}
var samples := []


# Одна цель может быть видна с нескольких сторон. Считаем её только один раз.
static func targets(board: Level) -> Dictionary:
	var seen := {}
	var counts := {}
	for side in 4:
		for lane in board.size:
			var cell := board.first_block(side,lane)
			if cell.x < 0 or seen.has(cell):
				continue
			seen[cell] = true
			if blocked(board,cell):
				continue
			var key := board.get_cell(cell.x,cell.y)
			counts[key] = counts.get(key,0) + 1
	return counts


static func blocked(board: Level, cell: Vector2i) -> bool:
	return board.ice.has(cell) or board.glacier.has_point(cell) or board.hidden_blocks.has(cell)


static func stock(board: Level) -> Dictionary:
	var result := {}
	for key in board.cells:
		if not key.is_empty():
			result[key] = result.get(key,0) + 1
	var refill := board.pipe_cost()
	for k in refill:
		result[k] = result.get(k, 0) + refill[k]
	var extra := board.barrier_cost()
	for key in extra:
		result[key] = result.get(key, 0) + extra[key]
	for cell in board.generators:
		result[board.get_cell(cell.x,cell.y)] += board.generators[cell]
	return result


# Глубина — число занятых клеток перед ближайшим блоком цвета по прямой.
# Стены и пустые гнёзда останавливают луч. Стоимость защиты не переводим в ряды.
# Независимый обход нужен для проверки кэшированных направлений сцены.
static func inspect(board: Level) -> Dictionary:
	var visible := {}
	var guarded := {}
	var frozen := {}
	var sides := {}
	var depth := {}
	var seen := {}
	var directions := [Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT]
	var end := board.size-1
	for lane in board.size:
		var starts := [Vector2i(lane,end),Vector2i(end,end-lane),Vector2i(end-lane,0),Vector2i(0,lane)]
		for side in 4:
			if board.walls.has(Vector2i(side,lane)):
				continue
			var pos: Vector2i = starts[side]
			var above := 0
			if board.barrier_blocks(side, lane):
				var arm := board.barrier_keys[side]
				visible[arm] = visible.get(arm, 0) + 1
				guarded[arm] = guarded.get(arm, 0) + 1
				sides[arm] = sides.get(arm, 0) | (1 << side)
				depth[arm] = 0
				above = 1
			for i in board.size:
				var cell := pos
				pos += directions[side]
				var key := board.get_cell(cell.x,cell.y)
				if key.is_empty():
					if board.pipe_bodies.has(cell) or board.pipe_area.has_point(cell) or board.egg_cells.has(cell): break
					continue
				depth[key] = mini(above,depth.get(key,board.size))
				above += 1
				if above != 1: continue
				if blocked(board,cell):
					if not seen.has(cell):
						frozen[key] = frozen.get(key,0) + 1
						seen[cell] = true
					continue
				sides[key] = sides.get(key,0) | (1 << side)
				if seen.has(cell): continue
				seen[cell] = true
				visible[key] = visible.get(key,0) + 1
				if board.covers.has(cell) or board.gate_at(cell).has_area() or board.plates.has(cell):
					guarded[key] = guarded.get(key,0) + 1
	return {"remaining":stock(board),"visible":visible,"guarded":guarded,
		"blocked":frozen,"sides":sides,"depth":depth}


# Сигнал поступает перед решением и после очистки. Урон по броне без удаления
# не меняет ни геометрию, ни множество цветов, по которым разрешено стрелять.
func observe(board: Level, frame: int, launches: int) -> void:
	var removed := board.destroyed
	if previous == removed and pipe_extra_seen == board.pipe_extra and pipe_area_seen == board.pipe_area and bodies_seen == board.pipe_bodies.size():
		return
	pipe_extra_seen = board.pipe_extra
	pipe_area_seen = board.pipe_area
	bodies_seen = board.pipe_bodies.size()
	if previous == -1:
		total = board.blocks_left()
		assert(total > 0 and removed == 0)
		for key in stock(board):
			history[key] = {"first":-1,"peak":0,"frames":0,"opens":[],"closes":[]}
	assert(removed >= previous and removed <= total and frame >= last_frame)
	var current := targets(board)
	for key in history:
		var item: Dictionary = history[key]
		if edge.has(key):
			item.frames += frame-last_frame
			if not current.has(key):
				item.closes.append([removed,frame,launches])
		elif current.has(key):
			if item.first < 0: item.first = removed
			item.opens.append([removed,frame,launches])
		item.peak = maxi(item.peak,current.get(key,0))
	edge = current
	last_frame = frame
	previous = removed
	# Берём первый реальный кадр каждого посещённого отрезка. Не достраиваем
	# пропущенные интервалы при одновременном исчезновении нескольких блоков.
	var band := floori(float(removed)*BANDS/total)
	if band >= BANDS or (not samples.is_empty() and samples.back().band == band):
		return
	var sample := inspect(board)
	assert(sample.visible == edge, "Сканирование и фактические цели расходятся")
	assert(board.blocks_left() == total-removed)
	sample.merge({"band":band,"removed":removed,"frame":frame,"launches":launches})
	samples.append(sample)


func report() -> Dictionary:
	assert(total > 0 and previous == total and edge.is_empty())
	for item in history.values():
		assert(item.opens.size() == item.closes.size())
	return {"total":total,"frames":last_frame,"colors":history,"samples":samples}
