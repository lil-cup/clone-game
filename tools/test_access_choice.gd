extends "res://tools/measure_access.gd"

var first := -1


func choose(game: Game, occupied: int, allow_pick: bool, full_belt := false) -> void:
	if launches == 0 and first >= 0:
		var s: Shooter = game.columns[first][0]
		game.send_to_belt(s)
		assert(game.pending.has(s))
		moves.append([s.color,s.ammo,game.level.destroyed])
		launches += 1
	else:
		super.choose(game,occupied,allow_pick,full_belt)


# Меняем только стартовую колонку. Остальные решения принимает та же стратегия.
func run() -> void:
	var profile := ConfigFile.new()
	Progress.test_config = profile
	var count := 0
	var changed := 0
	var valid := true
	for id in Trials.CARDS.size():
		var card: Dictionary = Trials.CARDS[id]
		Trials.begin(id)
		for variant in card.layouts.size():
			var paths := []
			for col in card.layouts[variant].columns.size():
				first = col
				moves = []
				var trace := Access.new()
				var result := await measure(Trials.STAGE,variant,30,trace.observe)
				var game := current_scene as Game
				var head: Dictionary = card.layouts[variant].columns[col][0]
				if moves.is_empty() or moves[0] != [head.color,head.ammo,0] or game.level.name != card.name:
					valid = false
					break
				var outcome := "Победа"
				var last := -1
				var visible := trace.samples.map(func(s): return s.visible.size())
				if result.is_empty():
					outcome = game.result_title.text if game.finished else "Лимит симуляции"
					if game.board_cleared: valid = false
				else:
					last = trace.history.values().map(func(v): return v.first).max()
					var path := trace.samples.map(func(s): return s.visible)
					if not paths.has(path): paths.append(path)
				print("choice ",JSON.stringify({"id":id+1,"name":card.name,"layout":variant+1,
					"column":col+1,"first":moves[0],"outcome":outcome,"removed":game.level.destroyed,
					"total":trace.total,"last":last,"visible":visible,"launches":moves.size()}))
				count += 1
			if paths.is_empty(): valid = false
			if paths.size() > 1: changed += 1
		Trials.close()
		assert(Progress.test_config == profile)
	Trials.return_to_list = false
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	if valid and changed > 0:
		print("PASS choices ",count," starts / ",changed," layouts with different successful paths")
		quit(0)
	else:
		push_error("Проверьте начальные колонки и различия путей")
		quit(1)
