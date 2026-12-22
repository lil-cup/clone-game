extends "res://tools/measure_mechanics_trials.gd"

const POINTS := [30,120,500,1500,3000]
const Players = preload("res://tools/measure_players.gd")
const Layers = preload("res://tools/layer_balance.gd")
const Gallery = preload("res://tools/gallery.gd")
# Мотив из галереи и цвета контуров от центра к краю.
const MOTIFS := {
	30:[[21,"BTYVG"],[40,"PVTS"],[71,"TB"],[67,"T","V"],[66,"VBTS"]],
	500:[[41,"VBPYOT"],[42,"SPTV"],[58,"VT"],[64,"B","D"],[78,"BVTSY"]],
	1500:[[51,"BVDGOT"],[46,"GMRY"],[65,"D","VP"],[69,"D","M","S"],[60,"DVTBY"]],
	3000:[[43,"VPTSYOB"],[73,"SMPB"],[79,"S","VD"],[75,"D","M","S"],[80,"BPVTO"]]
}
# Номера четырёх кандидатов в каждом семействе. Для №120 используется reference().
const PILOT_PICKS := {
	30:[[204,210,200,210],[5,8,9,4],[8,2,4,7],[6,5,7,8],[11,2,4,5]],
	500:[[208,201,201,206],[1,3,9,10],[8,2,4,11],[0,3,8,8],[11,3,8,2]],
	1500:[[204,200,211,201],[11,3,3,5],[9,10,9,8],[1,7,9,4],[0,4,2,5]],
	3000:[[201,207,200,208],[3,11,5,0],[1,10,2,10],[1,10,6,10],[1,6,8,6]]
}
const CLOCK := {30:170,500:220,1500:260,3000:260}
var layers := Layers.new()
var seconds := 0


func enable_timer(game: Game, _id: int) -> void:
	if seconds > 0:
		game.time_left = seconds
		game.time_label = Label.new()
		game.add_child(game.time_label)


func profile_for(n: int) -> Dictionary:
	var row := samples.builder.stage(n).duplicate()
	row.tier = "EMHVT"[id]
	row.index = Goals.P.base(n,row.tier)
	row.lesson = ""
	row.recovery = false
	row.link = 0
	row.layouts = 4
	if n == Trials.STAGE:
		row.columns = Trials.CARDS[id].layouts[0].columns.size()
	row.planner_win = Goals.P.interpolate(n,Goals.P.PLANNER_POINTS,Goals.P.PLANNER[row.tier])
	row.reserve = Goals.P.interpolate(n,Goals.P.TIME_POINTS,Goals.P.RESERVE) if id == 4 else 0.0
	return row


func report_card(board: Level) -> void:
	var rows := []
	for y in board.size:
		var line := ""
		for x in board.size:
			var key := board.cells[y*board.size+x]
			line += "." if key.is_empty() else key
		rows.append(line)
	print("card ",JSON.stringify({"name":board.name,"map":rows,"layouts":board.campaign_layouts,
		"seconds":seconds,"goal":goal}))


func test_card(board: Level, pace: bool, slots := [0,1,2,3]) -> bool:
	for slot in slots:
		if pace:
			# Отдельный диагностический темп подбора. Не входит в контрольные победы.
			var scene := await start_match(board,id,slot,2800)
			var score := await measure_loaded(scene,goal.level,30)
			if score.is_empty(): return false
			print("pace ",JSON.stringify([slot+1,score.frames,score.raw]))
			continue
		var cols: Array[Array] = []
		cols.assign(board.campaign_layouts[slot].columns)
		for mode in [Sim.RANDOM,Sim.BEGINNER]:
			for value in Players.CHECK_SEEDS:
				rng.seed = value
				var won := sim.play(board,cols,mode,rng)
				print("index ",JSON.stringify([slot+1,Players.LABELS[mode],value,int(won)]))
		for i in TEMPOS.size():
			var game := await start_match(board,id,slot,FIRST_SEED+i)
			var result := await measure_loaded(game,goal.level,TEMPOS[i])
			if result.is_empty():
				if last_outcome.is_empty() or last_outcome.outcome == "clear":
					push_error("Не подтверждён замер %d/%d/%d" % [id,slot,TEMPOS[i]])
					return false
				result = last_outcome.duplicate()
			result.merge({"id":id,"layout":slot+1,"interval":TEMPOS[i],"mode":"plan","trial":FIRST_SEED+i})
			print("run ",JSON.stringify(result))
		for i in REPEATS:
			var result := await match_scene(board,slot,"reserve5",FIRST_SEED+i,Spam.TAP_FRAMES)
			print("run ",JSON.stringify(result))
	return true


# Достаём только контур силуэта, не закрашивая отверстия внутри.
func outline(rows: Array, keys: String) -> Array:
	var width: int = rows[0].length()+2
	var grid := [".".repeat(width)]
	for line in rows:
		grid.append("."+line+".")
	grid.append(grid[0])
	var result := grid.duplicate()
	for y in grid.size():
		for x in width:
			if grid[y][x] != ".": continue
			var border := false
			for v in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				var p: Vector2i = Vector2i(x,y)+v
				if not Rect2i(0,0,width,grid.size()).has_point(p) or grid[p.y][p.x] == ".": continue
				var outside := true
				p = Vector2i(x,y)-v
				while Rect2i(0,0,width,grid.size()).has_point(p):
					if grid[p.y][p.x] != ".":
						outside = false
						break
					p -= v
				if outside:
					border = true
					break
			if border:
				var angle := Vector2(x-(width-1)*0.5,y-(grid.size()-1)*0.5).angle()
				result[y][x] = keys[roundi(angle*keys.length()/TAU)%keys.length()]
	return result


func prepare(row: Dictionary, select: bool) -> Level:
	var recipe: Array = MOTIFS[row.level][id]
	var art := Gallery.card(recipe[0])
	var rows: Array = art.map
	for keys in recipe.slice(1):
		rows = outline(rows,keys)
	var fit := Goals.assess_map(goal,rows)
	var counts: Dictionary = Goals.Art.measure(rows).counts
	print("shape ",row.level," ",id," ",art.name," ",fit," ",counts)
	if not fit.fits or counts.values().min() < Level.MIN_AMMO: return null
	var opening := {}
	var depths := Layers.Templates.Regions.peel(rows)
	for p in depths:
		var color: String = rows[p.y][p.x]
		if not opening.has(color): opening[color] = depths[p]
	var board := Level.new()
	# Номер испытания нужен только для загрузки сцены без обучения.
	board.index = Trials.STAGE-1
	board.name = art.name
	board.column_count = row.columns
	board.settings = {"min_ammo":Level.MIN_AMMO}
	board.difficulty = Trials.CARDS[id].badge
	board.fill_map(rows)
	board.cache_lane_fronts()
	var times := []
	for slot in 4:
		var prior := board.campaign_layouts.duplicate()
		var accepted := false
		var options := [{"n":PILOT_PICKS[row.level][id][slot]}]
		if select:
			options = layers.layer_options(board,row,goal,opening,slot,12,200 if id == 0 else 0)
		for option in options:
			var entry := layers.candidate(board,row,goal,opening,slot,option.n)
			if entry.is_empty() or not layers.validate(board,goal,entry,prior): continue
			board.campaign_layouts = prior + [entry]
			if select:
				var check := await planned(board,slot,2800,30)
				if check.outcome != "clear": continue
				print("pick ",slot," ",option.n," ",check.frames)
				times.append(check.frames)
			accepted = true
			break
		if not accepted:
			push_error("Нет решения %d/%d/%d" % [row.level,id,slot])
			return null
	if id == 4:
		seconds = 5*ceili(times.max()/(FPS*(1.0-row.reserve)*5)) if select else CLOCK[row.level]
	return board


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[2] if args.size() == 3 else "test"
	if args.size() not in [2,3] or mode not in ["test","select","pace"] or not args[0].is_valid_int() \
			or int(args[0]) not in POINTS or not args[1].is_valid_int() or int(args[1]) not in range(5):
		push_error("pilot.gd -- <30|120|500|1500|3000> <0..4> [test|select|pace]")
		quit(1)
		return
	var n := int(args[0])
	id = int(args[1])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var row := profile_for(n)
	var board: Level
	if n == Trials.STAGE:
		board = reference()
		seconds = Trials.CARDS[id].seconds
	goal = Goals.profile(row)
	if n != Trials.STAGE:
		board = await prepare(row,mode == "select")
	if board == null:
		quit(1)
		return
	var cells := board.cells.duplicate()
	report_card(board)
	if mode != "select" and not await test_card(board,mode == "pace"):
		quit(1)
		return
	assert(Trials.CARDS == original and board.destroyed == 0 and board.cells == cells)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",n," ",id)
	quit()
