extends "res://tools/measure_layers.gd"

# Воспроизведение эксперимента. Это номера попыток, без игровых данных.
const SELECTED := [[211,235,206,13],[16,31,33,14],[3,1,26,510],[102,304,311,307],[27,24,10,31]]

# Помимо общего процента побед сравниваем видимые решения и давление
# на запас в трёх частях партии. Не меняем выбор обычного планировщика.
var trace := {}
var total := 0


func choose(game: Game, occupied: int, allow_pick: bool, full_belt := false) -> void:
	var before := launches
	var phase := mini(2,3*game.level.destroyed/total)
	var options := sim.visible_counts(game.level)
	var ready := false
	var depth := Model.DEPTH.size()-1
	for col in game.columns:
		for i in mini(col.size(),depth):
			var s: Shooter = col[i]
			if not s.hidden and s.visible and options.get(s.color,0) >= s.ammo*Model.GOOD_FRACTION:
				depth = i
				break
	for s in game.slots:
		if s and s.state == Shooter.State.IN_SLOT and options.has(s.color): ready = true
	super.choose(game,occupied,allow_pick,full_belt)
	if launches == before: return
	var pick := game.pending.back() as Shooter
	var part: Dictionary = trace.thirds[phase]
	part.moves += 1
	part.colors += options.size()
	part.depth += 0 if ready else depth
	part.busy += occupied
	part.peak = maxi(part.peak,occupied)
	trace.path += pick.color
	if options.has(pick.color):
		trace.hits += pick.color
	elif not game.endgame():
		part.blank += 1


func sample_field(board: Level, _frame: int, _starts: int) -> void:
	if trace.removed == board.destroyed: return
	trace.removed = board.destroyed
	for key in sim.visible_counts(board):
		if not trace.first.has(key):
			trace.first[key] = board.destroyed


func audit(board: Level, slots: Array) -> bool:
	total = board.blocks_left()
	for slot in slots:
		var entry: Dictionary = board.campaign_layouts[slot]
		var columns := []
		for col in entry.columns:
			var colors := ""
			for item in col:
				colors += "?" if item.hide else item.color
			columns.append(colors)
		for i in TEMPOS.size():
			var game := await start_match(board,id,slot,FIRST_SEED+i)
			trace = {"first":{},"removed":-1,"path":"","hits":"","thirds":[]}
			for p in 3:
				trace.thirds.append({"moves":0,"colors":0,"depth":0,"busy":0,"peak":0,"blank":0})
			var result := await measure_loaded(game,Trials.STAGE,TEMPOS[i],sample_field)
			if result.is_empty():
				if last_outcome.is_empty(): return false
				result = last_outcome.duplicate()
			result.merge({"id":id,"layout":slot+1,"interval":TEMPOS[i],"columns":columns,
				"front":Layers.useful_front(board,entry.columns),"depth":entry.depth,
				"waves":Layers.waves(trace.first,total),"trace":trace})
			print("verified ",JSON.stringify(result))
	return true


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[2] == "selected" and args[0].is_valid_int() and int(args[0]) in range(5):
		args.resize(2)
		for n in SELECTED[int(args[0])]: args.append(str(n))
	if args.size() not in [2,6,7] or args[1] not in ["audit","play","verify","fresh"] \
			or not args[0].is_valid_int() or int(args[0]) not in range(5):
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	plan = samples.plan_for(id)
	goal = Goals.profile(plan)
	var board: Level
	var slots := [0,1,2,3]
	if args.size() == 7:
		slots.clear()
		for value in args[6].split(","):
			if not value.is_valid_int() or int(value) not in range(1,5) or int(value)-1 in slots:
				quit(1)
				return
			slots.append(int(value)-1)
	if args.size() == 2:
		board = reference()
	else:
		var template := Layers.template_for(id)
		design = Layers.designs(template,goal)[0]
		board = Layers.mosaic(Trials.make_level(id),design.map)
		for slot in 4:
			if not args[2+slot].is_valid_int() or int(args[2+slot]) < 0:
				quit(1)
				return
			var n := int(args[2+slot])
			var entry := layers.candidate(board,plan,goal,design.opening,slot,n)
			if entry.is_empty() or not layers.validate(board,goal,entry,board.campaign_layouts):
				push_error("Некорректная очередь %d/%d" % [id,slot+1])
				quit(1)
				return
			board.campaign_layouts.append(entry)
	var cells := board.cells.duplicate()
	var saved := board.campaign_layouts.duplicate(true)
	var ok := true
	match args[1]:
		"play":
			await control_phases(board,slots)
		"audit":
			ok = await audit(board,slots)
		"verify", "fresh":
			var tempos := [24,28,32,36] if args[1] == "verify" else [19,27,29,33,37]
			for slot in slots:
				for interval in tempos:
					var result := await planned(board,slot,3000,interval)
					print("verify ",slot," ",interval," ",result.outcome)
					if result.outcome != "clear":
						ok = false
						if args[1] == "verify": break
	assert(Trials.CARDS == original and board.destroyed == 0 and board.cells == cells)
	assert(saved == board.campaign_layouts)
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	if ok: print("PASS ",id)
	quit(0 if ok else 1)
