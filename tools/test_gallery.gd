extends SceneTree

const Gallery = preload("res://tools/gallery.gd")
const Art = preload("res://tools/mosaics.gd")


func _initialize() -> void:
	var titles := {}
	var last := ""
	var streak := 0
	var failures := 0
	for n in range(1,81):
		var entry := Gallery.card(n)
		var data := Art.measure(entry.map)
		assert(Art.Packs.valid(entry))
		assert(not entry.theme.is_empty())
		if n not in Gallery.SCENES:
			assert(data.visible.size() >= Art.measure(Art.compose(n)).visible.size())
		assert(not titles.has(entry.name))
		titles[entry.name] = true
		var limits := [180,850,2,7] if n <= 20 else ([300,1100,4,8] if n <= 50 else [350,1250,5,9])
		var ok: bool = data.blocks >= limits[0] and data.blocks <= limits[1]
		ok = ok and data.counts.size() >= limits[2] and data.counts.size() <= limits[3]
		ok = ok and data.dominant*100 <= Art.limit(n)*data.blocks and data.visible.size() >= 2
		ok = ok and data.counts.values().min() >= Level.MIN_AMMO
		streak = streak+1 if entry.theme == last else 1
		last = entry.theme
		if not ok or streak > 2:
			print(n," ",entry.name," ",data.blocks," ",data.counts," ",data.visible.size()," ",streak)
			failures += 1
	assert(failures == 0)
	print("PASS gallery")
	quit()
