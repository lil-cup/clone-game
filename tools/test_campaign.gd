extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")

func _init() -> void:
	var totals := {"E": 0, "M": 0, "H": 0, "V": 0}
	var timed := []
	var lessons := []
	var crystals := 0
	var variants := 0
	for number in range(1, Campaign.count_levels() + 1):
		var stage := Campaign.describe(number)
		totals[stage.difficulty] += 1
		crystals += stage.crystals
		variants += stage.variants
		if stage.seconds > 0:
			timed.append(number)
		if stage.lesson != "":
			lessons.append(number)
	var checks := [
		Campaign.count_levels() == 200, Campaign.describe(0).is_empty(),
		Campaign.describe(201).is_empty(), totals == {"E": 103, "M": 47, "H": 31, "V": 19},
		timed == [41, 61, 81, 101, 119, 139, 159, 179, 199], crystals == 78, variants == 791,
		lessons == [1, 2, 3, 5, 8, 14, 20, 27, 30, 40, 41, 50, 55, 65, 70, 85, 100, 110, 120, 140, 160, 171, 200],
		Campaign.describe(17).difficulty == "M", Campaign.describe(24).crystals == 1,
		Campaign.describe(29).crystals == 2, Campaign.describe(40).difficulty == "E",
		Campaign.describe(60).difficulty == "H", Campaign.SECONDS == {41: 140, 61: 115, 81: 120, 101: 120, 119: 100, 139: 130, 159: 110, 179: 105, 199: 150},
	]
	if checks.has(false):
		push_error(str(checks))
		quit(1)
		return
	print("PASS ", totals, " таймеры ", timed, " кристаллы ", crystals, " раскладки ", variants)
	quit()
