extends "res://tools/decision_cost.gd"

# Изолированный запуск копии. Сохраняются только счётчики принятых запусков.
class SessionGame extends Game:
	var accepted := 0
	var choices := 0
	var columns_picked := 0
	var full_choices := 0
	var full_columns := 0
	var log_file: FileAccess
	var number: int
	var variant_id: int

	func launch_group(group: Array[Shooter]) -> void:
		var free := belt_limit-on_belt_count()
		var reserve_possible := false
		var column_possible := false
		for s in slots:
			if s and Spam.can_launch(self, s, free):
				reserve_possible = true
		for col in columns:
			if col and Spam.can_launch(self, col[0], free):
				column_possible = true
		var column := group[0].state == Shooter.State.IN_COLUMN
		var full := free_reserve_slots()==0
		super.launch_group(group)
		accepted += 1
		if reserve_possible and column_possible:
			choices += 1
			columns_picked += int(column)
			if full:
				full_choices += 1
				full_columns += int(column)
		record("smoke" if DisplayServer.get_name()=="headless" else "unfinished")

	func record(outcome: String) -> void:
		# Новая строка только при изменении счётчиков или завершении партии.
		var values := [number,variant_id,accepted,choices,columns_picked,full_choices,full_columns,outcome]
		log_file.store_line(JSON.stringify(values))
		log_file.flush()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=3 or int(args[0]) not in [33,36,39] or int(args[1]) not in [1,2,3,4]:
		push_error("Укажите номер копии, очередь от 1 до 4 и новый путь для лога")
		quit(1)
		return
	var n := int(args[0])
	var k := int(args[1])-1
	var path := args[2]
	if not path.is_absolute_path() or FileAccess.file_exists(path):
		push_error("Нужен новый абсолютный путь")
		quit(1)
		return
	var log_file := FileAccess.open(path,FileAccess.WRITE)
	if not log_file:
		quit(1)
		return
	Progress.test_config=ConfigFile.new()
	Progress.write("guide_skip",1)
	Progress.write("campaign_layout_%d" % (n-1),k)
	Progress.set_speed_boost_enabled(false)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var rows: Array=JSON.parse_string(FileAccess.get_file_as_string("res://docs/mosaic-trial.json"))
	var card: Dictionary=rows[[33,36,39].find(n)].candidate
	var packs:=Packs.new()
	packs.open_playable(n)
	assert(int(card.level)==n and packs.signature(n)==card.signature)
	var data: Dictionary=packs._maps[n].duplicate(true)
	data.map=card.map
	var board:=Packs.new(func(_first):return {n:data}).open(n)
	board.campaign_layouts=restore_numbers(card.layouts)
	board.cache_lane_fronts()
	prepare_copy(board,{})
	var scene := preload("res://scenes/game.tscn").instantiate()
	scene.set_script(SessionGame)
	var game := scene as SessionGame
	game.grid=scene.get_node("GridMap")
	game.conveyor=scene.get_node("Conveyor")
	game.camera=scene.get_node("Camera3D")
	game.number=n
	game.variant_id=k+1
	game.log_file=log_file
	var automated := DisplayServer.get_name()=="headless"
	root.add_child(game)
	current_scene=game
	game.record("smoke" if automated else "unfinished")
	var frame := 0
	while is_instance_valid(game) and current_scene==game and not game.finished and not game.board_cleared:
		if DisplayServer.get_name()=="headless" and frame%6==0:
			Spam.tap(game,false,rng)
		await process_frame
		frame+=1
		if DisplayServer.get_name()=="headless" and frame>=18000: break
	if is_instance_valid(game) and current_scene==game:
		var outcome := "clear" if game.board_cleared else ("overflow" if game.finished else "unfinished")
		if DisplayServer.get_name()=="headless": outcome="smoke"
		game.record(outcome)
		print("PASS session ",game.accepted," ",game.full_choices)
		await create_timer(1.5).timeout
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	if current_scene: unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	log_file.close()
	quit()
