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
			24, 26, 36, 41, 43, 46, 51, 56, 58, 60, 61, 81, 83, 86, 88, 92, 96, 101, 104, 111, 113, 119, 121, 125, 127, 132, 138, 139, 143, 145, 154, 159, 163, 165, 173, 176, 179, 189, 196, 199:
				expected = 1
			29, 33, 38, 66, 73, 75, 77, 94, 109, 117, 122, 136, 148, 150, 161, 166, 185, 187, 194:
				expected = 2
		Progress.complete(index)
		assert(Progress.coins() == 137 + 40 * (index + 1))
		assert(Progress.crystals() == before + expected, str(index + 1))
		var saved := Progress.test_config.encode_to_text()
		Progress.test_config = ConfigFile.new()
		assert(Progress.test_config.parse(saved) == OK)
		Progress.complete(index)
		assert(Progress.test_config.encode_to_text() == saved)
	assert(Progress.crystals() == 85)
	assert(Progress.take_coins_to_show() == 8000)
	assert(Progress.take_coins_to_show() == 0)
	Progress.complete(200)
	assert(Progress.completed() == 200)
	Progress.reset()
	for index in 200:
		Progress.complete(index)
	assert(Progress.completed() == 200 and Progress.coins() == 8137 and Progress.crystals() == 85)
	print("PASS награды, сохранение, повтор и сброс")
	quit()
