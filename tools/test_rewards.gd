extends SceneTree

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("coins", 137)
	Progress.write("crystals", 7)
	Progress.complete(1)
	assert(Progress.coins() == 137)
	for index in Level.count():
		var before := Progress.crystals()
		var expected := 0
		match index + 1:
			24, 28, 33, 38, 40, 44, 49, 53, 59, 60, 63, 68, 73, 79, 80:
				expected = 1
			29, 36, 45, 54, 64, 69, 75:
				expected = 2
		Progress.complete(index)
		assert(Progress.coins() == 137 + 40 * (index + 1))
		assert(Progress.crystals() == before + expected, str(index + 1))
		var saved := Progress.test_config.encode_to_text()
		Progress.test_config = ConfigFile.new()
		assert(Progress.test_config.parse(saved) == OK)
		Progress.complete(index)
		assert(Progress.test_config.encode_to_text() == saved)
	assert(Progress.crystals() == 36)
	assert(Progress.take_coins_to_show() == 3200)
	assert(Progress.take_coins_to_show() == 0)
	Progress.complete(80)
	assert(Progress.completed() == 80)
	Progress.reset()
	for index in 80:
		Progress.complete(index)
	assert(Progress.completed() == 80 and Progress.coins() == 3337 and Progress.crystals() == 36)
	print("PASS награды, сохранение, повтор и сброс")
	quit()
