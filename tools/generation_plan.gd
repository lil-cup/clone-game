extends SceneTree

# Параметры будущих карт. Запуск скрипта выводит CSV, игровые пакеты не открывает.
const Schedule = preload("res://tools/schedule.gd")
const P = preload("res://tools/progression.gd")
const Model = preload("res://tools/difficulty_model.gd")
const Art = preload("res://tools/mosaics.gd")

# Цели D внутри категории. На №120 — пять измеренных испытаний без скидки за урок.
const STAGES := [1,10,40,120,200,500,1000,2000,3000]
const SCORE := {
	"E":[5,16,27,34.8,35,36,37,38,39],
	"M":[41,41,45,54.2,54.2,55,56,57,58],
	"H":[61,61,68,75,75,76,77,78,79],
	"V":[80,80,82,86.6,87,88,89,91,93],
	"T":[25,25,38,51.5,52,53,54,55,56],
}
const LIMITS := {"E":[0,39.99],"M":[40,59.99],"H":[60,79.99],"V":[80,100],"T":[0,100]}
const HIDDEN := {"E":0.12,"M":0.20,"H":0.28,"V":0.35,"T":0.12}
# Доля доступных цветов у образцов №120 и ориентир глубины полезной панды.
const FRONT := {"E":0.625,"M":0.375,"H":0.25,"V":0.10,"T":0.50}
const DEPTH := {"E":1.0,"M":1.5,"H":2.0,"V":2.5,"T":1.0}
# До номера включительно → блоки, цвета, панды.
const SIZES := {
	20:[180,850,2,7,6,34], 50:[300,1100,4,8,15,42],
	100:[350,1250,5,9,20,55], 200:[450,1500,5,11,25,70],
	500:[500,1750,6,12,30,90], 1000:[600,1900,6,12,40,100],
	3000:[650,2300,7,14,40,135],
}


static func sizes(n: int) -> Array:
	for last in SIZES:
		if n <= last:
			return SIZES[last]
	return []


static func hidden_rate(row: Dictionary) -> float:
	if row.level < 8 or row.level == 41:
		return 0.0
	return HIDDEN[row.tier] * (0.5 if row.recovery else 1.0)


static func profile(row: Dictionary) -> Dictionary:
	var n: int = row.level
	var tier: String = row.tier
	var base := P.base(n,tier)
	# Индекс и D имеют разные единицы. Внутри сегмента переносим долю пути.
	var score: float = SCORE[tier][0]
	for i in range(1,STAGES.size()):
		if n > STAGES[i]:
			continue
		var a := P.base(STAGES[i-1],tier)
		var b := P.base(STAGES[i],tier)
		var t := inverse_lerp(a,b,base) if b > a else 0.0
		score = lerpf(SCORE[tier][i-1],SCORE[tier][i],t)
		break
	# Урок или передышка уже учтены в index. Не применяем обе скидки.
	var factor: float = row.index / base if tier == "E" and (row.recovery or not row.lesson.is_empty()) else 1.0
	score = snappedf(score * factor,0.01)
	var scale := score / float(SCORE[tier][3])
	var size := sizes(n)
	var min_count: int = 7 * row.columns if n == 65 else size[4]
	var goal := {
		"level":n, "tier":tier, "index":row.index, "d_target":score,
		"d_min":maxf(LIMITS[tier][0],score-3), "d_max":minf(LIMITS[tier][1],score+3),
		"blocks_min":size[0], "blocks_max":size[1], "colors_min":size[2], "colors_max":size[3],
		"dominant_pct":Art.limit(n), "open_fraction":snappedf(clampf(1-(1-FRONT[tier])*scale,0.1,1),0.001),
		"pandas_min":min_count, "pandas_max":size[5], "hidden_fraction":hidden_rate(row),
		"first_depth":snappedf(1.0+(DEPTH[tier]-1.0)*scale,0.01),
		"columns":row.columns, "link":row.link, "layouts":row.layouts,
		"planner_win":row.planner_win, "reserve":row.reserve,
	}
	if row.has("min_rows"):
		goal.merge({"min_rows":row.min_rows, "preferred_min":row.preferred_min,
			"preferred_max":row.preferred_max, "timed":row.timed})
		goal.pandas_min = maxi(min_count, row.columns * row.min_rows)
		if row.columns == 5:
			# 40 панд с ориентиром 20 блоков на заряд без дробления маленькой карты.
			goal.blocks_min = maxi(goal.blocks_min, 20 * goal.pandas_min)
	return goal


static func depth_ok(goal: Dictionary, columns: Array) -> bool:
	if columns.size() != goal.columns:
		return false
	var count := 0
	for col in columns:
		if col.size() < goal.get("min_rows", 0):
			return false
		count += col.size()
	return count >= goal.pandas_min and count <= goal.pandas_max


# Замеры побед без ускорения и помощи в секундах, по всем четырём очередям.
# Как в batch_pilot, округляем вверх с шагом в пять секунд.
static func timer_seconds(goal: Dictionary, runs: Array) -> int:
	if not goal.get("timed", false) or runs.size() != goal.layouts or not (0 < goal.reserve and goal.reserve < 1):
		return 0
	var longest := 0.0
	for samples in runs:
		if samples.is_empty():
			return 0
		for seconds in samples:
			if not is_finite(seconds) or seconds <= 0:
				return 0
			longest = maxf(longest, seconds)
	return 5 * ceili(longest / (5.0 * (1.0 - goal.reserve)))


# Ограничения на форму и мягкое отклонение от желаемой открытости края.
static func assess_map(goal: Dictionary, rows: Array) -> Dictionary:
	if not Art.Packs.valid({"name":"Черновик","map":rows}):
		return {"fits":false, "visible":0, "target":0, "error":INF}
	return assess_art(goal,Art.measure(rows))


# Генератор областей уже измерил пятна и доли на проверенной карте.
static func assess_art(goal: Dictionary, art: Dictionary) -> Dictionary:
	var colors: int = art.counts.size()
	var visible := clampi(roundi(colors*goal.open_fraction),1,maxi(1,colors))
	var valid: bool = art.blocks >= goal.blocks_min and art.blocks <= goal.blocks_max
	valid = valid and colors >= goal.colors_min and colors <= goal.colors_max
	valid = valid and art.dominant*100 <= goal.dominant_pct*art.blocks
	return {"fits":valid, "visible":art.visible.size(), "target":visible,
		"error":absi(art.visible.size()-visible)}


# При равном результате оставляем первый вариант. Исходные мозаики не меняем.
static func select_map(goal: Dictionary, options: Array) -> Array:
	var best := []
	var error := INF
	for rows in options:
		var fit := assess_map(goal,rows)
		if fit.fits and fit.error < error:
			error = fit.error
			best = rows
	return best


# Только сортировка решаемых кандидатов, без подмены полного измерения сцены.
static func opening_error(goal: Dictionary, columns: Array, edge: Dictionary) -> float:
	var depths := Model.depths(columns,edge)
	var first: int = Model.DEPTH.size() if depths.is_empty() else depths.min()+1
	return absf(first-goal.first_depth)


# Сравниваем только завершённые замеры раскладок на одной калибровке.
static func compare(goal: Dictionary, raw: float, normal: float, hard: float) -> Dictionary:
	var score := Model.normalize(raw,normal,hard)
	return {"score":score, "delta":score-goal.d_target,
		"within":score >= goal.d_min and score <= goal.d_max}


func _initialize() -> void:
	var rows := Schedule.next_chapter().slice(100,200) if OS.get_cmdline_user_args().has("next") else Schedule.generate()
	print(",".join(profile(rows[0]).keys()))
	for row in rows:
		print(",".join(profile(row).values()))
	quit()
