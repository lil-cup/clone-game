extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")

func _initialize() -> void:
	Progress.test_config = ConfigFile.new()
	var builder := Builder.new()
	var maps := Packs.new(sample)
	var checked := 0
	for number in [1, 3, 4, 8, 14, 17, 24, 29, 40, 55, 60, 80]:
		var level := maps.open(number)
		var layouts := builder.build(level)
		assert(layouts.size() == (1 if number <= 3 else 4), str(number))
		var seen := {}
		for entry in layouts:
			var columns: Array[Array] = []
			columns.assign(entry.columns)
			assert(columns.size() == level.column_count and not seen.has(str(columns)))
			seen[str(columns)] = true
			check_queue(level, columns)
			assert(builder.solved(level, columns, entry.proof))
			checked += 1
		level.campaign_layouts = layouts
		var first := level.attempt_columns()
		assert(first == layouts[0].columns)
		var second := level.attempt_columns()
		assert(second == layouts[1].columns if number > 3 else second[0] == first[1])
		first[0].clear()
		assert(not layouts[0].columns[0].is_empty())
	print("PASS проверено раскладок ", checked)
	quit()

func sample(first: int) -> Dictionary:
	var maps := {}
	var rows := []
	for y in 20:
		var row := ""
		for x in 20:
			row += "YBGR"[((x >> 2) + (y >> 2)) % 4]
		rows.append(row)
	for n in range(first, first + 40):
		maps[n] = {"name": "Проверка", "map": rows, "columns": 3 + n % 3}
	return maps

func check_queue(level: Level, columns: Array[Array]) -> void:
	var number := level.index + 1
	var hidden := 0
	var largest := 0
	var ammo := {}
	for col in columns:
		assert(not col.is_empty() and not col[0].hide)
		for panda in col:
			assert(panda.ammo >= level.settings.min_ammo)
			ammo[panda.color] = ammo.get(panda.color, 0) + panda.ammo
			if panda.hide:
				hidden += 1
				assert(not panda.has("pair"))
			largest = maxi(largest, panda.get("group_size", 1))
	for color in Level.COLORS:
		assert(level.cells.count(color) == ammo.get(color, 0))
	if number < 8 or number == 40:
		assert(hidden == 0)
	if number == 8:
		assert(hidden > 0)
	if number < 14 or number == 40:
		assert(largest == 1)
	if number == 14:
		assert(largest == 2)
	if number < 55:
		assert(largest < 3)
	if number == 55:
		assert(largest == 3)
