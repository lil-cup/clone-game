extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Schedule = preload("res://tools/schedule.gd")


const DEVICES := {
	43: {"plates": {Rect2i(0, 18, 3, 3): 1, Rect2i(0, 13, 3, 3): 2}},
	45: {"vaults": {Rect2i(1, 17, 2, 2): "Y"}},
	46: {"plates": {Rect2i(0, 16, 3, 3): 1, Rect2i(0, 22, 3, 3): 2}},
	48: {"plates": {Rect2i(2, 16, 3, 1): 1, Rect2i(2, 20, 3, 1): 2}},
	49: {"vaults": {Rect2i(1, 13, 2, 2): "Y"}},
	51: {"plates": {Rect2i(0, 16, 3, 3): 1, Rect2i(0, 12, 1, 3): 2}},
	53: {"vaults": {Rect2i(5, 27, 2, 2): "Y"}},
	54: {"plates": {Rect2i(3, 15, 3, 3): 1, Rect2i(2, 11, 1, 3): 2}},
	55: {"barriers": [{"side": "bottom", "offset": 9, "length": 5, "reverse": true, "key": "B"}]},
	56: {"plates": {Rect2i(0, 18, 3, 3): 1, Rect2i(0, 24, 3, 3): 2}},
	58: {"barriers": [{"side": "right", "offset": 17, "length": 4, "reverse": true, "key": "M"}]},
	60: {"plates": {Rect2i(0, 18, 3, 3): 1, Rect2i(0, 12, 3, 3): 11}},
	63: {"vaults": {Rect2i(2, 21, 2, 2): "Y"}},
	64: {"barriers": [{"side": "left", "offset": 18, "length": 7, "reverse": true, "key": "N"}]},
	66: {"plates": {Rect2i(0, 18, 1, 3): 1, Rect2i(0, 21, 3, 1): 2}},
	68: {"barriers": [{"side": "top", "offset": 8, "length": 8, "reverse": false, "key": "N"}]},
	69: {"plates": {Rect2i(0, 18, 1, 3): 1, Rect2i(0, 24, 3, 3): 2}},
	70: {"block_pipes": [[1,17,4,"B"]]},
	71: {"vaults": {Rect2i(3, 15, 2, 2): "Y"}},
	72: {"block_pipes": [[1,4,4,"B"]]},
	73: {"plates": {Rect2i(1, 19, 3, 3): 1, Rect2i(1, 25, 3, 3): 2}},
	75: {"barriers": [{"side": "left", "offset": 5, "length": 24, "reverse": false, "key": "O"}, {"side": "right", "offset": 13, "length": 10, "reverse": true, "key": "B"}]},
	77: {"block_pipes": [[0,19,6,"V"],[29,27,4,"P"]]},
	79: {"block_pipes": [[0,17,4,"V"],[26,17,4,"V"]]},
	80: {"barriers": [{"side": "bottom", "offset": 13, "length": 8, "reverse": false, "key": "N"}]},
}


func _initialize() -> void:
	var plan := Schedule.generate()
	var file := FileAccess.open("res://campaign/pack_0041.gd.tmp", FileAccess.WRITE)
	file.store_string("extends RefCounted\n\nconst MAPS := {\n")
	for n in range(41, 81):
		var card := Gallery.card(n)
		var extra := ""
		for field in DEVICES.get(n, {}):
			if DEVICES[n][field] is Array:
				extra += ', "' + field + '": ' + JSON.stringify(DEVICES[n][field])
				continue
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
