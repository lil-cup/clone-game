extends SceneTree

const UNLOCK := {"slot": 5, "pick": 20, "shuffle": 27}

func _initialize() -> void:
	run.call_deferred()


func board(n: int) -> Game:
	paused = false
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for i in 8:
		await process_frame
	return current_scene as Game


func close_card(card: CardScreen, accept: bool) -> void:
	assert(paused)
	if accept:
		card.button.pressed.emit()
		card.ok()
		card.cancel()
	else:
		card.cancel()
		card.ok()
	for i in 24:
		await process_frame
	assert(not is_instance_valid(card))


func lesson(id: String, variant: int) -> void:
	Progress.test_config = ConfigFile.new()
	var n: int = UNLOCK[id]
	for earlier in UNLOCK:
		if UNLOCK[earlier] < n:
			Progress.take_booster_gift(earlier)
	Progress.write("campaign_layout_%d" % (n - 1), variant)
	var game := await board(n)
	var gift := game.hud.get_child(-1) as CardScreen
	assert(gift and gift.button_text == "Забрать 3" and Progress.boosters(id) == 0)
	await close_card(gift, true)
	var guide := game.tutorial
	assert(paused and guide.step == Tutorial.Step.BOOST and guide.booster == id)
	assert(game.booster_bar.next_gift() == "" and Progress.boosters(id) == 3)
	for viewport in [Vector2i(320,568), Vector2i(1280,720), Vector2i(405,820)]:
		root.size = viewport
		for i in 6:
			await process_frame
		assert(guide.focus.has_point(game.booster_bar.center_of(id)))
		assert(not guide.focus.intersects(guide.bubble.get_rect()))
	if variant == 3:
		guide.skip()
		assert(not paused and Progress.boosters(id) == 3)
		game = await board(n)
		assert(not paused and game.booster_bar.next_gift() == "" and Progress.boosters(id) == 3)
		return
	guide.hit_area.pressed.emit()
	assert(not paused)
	if id == "slot":
		assert(game.belt_limit == 6 and game.slots.size() == 5)
	elif id == "pick":
		assert(game.picking and Progress.boosters(id) == 3)
		game.booster_bar.use(id)
		assert(not game.picking and Progress.boosters(id) == 3)
		game.booster_bar.use(id)
		game.pick_any(game.columns[0][1])
		assert(not game.picking and game.on_belt_count() > 0)
	assert(Progress.boosters(id) == 2)
	Progress.take_booster_gift(id)
	assert(Progress.boosters(id) == 2)


func purchase(id: String) -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in UNLOCK:
		Progress.take_booster_gift(kind)
	for i in 3:
		Progress.use_booster(id)
	Progress.write("coins", 399)
	var game := await board(41)
	var bar := game.booster_bar
	assert(bar.buttons[id].label.text == "+")
	bar.button_of(id).pressed.emit()
	var card := game.hud.get_child(-1) as CardScreen
	var remaining := game.time_left
	assert(card and "400" in card.caption_text and "399" in card.caption_text)
	for i in 30:
		await process_frame
	assert(game.time_left == remaining)
	await close_card(card, true)
	assert(not paused and Progress.coins() == 399 and Progress.boosters(id) == 0)
	assert(not Progress.buy_booster(id))
	Progress.write("coins", 800)
	for accept in [false, true]:
		bar.button_of(id).pressed.emit()
		card = game.hud.get_child(-1) as CardScreen
		assert(card and "400" in card.button_text)
		await close_card(card, accept)
		assert(not paused and Progress.coins() == (400 if accept else 800))
		assert(Progress.boosters(id) == int(accept))
	assert(game.coins_label.text == "400" and bar.buttons[id].label.text == "1")
	assert(not game.picking and game.belt_limit == 5 and game.on_belt_count() == 0)
	bar.button_of(id).pressed.emit()
	if id == "pick":
		game.pick_any(game.columns[0][1])
	assert(Progress.boosters(id) == 0 and bar.buttons[id].label.text == "+")
	bar.button_of(id).pressed.emit()
	await close_card(game.hud.get_child(-1) as CardScreen, true)
	assert(Progress.coins() == 0 and Progress.boosters(id) == 1)
	game = await board(41)
	assert(Progress.boosters(id) == 1 and game.coins_label.text == "0")


func run() -> void:
	assert(Progress.BOOSTER_PRICE == 400 and Progress.BOOSTER_GIFT_AMOUNT == 3)
	for id in UNLOCK:
		for variant in 4:
			await lesson(id, variant)
		await purchase(id)
		print("PASS gift, hint, skip, purchase ", id)
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for id in UNLOCK:
		Progress.take_booster_gift(id)
	var game := await board(160)
	var group := game.launch_order(game.columns[0][0])
	assert(group.size() == 5)
	var heights := game.columns.map(func(col): return col.size())
	game.booster_bar.use("shuffle")
	assert(game.columns.map(func(col): return col.size()) == heights)
	for member in group:
		assert(game.columns[member.column][0] == member)
	game.send_to_belt(group[0])
	assert(game.on_belt_count() == 5)
	var sixth: Shooter = game.columns[0][0]
	game.send_to_belt(sixth)
	assert(game.on_belt_count() == 5)
	game.booster_bar.use("slot")
	assert(game.belt_limit == 6 and game.slots.size() == 5)
	game.send_to_belt(sixth)
	assert(game.on_belt_count() == 6)
	game.booster_bar.use("slot")
	assert(game.belt_limit == 7)
	game.booster_bar.speed_button.pressed.emit()
	assert(game.speed_boost_active and Progress.speed_boost_enabled())
	game = await board(171)
	assert(game.speed_boost_active and game.belt_limit == 5)
	game.booster_bar.speed_button.pressed.emit()
	assert(not game.speed_boost_active and Progress.coins() == 0)
	var stock := game.pipe_stock
	# В первой колонке перед трубой один кандидат. Проверяем выбор
	# по открытым блокам, не меняя саму мозаику и запасы в трубе.
	var previous: Shooter = game.columns[0][0]
	var before := game.level.blocks_left()
	var best := 0.0
	for col in game.columns:
		for s: Shooter in col:
			if not s.can_shuffle() or (s.color == previous.color and s.ammo == previous.ammo):
				continue
			var hits := game.level.copy_board().simulate_lap(s.color, s.ammo)
			best = maxf(best, float(hits) / s.ammo)
	game.booster_bar.use("shuffle")
	var next: Shooter = game.columns[0][0]
	assert(best > 0 and next != previous and stock == game.pipe_stock)
	assert(game.level.blocks_left() == before)
	assert(is_equal_approx(float(game.level.copy_board().simulate_lap(next.color, next.ammo)) / next.ammo, best))
	var count := Progress.boosters("shuffle")
	for col in game.columns:
		for s: Shooter in col:
			s.lock_id = "Y"
	game.booster_bar.use("shuffle")
	assert(Progress.boosters("shuffle") == count and game.pipe_stock == stock)
	Progress.use_booster("shuffle")
	assert(Progress.boosters("shuffle") == 0)
	game.booster_bar.use("shuffle")
	assert(not paused)
	print("PASS extra capacity, speed, blocked shuffle")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
