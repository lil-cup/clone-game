extends SceneTree

var game: Game
var team: Array[Shooter] = []


func _initialize() -> void:
	run.call_deferred()


func load_case(size: int, finale := false) -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip",1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	var board := Level.new()
	board.index = 32
	board.name = "Тест связки"
	board.column_count = size
	var rows := []
	for y in 12:
		rows.append("RRYYYYYYYYRR" if y >= 2 and y < 10 else "RRRRRRRRRRRR")
	board.fill_map(["YYYYYYYYYY","YYYYYYYYYY","YYYYYYYYYY","YYYYYYYYYY","YYYYYYYYYY"] if finale else rows)
	board.cache_lane_fronts()
	var columns := []
	for i in size:
		var col := []
		if i == 0:
			col.append({"color":"R","ammo":10,"hide":false})
		var ammo := 64/(size-1) + int(i > 0 and i <= 64%(size-1))
		col.append({"color":"R" if i == 0 else "Y","ammo":10 if i == 0 else ammo,
			"hide":false,"pair":0,"link_order":i,"group_size":size})
		col.append({"color":"R","ammo":60/size,"hide":false})
		if finale:
			col = [{"color":"Y","ammo":10,"hide":false,"pair":0,"link_order":i,"group_size":size}]
		columns.append(col)
	board.campaign_layouts = [{"columns":columns}]
	Game.level_index = board.index
	Game.prepared_level = board
	var previous: WeakRef = weakref(game) if game else null
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	assert(previous == null or previous.get_ref() == null)
	game = current_scene
	team.clear()
	for col in game.columns:
		for s in col:
			if s.linked.size():
				team.append(s)
	assert(team.size() == size and game.links.size() == size-1)


func lap(size: int) -> bool:
	await load_case(size)
	game.send_to_belt(team[1])
	assert(game.on_belt_count() == 0)
	game.send_to_belt(game.columns[0][0])
	if size == 5:
		game.send_to_belt(team[2])
		assert(game.on_belt_count() == 1)
	for frame in 600:
		await process_frame
		if game.on_belt_count() == 0 and frame > 25:
			break
	for s in team:
		assert(s.position.is_equal_approx(game.column_position(s.column,0)))
	game.send_to_belt(team[(size-1)/2])
	assert(game.pending == team)
	var sides := {}
	for frame in 700:
		await process_frame
		for s in game.belt:
			assert(s.position.is_equal_approx(game.conveyor.rider_position(s.distance)))
			sides[game.conveyor.side_at(s.distance)] = true
		for link in game.links:
			var a: Shooter = link.a
			var b: Shooter = link.b
			if game.belt.has(a) and game.belt.has(b):
				var mid := game.conveyor.rider_position((a.distance + b.distance) / 2.0)
				var joint: Vector3 = link.joints.poses[Game.LINK_SEGMENTS/2-1].origin
				assert(Vector2(mid.x, mid.z).distance_to(Vector2(joint.x, joint.z)) < 0.001)
		if team.all(func(s): return s.state == Shooter.State.IN_SLOT):
			break
	assert(sides.size() == 4 and team[0].ammo == 0)
	assert(game.belt_limit == 5 and not game.finished)
	for i in size:
		assert(team[i].slot == i and team[i].position.is_equal_approx(game.slot_position(i)))
	game.send_to_belt(team.back())
	var reversed := team.duplicate()
	reversed.reverse()
	assert(game.pending == reversed and game.slots.count(null) == 5)
	return true


func boosters() -> bool:
	await load_case(5)
	game.booster_bar.use("shuffle")
	for i in 5:
		assert(game.columns[i][int(i == 0)] == team[i])
	var charges := Progress.boosters("pick")
	game.booster_bar.use("pick")
	game.belt_limit = 4
	game.pick_any(team[0])
	assert(game.picking and game.pending.is_empty() and Progress.boosters("pick") == charges)
	game.belt_limit = 5
	game.pick_any(team[0])
	assert(game.pending == team and game.links.size() == 4)
	assert(not game.picking and Progress.boosters("pick") == charges-1)
	return true


func finale_without_boosters() -> bool:
	await load_case(5, true)
	game.send_to_belt(team[2])
	for frame in 900:
		await process_frame
		if game.board_cleared:
			break
	assert(game.board_cleared and game.links.is_empty() and game.on_belt_count() == 0)
	assert(game.belt_limit == 5 and game.slots.count(null) == 5)
	return true


func vanish_during_landing() -> void:
	await load_case(3)
	var rider := Shooter.new()
	game.add_child(rider)
	rider.setup("R", 0)
	game.finish_lap(rider)
	var landing := rider.landing
	assert(landing.is_valid() and rider.slot == 0)
	game.vanish(rider)
	assert(not landing.is_valid() and game.slots.count(null) == 5)
	await create_timer(Game.MOVE_TIME + 0.1).timeout
	assert(not is_instance_valid(rider))


func run() -> void:
	await vanish_during_landing()
	for size in [5,4,3,2]:
		if not await lap(size):
			quit(1)
			return
	if not await boosters() or not await finale_without_boosters():
		quit(1)
		return
	print("PASS group motion")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
