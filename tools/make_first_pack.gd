extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Schedule = preload("res://tools/schedule.gd")


const DEVICES := {
	30: {"plates": {Rect2i(0, 18, 3, 3): 1, Rect2i(3, 21, 3, 3): 1, Rect2i(18, 33, 3, 3): 1, Rect2i(30, 6, 3, 3): 1, Rect2i(18, 9, 3, 3): 1}},
	32: {"plates": {Rect2i(3, 17, 3, 1): 1, Rect2i(9, 28, 3, 1): 1}},
	34: {"plates": {Rect2i(0, 20, 3, 1): 1, Rect2i(19, 14, 1, 3): 1}},
	36: {"plates": {Rect2i(0, 30, 2, 2): 2, Rect2i(30, 28, 2, 2): 2, Rect2i(30, 18, 2, 2): 2}},
	38: {"plates": {Rect2i(7, 21, 3, 1): 2, Rect2i(20, 18, 3, 1): 2, Rect2i(23, 15, 1, 3): 2}},
	40: {"vaults": {Rect2i(6, 20, 2, 2): "Y"}},
}


func _initialize() -> void:
	var plan := Schedule.generate()
	var file := FileAccess.open("res://campaign/pack_0001.gd.tmp", FileAccess.WRITE)
	file.store_string("extends RefCounted\n\nconst MAPS := {\n")
	for n in range(1, 41):
		var card := Gallery.card(n)
		var extra := ""
		for field in DEVICES.get(n, {}):
			var entries := []
			for pos in DEVICES[n][field]:
				var kind := "Rect2i" if pos is Rect2i else "Vector2i"
				var coords := "(%d, %d, %d, %d)" % [pos.position.x,pos.position.y,pos.size.x,pos.size.y] if pos is Rect2i else str(pos)
				entries.append(kind + coords + ": " + JSON.stringify(DEVICES[n][field][pos]))
			extra += ', "' + field + '": {' + ", ".join(entries) + "}"
		file.store_string("\t%d: {\"name\": %s, \"columns\": %d%s, \"map\": [\n" % [n, JSON.stringify(card.name), plan[n-1].columns, extra])
		for row in card.map:
			file.store_string("\t\t\"%s\",\n" % row)
		file.store_string("\t]},\n")
	file.store_string("}\n")
	file.close()
	assert(DirAccess.rename_absolute("res://campaign/pack_0001.gd.tmp", "res://campaign/pack_0001.gd") == OK)
	quit()
