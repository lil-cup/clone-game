extends SceneTree

const Templates = preload("res://tools/region_templates.gd")
const Trials = Templates.Trials
const Goals = Templates.Regions.Goals
const Access = Templates.Regions.Access


func _initialize() -> void:
	run.call_deferred()


# Независимый проход без кэша граней. Записываем номер слоя вместо времени.
func check_opening(option: Dictionary) -> void:
	var board := Level.new()
	board.fill_map(option.map)
	var trace := Access.new()
	var layer := 0
	trace.observe(board,layer,0)
	assert(trace.edge == option.targets)
	while board.blocks_left() > 0:
		var cells := {}
		for side in 4:
			for lane in board.size:
				var p := board.scan_front(side,lane)
				if p.x >= 0:
					cells[p] = board.get_cell(p.x,p.y)
		assert(not cells.is_empty())
		for p in cells:
			assert(board.hit(p,cells[p]) == Level.Hit.BLOCK)
		layer += 1
		trace.observe(board,layer,0)
	var report := trace.report()
	for key in report.colors:
		assert(report.colors[key].opens[0][1] == option.opening[key])


func run() -> void:
	Progress.test_config = ConfigFile.new()
	root.size = Vector2i(320,568)
	var base: Dictionary = Goals.Schedule.generate()[119]
	for id in 5:
		var card: Dictionary = Trials.CARDS[id]
		var original: Array = card.map.duplicate()
		var row := base.duplicate()
		row.tier = "EMHVT"[id]
		row.lesson = ""
		row.recovery = false
		row.index = Goals.P.base(120,row.tier)
		row.columns = card.layouts[0].columns.size()
		row.reserve = 0.2 if id == 4 else 0.0
		var goal := Goals.profile(row)
		var template := Templates.trial(id)
		var options: Array = template.generate(goal)
		assert(options.size() == 3 and options == template.generate(goal))
		var orders := [template.first]
		Trials.begin(id)
		Game.level_index = Trials.STAGE-1
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		var game := current_scene as Game
		game.set_process(false)
		var scale_px := Vector2(root.size)/root.get_visible_rect().size
		var origin := game.camera.unproject_position(game.grid.cell_to_world(Vector2i.ZERO))*scale_px
		var step := game.camera.unproject_position(game.grid.cell_to_world(Vector2i.ONE))*scale_px-origin
		assert(root.size == Vector2i(320,568) and minf(step.x,step.y) >= 4)
		print(card.name," 320x568 ",step," ",template.first)
		for option in options:
			assert(option.opening not in orders)
			orders.append(option.opening)
			var fit := Goals.assess_map(goal,option.map)
			assert(fit.fits and fit.error == 0 and fit.target == option.targets.size())
			assert(option.counts.values().min() >= Level.MIN_AMMO)
			assert(option.largest <= maxf(template.original.largest,template.original.blocks*0.20))
			check_opening(option)
			# В сцене меняем только геометрию сетки. Старые очереди к копиям не применяем.
			var board := Level.new()
			board.fill_map(option.map)
			game.grid.build_level(board,game.FIELD)
			assert(game.grid.blocks.size() == template.original.blocks)
			for p in game.grid.blocks:
				var pos := game.camera.unproject_position(game.grid.cell_to_world(p))*scale_px
				assert(Rect2(Vector2.ZERO,Vector2(root.size)).grow(-4).has_point(pos))
			print(option.changed," cells, largest ",option.largest," ",option.opening)
		assert(card.map == original and template.source == original)
		if id == 0:
			var broken: Array = options[0].map.duplicate()
			broken[0][0] = "O" # добавили клетку вне силуэта
			assert(template.assess(goal,broken).is_empty())
			broken = options[0].map.duplicate()
			broken[7][17] = "R" # испортили фонарь
			assert(template.assess(goal,broken).is_empty())
			broken = options[0].map.duplicate()
			broken[1][17] = "Y" # изменили только одну клетку полосы
			assert(template.assess(goal,broken).is_empty())
			goal.dominant_pct = 10
			assert(template.generate(goal).is_empty())
		Trials.close()
	Trials.return_to_list = false
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS 5 шаблонов, 15 вариантов, открытие по слоям и проекция 320x568")
	quit()
