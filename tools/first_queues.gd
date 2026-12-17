extends "res://tools/linked_queues.gd"

# Номера проверенных попыток генератора для уровней 1–200.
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
	81: [1, 2, 3, 6],
	82: [1000, 1002, 1004, 1006],
	83: [1, 2, 4, 9],
	84: [2, 1001, 1003, 1007],
	85: [6, 1009, 1011, 1013],
	86: [0, 2, 3, 8],
	87: [2, 7, 11, 1006],
	88: [1, 12, 32, 37],
	89: [0, 3, 4, 7],
	90: [6, 8, 1004, 1005],
	91: [1, 2, 3, 5],
	92: [3, 4, 5, 6],
	93: [0, 1002, 1004, 1007],
	94: [2, 4, 6, 7],
	95: [0, 1, 4, 6],
	96: [1, 2, 3, 19],
	97: [0, 2, 6, 9],
	98: [1001, 1002, 1003, 1007],
	99: [1002, 1006, 1008, 1010],
	100: [50, 53, 2004, 2005],
	101: [1008, 1009, 1025, 8],
	102: [1000, 1004, 1005, 1008],
	103: [3, 5, 6, 1006],
	104: [0, 1, 4, 7],
	105: [4, 1002, 1003, 1007],
	106: [25, 26, 1002, 1007],
	107: [0, 2, 11, 1007],
	108: [1004, 15, 16, 21],
	109: [10, 13, 18, 25],
	110: [2002, 2004, 2005, 2006],
	111: [0, 1, 2, 4],
	112: [1001, 1004, 1005, 1008],
	113: [109, 128, 1000, 1004],
	114: [2, 6, 7, 1010],
	115: [0, 3, 5, 7],
	116: [1004, 1017, 1020, 1021],
	117: [6, 18, 23, 26],
	118: [2, 4, 5, 7],
	119: [1, 2, 6, 4],
	120: [1002, 1003, 1004, 1007],
	121: [1, 7, 8, 9],
	122: [0, 3, 7, 10],
	123: [1005, 1013, 1016, 1020],
	124: [1005, 1008, 1014, 1018],
	125: [0, 1, 4, 5],
	126: [1053, 1060, 1064, 9],
	127: [24, 47, 56, 85],
	128: [1000, 1002, 1003, 1004],
	129: [0, 1, 3, 4],
	130: [1001, 1005, 1006, 0],
	131: [1003, 22, 49, 66],
	132: [0, 2, 5, 10],
	133: [0, 1, 5, 14],
	134: [1001, 1007, 2, 4],
	135: [1006, 0, 88, 98],
	136: [3, 4, 6, 11],
	137: [1000, 1002, 1003, 1007],
	138: [1, 16, 17, 35],
	139: [0, 1, 4, 8],
	140: [1000, 1004, 1026, 5],
	141: [0, 4, 1000, 1007],
	142: [2, 3, 9, 10],
	143: [1, 3, 7, 8],
	144: [0, 7, 1000, 1012],
	145: [6, 18, 20, 21],
	146: [0, 5, 6, 8],
	147: [2, 1011, 1016, 1019],
	148: [1, 12, 13, 25],
	149: [1001, 0, 2, 4],
	150: [28, 81, 108, 114],
	151: [4, 6, 8, 1000],
	152: [1002, 1003, 1004, 1008],
	153: [5, 6, 8, 1004],
	154: [0, 1, 3, 6],
	155: [1, 2, 5, 6],
	156: [1003, 1005, 1006, 1009],
	157: [3, 4, 5, 9],
	158: [1005, 1008, 2, 7],
	159: [1031, 42, 51, 80],
	160: [1004, 1007, 1009, 6],
	161: [0, 5, 6, 9],
	162: [1001, 1003, 1006, 0],
	163: [6, 10, 11, 12],
	164: [1000, 1007, 3, 6],
	165: [6, 8, 9, 10],
	166: [4, 22, 35, 37],
	167: [1001, 1002, 1005, 1006],
	168: [2, 1001, 1011, 1014],
	169: [2, 4, 5, 6],
	170: [22, 59, 65, 71],
	171: [1001, 1005, 1006, 3],
	172: [1013, 1014, 1018, 92],
	173: [10, 15, 17, 23],
	174: [1006, 1010, 5, 8],
	175: [2, 3, 9, 11],
	176: [0, 1, 6, 8],
	177: [5, 6, 8, 12],
	178: [1009, 1018, 1023, 1036],
	179: [1, 1003, 1005, 1006],
	180: [1, 1000, 1004, 1005],
	181: [0, 1002, 1006, 1007],
	182: [1, 4, 6, 7],
	183: [1, 2, 3, 5],
	184: [1, 3, 6, 10],
	185: [1, 2, 3, 7],
	186: [1000, 1001, 1003, 1004],
	187: [1, 3, 4, 6],
	188: [1000, 1006, 3, 5],
	189: [6, 11, 12, 13],
	190: [2, 5, 6, 1006],
	191: [1009, 1026, 1034, 1037],
	192: [1, 3, 18, 27],
	193: [0, 6, 1000, 1004],
	194: [1, 3, 4, 6],
	195: [5, 7, 1005, 1006],
	196: [1, 2, 5, 6],
	197: [0, 1, 3, 6],
	198: [1004, 0, 3, 7],
	199: [409, 419, 203, 309],
	200: [1001, 1004, 1007, 2],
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
	edge = edge or (plan.level >= 81 and attempt >= 1000)
	if plan.level in [100,110] and attempt >= 2000:
		charge = 26 if plan.level == 100 else 18
	var cols := distribute(board,plan,attempt,edge,charge)
	if cols.is_empty():
		return []
	if plan.level in [171, 176, 180, 185, 190, 194, 197]:
		# Перед учебной трубой одна панда, которая сразу попадает в цель.
		var ahead := 1 if plan.level == 171 else 2
		var placed := false
		for col in cols:
			if col.size() <= ahead:
				continue
			if plan.level == 171 and board.copy_board().simulate_lap(col[0].color, col[0].ammo) == 0:
				continue
			for i in range(ahead, col.size()):
				col[i].hide = false
				col[i].pipe = true
			placed = true
			break
		if not placed or not Level.valid_pipes(cols):
			return []
	# Учебная группа освобождает ленту за один круг.
	if plan.level in [110, 160]:
		var team := []
		for col in cols:
			var leader: Dictionary = col[0]
			if not leader.has("pair"):
				continue
			for lane in cols:
				for other in lane.slice(1):
					if other.color == leader.color and other.ammo < 25:
						other.ammo += leader.ammo - Level.MIN_AMMO
						leader.ammo = Level.MIN_AMMO
						break
				if leader.ammo == Level.MIN_AMMO:
					break
			team.append(leader.duplicate())
		var trial := board.copy_board()
		trial.cache_lane_fronts()
		solver.sim.fire_group(trial,team)
		if solver.sim.total_ammo(team) != 0:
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
