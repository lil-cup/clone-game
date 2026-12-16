extends RefCounted

# Offline targets. Stage 5 selects the actual sequence.
const FIRST := {17:"M", 24:"H", 29:"V", 41:"T"}
const LESSONS := [
	1,2,3,5,8,14,20,27,30,40,50,55,65,70,85,100,110,120,140,160,171,200,
	230,290,350,400,500,600,700,801,901,1001,1101,1201,1301,1401,1501,
	1601,1701,1801,1901,2001,2201,2401,2601,2801
]
const POINTS := [1,5,10,11,20,40,60,80,100,200,500,1000,2000,3000]
const INDEX := {
	"E":[1,4,23,27,49,58,69,77,79,82,84,85,86,87],
	"M":[65,65,66,67,70,73,76,79,82,85,87,89,90,91],
	"H":[82,82,83,84,86,88,90,91,92,93,94,95,96,97],
	"V":[91,91,92,92,93,94,95,96,97,98,98.3,98.6,99,99.5],
}
const TIME_POINTS := [41,60,80,100,120,140,160,180,200]
const RESERVE := [0.375,0.30,0.25,0.23,0.20,0.18,0.16,0.14,0.13]
const PLANNER_POINTS := [1,80,200,3000]
const PLANNER := {
	"E":[1.0,0.96,0.94,0.90], "M":[0.98,0.92,0.88,0.82],
	"H":[0.84,0.74,0.70,0.64], "V":[0.73,0.63,0.58,0.52],
	"T":[0.99,0.95,0.91,0.86]
}


static func allowed(n: int, previous: String, penultimate := "") -> Array:
	assert(n >= 1 and n <= 3000)
	var options := ["E"]
	for start in FIRST:
		if n >= start:
			options.append(FIRST[start])
	if n in LESSONS or previous in ["V","T"] or (previous == "H" and penultimate in ["H","V","T"]):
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


static func base(n: int, tier: String) -> float:
	if tier == "T":
		return lerpf(base(n,"E"), base(n,"M"), 0.35)
	return interpolate(n, POINTS, INDEX[tier])


static func target(n: int, tier: String, previous: String) -> Dictionary:
	var lesson := n in LESSONS or n == 41
	var recovery := tier == "E" and previous in ["H","V","T"]
	var factor := 1.0
	if recovery:
		factor = 0.90 if previous == "H" else 0.80
	elif lesson and tier == "E":
		factor = 0.97 if n <= 20 else 0.90
	var win := interpolate(n, PLANNER_POINTS, PLANNER[tier])
	return {
		"index": base(n,tier) * factor,
		"planner_win": 1.0 - (1.0 - win) * factor,
		"reserve": interpolate(n, TIME_POINTS, RESERVE) if tier == "T" else 0.0,
		"lesson": lesson, "recovery": recovery
	}
