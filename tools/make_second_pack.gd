extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Schedule = preload("res://tools/schedule.gd")


const DEVICES := {
	43: {"durability": {Vector2i(0, 19): 2, Vector2i(0, 13): 3}},
	45: {"keys": {Vector2i(0, 18): "Y"}},
	46: {"durability": {Vector2i(0, 17): 2, Vector2i(0, 23): 3}},
	48: {"durability": {Vector2i(1, 17): 2, Vector2i(1, 23): 3}},
	49: {"keys": {Vector2i(0, 14): "Y"}},
	51: {"durability": {Vector2i(0, 19): 2, Vector2i(0, 13): 3}},
	53: {"keys": {Vector2i(6, 22): "Y"}},
	54: {"durability": {Vector2i(1, 19): 2, Vector2i(1, 13): 3}},
	55: {"gates": {Rect2i(1, 16, 4, 1): 3}},
	56: {"durability": {Vector2i(0, 19): 2, Vector2i(0, 25): 3}},
	58: {"gates": {Rect2i(3, 19, 1, 4): 5}},
	60: {"durability": {Vector2i(0, 19): 2, Vector2i(0, 13): 3}},
	63: {"keys": {Vector2i(0, 22): "Y"}},
	64: {"gates": {Rect2i(1, 17, 1, 4): 5}},
	66: {"durability": {Vector2i(0, 20): 2, Vector2i(0, 26): 3}},
	68: {"gates": {Rect2i(1, 20, 1, 4): 5}},
	69: {"durability": {Vector2i(0, 19): 2, Vector2i(0, 25): 3}},
	70: {"generators": {Vector2i(1, 17): 3}},
	71: {"keys": {Vector2i(1, 16): "Y"}},
	72: {"generators": {Vector2i(0, 17): 6}},
	73: {"durability": {Vector2i(1, 20): 2, Vector2i(1, 26): 3}},
	75: {"gates": {Rect2i(2, 22, 1, 4): 5}},
	77: {"generators": {Vector2i(0, 20): 6}},
	79: {"generators": {Vector2i(0, 18): 6}},
	80: {"gates": {Rect2i(0, 22, 1, 4): 5}},
}


func _initialize() -> void:
	var plan := Schedule.generate()
	var file := FileAccess.open("res://campaign/pack_0041.gd.tmp", FileAccess.WRITE)
	file.store_string("extends RefCounted\n\nconst MAPS := {\n")
	for n in range(41, 81):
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
	assert(DirAccess.rename_absolute("res://campaign/pack_0041.gd.tmp", "res://campaign/pack_0041.gd") == OK)
	quit()
