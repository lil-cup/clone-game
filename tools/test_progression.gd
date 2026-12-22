extends SceneTree

const Progression = preload("res://tools/progression.gd")


func _initialize() -> void:
	assert(Progression.base(10,"E") == 23 and Progression.base(40,"E") == 43)
	assert(Progression.base(120,"E") == 62.5 and Progression.base(200,"E") == 82)
	assert(Progression.base(3000,"V") == 99.5)
	assert(Progression.allowed(16, "E") == ["E"])
	for n in Progression.FIRST:
		assert(Progression.allowed(n, "E") == [Progression.FIRST[n]])
	for lesson in Progression.LESSONS:
		assert(Progression.allowed(lesson, "E") == ["E"])
	assert(Progression.allowed(81, "V") == ["E"])
	assert(Progression.allowed(81, "T") == ["E"])
	assert(Progression.allowed(81, "H", "H") == ["E"])
	assert(Progression.allowed(81, "H").has("V"))
	assert(not Progression.allowed(40, "E").has("T"))
	assert(not Progression.allowed(28, "E").has("V"))
	assert(not Progression.allowed(16, "E").has("H"))
	assert(Progression.allowed(42, "T") == ["E"])
	assert(Progression.allowed(17, "T").is_empty())
	for n in range(1, 3001):
		var lower := -1.0
		for tier in ["E", "M", "H", "V", "T"]:
			var base := Progression.base(n, tier)
			if n > 1:
				assert(base >= Progression.base(n - 1, tier))
			if tier != "T":
				assert(base > lower)
				lower = base
			assert(base >= 0 and base <= 100)
		if n > 41:
			var normal := Progression.target(n, "E", "E")
			var rest := Progression.target(n, "E", "V")
			assert(rest.recovery and rest.index < normal.index)
			assert(rest.index == Progression.target(n, "E", "T").index)
	assert(Progression.target(80, "T", "E").reserve < Progression.target(41, "T", "E").reserve)
	assert(Progression.target(160, "E", "E").lesson)
	assert(Progression.target(75, "H", "E").planner_win > Progression.target(75, "V", "E").planner_win)
	assert(Progression.target(100, "E", "E").index > Progression.target(20, "E", "E").index)
	assert(Progression.target(21, "E", "E").index - Progression.target(20, "E", "E").index < 4)
	assert(Progression.target(61, "E", "E").index > Progression.target(60, "E", "E").index)
	assert(Progression.allowed(28, "H") == ["E", "M"])
	assert(Progression.allowed(23, "E") == ["E", "M"])
	print("PASS прогрессия 1–3000, уроки, передышки, лимит серий")
	quit()
