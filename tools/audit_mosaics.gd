extends SceneTree

const Art = preload("res://tools/mosaics.gd")


func _initialize() -> void:
	var packs := Art.Packs.new()
	var image := Image.create(1000,800,false,Image.FORMAT_RGB8)
	image.fill(Color("383958"))
	print("level,name,limit,old_share,share,old_patch,patch,old_visible,visible,min_count,colors,blocks")
	for i in 80:
		var n := i+1
		var level := packs.open(n)
		var old := Art.measure(Art.source(n))
		var rows := Art.compose(n)
		var data := Art.measure(rows)
		var unit: float = 100.0/data.blocks
		print("%d,%s,%d,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d" % [
			n,Art.title(n),Art.limit(n),old.dominant*100.0/old.blocks,data.dominant*unit,
			old.largest*100.0/old.blocks,data.largest*unit,old.visible.size(),data.visible.size(),
			data.counts.values().min(),data.counts.size(),data.blocks])
		level.fill_map(rows)
		var scale := floori(96.0/level.size)
		var offset := (100-level.size*scale)/2
		for j in level.cells.size():
			if level.cells[j]:
				var x := i%10*100+offset+j%level.size*scale
				var y := i/10*100+offset+j/level.size*scale
				image.fill_rect(Rect2i(x,y,scale,scale),Level.COLORS[level.cells[j]])
	if "--preview" in OS.get_cmdline_user_args():
		image.save_png("/tmp/mosaics.png")
	quit()
