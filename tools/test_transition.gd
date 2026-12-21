extends SceneTree

const Wallpaper := preload("res://scripts/wallpaper.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	for frame in 6:
		await process_frame
	assert(current_scene.background.illustration_path.contains("/winter"))
	Progress.write(Wallpaper.KEY, Wallpaper.CLASSIC)
	var player := root.get_node("Soundtrack") as AudioStreamPlayer
	assert(player.playing and player.stream.resource_path.ends_with("panda_detective.mp3"))
	assert(Conveyor.strips.size() == 3 and is_instance_valid(UI.click_player))
	assert(UI.click_player.get_parent() == root and UI.click_player.is_inside_tree())
	assert(Game.prepared_level.index == 0)
	assert(Progress.read("campaign_layout_0") == 0)
	current_scene.start(0)
	await scene_changed
	assert(player.playing and player.stream.resource_path.ends_with("briar_fox.ogg"))
	assert(Progress.read("campaign_layout_0") == 1)
	await create_timer(0.25).timeout
	var at := player.get_playback_position()
	assert(at > 0.0)
	current_scene.restart()
	await scene_changed
	assert(player.get_playback_position() >= at)
	current_scene.go_to_menu()
	await scene_changed
	await process_frame
	assert(player.playing and player.stream.resource_path.ends_with("panda_detective.mp3"))
	assert(current_scene.wallpaper == Wallpaper.CLASSIC)
	change_scene_to_file("res://scenes/shop.tscn")
	await scene_changed
	assert(player.playing and player.stream.resource_path.ends_with("pocket_parade.mp3"))
	player.stop()
	await create_timer(0.15).timeout
	print("PASS transition")
	quit()
