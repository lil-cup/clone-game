extends RefCounted

const Campaign = preload("res://scripts/campaign.gd")
const PACK_SIZE := 40
const GeneratorBank = preload("res://scripts/generator_bank.gd")

var _reader: Callable
var _first := 0
var _maps := {}
var _queues := {}

func _init(reader: Callable = Callable()) -> void:
	_reader = reader if reader.is_valid() else read_pack


static func read_pack(first: int) -> Dictionary:
	return _read_table("res://campaign/pack_%04d.gd" % first, "MAPS")


static func _read_table(path: String, key: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var pack := load(path) as Script
	if pack == null:
		return {}
	var maps: Variant = pack.get_script_constant_map().get(key)
	return maps if maps is Dictionary else {}


func open(number: int) -> Level:
	var stage := Campaign.describe(number)
	if stage.is_empty():
		return null
	var first := number - (number - 1) % PACK_SIZE
	if _first != first:
		_maps = _reader.call(first)
		_first = first
		_queues = {}
	var data: Variant = _maps.get(number)
	if not valid(data):
		return null
	var level := Level.new()
	level.index = number - 1
	level.name = data.name
	level.column_count = data.get("columns", Level.COLUMNS)
	level.difficulty = Campaign.TIERS[stage.difficulty]
	level.settings = {"min_ammo": Level.MIN_AMMO}
	level.settings.merge(Campaign.PROFILES[stage.difficulty], true)
	level.fill_map(data.map)
	for span in data.get("plates", {}):
		if not level.add_plate(span, data.plates[span]):
			return null
	for span in data.get("vaults", {}):
		if not level.add_vault(span, data.vaults[span]):
			return null
	for cell in data.get("durability", {}):
		if not level.add_cover(cell, data.durability[cell] - 1):
			return null
	for cell in data.get("keys", {}):
		if not level.add_key(cell, data.keys[cell]):
			return null
	for span in data.get("gates", {}):
		if not level.add_gate(span, data.gates[span]):
			return null
	for span in data.get("dispensers", {}):
		if not level.add_dispenser(span, data.dispensers[span]):
			return null
	for span in data.get("glacier", {}):
		if not level.add_glacier(span, data.glacier[span]):
			return null
	for cell in data.get("generators", {}):
		if not level.add_generator(cell, data.generators[cell]):
			return null
	level.wall_section = data.get("wall_section", 0)
	for start in data.get("walls", {}):
		if not level.add_wall(start, data.walls[start]):
			return null
	for box in data.get("egg_boxes", []):
		if not level.add_egg_box(box, data.get("shell_hits", 1)):
			return null
	for cell in data.get("hidden_blocks", []):
		if not level.add_hidden(cell):
			return null
	if data.has("snake") and not level.add_snake(data.snake):
		return null
	if data.has("second_snake") and not level.add_snake(data.second_snake, true):
		return null
	for cell in data.get("ice", {}):
		if not level.add_ice(cell, data.ice[cell]):
			return null
	for origin in data.get("block_pipe", {}):
		if not level.add_block_pipe(origin, data.block_pipe[origin]):
			return null
	if data.has("block_pipes") and not GeneratorBank.new().configure(level,data.block_pipes):
		return null
	if data.has("barriers") and not level.set_barriers(data.barriers):
		return null
	if not level.reachable_geometry():
		return null
	# На крупных картинах увеличиваем заряды, чтобы не удлинять очередь вдвое.
	if level.blocks_left() >= 1000:
		level.settings.caps = [32, 40, 48]
	elif level.blocks_left() >= 650:
		level.settings.caps = [26, 32, 38]
	return level


static func queues_path(first: int) -> String:
	return "res://campaign/queues_%04d.gd" % first


func signature(number: int) -> String:
	var stage := Campaign.describe(number)
	return str([_maps[number], stage, Campaign.PROFILES[stage.difficulty]]).sha256_text()


# Карта без проверенного комплекта не должна попасть в игровую сцену.
func open_playable(number: int) -> Level:
	var level := open(number)
	if level == null:
		return null
	if _queues.is_empty():
		_queues = _read_table(queues_path(_first), "QUEUES")
	var entry: Dictionary = _queues.get(number, {})
	if entry.get("signature") != signature(number):
		return null
	var layouts: Array = entry.get("layouts", [])
	if layouts.size() != Campaign.describe(number).variants:
		return null
	for layout in layouts:
		if not Level.valid_pipes(layout.columns) or not level.valid_locks(layout.columns):
			return null
	level.campaign_layouts = layouts
	return level


static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("name") is String or data.name.strip_edges().is_empty():
		return false
	if data.get("columns", Level.COLUMNS) not in [3, 4, 5]:
		return false
	var rows: Variant = data.get("map")
	if not rows is Array or rows.is_empty() or not rows[0] is String:
		return false
	if data.has("wall_section") and (not data.wall_section is int or data.wall_section not in [1, 2]):
		return false
	if data.has("barriers") and not data.barriers is Array:
		return false
	var boxes: Variant = data.get("egg_boxes", [])
	if not boxes is Array or not boxes.all(func(box): return box is Rect2i):
		return false
	for field in ["hidden_blocks", "snake", "second_snake"]:
		var path: Variant = data.get(field, [])
		if not path is Array or not path.all(func(cell): return cell is Vector2i):
			return false
	if not data.get("shell_hits", 1) is int:
		return false
	if data.has("block_pipes"):
		if not data.block_pipes is Array or data.block_pipes.is_empty():
			return false
		for other in ["block_pipe", "dispensers", "generators"]:
			if data.has(other):
				return false
		for spec in data.block_pipes:
			if not spec is Array or spec.size()!=4 or not spec[0] is int or not spec[1] is int or not spec[2] is int or spec[2] not in [4,6] or not Level.COLORS.has(spec[3]):
				return false
	var pipe: Variant = data.get("block_pipe", {})
	if not pipe is Dictionary or pipe.size() > 1:
		return false
	for origin in pipe:
		if not origin is Vector2i or not pipe[origin] is String or not Level.COLORS.has(pipe[origin]):
			return false
	for field in ["glacier", "dispensers", "plates", "vaults", "durability", "keys", "gates", "generators", "walls", "ice"]:
		var entries: Variant = data.get(field, {})
		if not entries is Dictionary:
			return false
		for cell in entries:
			if field in ["gates", "generators", "walls", "ice"] and not entries[cell] is int:
				return false
			if field in ["plates", "vaults", "dispensers", "glacier"]:
				if not cell is Rect2i or typeof(entries[cell]) != (TYPE_STRING if field == "vaults" else TYPE_INT):
					return false
				continue
			if field == "gates":
				if not cell is Rect2i:
					return false
				continue
			if not cell is Vector2i:
				return false
			if field == "durability" and (not entries[cell] is int or entries[cell] not in [2, 3]):
				return false
			if field == "keys" and not entries[cell] is String:
				return false
	var occupied := false
	for row in rows:
		if not row is String or row.length() != rows[0].length():
			return false
		for key in row:
			if key == ".":
				continue
			if not Level.COLORS.has(key):
				return false
			occupied = true
	return occupied
