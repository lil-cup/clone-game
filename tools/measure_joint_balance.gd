extends "res://tools/measure_reserve_balance.gd"

const Joint = preload("res://tools/joint_balance.gd")
# Номера вариантов из docs/joint-120.csv для повторных прогонов в памяти.
const CELLS_CHANGED := [18,56,40,11,33]
const CHOSEN := [[3,3,4,4],[2,0,3,1],[10,3,5,10],[8,2,5,6],[0,2,5,1]]
var challenge := false
var mistake := {}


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


# Ровно одна ошибка при наличии альтернативы. После неё снова используем
# обычный планировщик, без перезапуска, бустеров и информации о решении.
func decide(game: Game, occupied: int, mode: String, branch: int) -> void:
	if challenge and mistake.is_empty() and occupied < Level.SLOTS and game.on_belt_count() < 3:
		var targets := Balance.Builder.Access.targets(game.level)
		var good := false
		var wrong: Shooter
		for col in game.columns:
			if col.is_empty() or not Spam.can_launch(game,col[0],game.belt_limit-game.on_belt_count()):
				continue
			if targets.has(col[0].color):
				good = true
			elif wrong == null:
				wrong = col[0]
		if good and wrong:
			mistake = {"at":launches,"occupied":occupied,"column":wrong.column,"color":wrong.color}
			game.send_to_belt(wrong)
			return
	super.decide(game,occupied,mode,branch)


func recover(board: Level, slot: int, trial: int, interval: int) -> Dictionary:
	challenge = true
	mistake = {}
	var result := await match_scene(board,slot,"plan",trial,interval)
	challenge = false
	result.mode = "recover"
	result.mistake = mistake
	return result


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_int() or int(args[0]) not in range(5) or args[1] not in ["before","tune"]:
		push_error("Укажите испытание 0–4 и режим before или tune")
		quit(1)
		return
	id = int(args[0])
	Progress.test_config = ConfigFile.new()
	var original := Trials.CARDS.duplicate(true)
	var board := previous()
	if args[1] == "tune":
		board = await select_joint(board)
	for slot in 4:
		for mode in ["reserve5","plan","recover"]:
			for i in (REPEATS if mode == "reserve5" else TEMPOS.size()):
				var interval: int = Spam.TAP_FRAMES if mode == "reserve5" else TEMPOS[i]
				var result: Dictionary
				if mode == "recover":
					result = await recover(board,slot,FIRST_SEED+i,interval)
				else:
					result = await match_scene(board,slot,mode,FIRST_SEED+i,interval)
				print("run ",JSON.stringify(result))
	assert(Trials.CARDS == original and board.destroyed == 0)
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",id)
	quit()


# Сохраняем номер очереди в формуле старта даже при одиночном кандидате.
func check_joint(board: Level, slot: int) -> Dictionary:
	var planned := []
	var blind := []
	var recovered := false
	for interval in [21,30,39]:
		var result := await match_scene(board,slot,"plan",800,interval)
		planned.append(result)
		if result.outcome != "clear":
			break
	if planned.back().outcome == "clear":
		var attempt := await recover(board,slot,800,30)
		recovered = not attempt.mistake.is_empty() and attempt.outcome == "clear"
		for trial in range(800,805):
			blind.append(await match_scene(board,slot,"reserve5",trial,Spam.TAP_FRAMES))
	var score := Reserve.score_scene(goal,planned,blind)
	score.recovered = recovered
	if not recovered:
		score.cost += 0.4
	return score


func select_joint(board: Level) -> Level:
	var joint := Joint.new()
	var result := await joint.choose(board,Samples.Templates.trial(id),samples.plan_for(id),check_joint)
	var winner: Level = result.board
	result.erase("board")
	result.front = Balance.Builder.Access.targets(winner)
	result.steps = winner.campaign_layouts.map(func(e): return e.attempt) if result.changed else []
	print("joint ",JSON.stringify(result))
	return winner
