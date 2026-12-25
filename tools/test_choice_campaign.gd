extends "res://tools/test_pilot_menu.gd"

const Choice = preload("res://scripts/choice_trials.gd")


func run() -> void:
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	for id in [3, 2, 0]:
		var card: Dictionary = Choice.CARDS[id]
		var expected := Choice.board(id)
		for slot in 4:
			Game.level_index = card.number - 1
			Progress.write("campaign_layout_%d" % Game.level_index, slot)
			change_scene_to_file("res://scenes/game.tscn")
			await scene_changed
			var game := current_scene as Game
			assert(game.level.index == card.number - 1)
			assert(game.level.cells == expected.cells)
			assert(game.level.plates == expected.plates)
			check_game(card, slot)
	print("PASS choice campaign")
	quit()
