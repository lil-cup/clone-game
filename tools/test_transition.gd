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
	var cached: WeakRef = weakref(current_scene.background.illustration)
	var duplicate_bg := Wallpaper.new()
	duplicate_bg.apply(Wallpaper.DEFAULT)
	assert(cached.get_ref() == duplicate_bg.illustration)
	duplicate_bg.free()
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
	var game := current_scene as Game
	var layers := 0
	for child in game.get_children():
		if child is MultiMeshInstance3D and child.multimesh.mesh in Game.slot_meshes():
			layers += 1
			var rim: bool = child.material_override == game.reserve_rim
			assert(child.multimesh.instance_count == Level.SLOTS)
			assert(is_equal_approx(child.scale.y, 0.09 if rim else 0.08))
			assert(is_equal_approx(child.position.y, 0.0 if rim else 0.08))
			# В headless у MultiMesh нет GPU-буфера, чтение всегда даёт единичную матрицу.
			if DisplayServer.get_name() == "headless":
				continue
			for i in Level.SLOTS:
				var pose: Transform3D = child.transform * child.multimesh.get_instance_transform(i)
				var expected := game.slot_position(i) + Vector3.UP * (0.0 if rim else 0.08)
				assert(pose.origin.is_equal_approx(expected))
				assert(is_equal_approx(pose.basis.y.y, 0.09 if rim else 0.08))
	assert(layers == 2)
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
