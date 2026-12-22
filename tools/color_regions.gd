extends RefCounted

# Только мозаики без устройств. Все варианты строятся на копиях.
const Goals = preload("res://tools/generation_plan.gd")
const Access = preload("res://tools/block_access.gd")
const Art = Goals.Art

var source: Array
var layers := {}
var zones := []
var zone_at := {}
var original: Dictionary
var first: Dictionary


# Одновременно снимаем все уникальные видимые клетки. Порядок обхода сторон
# не влияет на результат. Для одинакового силуэта слои считаются один раз.
static func peel(rows: Array) -> Dictionary:
	var board := Level.new()
	board.fill_map(rows)
	board.cache_lane_fronts()
	var offset := Vector2i((board.size-rows[0].length())/2, (board.size-rows.size())/2)
	var result := {}
	var index := 0
	while board.blocks_left() > 0:
		var front := {}
		for cell in board.lane_fronts:
			if cell.x >= 0:
				front[cell] = true
		if front.is_empty():
			return {}
		for cell in front:
			result[cell-offset] = index
			board.remove(cell)
		index += 1
	return result


func _init(rows: Array, rules: Array) -> void:
	source = rows.duplicate()
	original = Art.measure(source)
	layers = peel(source)
	first = opening(source)
	# Каждый шаблон задаёт непересекающиеся маски. Остальные клетки защищены.
	for rule in rules:
		var mask := []
		for p in layers:
			if rule.rect.has_point(p) and source[p.y][p.x] in rule.inks:
				assert(not zone_at.has(p))
				zone_at[p] = zones.size()
				mask.append(p)
		assert(not mask.is_empty())
		var choices := []
		for stripe in [""] + rule.stripes:
			var paint := {}
			for p in mask:
				var k: int = layers[p]
				if k < stripe.length() and stripe[k] != "-":
					assert(stripe[k] in rule.inks and original.counts.has(stripe[k]))
					if stripe[k] != source[p.y][p.x]:
						paint[p] = stripe[k]
			if paint not in choices:
				choices.append(paint)
		zones.append(choices)


func opening(rows: Array) -> Dictionary:
	var result := {}
	for p in layers:
		var key: String = rows[p.y][p.x]
		if not result.has(key):
			result[key] = layers[p]
	return result


func assess(goal: Dictionary, rows: Array) -> Dictionary:
	if rows.size() != source.size():
		return {}
	# Даже если карту отредактировали после генерации, принимаем только
	# целую полосу из шаблона. Нельзя перекрасить часть полосы или деталь.
	var changes := {}
	var changed := 0
	for y in rows.size():
		if not rows[y] is String or rows[y].length() != source[y].length():
			return {}
		for x in rows[y].length():
			if rows[y][x] != source[y][x]:
				var p := Vector2i(x,y)
				if not zone_at.has(p):
					return {}
				var zone: int = zone_at[p]
				if not changes.has(zone):
					changes[zone] = {}
				changes[zone][p] = rows[y][x]
				if rows[y][x] == ".":
					return {}
				changed += 1
	for zone in changes:
		if changes[zone] not in zones[zone]:
			return {}
	if changed < 10 or changed > original.blocks * 0.20:
		return {}
	var art := Art.measure(rows)
	var fit := Goals.assess_art(goal,art)
	if not fit.fits:
		return {}
	if not art.counts.has_all(original.counts.keys()) or art.counts.values().min() < Level.MIN_AMMO:
		return {}
	if art.largest > maxf(original.largest, original.blocks * 0.20):
		return {}
	var order := opening(rows)
	if order == first:
		return {}
	return {"map":rows, "opening":order, "error":fit.error,
		"changed":changed, "largest":art.largest, "counts":art.counts}


func generate(goal: Dictionary, count := 3) -> Array:
	var pool := []
	expand(goal,source,0,pool)
	# При равной близости к цели предпочитаем разные моменты открытия.
	var picked := []
	var orders := [first]
	while picked.size() < count:
		var best := {}
		var distance := 0
		for option in pool:
			if option.opening in orders:
				continue
			var gap := layers.size()
			for order in orders:
				var delta := 0
				for key in order:
					delta += absi(order[key]-option.opening[key])
				gap = mini(gap,delta)
			if best.is_empty() or option.error < best.error or (option.error == best.error and gap > distance):
				best = option
				distance = gap
		if best.is_empty():
			break
		var board := Level.new()
		board.fill_map(best.map)
		best.targets = Access.targets(board)
		picked.append(best)
		orders.append(best.opening)
	return picked


func expand(goal: Dictionary, rows: Array, index: int, pool: Array) -> void:
	if index == zones.size():
		var candidate := assess(goal,rows)
		if not candidate.is_empty():
			pool.append(candidate)
		return
	for paint in zones[index]:
		var next := rows.duplicate()
		for p in paint:
			next[p.y][p.x] = paint[p]
		expand(goal,next,index+1,pool)
