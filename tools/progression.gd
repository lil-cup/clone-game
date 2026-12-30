extends RefCounted

# План для генерации. Ритм, уроки и таймеры задаются отдельно.
const FIRST := {17:"M", 24:"H", 29:"V", 41:"T"}
const LESSONS := [
	1,2,3,5,8,11,14,30,40,50,55,65,70,85,100,110,120,140,160,171,200,
	230,290,350,400,500,600,700,801,901,1001,1101,1201,1301,1401,1501,
	1601,1701,1801,1901,2001,2201,2401,2601,2801
]
const POINTS := [1,5,10,40,200,500,1000,2000,3000]
const INDEX := {
	"E":[1,4,23,43,82,84,85,86,87],
	"M":[39,39,39,56,85,87,89,90,91],
	"H":[55,55,55,70,93,94,95,96,97],
	"V":[69,69,69,82,98,98.3,98.6,99,99.5],
}
# Средние по обычным уровням, с учётом передышек.
const BANDS := {
	10:[5,10], 20:[24,29], 40:[30,35], 60:[39,44], 80:[42,48], 100:[49,54],
	120:[50,56], 140:[55,61], 160:[62,68], 180:[64,70], 200:[70,76]
}
const TIME_POINTS := [41,60,80,100,120,140,160,180,200]
const RESERVE := [0.375,0.30,0.25,0.23,0.20,0.18,0.16,0.14,0.13]
const PLANNER_POINTS := [1,80,200,3000]
const PLANNER := {
	"E":[1.0,0.96,0.94,0.90], "M":[0.98,0.92,0.88,0.82],
	"H":[0.84,0.74,0.70,0.64], "V":[0.73,0.63,0.58,0.52],
	"T":[0.99,0.95,0.91,0.86]
}


# Ритм и цели уже выпущенных карт не меняются при переносе подсказок.
static func eased_level(n: int) -> bool:
	return n in [20, 27] or (n in LESSONS and n != 11)


static func allowed(n: int, previous: String, penultimate := "") -> Array:
	assert(n >= 1 and n <= 3000)
	var options := ["E"]
	for start in FIRST:
		if n >= start:
			options.append(FIRST[start])
	if eased_level(n) or previous in ["V","T"] or (previous == "H" and penultimate in ["H","V","T"]):
		options = ["E"]
	# Leave room for tomorrow's mandatory peak.
	if FIRST.has(n + 1):
		options.erase("V")
		options.erase("T")
		if previous == "H":
			options.erase("H")
	if FIRST.has(n):
		return [FIRST[n]] if options.has(FIRST[n]) else []
	return options


static func interpolate(n: int, points: Array, values: Array) -> float:
	for i in range(1, points.size()):
		if n <= points[i]:
			var weight := inverse_lerp(points[i-1], points[i], maxi(n, points[0]))
			return lerpf(values[i-1], values[i], weight)
	return values.back()


static func anchor(i: int, tier: String) -> float:
	if tier == "T":
		return lerpf(INDEX.E[i],INDEX.M[i],0.35)
	return INDEX[tier][i]


static func base(n: int, tier: String) -> float:
	# В расчёте согласованной диаграммы умножение идёт до деления.
	if n > 10 and n < 200:
		var i := 2 if n <= 40 else 3
		var start := anchor(i,tier)
		var end := anchor(i+1,tier)
		return start + (end-start) * (n-POINTS[i]) / float(POINTS[i+1]-POINTS[i])
	if tier == "T":
		return lerpf(base(n,"E"), base(n,"M"), 0.35)
	return interpolate(n, POINTS, INDEX[tier])


static func target(n: int, tier: String, previous: String) -> Dictionary:
	var lesson := n in LESSONS or n == 41
	var recovery := tier == "E" and previous in ["H","V","T"]
	var factor := 1.0
	if recovery:
		factor = 0.90 if previous == "H" else 0.80
	elif eased_level(n) and tier == "E":
		factor = 0.97 if n <= 20 else 0.90
	var win := interpolate(n, PLANNER_POINTS, PLANNER[tier])
	return {
		"index": base(n,tier) * factor,
		"planner_win": 1.0 - (1.0 - win) * factor,
		"reserve": interpolate(n, TIME_POINTS, RESERVE) if tier == "T" else 0.0,
		"lesson": lesson, "recovery": recovery
	}
