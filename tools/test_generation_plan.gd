extends SceneTree

const Goals = preload("res://tools/generation_plan.gd")
const Trials = preload("res://scripts/trials.gd")
const Campaign = preload("res://scripts/campaign.gd")


func _initialize() -> void:
	quit(1)
	verify()


func verify() -> void:
	var rows := Goals.Schedule.generate()
	var csv := FileAccess.open("res://docs/generation-3000.csv",FileAccess.READ)
	assert(rows.size() == 3000)
	assert(",".join(csv.get_csv_line()) == ",".join(Goals.profile(rows[0]).keys()))
	for row in rows:
		var g := Goals.profile(row)
		assert(",".join(csv.get_csv_line()) == ",".join(g.values()),str(row.level))
		assert(g.d_min <= g.d_target and g.d_target <= g.d_max)
		assert(g.d_min >= 0 and g.d_max <= 100 and g.open_fraction > 0 and g.open_fraction <= 1)
		assert(g.blocks_min <= g.blocks_max and g.colors_max <= Level.COLORS.size())
		assert(g.pandas_min <= g.pandas_max and g.pandas_min >= g.columns)
		assert(g.link <= g.columns and (g.reserve > 0) == (g.tier == "T"))
		if row.level <= Campaign.ACTIVE_COUNT:
			var active := Campaign.describe(row.level)
			# У двух обновлённых таймеров в кампании уже сложный профиль.
			var timer_tier := "H" if row.level in [101, 119] else "M"
			assert(active.difficulty == (timer_tier if row.tier == "T" else row.tier))
			assert((active.seconds > 0) == (row.tier == "T"))
			assert(Campaign.NEW_LESSONS.has(row.level) == (not row.lesson.is_empty()))
	assert(csv.get_position() == csv.get_length())
	assert(rows[119].recovery and rows[119].lesson == "Стены")
	assert(is_equal_approx(Goals.profile(rows[119]).d_target,27.84))
	var expected := [34.8,54.2,75.0,86.6,51.5]
	for i in 5:
		var trial: Dictionary = rows[119].duplicate()
		trial.tier = "EMHVT"[i]
		trial.lesson = ""
		trial.recovery = false
		trial.index = Goals.P.base(120,trial.tier)
		var g := Goals.profile(trial)
		assert(is_equal_approx(g.d_target,expected[i]))
		var art := Goals.assess_map(g,Trials.CARDS[i].map)
		assert(art.fits)
		if i < 4:
			assert(art.error == 0)
			var options := [Trials.CARDS[0].map,Trials.CARDS[3].map]
			if i in [0,3]:
				assert(Goals.select_map(g,options) == Trials.CARDS[i].map)
	# Временная проверка без записи новых карт. №204 — обычный без урока и связок.
	var builder := preload("res://tools/linked_queues.gd").new()
	assert(builder.draft(204,[[],["?"]]).is_empty())
	# У маяка 228/865 клеток одного цвета. Он годится для №120, но выходит за 26% на №204.
	assert(not Goals.assess_map(Goals.profile(rows[203]),Trials.CARDS[0].map).fits)
	var sample := builder.draft(204,[Trials.CARDS[3].map,Trials.CARDS[0].map,Trials.CARDS[2].map])
	assert(sample.map == Trials.CARDS[2].map and sample.layouts.size() == 4)
	assert(sample.goal == Goals.profile(rows[203]))
	var a := {"color":"R","ammo":20,"hide":false}
	var b := {"color":"B","ammo":20,"hide":false}
	assert(Goals.opening_error({"first_depth":2},[[a,b]],{"B":5}) == 0)
	assert(Goals.opening_error({"first_depth":2},[[a,b]],{"B":4}) > 0)
	var goal := {"d_target":70,"d_min":67,"d_max":73}
	assert(Goals.compare(goal,35,20,35).within and not Goals.compare(goal,20,20,35).within)
	print("PASS 3000 профилей, 200 активных номеров, 5 эталонов, блоки и глубина очереди")
	quit(0)
