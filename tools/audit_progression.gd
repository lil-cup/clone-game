extends SceneTree

const Progression = preload("res://tools/progression.gd")
const BANDS := {10:[5,10],20:[33,38],40:[45,55],60:[55,65],80:[65,72]}


func _initialize() -> void:
	var source := FileAccess.open("res://docs/players-80/layouts.csv", FileAccess.READ)
	source.get_csv_line()
	var levels := {}
	var count := 0
	while not source.eof_reached():
		var row := source.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		var n := int(row[0])
		if not levels.has(n):
			levels[n] = {"tier":row[2], "count":0, "total":0.0, "planner":0.0}
		var level: Dictionary = levels[n]
		assert(level.tier == row[2] and int(row[1]) == level.count + 1)
		level.count += 1
		level.total += float(row[7])
		level.planner += float(row[6]) / 8.0
		count += 1
	assert(count == 311 and levels.size() == 80)
	var previous := ""
	var penultimate := ""
	var measured: Array[float] = []
	var projected: Array[float] = []
	print("level,current,index,planner_win,preview,target,planner_target,reserve,lesson,recovery")
	for n in range(1,81):
		var level: Dictionary = levels[n]
		var options := Progression.allowed(n,previous,penultimate)
		var tier: String = level.tier if level.tier in options else options[0]
		var goal := Progression.target(n,tier,previous)
		var actual: float = level.total / level.count
		if level.tier == "E":
			measured.append(actual)
		if tier == "E":
			projected.append(goal.index)
		print("%d,%s,%.2f,%.4f,%s,%.2f,%.4f,%.3f,%s,%s" % [
			n,level.tier,actual,level.planner/level.count,tier,goal.index,
			goal.planner_win,goal.reserve,goal.lesson,goal.recovery])
		if BANDS.has(n):
			var mean: float = projected.reduce(add) / projected.size()
			printerr("E through %d  %.2f -> %.2f" % [n, measured.reduce(add)/measured.size(),mean])
			assert(mean >= BANDS[n][0] and mean <= BANDS[n][1])
			measured.clear()
			projected.clear()
		penultimate = previous
		previous = tier
	printerr("PASS 80 levels / 311 layouts")
	quit()


func add(a: float,b: float) -> float:
	return a + b
