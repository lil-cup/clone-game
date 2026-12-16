extends SceneTree

const Packs = preload("res://scripts/campaign_maps.gd")
const Builder = preload("res://tools/campaign_queues.gd")

# Номера попыток, прошедших проверку в игровой сцене на ×1 (check_timers.gd).
const CHECKED := {
	65: [3, 4, 5, 17],
	60: [0, 1, 2, 4], 80: [4, 16, 41, 28],
}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_int():
		push_error("Передай номер начала пакета после --")
		quit(1)
		return
	var first := int(args[0])
	if first < 1 or (first - 1) % Packs.PACK_SIZE != 0:
		quit(1)
		return
	var builder := Builder.new()
	var revised := preload("res://tools/first_queues.gd").new() if first == 1 else null
	var packs := Packs.new()
	var data := {}
	var source := Packs.read_pack(first)
	if source.is_empty():
		push_error("Нет карт в пакете %d" % first)
		quit(1)
		return
	for number in source:
		if not number is int or number < first or number >= first + Packs.PACK_SIZE:
			push_error("Неверный номер карты в пакете")
			quit(1)
			return
		var level := packs.open(number)
		# На обычных картах с длинными очередями ослабляем давление на резерв.
		if level and number == 65:
			level.settings.links = [0, 0]
			level.settings.hidden = [0.0, 0.06]
		var layouts := []
		if level:
			layouts = revised.prepare(level) if revised else builder.build(level, CHECKED.get(number, []))
		if layouts.is_empty():
			push_error("Не удалось подготовить уровень %d" % number)
			quit(1)
			return
		data[number] = {"signature": packs.signature(number), "layouts": layouts}
		print("Уровень ", number, " · вариантов ", layouts.size())
	var path := Packs.queues_path(first)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string("# Сгенерировано tools/bake_campaign.gd\nextends RefCounted\nconst QUEUES := {\n")
	for number in data:
		file.store_string("\t%d: %s,\n" % [number, JSON.stringify(data[number])])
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
