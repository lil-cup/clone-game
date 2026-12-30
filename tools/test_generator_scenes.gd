extends "res://tools/measure_difficulty.gd"

const Maps = preload("res://scripts/campaign_maps.gd")
const PathQueues = preload("res://tools/path_queues.gd")
const Access = preload("res://tools/block_access.gd")
const Lessons = preload("res://scripts/lesson_targets.gd")
const IDS = [70,72,77,79,87,93,97,126,135]
var frames := 0
var scenes := 0
var practice := 0

func load_map(n: int, variant: int) -> Game:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip",0 if n==70 else 1)
	Progress.write("campaign_layout_%d" % (n-1),variant)
	Progress.set_speed_boost_enabled(false)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.prepared_level = null
	Game.level_index = n-1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(game.level.index==n-1 and game.level.sources.size()>0)
	assert(game.block_pipe.ports.size()==game.level.sources.size())
	assert(game.grid.blocks.size() + 8 * game.block_pipe.ports.size()==game.blocks_remaining)
	assert(game.level.blocks_left() == game.blocks_remaining)
	assert(Access.inspect(game.level).visible==Access.targets(game.level))
	assert(PathQueues.balanced(PathQueues.demand(game.level),game.level.campaign_layouts[variant].columns,
		{"columns":game.level.column_count,"pandas_min":20,"pandas_max":55}))
	for port in game.block_pipe.ports:
		assert(port.model and port.model.visible and port.counter.text=="8")
		assert(is_equal_approx(port.model.scale.x,port.area.size.x/6.0))
		for y in range(port.area.position.y,port.area.end.y):
			for x in range(port.area.position.x,port.area.end.x):
				var c :=Vector2i(x,y)
				assert(not game.grid.blocks.has(c) and not port.targets.has(c))
	scenes+=1
	return game


func lesson(game: Game,variant:int) -> void:
	await process_frame
	await process_frame
	var guide:=game.tutorial
	assert(guide!=null and paused and guide.step==Tutorial.Step.INTRO)
	assert(guide.intro_key=="guide_generators" and guide.focus.has_area())
	var center := game.camera.unproject_position(game.block_pipe.ports.front().model.global_position)
	assert(guide.focus.has_point(center))
	var expected := Lessons.action(game, "generators")
	assert(expected and expected.color=="B" and game.columns[expected.column].front()==expected)
	var column := expected.column
	var charge := expected.ammo
	guide.advance()
	assert(guide.step==Tutorial.Step.PRACTICE and guide.target==expected and guide.hit_area.visible)
	assert(guide.focus.has_point(game.camera.unproject_position(expected.global_position)))
	var replay:=Replay.new(game)
	var before := replay.options(game, Sim.new())
	assert(not before.is_empty())
	guide.hit_area.pressed.emit()
	assert(not paused and Progress.read("guide_generators")==1)
	assert(replay.launched(game,before))
	var pipe = game.block_pipe.ports[0]
	var launched := false
	var landed := false
	for i in 550:
		replay.advance(game)
		await process_frame
		frames+=1
		assert(replay.agrees(game), "desync "+"%d at frame %d"%[variant,i])
		if pipe.stock<8: launched=true
		if game.level.pipe_extra<8: landed=true
		if launched and game.on_belt_count()==0 and game.flying_bullets.is_empty() and pipe.flights.is_empty():break
	assert(launched and landed and game.level.destroyed>0)
	assert(int(pipe.counter.text)==pipe.stock)
	assert(not game.finished and not game.board_cleared)
	print("LESSON variant=",variant+1," column=",column+1," ammo=",charge," stock=",pipe.stock," landed=",8-game.level.pipe_extra," fired=",game.level.destroyed)
	practice += 1


func inspect_flights(_level:Level, _frame:int, _launches:int, game:Game) -> void:
	var targets:={}
	for port in game.block_pipe.ports:
		for flight in port.flights:
			assert(not targets.has(flight.cell) and flight.cell in port.targets)
			targets[flight.cell]=true
		assert(port.counter.text==str(port.stock))
	assert(targets==game.block_pipe.reserved)
	frames+=1


func check_completion(game:Game, n:int, variant:int) -> void:
	var metrics:=await measure_loaded(game,n,27,inspect_flights.bind(game))
	assert(metrics.get("outcome")=="clear", str([n,variant,last_outcome]))
	for i in 36:await process_frame
	assert(game.level.pipe_extra==0 and game.level.pipe_bodies.is_empty())
	assert(game.block_pipe.reserved.is_empty())
	assert(game.grid.blocks.is_empty() and game.blocks_remaining==0)
	for port in game.block_pipe.ports:
		assert(port.stock==0 and port.flights.is_empty() and not port.model.visible)


func run() -> void:
	var packs:= Maps.new()
	for n in 200:
		var b:=packs.open_playable(n+1)
		assert(b!=null, "failed to load %d"%(n+1))
	print("Loaded 200 campaigns")
	for n in IDS:
		for variant in 4:
			var game: Game = await load_map(n,variant)
			if n==70: await lesson(game,variant)
			else: await check_completion(game,n,variant)
		print("SCENE ",n," slots=4")
	assert(scenes==IDS.size()*4 and practice==4)
	print("PASS scenes=",scenes," practice=",practice," frames=",frames)
	var music := preload("res://scripts/soundtrack.gd")
	music.player.stop()
	music.player.stream = null
	music.player.queue_free()
	unload_current_scene()
	for i in 45:
		OS.delay_msec(10)
		await process_frame
	quit()
