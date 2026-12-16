extends SceneTree

const Art = preload("res://tools/mosaics.gd")


func _initialize() -> void:
	var sample := Art.measure(["R.R",".Y.","R.R"])
	assert(sample.blocks == 5 and sample.largest == 1 and sample.dominant == 4)
	assert(sample.edge.size() == 5)
	var enclosed := Art.measure(["RRR","RYR","RRR"])
	assert(enclosed.largest == 8 and enclosed.edge.size() == 8)
	assert(enclosed.visible.keys() == ["R"])
	assert(Art.measure(["WW","WW"]).edge.size() == 4)
	var titles := {}
	for n in range(1,81):
		var title := Art.title(n)
		assert(not titles.has(title))
		titles[title] = true
		var original := Art.source(n).duplicate()
		var old := Art.measure(original)
		var rows := Art.compose(n)
		assert(original == Art.source(n))
		assert(Art.Packs.valid({"name":"preview","map":rows}))
		for y in (0 if n in Art.DESIGNS else original.size()):
			for x in original[y].length():
				assert((original[y][x] == ".") == (rows[y][x] == "."))
		var data := Art.measure(rows)
		assert(data.largest * old.blocks <= old.largest * data.blocks)
		assert(data.visible.size() >= maxi(2,old.visible.size()))
		assert(data.counts.values().min() >= Level.MIN_AMMO)
		assert(data.dominant * 100 <= Art.limit(n) * data.blocks)
	print("PASS mosaic composition")
	quit()
