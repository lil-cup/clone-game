extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func reload_profile() -> void:
	var text := Progress.test_config.encode_to_text()
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(text) == OK)


func calendar_cycle() -> void:
	Progress.test_config = ConfigFile.new()
	for i in 8:
		assert(Progress.complete(i))
	assert(Progress.claim_daily().is_empty())
	assert(Progress.complete(8))
	assert(Progress.take_coins_to_show() == 360)
	var expected := 360
	for i in 14:
		if i > 0:
			# Дата до сегодняшней, включая длинный перерыв.
			Progress.write("daily_date", 20000101 + i)
		var status := Progress.daily_status(Progress.test_config)
		assert(status.available and status.collected == i % 7)
		var gift: Dictionary = [{"coins":200}, {"slot":1}, {"lives":1}, {"speed":30},
				{"coins":500}, {"shuffle":1,"pick":1}, {"coins":1000,"lives":2}][i % 7]
		assert(Progress.claim_daily((i+1) % 7 + 1).is_empty())
		assert(Progress.claim_daily(i % 7 + 1) == gift)
		expected += int(gift.get("coins", 0))
		reload_profile()
		assert(Progress.claim_daily().is_empty() and Progress.coins() == expected)
		assert(Progress.daily_status(Progress.test_config).collected == i % 7 + 1)
	assert(Progress.lives() == 11 and Progress.speed_access() == Progress.SpeedAccess.LOCKED)
	for item in ["slot", "pick", "shuffle"]:
		assert(Progress.boosters(item) == 2)
	assert(expected == 3760 and Progress.take_coins_to_show() == 0)
	Progress.reset()
	for i in 9:
		assert(not Progress.complete(i))
	assert(Progress.claim_daily().is_empty() and Progress.coins() == expected)
	Progress.write("daily_date", 29991231)
	assert(Progress.claim_daily().is_empty() and Progress.read("daily_count") == 14)
	print("PASS calendar cycles, repeat, rollback, reset")


func life_cycle() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("coins", 1000)
	Progress.lose_life(0)
	assert(Progress.lives() == 5 and not Progress.buy_life() and Progress.coins() == 1000)
	for i in 6:
		Progress.lose_life(1)
	assert(Progress.lives() == 0)
	var since := Progress.now() - 2 * Progress.LIFE_SECONDS - 3600
	Progress.write("lives_since", since)
	reload_profile()
	assert(Progress.lives() == 2 and Progress.lives() == 2)
	var remaining := Progress.next_life_in()
	assert(abs(remaining - 82800) <= 2)
	for i in 2:
		assert(Progress.buy_life())
		reload_profile()
		assert(Progress.lives() == 3 + i and Progress.coins() == 500 - 500 * i)
		assert(abs(remaining - Progress.next_life_in()) <= 2)
	Progress.write("coins", 499)
	assert(not Progress.buy_life() and Progress.coins() == 499 and Progress.lives() == 4)
	Progress.write("lives_since", since - 10 * Progress.LIFE_SECONDS)
	assert(Progress.lives() == 5 and Progress.next_life_in() == 0)
	Progress.lose_life(1)
	assert(abs(Progress.next_life_in() - 86400) <= 2)
	print("PASS lives, refill, repeated purchase, insufficient coins")


func campaign() -> void:
	Progress.test_config = ConfigFile.new()
	for i in 200:
		assert(Progress.complete(i))
		if i == 9:
			assert(Progress.buy_booster("slot") and Progress.coins() == 100)
			assert(Progress.take_coins_to_show() == 100)
		if (i + 1) % 20 == 0:
			print("economy,",i + 1,",",Progress.coins() + Progress.booster_price("slot"),",",Progress.crystals())
	assert(Progress.coins() == 7700 and Progress.crystals() == 78)
	assert(not Progress.can_use_speed_boost() and Progress.start_speed_trial())
	Progress.set_speed_boost_enabled(true)
	assert(Progress.speed_boost_enabled() and Progress.crystals() == 78)
	print("PASS campaign balances and speed access")


# Сравниваем постоянные расходы при одинаковых первых победах.
# Потеря перед покупкой жизни создаёт свободное место в счётчике.
func budget(slot_interval: int, life_interval: int, days: int) -> void:
	Progress.test_config = ConfigFile.new()
	var bought := 0
	var lives := 0
	var refused := 0
	var daily := 0
	for n in range(1, 201):
		assert(Progress.complete(n - 1))
		if n >= 9 and n < 9 + days:
			Progress.write("daily_date", 20000101)
			daily += int(Progress.claim_daily().get("coins", 0))
		if slot_interval > 0 and n % slot_interval == 0:
			if Progress.buy_booster("slot"):
				bought += 1
				Progress.use_booster("slot")
			else:
				refused += 1
		if life_interval > 0 and n % life_interval == 0:
			Progress.lose_life(n - 1)
			if Progress.buy_life():
				lives += 1
			else:
				refused += 1
		assert(Progress.coins() == n * 40 + daily - bought * Progress.booster_price("slot") - lives * Progress.LIFE_PRICE)
		assert(Progress.coins() >= 0)
		if n % 20 == 0:
			reload_profile()
	assert(Progress.crystals() == 78)
	print("budget,", slot_interval, ",", life_interval, ",", days, ",", daily, ",", bought, ",", lives, ",", refused, ",", Progress.coins())


func run() -> void:
	calendar_cycle()
	life_cycle()
	campaign()
	budget(0, 0, 0)
	budget(10, 0, 0)
	budget(0, 20, 0)
	budget(20, 40, 0)
	budget(20, 40, 7)
	budget(10, 40, 14)
	Progress.test_config = ConfigFile.new()
	Progress.write("campaign_completed", 8)
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	for i in 12:
		await process_frame
	var menu = current_scene
	menu.show_daily_rewards()
	assert(menu.daily_rewards == null)
	assert(Progress.complete(8))
	Progress.write("coins", 800)
	Progress.lose_life(2)
	Progress.lose_life(2)
	reload_current_scene()
	await scene_changed
	for i in 12:
		await process_frame
	menu = current_scene
	menu.show_daily_rewards()
	var panel = menu.daily_rewards
	assert(panel.visible and not panel.tiles[0].disabled and panel.progress.value == 0)
	for i in 10:
		await process_frame
	assert(panel.find_child("ClaimReward", true, false) == null)
	panel.tiles[2].pressed.emit()
	assert(Progress.coins() == 800)
	panel.tiles[0].pressed.emit()
	panel.collect(1)
	assert(Progress.coins() == 1000 and panel.tiles[0].disabled and panel.progress.value == 1)
	panel.hide()
	menu.show_daily_rewards()
	assert(panel.tiles[0].disabled)
	panel.hide()
	for i in 2:
		menu.offer_life()
		var buy: Button = menu.settings_buttons.get_child(0)
		buy.pressed.emit()
		buy.pressed.emit()
		assert(Progress.coins() == 500 - 500 * i and Progress.lives() == 4 + i)
		assert(int(menu.coins_label.text) >= 0)
	for i in 170:
		await process_frame
	assert(menu.coins_label.text == "0")
	reload_profile()
	assert(Progress.claim_daily().is_empty() and Progress.lives() == 5)
	print("PASS calendar UI, double tap, life purchases, coin animation")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 15:
		OS.delay_msec(15)
		await process_frame
	quit()
