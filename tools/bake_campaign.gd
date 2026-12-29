extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_int():
		push_error("Передай номер начала пакета после --")
		quit(1)
		return
	var first := int(args[0])
	if first < 1 or (first - 1) % Packs.PACK_SIZE != 0:
		quit(1)
		return
	var selected := {}
	for arg in args.slice(1):
		if not arg.is_valid_int() or int(arg) < first or int(arg) >= first + Packs.PACK_SIZE:
			push_error("Номер карты за пределами пакета")
			quit(1)
			return
		selected[int(arg)] = true
	var builder := Builder.new()
	var revised := preload("res://tools/first_queues.gd").new() if first in [1, 41, 81, 121, 161] else null
	var packs := Packs.new()
	var data := {}
	var path := Packs.queues_path(first)
	var original := {}
	if FileAccess.file_exists(path):
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var key := line.get_slice(":", 0).strip_edges()
			if key.is_valid_int():
				original[int(key)] = line
	var source := Packs.read_pack(first)
	if source.is_empty() or not source.has_all(selected.keys()):
		push_error("Нет карт в пакете %d" % first)
		quit(1)
		return
	for number in source:
		if not number is int or number < first or number >= first + Packs.PACK_SIZE:
			push_error("Неверный номер карты в пакете")
			quit(1)
			return
		var level := packs.open(number)
		var layouts := []
		# При частичной пересборке переносим только совместимые комплекты.
		# Ручной подбор устройств не воспроизводится старым SELECTED.
		var device := level != null and (level.pipe_extra > 0 or not level.barrier_keys.is_empty())
		if device or (not selected.is_empty() and not selected.has(number)):
			var saved := packs.open_playable(number)
			if not saved:
				push_error("Для карты %d нет проверенного комплекта с актуальной подписью" % number)
				quit(1)
				return
			layouts = saved.campaign_layouts
			if device:
				for layout in layouts:
					var columns: Array[Array] = []
					columns.assign(layout.columns)
					if not builder.solved(saved, columns, layout.proof):
						push_error("Уровень %d не прошёл контрольное решение" % number)
						quit(1)
						return
			# Храним исходную строку, включая порядок полей вложенных словарей.
			if not original.has(number):
				push_error("Нет сохранённой строки для %d" % number)
				quit(1)
				return
			data[number] = original[number]
			continue
		elif level:
			layouts = revised.prepare(level) if revised else builder.build(level)
		if layouts.is_empty():
			push_error("Не удалось подготовить уровень %d" % number)
			quit(1)
			return
		var entry := {"signature": packs.signature(number), "layouts": layouts}
		data[number] = "\t%d: %s," % [number, JSON.stringify(entry)]
		print("Уровень ", number, " · вариантов ", layouts.size())
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string("# Сгенерировано tools/bake_campaign.gd\nextends RefCounted\nconst QUEUES := {\n")
	for number in data:
		file.store_line(data[number])
	file.store_string("}\n")
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_error("Ошибка записи " + path)
		quit(1)
		return
	print("PASS ", path)
	quit()
