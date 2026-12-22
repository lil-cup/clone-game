extends RefCounted

const Templates = preload("res://tools/region_templates.gd")
const Trials = Templates.Trials
const Builder = preload("res://tools/path_queues.gd")
var builder := Builder.new()


func plan_for(id: int) -> Dictionary:
	var row := builder.stage(Trials.STAGE).duplicate()
	row.tier = "EMHVT"[id]
	row.index = Builder.Goals.P.base(Trials.STAGE,row.tier)
	row.lesson = ""
	row.recovery = false
	row.link = 0
	row.columns = Trials.CARDS[id].layouts[0].columns.size()
	row.reserve = 0.2 if id == 4 else 0.0
	return row


func sample(id: int, series: String, check := Callable()) -> Level:
	assert(series in ["old","new","A","B","C"])
	var board := Trials.make_level(id)
	if series == "old":
		return board
	var plan := plan_for(id)
	if series != "new":
		var options: Array = Templates.trial(id).generate(Builder.Goals.profile(plan))
		board.fill_map(options[["A","B","C"].find(series)].map)
		board.cache_lane_fronts()
	if check.is_valid():
		board.campaign_layouts = await builder.build_checked(board,plan,check.bind(board,id))
	else:
		board.campaign_layouts = builder.build(board,plan)
	return board
