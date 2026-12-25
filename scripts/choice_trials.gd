extends RefCounted

const CARDS = preload("res://scripts/choice_cards.gd").CARDS
const Packs = preload("res://scripts/campaign_maps.gd")
const POINT := -1
const WEB_KEY := "panda-choice-13-4-10"

static var path := "user://choice-13-4-10.json"
static var history: Array = []
static var loaded := false
static var saved := true
static var attempt: Dictionary = {}


static func board(id: int) -> Level:
	var card: Dictionary = CARDS[id]
	var data := {"name":card.name, "columns":card.layouts[0].columns.size(), "map":card.map}
	if card.number == 36:
		data.plates = {Rect2i(0,30,2,2):2, Rect2i(30,28,2,2):2, Rect2i(30,18,2,2):2}
	var level := Packs.new(func(_first): return {card.number:data}).open(card.number)
	level.campaign_layouts = card.layouts
	level.cache_lane_fronts()
	return level


static func load_history() -> void:
	if loaded: return
	loaded = true
	var text := ""
	if OS.has_feature("web"):
		var value = JavaScriptBridge.eval("try { localStorage.getItem('%s') } catch (_) { null }" % WEB_KEY)
		if value is String: text = value
	elif FileAccess.file_exists(path):
		text = FileAccess.get_file_as_string(path)
	if not text.is_empty():
		var rows = JSON.parse_string(text)
		if rows is Array:
			var fields := ["level", "layout", "launches", "from_columns", "both", "column", "full_both", "full_column"]
			for row in rows:
				if not row is Dictionary or not row.has_all(fields) or row.get("outcome") not in ["clear","overflow","exit","retry"]:
					continue
				for key in fields:
					row[key] = int(row[key])
				history.append(row)


static func persist() -> void:
	var text := JSON.stringify(history)
	if OS.has_feature("web"):
		saved = JavaScriptBridge.eval("try { localStorage.setItem('%s', %s); true } catch (_) { false }" % [WEB_KEY, JSON.stringify(text)]) == true
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		saved = file != null
		if file:
			file.store_string(text)
			file.flush()
			saved = file.get_error() == OK
			file.close()


static func begin(number: int, layout: int) -> void:
	load_history()
	attempt = {"level":number, "layout":layout+1, "launches":0, "from_columns":0, "both":0, "column":0,
		"full_both":0, "full_column":0, "x2":false}


static func available(game, shooter: Shooter, free: int) -> bool:
	var group: Array[Shooter] = game.launch_order(shooter)
	if group.size() > free: return false
	for member in group:
		if not game.can_go(member, group): return false
	return true


# До удаления из колонки или запаса. Связка считается одним запуском.
static func record(game, from_column: bool) -> void:
	if attempt.is_empty(): return
	attempt.launches += 1
	attempt.from_columns += int(from_column)
	attempt.x2 = attempt.x2 or game.speed_boost_active
	var free: int = game.belt_limit - game.on_belt_count()
	var reserve := false
	for s in game.slots:
		if s and available(game, s, free):
			reserve = true
			break
	if not reserve: return
	for col in game.columns:
		if not col.is_empty() and available(game, col[0], free):
			attempt.both += 1
			attempt.column += int(from_column)
			if game.free_reserve_slots() == 0:
				attempt.full_both += 1
				attempt.full_column += int(from_column)
			break


static func finish(outcome: String) -> void:
	if attempt.is_empty(): return
	if attempt.launches > 0 or outcome in ["clear", "overflow"]:
		attempt.outcome = outcome
		history.append(attempt)
		persist()
	attempt = {}


static func report() -> String:
	load_history()
	return JSON.stringify({"stage":"13.4.10", "copies":"13.4.8", "attempts":history})


static func summary() -> String:
	load_history()
	var wins := 0
	var losses := 0
	var total := 0
	var picked := 0
	for row in history:
		wins += int(row.outcome == "clear")
		losses += int(row.outcome == "overflow")
		total += int(row.full_both)
		picked += int(row.full_column)
	return "Побед %d · Поражений %d\nПрервано %d\nКолонки при 5 из 5 — %d из %d" % [wins, losses, history.size()-wins-losses, picked, total]
