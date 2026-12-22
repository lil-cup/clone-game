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
	23: [1, 1001, 2, 1002],
	24: [21, 6, 7, 36],
	25: [2, 4, 7, 10],
	26: [8104, 8148, 8109, 8133],
	27: [0, 1, 2, 3],
	28: [8395, 8006, 8204, 8448],
	29: [2, 8001, 8002, 8006],
	30: [26, 8055, 8057, 8058],
	31: [9008, 9047, 9003, 9037],
	32: [0, 2, 4, 5],
	33: [1, 8000, 8002, 8006],
	34: [0, 2, 1002, 8056],
	35: [0, 1, 1001, 1002],
	36: [0, 1, 10, 28],
	37: [0, 1, 2, 3],
	38: [8059, 8062, 8063, 8064],
	39: [3, 4, 5, 6],
	40: [8062, 140, 142, 144],
	41: [0, 2, 8, 13],
	42: [1000, 1, 2, 1002],
	43: [0, 18, 19, 23],
	44: [1, 5, 15, 17],
	45: [1019, 145, 150, 152],
	46: [0, 1, 10, 12],
	47: [0, 1000, 2, 1002],
	48: [3, 5, 8010, 8018],
	49: [8197, 8119, 8229, 8043],
	50: [8, 1, 5, 9],
	51: [1001, 0, 1003, 1007],
	52: [25, 17, 34, 72],
	53: [5146, 7118, 6187, 13060],
	54: [8018, 8019, 7, 8],
	55: [0, 13, 1, 38],
	56: [0, 14, 8056, 8058],
	57: [2, 6, 7, 4008],
	58: [8006, 5, 2, 8004],
	59: [0, 1000, 1, 1001],
	60: [1010, 15, 28, 8032],
	61: [0, 1, 2, 7],
	62: [0, 1000, 1002, 3],
	63: [38, 24, 31, 35],
	64: [4, 2, 17, 3],
	65: [6001, 4, 6011, 4008],
	66: [0, 8012, 8016, 8055],
	67: [4, 7, 8, 9],
	68: [8015, 0, 8004, 8005],
	69: [6002, 8070, 2, 1],
	70: [2008, 6028, 8000, 6015],
	71: [2, 5, 8, 8014],
	72: [1001, 8010, 8006, 0],
	73: [0, 1, 3, 5],
	74: [6, 7, 9, 13],
	75: [8022, 8011, 8009, 2008],
	76: [0, 1, 10, 11],
	77: [2, 5, 1, 0],
	78: [0, 2, 3, 8],
	79: [11, 8010, 8006, 1],
	80: [6005, 8000, 9, 8004],
	81: [1, 2, 3, 6],
	82: [1000, 1002, 1004, 1006],
	83: [8010, 8011, 8014, 8016],
	84: [3, 0, 1, 1001],
	85: [6, 1009, 1011, 1013],
	86: [8012, 8016, 7, 10],
	87: [13, 8007, 7, 1006],
	88: [1, 12, 32, 37],
	89: [1000, 1001, 2, 1002],
	90: [8064, 8010, 8023, 11],
	91: [1, 2, 3, 5],
	92: [8003, 8002, 8004, 8006],
	93: [11, 10, 8021, 12],
	94: [2, 4, 6, 7],
	95: [0, 1, 4, 6],
	96: [8002, 16, 8012, 8000],
	97: [6, 8001, 2, 8003],
	98: [0, 8004, 8045, 8008],
	99: [0, 1, 2, 1002],
	100: [8001, 1000, 1001, 4],
	101: [1, 1000, 2, 1005],
	102: [1000, 0, 1001, 8002],
	103: [8000, 8003, 2, 1],
	104: [8002, 8004, 1, 0],
	105: [1001, 1000, 1002, 8000],
	106: [0, 1001, 3, 4],
	107: [1002, 0, 1003, 8001],
	108: [1000, 3, 1, 8004],
	109: [8002, 8004, 0, 8003],
	110: [2006, 2000, 2003, 2007],
	111: [8002, 0, 2, 8001],
	112: [8001, 8003, 1003, 0],
	113: [3, 8000, 8001, 0],
	114: [1000, 8004, 1001, 8000],
	115: [8000, 3, 2, 8001],
	116: [8005, 1001, 1004, 8000],
	117: [8004, 8005, 2, 8002],
	118: [1001, 3, 8000, 8001],
	119: [0, 1001, 1, 1002],
	120: [1002, 8002, 8004, 8000],
	121: [8007, 5, 8006, 8004],
	122: [0, 2, 3, 8000],
	123: [1004, 4, 1000, 8005],
	124: [1007, 1000, 1009, 8000],
	125: [8003, 1, 8002, 0],
	126: [1003, 1000, 1001, 1002],
	127: [8005, 1, 1003, 9],
	128: [1003, 8003, 1000, 1001],
	129: [8000, 8003, 1, 8001],
	130: [1002, 1001, 8000, 8001],
	131: [1010, 0, 1000, 1009],
	132: [8005, 1, 8002, 8001],
	133: [4, 20, 8, 23],
	134: [1001, 2, 1000, 1002],
	135: [1002, 8000, 1006, 0],
	136: [8016, 0, 1, 2],
	137: [1002, 0, 1000, 1001],
	138: [8000, 0, 3, 4],
	139: [1000, 1003, 0, 1],
	140: [47, 55, 75, 5],
	141: [1003, 1, 8000, 0],
	142: [6, 1003, 1004, 1005],
	143: [8000, 8001, 1001, 8002],
	144: [1000, 8002, 1002, 8005],
	145: [8001, 3, 1003, 8002],
	146: [2, 3, 4, 5],
	147: [1002, 0, 1000, 8001],
	148: [2, 8002, 0, 8004],
	149: [1001, 8001, 0, 1000],
	150: [8001, 0, 1, 1004],
	151: [12, 2, 4, 8007],
	152: [1002, 1005, 6, 1010],
	153: [8010, 8020, 8030, 8035],
	154: [8002, 0, 8011, 3],
	155: [0, 1001, 2, 1002],
	156: [1003, 8011, 1006, 8006],
	157: [1, 2, 8006, 8007],
	158: [1000, 1016, 1017, 1024],
	159: [1031, 42, 51, 80],
	160: [1004, 1007, 1009, 6],
	161: [3, 8002, 8004, 8007],
	162: [0, 3, 8005, 1001],
	163: [10, 8002, 12, 6],
	164: [0, 1, 1001, 2],
	165: [0, 8020, 2, 17],
	166: [8000, 8008, 8035, 8040],
	167: [1021, 1030, 1024, 1007],
	168: [0, 8002, 1002, 8005],
	169: [0, 8000, 8005, 8007],
	170: [59, 65, 8076, 9080],
	171: [1001, 1005, 1006, 3],
	172: [1013, 1014, 1018, 92],
	173: [8027, 8103, 8024, 20],
	174: [8019, 8020, 1002, 8017],
	175: [5, 8002, 8003, 8006],
	176: [0, 8057, 8058, 8060],
	177: [1, 2, 3, 1004],
	178: [1009, 1018, 1023, 1036],
	179: [1, 1003, 1005, 1006],
	180: [8001, 1000, 1, 8006],
	181: [1002, 1007, 0, 1006],
	182: [1, 3, 8003, 8004],
	183: [1, 2, 1002, 3],
	184: [1, 3, 6, 8062],
	185: [8003, 8008, 8002, 2],
	186: [1003, 7, 11, 1001],
	187: [1, 3, 4, 6],
	188: [8000, 8001, 8003, 9],
	189: [6, 11, 12, 13],
	190: [0, 1001, 2, 3],
	191: [1009, 1026, 1034, 1037],
	192: [8033, 8041, 8102, 23],
	193: [0, 6, 1000, 1004],
	194: [8359, 8102, 8049, 8352],
	195: [1005, 5, 1006, 7],
	196: [0, 8003, 8005, 8007],
	197: [8000, 0, 8002, 1],
	198: [1004, 3, 7, 8061],
	199: [409, 419, 203, 309],
	200: [1004, 1001, 1007, 8005],
}


# Позиции со знаком вопроса остаются на прежней глубине.
static func swap_shooters(col: Array, a: int, b: int) -> void:
	var temp: Dictionary = col[a]
	col[a] = col[b]
	col[b] = temp
	var hidden: bool = temp.hide
	temp.hide = col[a].hide
	col[a].hide = hidden


# В «Самоцветах» с края открыты сразу четыре камня. За жёлтыми
# пандами видны разные пути к ним. Строка задаёт колонку от входа,
# строчная буква отмечает скрытую панду.
const GEMS := {
	9008: ["WGYPP", "YYPgR", "YRyRB", "YBYBG"],
	9047: ["YYRRB", "YYGPG", "YBYbr", "WYPGP"],
	9003: ["GYyBG", "YPRpR", "YYBGB", "WYYRP"],
	9037: ["YYYpR", "YRPBP", "WYBgB", "YGRYG"],
}


static func gem_columns(board: Level, attempt: int) -> Array[Array]:
	# Первые две панды каждого камня получают больше 22 зарядов,
	# доступных за круг на старте. Малый заряд оставляем на конец.
	var ammo := {"Y": [], "W": [board.cells.count("W")]}
	var center := board.cells.count("Y")
	for left in range(7, 0, -1):
		var portion := floori(float(center) / left)
		ammo.Y.append(portion)
		center -= portion
	for color in ["R", "G", "B", "P"]:
		ammo[color] = [board.cells.count(color) - 35, 25, 10]
	var cols: Array[Array] = [[], [], [], []]
	for row in 5:
		for c in cols.size():
			var mark: String = GEMS[attempt][c][row]
			var color := mark.to_upper()
			cols[c].append({"color": color, "ammo": ammo[color].pop_front(), "hide": mark != color})
	return cols


func candidate(board: Level, plan: Dictionary, attempt: int) -> Array[Array]:
	if plan.level == 31 and GEMS.has(attempt):
		return gem_columns(board, attempt)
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
	# У силуэтов открыто больше цветов. Меняем порядок зарядов внутри
	# колонок, оставляя связки и маски на назначенной глубине.
	if attempt >= 8000:
		var order := RandomNumberGenerator.new()
		order.seed = plan.level * 10000 + attempt
		var distance := 2 + attempt % 5
		for col in cols:
			for i in range(col.size() - 1, 0, -1):
				var j := order.randi_range(maxi(0, i - distance), i)
				for field in ["color", "ammo"]:
					var value: Variant = col[i][field]
					col[i][field] = col[j][field]
					col[j][field] = value
	if plan.level in [171, 176, 180, 185, 190, 194, 197]:
		# Перед учебной трубой одна панда, которая сразу попадает в цель.
		var remaining := 3 if plan.level in [176, 190, 194, 197] else 1
		var ahead := 1 if plan.level == 171 or remaining == 3 else 2
		for col in cols:
			if col.size() <= ahead:
				continue
			if plan.level == 171 and board.copy_board().simulate_lap(col[0].color, col[0].ammo) == 0:
				continue
			for i in range(ahead, col.size()):
				col[i].hide = false
				col[i].pipe = true
			remaining -= 1
			if remaining == 0:
				break
		if remaining or not Level.valid_pipes(cols):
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
		# На уроке оставляем свободной панду, открывающую путь к ключу за круг.
		var keep := -1
		for i in cols.size():
			var first: Dictionary = cols[i][0]
			var preview := board.copy_board()
			preview.simulate_lap(first.color, first.ammo)
			if preview.keys != board.keys:
				keep = i
				break
		if keep == -1 and plan.level == 40:
			return []
		for i in cols.size():
			if i != keep and not cols[i][0].has("pair"):
				cols[i][0].lock = board.keys.values()[0]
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
	if plan.level >= 100 and plan.level <= 150:
		raise_masks(cols, plan.level * 10000 + attempt)
	return cols


# После размещения связок оставляем вопросы преимущественно во 2–4-м рядах.
# Последние две панды каждой очереди видимы, у передней всегда открыт цвет.
static func raise_masks(cols: Array[Array], seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := 0
	var choices := []
	for col in cols:
		for i in col.size():
			var item: Dictionary = col[i]
			if item.hide:
				count += 1
				item.hide = false
			if i > 0 and i < col.size() - 2 and not item.has("pair"):
				choices.append({"item": item, "priority": i + rng.randf_range(0.0, 2.5)})
	choices.sort_custom(func(a, b): return a.priority < b.priority)
	for i in mini(count, choices.size()):
		choices[i].item.hide = true


# Параметр распределения зарядов для повторения сохранённых попыток SELECTED.
# Сотые доли зафиксированы вместе с порядком попыток. Для новых кандидатов берём stage(n).
const REPLAY_INDEX := [
	97,170,242,325,388,780,1160,1494,1920,2300,
	2700,2944,3189,3330,3678,3922,6900,4411,4656,4753,
	4945,7030,5035,8640,4613,8660,4694,7120,9345,4280,
	5395,7180,9365,4424,7225,8760,7255,9390,4604,5220,
	6366,4728,8830,5418,7375,8860,5567,7420,6295,5715,
	8910,7480,6515,7510,5963,8960,7555,8980,6161,9000,
	7176,5584,7645,7060,6390,9530,5744,7720,7260,6570,
	7340,7780,9565,5968,9575,6032,9585,6096,7885,7700,
	7782,6176,9115,7960,6975,9130,8005,9140,8035,7800,
	7810,9160,7047,9670,6280,9180,8155,7880,7890,7110,
	8008,6325,8209,9204,7124,8218,8221,7924,9709,6344,
	9211,8236,9213,7148,7945,8248,9717,6363,8062,6368,
	9221,9722,6375,8272,9225,7180,9227,7186,8287,7990,
	8293,9232,8299,8002,8305,9736,6409,9238,8122,6416,
	8023,8026,9243,7229,9245,8338,8041,9748,6438,9750,
	6442,8056,8059,9254,8365,8068,8371,8074,8182,6464,
	9761,6469,9263,7283,9265,9766,6481,8404,8107,8410,
	7302,8416,9273,7310,8425,9276,7318,8134,8242,6512,
	8143,8446,8149,8152,9785,6526,9787,6531,9289,7353,
	8473,8176,8179,9794,6548,9296,7372,8194,8302,6560,
]


func prepare(board: Level) -> Array:
	var n := board.index + 1
	var plan := stage(n).duplicate()
	plan.index = REPLAY_INDEX[n-1] / 100.0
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
