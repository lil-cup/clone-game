extends SceneTree

# В обычном тестовом режиме события отключены. Для проверки реальных условий
# используем пустой временный профиль, а вместо браузера только этот список.
var events: Array = []


func _initialize() -> void:
	if not OS.get_user_data_dir().contains("/panda-metrika-test.") or FileAccess.file_exists(Progress.PATH):
		printerr("Нужен новый временный HOME. См. docs/yandex-metrika.md")
		quit(1)
		return
	Metrika._bridge = self
	run.call_deferred()


func levelComplete(number, layout, first):
	events.append(["win", number, layout, first])


func boosterUsed(id, number):
	events.append([id, number])


func shopClick(item, source, result):
	events.append(["click", item, source, result])


func boughtLives(count, source):
	events.append(["lives", count, source])


func board(n: int) -> Game:
	paused = false
	Game.level_index = n - 1
	Progress.write("campaign_completed", n - 1)
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for i in 8:
		await process_frame
	return current_scene as Game


func boosters() -> void:
	for pair in [["slot", 5], ["pick", 20], ["shuffle", 27]]:
		var id: String = pair[0]
		var n: int = pair[1]
		var game := await board(n)
		var gift := game.hud.get_child(-1) as CardScreen
		assert(gift and paused)
		gift.button.pressed.emit()
		for i in 24:
			await process_frame
		assert(game.tutorial.step == Tutorial.Step.BOOST)
		game.tutorial.hit_area.pressed.emit()
		if id == "pick":
			game.pick_any(game.columns[0][1])
		assert(events.is_empty() and Progress.boosters(id) == 2)
		game.booster_bar.use(id)
		if id == "pick":
			game.booster_bar.use(id)
			assert(events.is_empty())
			game.booster_bar.use(id)
			game.pick_any(game.columns[1][1])
		assert(events == [[id, n]])
		events.clear()
	print("PASS три учебных применения исключены, отмена выбора и три самостоятельных списания")


func campaign() -> void:
	Progress.write("guide_skip", 1)
	Progress.write("campaign_layout_29", 2)
	var game := await board(30)
	game.show_result(false)
	assert(events.is_empty())
	game = await board(30)
	game.show_result(true)
	game.show_result(true)
	assert(events == [["win",30,4,true]])
	Progress.reset()
	game = await board(30)
	game.show_result(true)
	assert(events.pop_back() == ["win",30,1,false])
	events.clear()
	Progress.start_test(30)
	game = await board(30)
	game.booster_bar.use("slot")
	game.show_result(true)
	assert(events.is_empty())
	Progress.stop_test()
	Tutorial.begin_replay()
	Metrika.booster("pick",20)
	Metrika.shop("Закрыть", "Меню", "Назад")
	Metrika.lives(1,"Меню")
	assert(events.is_empty())
	Tutorial.end_replay()
	print("PASS победа, повтор, проигрыш, расстановка, тестовый профиль и повтор обучения")


func shop_events() -> void:
	paused = false
	Progress.write("coins", 6000)
	change_scene_to_file("res://scenes/shop.tscn")
	await scene_changed
	var shop = current_scene
	for key in ["PandaPass","Coins1000","Coins5000","Coins10000","Coins25000","Coins50000","Coins100000","Bundle2000","Bundle10000","Bundle25000"]:
		shop.find_child(key,true,false).pressed.emit()
		assert(events.back()[2] == "Меню" and events.back()[3] == "Оплата недоступна")
	assert(events.size() == 10 and Progress.coins() == 6000)
	events.clear()
	for count in [1,5,10]:
		var button = shop.find_child("Lives%d" % count,true,false)
		button.pressed.emit()
		button.pressed.emit()
		assert(events.size() == 3 and events[0][3] == "Куплено" and events[1] == ["lives",count,"Меню"])
		assert(events[2][3] == "Повторное нажатие")
		events.clear()
		await create_timer(0.6).timeout
	shop.purchase(1)
	assert(events.size() == 1 and events[0][3] == "Не хватает монет")
	shop.exit_button.pressed.emit()
	assert(events.back() == ["click","Закрыть","Меню","Крестик"])
	await scene_changed
	for i in 12:
		await process_frame
	Progress.write("coins", 500)
	Progress.write("extra_lives", 0)
	Progress.lose_life(29)
	current_scene.offer_life()
	current_scene.buy_life(Callable())
	assert(events.back() == ["lives",1,"Быстрая покупка"] and Progress.coins() == 0)
	var overlay = load("res://scenes/shop.tscn").instantiate()
	overlay.return_to_game = func(): pass
	current_scene.add_child(overlay)
	var back := InputEventAction.new()
	back.action = "ui_cancel"
	back.pressed = true
	overlay._unhandled_input(back)
	assert(events.back() == ["click","Закрыть","Уровень","Назад"])
	print("PASS 13 товаров, повторные клики, нехватка монет, быстрые жизни, крестик и Назад")


func run() -> void:
	await boosters()
	await campaign()
	await shop_events()
	for i in 6:
		await process_frame
	Metrika._bridge = null
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	# Аудиопоток работает в реальном времени даже с --fixed-fps.
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
