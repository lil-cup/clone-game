extends "res://tools/phase_trace.gd"
const QueueMaker = preload("res://tools/linked_queues.gd")


var pilot_seconds := 0


func enable_timer(game: Game, n: int) -> void:
	super.enable_timer(game, n)
	if pilot_seconds > 0:
		assert(game.timed_round)
		game.time_left = pilot_seconds


func run() -> void:
	Progress.test_config=ConfigFile.new()
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=restore_numbers(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	pilot_seconds = job.get("seconds", 0)
	var maker:=QueueMaker.new()
	maker.use_next_chapter()
	var n:int=job.level
	var plan:=maker.stage(n)
	var goal_data:=Goals.profile(plan)
	var board:=Level.new()
	board.index=n-1
	board.column_count=plan.columns
	board.fill_map(job.map)
	if job.has("vault"):
		var placed := board.add_vault(Rect2i(job.vault.x,job.vault.y,2,2),"Y")
		assert(placed)
	board.cache_lane_fronts()
	var edge:=sim.visible_counts(board)
	var seen:={}
	var entries:=[]
	for trial in job.get("repair",[]):
		if seen.has(str(trial.columns)):continue
		var columns:Array[Array]=[]
		columns.assign(trial.columns)
		if not QueueMaker.valid(columns) or not board.valid_locks(columns):continue
		if job.has("vault"):
			var locked:=columns.filter(func(col):return col[0].has("lock"))
			if locked.size()!=1:continue
			var color:String=locked[0][0].color
			if not edge.has(color) or columns.filter(func(col):return col[0].color==color).size()!=1:continue
		for k in 3:
			if maker.solved(board,columns,k):
				trial.proof=k
				entries.append(trial)
				seen[str(columns)]=true
				break
		if entries.size()==8:break
	for i in (0 if job.get("fixed",false) else 120):
		if entries.size()>=8:break
		var cols:=maker.distribute(board,plan,i+job.offset,i%2==0)
		if cols.is_empty() or not QueueMaker.valid(cols):continue
		if job.has("vault"):
			var best:=-1
			var weight:=0
			for j in cols.size():
				var g:Dictionary=cols[j][0]
				if g.has("pair") or g.hide:continue
				var score:=mini(g.ammo,edge.get(g.color,0))
				for k in cols.size():
					if j!=k and cols[k][0].color==g.color:score=0
				if score>weight:
					weight=score
					best=j
			if best<0:continue
			cols[best][0].lock="Y"
		if not board.valid_locks(cols) or seen.has(str(cols)):continue
		for proof in 3:
			if maker.solved(board,cols,proof):
				entries.append({"columns":cols,"proof":proof,"attempt":i+job.offset})
				seen[str(cols)]=true
				break
		if entries.size()==8:break
	var accepted:=[]
	var traces:=[]
	for e in entries:
		if accepted.size()==4:break
		board.campaign_layouts=[e]
		tempo=30
		var game:=await start_match(board,n,0,10030)
		initial=game.blocks_remaining
		flights.clear()
		windows.clear()
		for i in 5:windows.append({"samples":0,"peak":0,"empty_returns":0,"options":0,"depth":0,"found":0})
		var check:=await measure_loaded(game,n,tempo,record_phase.bind(game))
		if check:
			accepted.append(e)
			traces.append(windows.duplicate(true))
	print("draft ",JSON.stringify([goal_data,accepted,traces]))
	if accepted.size()==4 and not job.get("trace_only",false):
		board.campaign_layouts=accepted
		await series(board,n,false)
		if job.has("vault"):
			board.keys.clear()
			board.vaults.clear()
			for e in accepted:
				for col in e.columns:col[0].erase("lock")
			await series(board,n,true)
	if root.has_node("Soundtrack"):root.get_node("Soundtrack").stop()
	if current_scene:unload_current_scene()
	flights.clear()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS pipeline")
	quit()


func series(board: Level,n: int,control: bool) -> void:
	for slot in 4:
		for tempo_value in [21,27,39]:
			var game := await start_match(board,n,slot,11000+tempo_value)
			var result := await measure_loaded(game,n,tempo_value)
			var row := result if result else last_outcome
			print("control " if control else "run ",JSON.stringify([slot,"plan",tempo_value,row.outcome,row.get("raw"),null]))
		if control:continue
		for i in 5:
			for strategy in ["reserve5","break5","mixed","random"]:
				var attempt := await match_scene(board,slot,strategy,11000+i,Spam.TAP_FRAMES)
				print("run ",JSON.stringify([slot,strategy,i,attempt.outcome,attempt.frames,attempt.escapes]))
