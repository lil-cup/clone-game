extends RefCounted

const Choice = preload("res://scripts/choice_trials.gd")
const CARDS = preload("res://campaign/trials.gd").CARDS
const PILOT = preload("res://scripts/pilot_cards.gd").CARDS
const STAGE := 120
# Нулевая точка оставляет прежние пять испытаний с автоматической сменой очереди.
static var point := 0
static var layout := 0
static var active := -1
static var return_to_list := false
static var parent_profile: ConfigFile


static func color(id: int) -> Color:
	return UI.TIMED_LEVEL_COLOR if CARDS[id].seconds else UI.DIFFICULTY_COLORS[CARDS[id].badge]


# Даже внутри теста по номеру даём испытанию свой временный профиль.
static func begin(id: int, pilot_point := 0, pilot_layout := 0) -> void:
	assert(active == -1)
	point = pilot_point
	layout = pilot_layout
	parent_profile = Progress.test_config
	active = id
	Progress.test_config = ConfigFile.new()
	Progress.start_test(STAGE)
	Progress.write("guide_skip", 1)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)


static func close() -> void:
	if active < 0: return
	Progress.test_config = parent_profile
	parent_profile = null
	active = -1
	return_to_list = true


static func card_for(id: int, pilot_point: int) -> Dictionary:
	if pilot_point == Choice.POINT: return Choice.CARDS[id]
	return CARDS[id] if pilot_point == 0 else PILOT[pilot_point][id]


static func make_level(id: int, pilot_point := 0) -> Level:
	if pilot_point == Choice.POINT: return Choice.board(id)
	var card := card_for(id, pilot_point)
	var board := Level.new()
	board.index = STAGE - 1
	board.name = card.name
	board.column_count = card.layouts[0].columns.size()
	board.settings = {"min_ammo": Level.MIN_AMMO}
	board.difficulty = CARDS[id].badge
	board.fill_map(card.map)
	board.campaign_layouts = card.layouts
	board.cache_lane_fronts()
	return board
