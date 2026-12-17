extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Schedule = preload("res://tools/schedule.gd")


func _initialize() -> void:
	var plan := Schedule.generate()
	var file := FileAccess.open("res://campaign/pack_0001.gd.tmp", FileAccess.WRITE)
	file.store_string("extends RefCounted\n\nconst MAPS := {\n")
	for n in range(1, 41):
		var card := Gallery.card(n)
		var extra := ""
		# Координаты после центрирования. На сапфире защищаем доступные с края блоки.
		var spots := {30:[Vector2i(0,20),Vector2i(3,23),Vector2i(18,35),Vector2i(32,8),Vector2i(20,9)],
			32:[Vector2i(3,17),Vector2i(9,28)],34:[Vector2i(1, 20),Vector2i(20, 14)],
			36:[Vector2i(0,31),Vector2i(31,29),Vector2i(31,19)],38:[Vector2i(7, 21),Vector2i(22, 18),Vector2i(23, 17)]}
		if spots.has(n):
			var entries := []
			for cell in spots[n]:
				entries.append("Vector2i%s: %d" % [cell, 3 if n >= 36 else 2])
			extra = ", \"durability\": {" + ", ".join(entries) + "}"
		if n == 40:
			extra = ", \"keys\": {Vector2i(1, 16): \"Y\"}"
		file.store_string("\t%d: {\"name\": %s, \"columns\": %d%s, \"map\": [\n" % [n, JSON.stringify(card.name), plan[n-1].columns, extra])
		for row in card.map:
			file.store_string("\t\t\"%s\",\n" % row)
		file.store_string("\t]},\n")
	file.store_string("}\n")
	file.close()
	assert(DirAccess.rename_absolute("res://campaign/pack_0001.gd.tmp", "res://campaign/pack_0001.gd") == OK)
	quit()
