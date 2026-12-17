extends "res://tools/linked_queues.gd"

# Номера проверенных попыток генератора для уровней 1–80.
const SELECTED := {
	1: [0],
	2: [0],
	3: [0],
	4: [0, 1, 2, 3],
	5: [0, 1, 2, 3],
	6: [0, 1, 2, 3],
	7: [0, 1, 2, 3],
	8: [0, 1, 2, 3],
	9: [0, 1, 2, 3],
	10: [0, 1, 2, 3],
	11: [0, 1, 22, 3],
	12: [5, 9, 8, 10],
	13: [1, 5, 12, 14],
	14: [0, 1, 2, 3],
	15: [0, 1, 2, 24],
	16: [0, 1, 2, 3],
	17: [0, 3, 4, 9],
	18: [6, 7, 11, 12],
	19: [0, 1, 2, 3],
	20: [18, 191, 50, 48],
	21: [0, 1, 2, 3],
	22: [0, 1, 2, 4],
	23: [0, 5, 6, 8],
	24: [21, 6, 7, 36],
	25: [2, 4, 7, 10],
	26: [0, 1, 2, 3],
	27: [0, 1, 2, 3],
	28: [13, 10, 14, 17],
	29: [20, 23, 3, 26],
	30: [21, 18, 26, 8],
	31: [3, 5, 6, 8],
	32: [0, 2, 4, 5],
	33: [0, 1, 2, 5],
	34: [0, 1, 2, 3],
	35: [2, 5, 6, 8],
	36: [0, 1, 10, 28],
	37: [0, 1, 2, 3],
	38: [0, 17, 3, 6],
	39: [3, 4, 5, 6],
	40: [2, 5, 6, 7],
	41: [0, 2, 8, 13],
	42: [6021, 6026, 6046, 4007],
	43: [0, 18, 19, 23],
	44: [1, 5, 15, 17],
	45: [1008, 1015, 1019, 1022],
	46: [0, 1, 10, 12],
	47: [1, 2, 4, 7],
	48: [0, 2, 5, 8],
	49: [13, 35, 1044, 1125],
	50: [8, 1, 5, 9],
	51: [1001, 0, 1003, 1007],
	52: [25, 17, 34, 72],
	53: [5094, 5145, 5146, 5152],
	54: [0, 2, 1001, 1007],
	55: [1, 4, 21, 38],
	56: [0, 6, 12, 14],
	57: [2, 6, 7, 4008],
	58: [2, 3, 5, 9],
	59: [6057, 7000, 7, 0],
	60: [4, 5, 7, 11],
	61: [0, 1, 2, 7],
	62: [2, 4002, 9, 4005],
	63: [5, 2001, 26, 38],
	64: [6008, 10, 4, 12],
	65: [6001, 4, 6011, 4008],
	66: [9, 11, 18, 27],
	67: [4, 7, 8, 9],
	68: [1, 12, 1003, 1008],
	69: [6006, 6015, 6002, 4001],
	70: [6015, 6028, 2003, 2008],
	71: [6005, 6011, 3, 13],
	72: [4, 7, 9, 10],
	73: [0, 1, 3, 5],
	74: [6, 7, 9, 13],
	75: [3, 5006, 47, 27],
	76: [0, 1, 10, 11],
	77: [0, 1, 2, 5],
	78: [0, 2, 3, 8],
	79: [5, 6, 11, 12],
	80: [6001, 1, 8, 6005],
}


# Позиции со знаком вопроса остаются на прежней глубине.
static func swap_shooters(col: Array, a: int, b: int) -> void:
	var temp: Dictionary = col[a]
	col[a] = col[b]
	col[b] = temp
	var hidden: bool = temp.hide
	temp.hide = col[a].hide
	col[a].hide = hidden


func candidate(board: Level, plan: Dictionary, attempt: int) -> Array[Array]:
	# На отдельных вариантах считаем боезапас по открытым краям.
	var edge: bool = plan.level in [45,70] or (plan.level == 59 and attempt >= 7000)
	edge = edge or (plan.level in [54,68,75] and attempt >= 1000)
	var charge: int = {63:36,70:28,75:46}.get(plan.level,0) if attempt >= 2000 else 0
	var cols := distribute(board,plan,attempt,edge,charge)
	if cols.is_empty():
		return []
	# На узком карандаше почти все цвета доступны с края. Часть чёрного контура оставляем на конец.
	if plan.level == 53:
		var rng := RandomNumberGenerator.new()
		rng.seed = 530000 + attempt
		for col in cols:
			for i in range(col.size()-1, 0, -1):
				swap_shooters(col, i, rng.randi_range(0, i))
			for i in range(col.size()-1):
				if col[i].color == "N" and rng.randf() < 0.8:
					swap_shooters(col, i, i+1)
	if not board.keys.is_empty():
		# Ключ доступен сразу. Замок не должен закрыть единственную панду его цвета.
		var key: Vector2i = board.keys.keys()[0]
		var color := board.get_cell(key.x, key.y)
		var available := false
		for col in cols:
			if col[0].color == color:
				available = true
		if not available:
			return []
		for col in cols:
			if col[0].color != color and not col[0].has("pair"):
				col[0].lock = board.keys[key]
				break
		if not board.valid_locks(cols):
			return []
	if plan.level in [30,40,55,70]:
		var works := false
		for col in cols:
			if col[0].has("lock"):
				continue
			var copy := board.copy_board()
			copy.simulate_lap(col[0].color, col[0].ammo)
			if copy.keys != board.keys or copy.covers != board.covers or copy.gates != board.gates or copy.generators != board.generators:
				works = true
		if not works:
			return []
	return cols


func prepare(board: Level) -> Array:
	var n := board.index + 1
	var plan := stage(n)
	var result := []
	for attempt in SELECTED[n]:
		var columns := candidate(board, plan, attempt)
		if columns.is_empty():
			push_error(str([n, attempt, "нет очереди"]))
			return []
		var found := false
		for proof in 12:
			if solved(board, columns, proof):
				result.append({"columns":columns,"attempt":attempt,"proof":proof})
				found = true
				break
		if not found:
			push_error(str([n, attempt, "нет решения"]))
			return []
	return result
