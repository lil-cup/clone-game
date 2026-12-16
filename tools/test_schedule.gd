extends SceneTree

const Schedule = preload("res://tools/schedule.gd")
const Progression = preload("res://tools/progression.gd")


func _initialize() -> void:
	var rows := Schedule.generate()
	assert(rows.size() == 3000 and rows == Schedule.generate())
	var csv := FileAccess.open("res://docs/schedule-3000.csv", FileAccess.READ)
	assert(",".join(csv.get_csv_line()) == ",".join(rows[0].keys()))
	assert(rows[20].tier == "E" and rows[177].link == 5)
	assert(rows[2999].mosaic == "Особая")
	var previous := ""
	var before := ""
	var timer := 0
	var columns := [0,0,0]
	var counts := [0,0,0,0,0]
	var sum := 0.0
	var blues := 0
	for i in rows.size():
		var n := i + 1
		var row: Dictionary = rows[i]
		assert(",".join(csv.get_csv_line()) == ",".join(row.values()))
		assert(row.layouts == (1 if n <= 3 else 4))
		var tier: String = row.tier
		assert(row.level == n and tier in Progression.allowed(n,previous,before))
		assert(row.lesson.is_empty() == (n not in Progression.LESSONS and n != 41))
		assert(row.columns in [3,4,5] and row.link <= row.columns)
		assert(row.link in [0,2,3,4,5])
		for start in Schedule.LINKS:
			if n < start:
				assert(row.link < Schedule.LINKS[start])
			if n == start:
				assert(row.link == Schedule.LINKS[start])
		if tier == "T":
			assert(n == 41 if not timer else n - timer >= 16 and n - timer <= 24)
			timer = n
		if tier == "E":
			sum += row.index
			blues += 1
		if Schedule.BANDS.has(n):
			var mean := sum / blues
			print(n," E ",mean)
			assert(mean >= Schedule.BANDS[n][0] and mean <= Schedule.BANDS[n][1])
			sum = 0.0
			blues = 0
		columns[row.columns-3] += 1
		if n % 200 == 0:
			assert(columns == ([60,90,50] if n == 200 else [60,80,60]))
			columns.fill(0)
		counts["EMHVT".find(tier)] += 1
		if Schedule.QUOTAS.has(n):
			assert(counts == Schedule.QUOTAS[n])
			counts.fill(0)
		before = previous
		previous = tier
	assert(csv.get_position() == csv.get_length())
	print("PASS schedule 1–3000")
	quit()
