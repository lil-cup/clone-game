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
		Campaign.count_levels() == 80, Campaign.describe(0).is_empty(),
		Campaign.describe(81).is_empty(), totals == {"E": 47, "M": 14, "H": 12, "V": 7},
		timed == [40, 60, 80], crystals == 29, variants == 311,
		lessons == [1, 2, 3, 5, 8, 14, 20, 30, 40, 55, 70],
		Campaign.describe(17).difficulty == "M", Campaign.describe(24).crystals == 1,
		Campaign.describe(29).crystals == 2, Campaign.describe(40).difficulty == "E",
		Campaign.describe(60).difficulty == "M", Campaign.SECONDS == {40: 60, 60: 95, 80: 115},
	]
	if checks.has(false):
		push_error(str(checks))
		quit(1)
		return
	print("PASS ", totals, " таймеры ", timed, " кристаллы ", crystals, " раскладки ", variants)
	quit()
