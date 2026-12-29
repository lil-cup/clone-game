extends "res://tools/test_first_pack.gd"


func run() -> void:
	var numbers := [55, 58, 64, 68, 70, 72, 75, 77, 79, 80, 84, 87, 92, 93, 96, 97]
	await check_maps(numbers, 64, [55, 70])
