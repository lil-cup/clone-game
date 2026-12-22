extends SceneTree

const Trials = preload("res://scripts/trials.gd")
const Layers = preload("res://tools/layer_balance.gd")
const Samples = preload("res://tools/trial_paths.gd")
const Audit = preload("res://tools/audit_layers.gd")
const Previous = preload("res://tools/measure_joint_balance.gd")


func _initialize() -> void:
	quit(1)
	verify()


func verify() -> void:
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var samples := Samples.new()
	var gen := Layers.new()
	var palette := {}
	for key in Level.COLORS:
		palette[key] = Level.COLORS[key].to_html(false)
	assert(Layers.waves({"x":0,"y":1,"z":20,"w":99},100) == 3)
	for id in 5:
		var plan := samples.plan_for(id)
		var goal := Layers.Goals.profile(plan)
		var template := Layers.template_for(id)
		var pool := Layers.designs(template,goal)
		assert(not pool.is_empty())
		var option: Dictionary = pool.front()
		assert(option == Layers.designs(template,goal).front())
		assert(not template.assess(goal,option.map).is_empty())
		var previous := Layers.maps(Samples.Templates.trial(id),goal).filter(
			func(o): return o.changed == Previous.CELLS_CHANGED[id])
		assert(previous.size() == 1 and previous[0].map != option.map)
		var changed := 0
		for y in option.map.size():
			for x in option.map[y].length():
				var a: String = template.source[y][x]
				var b: String = option.map[y][x]
				assert((a == ".") == (b == ".") and (b == "." or palette.has(b)))
				assert(a == b or template.zone_at.has(Vector2i(x,y)))
				changed += int(previous[0].map[y][x] != b)
		var board := Layers.mosaic(Trials.make_level(id),option.map)
		var saved := board.cells.duplicate()
		var chosen := []
		for slot in 4:
			var n: int = Audit.SELECTED[id][slot]
			var entry := gen.candidate(board,plan,goal,option.opening,slot,n)
			assert(entry == gen.candidate(board,plan,goal,option.opening,slot,n))
			assert(not entry.is_empty() and gen.validate(board,goal,entry,chosen))
			assert(not gen.validate(board,goal,entry,[entry]))
			chosen.append(entry)
			var hidden := 0
			var positions := 0
			for col in entry.columns:
				positions += col.size()-1
				hidden += col.filter(func(s): return s.hide).size()
			var expected := maxi(1,roundi(positions*goal.hidden_fraction))
			assert(hidden == (mini(expected,3) if goal.tier == "T" else expected))
		assert(board.cells == saved and board.destroyed == 0)
		print("design ",JSON.stringify({"id":id,"count":pool.size(),"changed":changed,
			"before":previous[0].map,"after":option.map,"palette":palette}))
	assert(Trials.CARDS == original)
	print("PASS layers")
	quit()
