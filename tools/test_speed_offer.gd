extends SceneTree

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func load_screen(path: String) -> Node:
	change_scene_to_file("res://scenes/%s.tscn" % path)
	await scene_changed
	for i in 12:
		await process_frame
	return current_scene


func reload_profile() -> void:
	var saved := Progress.test_config.encode_to_text()
	Progress.test_config = ConfigFile.new()
	assert(Progress.test_config.parse(saved) == OK)


func run() -> void:
	root.size = Vector2i(320, 568)
	Progress.write("campaign_completed", 13)
	Progress.write("belt_speed_mode", 2)
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var menu = await load_screen("menu")
	assert(menu.get_node("SpeedBoostButton").disabled)
	assert(not Progress.start_speed_trial() and not Progress.speed_boost_enabled())
	Game.level_index = 13
	var game = await load_screen("game")
	game.toggle_speed()
	assert(game.booster_bar.speed_button == null and not game.speed_boost_active)
	Progress.complete(13)
	menu = await load_screen("menu")
	assert(menu.settings_panel.visible and menu.settings_title.text == "Скорость ×2")
	var offer = menu.settings_buttons.get_node("SpeedOffer")
	assert(offer.primary.text == "Попробовать бесплатно")
	assert(root.get_visible_rect().encloses(menu.settings_card.get_global_rect()))
	offer.get_node("Back").pressed.emit()
	assert(not menu.settings_panel.visible and not Progress.can_use_speed_boost())
	menu = await load_screen("menu")
	assert(not menu.settings_panel.visible)
	menu.get_node("SpeedBoostButton").pressed.emit()
	offer = menu.settings_buttons.get_node("SpeedOffer")
	var start := Progress.now()
	offer.primary.pressed.emit()
	offer.primary.pressed.emit()
	var deadline := Progress.read("speed_trial_until")
	assert(deadline >= start + 1800 and deadline <= Progress.now() + 1800)
	assert(Progress.speed_boost_enabled() and not Progress.has_speed_boost())
	assert(not Progress.start_speed_trial() and not Progress.buy_speed_boost())
	reload_profile()
	menu = await load_screen("menu")
	assert(menu.speed_badge.visible and ":" in menu.speed_caption.text)
	menu.show_speed_offer()
	offer = menu.settings_buttons.get_node("SpeedOffer")
	offer.primary.pressed.emit()
	assert(not Progress.speed_boost_enabled())
	offer.primary.pressed.emit()
	assert(Progress.speed_boost_enabled() and Progress.read("speed_trial_until") == deadline)
	Game.level_index = 9
	game = await load_screen("game")
	assert(game.speed_boost_active and game.belt_speed == Game.SPEED * 2)
	# Имитируем возврат из фона после окончания пробы.
	Progress.write("speed_trial_until", Progress.now() - 3)
	game.speed_trial_end = Progress.read("speed_trial_until")
	await process_frame
	await process_frame
	assert(not game.speed_boost_active and not Progress.can_use_speed_boost())
	assert(game.target_belt_speed() == Game.SPEED and not paused)
	Progress.reset()
	reload_profile()
	assert(not Progress.start_speed_trial())
	Progress.write("campaign_completed", 14)
	Progress.write("crystals", 199)
	game = await load_screen("game")
	game.booster_bar.speed_button.pressed.emit()
	assert(paused)
	offer = game.result_buttons.get_node("SpeedOffer")
	assert("200" in offer.primary.accessibility_name)
	offer.primary.pressed.emit()
	assert(Progress.crystals() == 199 and not Progress.has_speed_boost())
	offer.get_node("Back").pressed.emit()
	assert(not paused and not game.speed_boost_active)
	Progress.write("crystals", 200)
	game = await load_screen("game")
	game.booster_bar.speed_button.pressed.emit()
	offer = game.result_buttons.get_node("SpeedOffer")
	offer.primary.pressed.emit()
	offer.primary.pressed.emit()
	assert(not paused and game.speed_boost_active and Progress.has_speed_boost())
	assert(game.coins_counter.find_child("CrystalAmount", true, false).text == "0")
	Progress.write("crystals", 500)
	reload_profile()
	assert(not Progress.buy_speed_boost() and Progress.crystals() == 500)
	menu = await load_screen("menu")
	assert(not menu.speed_badge.visible and Progress.speed_boost_enabled())
	Progress.write("speed_boost", 0)
	menu = await load_screen("menu")
	menu.show_speed_offer()
	offer = menu.settings_buttons.get_node("SpeedOffer")
	offer.primary.pressed.emit()
	assert(Progress.has_speed_boost() and Progress.crystals() == 300)
	assert(menu.coins_panel.find_child("CrystalAmount", true, false).text == "300")
	print("PASS ×2 на №15, отказ, 30 минут, перезапуск, истечение в раунде, 199/200, однократная покупка из игры и меню")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
