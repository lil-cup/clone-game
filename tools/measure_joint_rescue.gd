extends "res://tools/measure_joint_balance.gd"

# Фиксируем уже выбранные номера предложений. Эта дополнительная проверка
# не участвует в подборе. Она начинается точно так же, как reserve5.
const CELLS_CHANGED := [18,56,40,11,33]
const CHOSEN := [[3,3,4,4],[2,0,3,1],[10,3,5,10],[8,2,5,6],[0,2,5,1]]
var switched := {}


func selected(source: Level) -> Level:
	var joint := Joint.new()
	var template := Samples.Templates.trial(id)
	var plan := samples.plan_for(id)
	var maps := Joint.maps(template,goal).filter(func(o): return o.changed == CELLS_CHANGED[id])
	assert(maps.size() == 1)
	var board := Joint.mosaic(source,maps[0].map)
	for slot in 4:
		var step: int = CHOSEN[id][slot]
		var entry := joint.layout(board,plan,goal,slot,step)
		assert(joint.validate(board,goal,entry,board.campaign_layouts))
		board.campaign_layouts.append(entry)
	return board


func decide(game: Game, occupied: int, mode: String, branch: int) -> void:
	if switched.is_empty():
		if occupied < Level.SLOTS-1:
			Spam.tap(game,false,rng)
			return
		switched = {"occupied":occupied,"riding":game.on_belt_count(),"at":launches,
			"left":game.level.blocks_left()}
	super.decide(game,occupied,mode,branch)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_int() or int(args[0]) not in range(5):
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var source := previous()
	var target := selected(source)
	for slot in 4:
		for trial in range(FIRST_SEED,FIRST_SEED+5):
			for board in [source,target]:
				switched = {}
				var result := await match_scene(board,slot,"plan",trial,Spam.TAP_FRAMES)
				result.mode = "rescue"
				result.series = "before" if board == source else "after"
				result.switch = switched
				print("rescue ",JSON.stringify(result))
	assert(original == Trials.CARDS)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()
