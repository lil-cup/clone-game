extends "res://tools/linked_queues.gd"

# Номера проверенных попыток генератора для первой части кампании.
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
}


func candidate(board: Level, plan: Dictionary, attempt: int) -> Array[Array]:
	var cols := distribute(board,plan,attempt)
	if cols.is_empty():
		return []
	if plan.level == 40:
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
			if col[0].color != color:
				col[0].lock = board.keys[key]
				break
	if plan.level in [30,40]:
		var works := false
		for col in cols:
			if col[0].has("lock"):
				continue
			var copy := board.copy_board()
			copy.simulate_lap(col[0].color, col[0].ammo)
			if copy.keys != board.keys or copy.covers != board.covers:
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
