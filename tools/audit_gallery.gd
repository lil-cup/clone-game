extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Art = preload("res://tools/mosaics.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(320,568)
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip",1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = 0
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	game.set_process(false)
	game.fit_camera()
	var view := root.get_visible_rect().size
	var pitch := Game.FIELD / game.camera.size * sin(deg_to_rad(Game.CAMERA_TILT))
	# The expanded viewport rounds its logical dimensions to whole pixels.
	assert(absf(view.aspect()-320.0/568.0) < 0.001)
	var sheet := Image.create(1280,1600,false,Image.FORMAT_RGB8)
	sheet.fill(Game.FIELD_BACKGROUND)
	print("level,title,theme,width,height,blocks,colors,share,patch,visible,cell_px_320")
	for i in 80:
		var entry := Gallery.card(i+1)
		var d := Art.measure(entry.map)
		var level := Level.new()
		level.fill_map(entry.map)
		assert(320.0*pitch/level.size >= 4.5)
		game.grid.build_level(level,Game.FIELD)
		assert(game.grid.blocks.size() == d.blocks)
		print("%d,%s,%s,%d,%d,%d,%d,%.2f,%.2f,%d,%.2f" % [
			i+1,entry.name,entry.theme,entry.map[0].length(),entry.map.size(),
			d.blocks,d.counts.size(),100.0*d.dominant/d.blocks,100.0*d.largest/d.blocks,
			d.visible.size(),320.0*pitch/level.size])
		var scale := floori(156.0/level.size)
		var margin := (160-level.size*scale)/2
		for pos in game.grid.blocks:
			var color := game.grid.block_tint(pos,level.get_cell(pos.x,pos.y))
			var origin: Vector2i = Vector2i(i%8*160,i/8*160) + Vector2i.ONE*margin + pos*scale
			sheet.fill_rect(Rect2i(origin,Vector2i.ONE*(scale-1)),color)
	sheet.save_png("/tmp/gallery.png")
	root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()
