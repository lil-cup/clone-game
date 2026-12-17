extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
var reads := []

func read_pack(first: int) -> Dictionary:
	reads.append(first)
	if first == 1:
		return {1: {"name": "Полоса", "map": ["Y.W"]}, 40: {"name": "Столб", "map": ["R", ".", "G"]}}
	return {41: {"name": "Квадрат", "map": ["PP", "PP"], "columns": 5}}

func _init() -> void:
	var packs := Packs.new(read_pack)
	assert(packs.open(0) == null and packs.open(141) == null and reads.is_empty())
	var a := packs.open(1)
	assert(a.size == 3 and a.blocks_left() == 2 and a.get_cell(0, 1) == "Y")
	a.remove(Vector2i(0, 1))
	assert(packs.open(1).blocks_left() == 2)
	var b := packs.open(40)
	assert(b.index == 39 and b.get_cell(1, 2) == "G" and b.get_cell(1, 0) == "R")
	assert(reads == [1])
	assert(packs.open(41).column_count == 5 and reads == [1, 41])
	assert(packs.open(42) == null)
	assert(packs.open(1).name == "Полоса" and reads == [1, 41, 1])
	for rows in [[], [".."], ["X"], ["GG", "G"], [1], [""]]:
		assert(not Packs.valid({"name": "Тест", "map": rows}))
	assert(not Packs.valid({"name": "Тест", "map": ["G"], "columns": 6}))
	print("PASS пакеты, границы, прямоугольники, независимость попыток")
	quit()
