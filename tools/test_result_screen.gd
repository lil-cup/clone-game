extends SceneTree

const Wallpaper := preload("res://scripts/wallpaper.gd")


func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	run.call_deferred()


func check_warmup(number: int, timed: bool) -> void:
	var sample := ResultScreen.TextWarmup.new(number, timed)
	root.add_child(sample)
	var seen := {}
	for frame in 240:
		await process_frame
		if not is_instance_valid(sample):
			break
		assert(sample.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(not root.get_visible_rect().intersects(sample.get_global_rect()))
		seen[sample.text] = true
	assert(not is_instance_valid(sample))
	assert(seen.has("Уровень %d" % number))
	assert(seen.has("ЗАПАС ЗАПОЛНЕН") and seen.has("ВРЕМЯ ВЫШЛО") == timed)
	assert(seen.has("Все уровни") == (number == Level.count()))
	assert(seen.has("Забрать") and seen.has("Заново"))


func run() -> void:
	await check_warmup(135, false)
	await check_warmup(Level.count(), true)
	# Фоны упакованы без повторного сжатия, включая широкие версии.
	var background := Wallpaper.new()
	root.add_child(background)
	for id in range(1, Wallpaper.CLASSIC):
		for dims in [Vector2(390, 844), Vector2(844, 390)]:
			background.size = dims
			background.apply(id)
			assert(background.illustration != null)
			assert(background.illustration_path.ends_with("-wide.webp") == (dims.x > dims.y))
			assert(background.illustration.get_width() > 0)
	background.free()
	assert(UI.read_webp("res://assets/daily_rewards_banner.webp") != null)

	for size_px in [Vector2i(320, 568), Vector2i(405, 820)]:
		root.size = size_px
		for won in [true, false]:
			var screen := ResultScreen.win("Уровень 24", "пройден!", 40, 3, noop) if won else ResultScreen.fail("Уровень 135", noop, noop, "Запас заполнен")
			root.add_child(screen)
			assert(screen.content.modulate.a == 1.0 and screen.content.scale.x < 1.0)
			assert(screen.button.scale.x < 0.01, str(screen.button.scale))
			await create_timer(0.23).timeout
			assert(screen.button.scale.x > 0.5)
			await create_timer(0.22).timeout
			assert(screen.content.scale == Vector2.ONE and screen.button.scale == Vector2.ONE)
			assert(screen.badge.scale == Vector2.ONE and screen.prize.scale == Vector2.ONE)
			assert(root.get_visible_rect().encloses(screen.button.get_global_rect()))
			if won:
				assert(screen.gem_reward.scale == Vector2.ONE and screen.amount.scale == Vector2.ONE)
				assert(not screen.amount.get_rect().intersects(screen.gem_reward.get_rect()))
			else:
				assert(screen.heart_halves.size() == 2)
				assert(screen.heart_halves[0].position.x > screen.heart_halves[1].position.x)
			screen.queue_free()
			await process_frame
	print("PASS фоны, баннер и окна победы и поражения")
	quit()


func noop() -> void:
	pass
