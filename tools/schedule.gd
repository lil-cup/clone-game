extends SceneTree

const P = preload("res://tools/progression.gd")
const QUOTAS := {
	100:[56,19,14,8,3], 200:[47,19,17,11,6], 400:[94,40,34,22,10],
	600:[92,40,36,22,10], 1000:[180,84,72,44,20], 2000:[440,210,190,110,50],
	2500:[215,110,95,55,25], 3000:[215,105,95,60,25]
}
const BANDS := P.BANDS
const LINKS := {14:2,50:3,110:4,160:5}
const TOPICS := [
	"Цель","Цвет","Возврат","Место на ленте","Скрытые панды","Выбор",
	"Перемешивание и пары","Прочность","Ключи","Тройки","Ворота","Глубокая очередь",
	"Генераторы","Скрытые блоки","Змея","Четвёрки","Стены","Яйца","Пятёрки",
	"Панды в бамбуке","Лёд","Дерево","Замороженный персонаж","Цветная дверь","Печенье",
	"Ракета","НЛО","Тыквы","Оковы","Занавес","Клетка","Дракон","Конфеты",
	"Тотем","Музыкальная игрушка","Стрела","Ворота с механизмом","Подземелье",
	"Закрытый слот","Матрёшка","Космонавт","Стена на ленте","Миксер","Осьминог","Фейерверк"
]


static func timers(rng: RandomNumberGenerator) -> Array:
	var result := [41,61,81,101,119,139,159,179,199]
	for center in range(219,3000,20):
		var n := center + rng.randi_range(-2,1)
		while n in P.LESSONS or n + 1 in P.LESSONS or n >= 3000:
			n -= 1
		result.append(n)
	return result


# Пропускаем попытки до уже выпущенной первой сотни. Число выборок
# влияет на все последующие колонки и связки. Цели проверяются отдельно.
static func released_start() -> String:
	const Campaign = preload("res://scripts/campaign.gd")
	var result := ""
	for n in range(1,101):
		result += "T" if Campaign.SECONDS.has(n) else Campaign.describe(n).difficulty
	return result


static func century(prefix: String, quota: Array, timed: Array, rng: RandomNumberGenerator) -> String:
	# Retry only this century if a mandatory lesson or recovery exhausts the quota.
	var required := released_start() if prefix.is_empty() else ""
	for attempt in 2000:
		var left := quota.duplicate()
		var wave := prefix
		for n in range(prefix.length()+1,prefix.length()+101):
			var prev := wave[-1] if n > 1 else ""
			var options := P.allowed(n,prev,wave[-2] if n > 2 else "")
			if n > 19 and wave.ends_with("EEE") and options.size() > 1:
				options.erase("E")
			if n in [21,178]:
				options = ["E"]
			if n > 2 and prev == "M" and wave[-2] == "M":
				options.erase("M")
			if n in timed:
				options = ["T"] if "T" in options else []
			else:
				options.erase("T")
			if n+1 in timed:
				options.erase("V")
				if prev == "H":
					options.erase("H")
			var best := ""
			var score := 0.0
			for tier in options:
				var weight: float = left["EMHVT".find(tier)] * rng.randf()
				if tier == "E" and options.size() > 1:
					weight *= 0.42 if n >= 17 else 1.0
				if tier == prev:
					weight *= 0.45
				if weight > score:
					best = tier
					score = weight
			if best.is_empty():
				break
			left["EMHVT".find(best)] -= 1
			wave += best
		if wave.length() == prefix.length()+100 and (required.is_empty() or wave == required):
			return wave
	assert(false,"No valid wave after " + str(prefix.length()))
	return ""


static func widths(first: int, rng: RandomNumberGenerator) -> Array:
	var bag := []
	for width in [3,4,5]:
		var amount := 60
		if width == 4:
			amount = 90 if first == 1 else 80
		elif width == 5 and first == 1:
			amount = 50
		for i in amount:
			bag.append(width)
	var result := []
	for n in range(first,first+200):
		var width: int = bag[rng.randi_range(0,bag.size()-1)]
		if n <= 3:
			width = 3
		elif n == 178:
			width = 5
		elif n in LINKS:
			width = maxi(width,LINKS[n])
		bag.erase(width)
		result.append(width)
	return result


static func link_size(n: int, width: int, tier: String, rng: RandomNumberGenerator) -> int:
	if n in LINKS:
		return LINKS[n]
	if n == 178:
		return 5
	if n < 14 or n == 41 or P.eased_level(n) or rng.randf() > (0.32 if tier == "E" else 0.65):
		return 0
	var size := 2
	for start in LINKS:
		if n > start and width >= LINKS[start] and rng.randf() < 0.55:
			size = LINKS[start]
	return size


# План следующей сотни хранится отдельно от активных пакетов и их CSV.
# Один символ на номер, одна строка на десятку. Сохраняем все размеры связок.
const NEXT_WIDTHS := [
	"3434454434", "3454343434", "4344344534", "4345434343", "4354344344",
	"3433443445", "4434345344", "3434344534", "4345344344", "5443433434",
]


static func next_chapter() -> Array:
	# Меняем ширину после розыгрыша связок, чтобы не сдвигать RNG у №201–3000.
	var rows := generate()
	for i in 100:
		var row: Dictionary = rows[i + 100]
		row.columns = int(NEXT_WIDTHS[floori(i / 10.0)][i % 10])
		row.min_rows = 8 if row.columns == 5 else 7
		row.preferred_min = 8 if row.columns == 4 else 9
		row.preferred_max = 12 if row.columns == 3 else 11
		row.timed = row.tier == "T"
		if row.timed:
			# T остаётся в календаре, для очередей и D используется профиль H.
			var hard := P.target(row.level, "H", rows[i + 99].tier)
			row.tier = "H"
			row.index = float("%.2f" % hard.index)
			row.planner_win = snappedf(hard.planner_win, 0.0001)
	return rows


static func generate() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300005
	var timed := timers(rng)
	var wave := ""
	for end in QUOTAS:
		var quota := []
		for value in QUOTAS[end]:
			quota.append(int(value * 100.0 / (end-wave.length())))
		while wave.length() < end:
			wave = century(wave,quota,timed,rng)
	var rows := []
	var columns := []
	for i in wave.length():
		if i % 200 == 0:
			columns = widths(i+1,rng)
		var n := i+1
		var tier := wave[i]
		var goal := P.target(n,tier,wave[i-1] if i else "")
		var width: int = columns[i%200]
		var lesson := "Таймер" if n == 41 else ""
		if n in P.LESSONS:
			lesson = TOPICS[P.LESSONS.find(n)]
		# В новом участке округление до сотых как в диаграмме, на остальных сохраняем CSV.
		var index := float("%.2f" % goal.index) if n > 10 and n < 200 else snappedf(goal.index,0.01)
		rows.append({"level":n,"tier":tier,"index":index,
			"planner_win":snappedf(goal.planner_win,0.0001),"reserve":snappedf(goal.reserve,0.0001),
			"recovery":goal.recovery,"lesson":lesson,"columns":width,
			"link":link_size(n,width,tier,rng),"layouts":1 if n <= 3 else 4,
			"mosaic":"Особая" if n == 3000 else ""})
	return rows


func _initialize() -> void:
	var rows := generate()
	print(",".join(rows[0].keys()))
	for row in rows:
		print(",".join(row.values()))
	quit()
