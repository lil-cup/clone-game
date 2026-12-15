extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	var data := preload("res://scripts/level_layouts.gd").DATA
	assert(data.size() == Level.count(), "Не все очереди подготовлены")
	for index in Level.count():
		var level := Level.load_map(index)
		var seeds: Array = LevelSeeds.VARIANTS[index]
		for variant in (Level.COLUMNS if index < 3 else seeds.size()):
			var rng := RandomNumberGenerator.new()
			rng.seed = seeds[0 if index < 3 else variant]
			var expected := level.make_columns(rng)
			if index < 3:
				for shift in variant:
					expected.push_back(expected.pop_front())
			assert(level.attempt_columns() == expected, "Уровень %d, вариант %d" % [index + 1, variant])
	var a := Conveyor.new()
	var b := Conveyor.new()
	a.build(Game.FIELD, 18)
	b.build(Game.FIELD, 30)
	assert(a.get_child(0).mesh == b.get_child(0).mesh)
	assert(a.chevrons != b.chevrons)
	a.free()
	b.free()
	print("PASS launch")
	quit()
