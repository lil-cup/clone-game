extends SceneTree

const PRICES := {"slot": 300, "pick": 500, "shuffle": 600}
const UNLOCK := {"slot": 5, "pick": 11, "shuffle": 14}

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
	else:
		guide.hit_area.pressed.emit()
	if id == "shuffle":
		assert(paused and guide.step == Tutorial.Step.INTRO and guide.intro_key == "guide_pair")
		assert(guide.focus.has_area() and not guide.hit_area.visible)
		guide.advance()
		assert(Progress.read("guide_pair") == 1)
	if variant == 3:
		assert(not paused and Progress.boosters(id) == 3)
		game = await board(n)
		assert(not paused and game.booster_bar.next_gift() == "" and Progress.boosters(id) == 3)
		return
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


func tap(control: Control) -> void:
	var pos := control.get_global_rect().get_center()
	for state in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.pressed = state
		root.push_input(event, true)
		await process_frame


func check_offer(card: CardScreen, price: int) -> void:
	assert(card and paused and card.price == price and card.button_text == "%d @" % price)
	assert(not card.caption_text.is_empty() and not card.caption_text.contains("@"))
	assert(card.title_text != "Ещё бустер" and card.button.accessibility_name == "Купить за %d монет" % price)
	var panel := card.content.get_child(0) as PanelContainer
	assert(root.get_visible_rect().encloses(panel.get_global_rect()))
	assert(panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) <= 1.0)
	var title := panel.get_child(0).get_child(0).get_child(0) as Label
	var close := card.content.get_child(-1) as Button
	var end_x := title.get_global_rect().get_center().x + title.get_minimum_size().x / 2
	assert(end_x + 14 <= close.global_position.x, card.title_text)
	assert(card.button.get_node("Price").get_child(0).get_child(1) is CoinIcon)


func insufficient(id: String, n: int) -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for kind in UNLOCK:
		Progress.take_booster_gift(kind)
	for i in 3:
		Progress.use_booster(id)
	var price: int = PRICES[id]
	Progress.write("coins", price - 1)
	root.size = Vector2i(320, 568) if n == 5 else Vector2i(405, 820)
	var game := await board(n)
	var bar := game.booster_bar
	var panda: Shooter = game.columns[0][0]
	game.send_to_belt(panda)
	for i in 4:
		await process_frame
	assert(game.on_belt_count() > 0)
	var music: AudioStreamPlayer = root.get_node("Soundtrack")
	var track := music.stream
	var board_state := game.level
	var before := Progress.test_config.encode_to_text()
	assert(not Progress.buy_booster(id))
	await tap(bar.buttons[id].label)
	var card := game.hud.get_child(-1) as CardScreen
	var remaining := game.time_left
	var clock := game.belt_clock
	var position := panda.position
	var left := game.level.blocks_left()
	assert(n != 41 or remaining > 0)
	for i in 70:
		await process_frame
	check_offer(card, price)
	assert(not str(price - 1) in card.caption_text)
	# Даже при нажатии на сам значок монеты кнопка должна сработать.
	await tap(card.button.get_node("Price").get_child(0).get_child(1))
	card.ok()
	for i in 40:
		await process_frame
	var shop := game.hud.get_child(-1) as Control
	assert(shop and shop.scene_file_path == "res://scenes/shop.tscn" and paused)
	assert(current_scene == game and music.stream == track and music.playing)
	assert(game.time_left == remaining and game.belt_clock == clock and panda.position == position)
	assert(game.level == board_state and game.level.blocks_left() == left)
	await tap(bar.button_of(id))
	assert(paused and game.hud.get_child(-1) == shop and game.belt_clock == clock)
	assert(before == Progress.test_config.encode_to_text())
	assert(root.get_visible_rect().encloses(shop.find_child("Close", true, false).get_global_rect()))
	if id == "shuffle":
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		root.push_input(key, true)
		key.pressed = false
		root.push_input(key, true)
	else:
		await tap(shop.find_child("Close", true, false))
	for i in 4:
		await process_frame
	assert(not paused and not is_instance_valid(shop) and current_scene == game)
	assert(game.level == board_state and game.belt_clock > clock and (n != 41 or game.time_left < remaining))
	assert(Progress.coins() == price - 1 and Progress.boosters(id) == 0 and bar.buttons[id].label.text == "+")
	assert(Progress.lives() == Progress.MAX_LIVES)


func purchase(id: String) -> void:
	var price: int = PRICES[id]
	assert(Progress.booster_price(id) == price)
	await insufficient(id, 41)
	Progress.write("coins", price * 2)
	var game := await board(41)
	var bar := game.booster_bar
	for accept in [false, true]:
		bar.button_of(id).pressed.emit()
		var card := game.hud.get_child(-1) as CardScreen
		for i in 24:
			await process_frame
		check_offer(card, price)
		await close_card(card, accept)
		assert(not paused and Progress.coins() == (price if accept else price * 2))
		assert(Progress.boosters(id) == int(accept))
	assert(game.coins_label.text == str(price) and bar.buttons[id].label.text == "1")
	assert(not game.picking and game.belt_limit == 5 and game.on_belt_count() == 0)
	bar.button_of(id).pressed.emit()
	if id == "pick":
		game.pick_any(game.columns[0][1])
	assert(Progress.boosters(id) == 0 and bar.buttons[id].label.text == "+")
	bar.button_of(id).pressed.emit()
	var exact := game.hud.get_child(-1) as CardScreen
	for i in 65:
		await process_frame
	await tap(exact.button)
	for i in 24:
		await process_frame
	assert(not paused and not is_instance_valid(exact))
	assert(Progress.coins() == 0 and Progress.boosters(id) == 1)
	game = await board(41)
	assert(Progress.boosters(id) == 1 and game.coins_label.text == "0")


func run() -> void:
	assert(Progress.BOOSTER_PRICES == PRICES and Progress.BOOSTER_GIFT_AMOUNT == 3)
	Progress.test_config = ConfigFile.new()
	Progress.write("coins", 1000)
	assert(not Progress.buy_booster("unknown") and Progress.coins() == 1000)
	await insufficient("slot", 5)
	for id in UNLOCK:
		for variant in 4:
			await lesson(id, variant)
		await purchase(id)
		print("PASS gift, hint, skip, purchase ", id)
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	for id in UNLOCK:
		Progress.take_booster_gift(id)
	Progress.write("speed_boost", 1)
	Progress.set_speed_boost_enabled(false)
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
