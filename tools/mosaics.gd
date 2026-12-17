extends RefCounted

const DESIGNS = preload("res://tools/mosaic_designs.gd").DESIGNS
const Packs = preload("res://scripts/campaign_maps.gd")
const LIMITS := {10:55,20:42,40:36,80:32,120:29,200:26}


static func limit(n: int) -> int:
	for end in LIMITS:
		if n <= end:
			return LIMITS[end]
	return 26


static func measure(rows: Array) -> Dictionary:
	var board := Level.new()
	board.fill_map(rows)
	var edge := {}
	var visible := {}
	for side in 4:
		for lane in board.size:
			var p := board.first_block(side,lane)
			if p.x >= 0:
				edge[p] = true
				visible[board.get_cell(p.x,p.y)] = true
	var seen := {}
	var counts := {}
	var largest := 0
	for i in board.cells.size():
		var color := board.cells[i]
		if color.is_empty():
			continue
		counts[color] = counts.get(color,0) + 1
		var point := Vector2i(i % board.size,i / board.size)
		if seen.has(point):
			continue
		var stack := [point]
		var area := 0
		seen[point] = true
		while stack:
			var cell: Vector2i = stack.pop_back()
			area += 1
			for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var next: Vector2i = cell + step
				if next.x < 0 or next.y < 0 or next.x >= board.size or next.y >= board.size:
					continue
				if not seen.has(next) and board.get_cell(next.x,next.y) == color:
					seen[next] = true
					stack.append(next)
		largest = maxi(largest,area)
	return {"blocks":seen.size(),"counts":counts,"largest":largest,"edge":edge,
		"visible":visible,"dominant":counts.values().max() if counts else 0}


# Source, accent, lighting direction, target percentage of the whole picture.
# A cut always follows a complete pixel contour, even at the boundary.
const CUTS := {
	1:["RMb30"],2:["RMb22"],4:["YWa31"],5:["RSu16"],
	11:["SMa18"],12:["WTh22"],13:["PVw23"],15:["WTa17"],18:["TBb15"],
	21:["BTu14"],22:["VBw18"],23:["GHa18"],26:["PVb9"],27:["HDw16"],28:["DHh18"],
	32:["OMb11"],34:["SMh17"],35:["BTu21"],36:["VNb19"],
	37:["BTu18"],38:["TBw12"],39:["VPb18","BTu10"],40:["TWu17","BVb12"],
	43:["BVu16"],44:["VBb22"],46:["RMb17","SPb16"],
	47:["BTu17"],48:["TBu11"],50:["DHw19","DTu11"],51:["BTl19"],
	52:["TVw11"],54:["NPb12"],55:["BTl19","BVb10"],
	57:["TWu14","DHb10"],59:["VBb14"],
	60:["DHh22","DTl14"],62:["VBu20","VPb12"],63:["BTu10"],
	64:["NVb12"],65:["BTu13"],66:["PVh18"],67:["YRu11","OMb10"],
	68:["DHh20"],69:["VPb13"],70:["BTu21"],71:["GHr10"],
	72:["TBw23"],73:["VPb11"],74:["SPw19","STl12"],75:["PMb11"],
	78:["TVw12"],
}


static func cut(rows: Array, rule: String, blocks: int) -> void:
	var bands := {}
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == rule[0]:
				var mid: int = rows[y].length()-1
				var dx: int = 2*x-mid
				var dy: int = 2*y-rows.size()+1
				var band: int = y * 2 + x
				match rule[2]:
					"a": band = dy*mid - dx*dx/2
					"h": band = y
					"w": band = y + roundi(1.5*sin(7.0*x/mid))
					"r": band = dx*dx + dy*dy
					"l": band = -x - y*2 + absi(dx)/2
					"u": band = -band
					"b": pass
					_: assert(false, "Unknown lighting direction")
				if not bands.has(band):
					bands[band] = []
				bands[band].append(Vector2i(x,y))
	var keys := bands.keys()
	keys.sort()
	var remaining := roundi(blocks * rule.substr(3).to_int() / 100.0)
	while remaining > 0 and keys:
		for point in bands[keys.pop_back()]:
			rows[point.y][point.x] = rule[1]
			remaining -= 1


static func source(n: int) -> Array:
	if n <= 40:
		return preload("res://tools/source_0001.gd").MAPS[n].map
	if n <= 80:
		return preload("res://tools/source_0041.gd").MAPS[n].map
	var first := n - (n-1) % Packs.PACK_SIZE
	return Packs.read_pack(first)[n].map


static func title(n: int) -> String:
	if n <= 40 and n not in DESIGNS:
		return preload("res://tools/source_0001.gd").MAPS[n].name
	if n in DESIGNS:
		return DESIGNS[n].name
	if n <= 80:
		return preload("res://tools/source_0041.gd").MAPS[n].name
	return Packs.read_pack(n - (n-1) % Packs.PACK_SIZE)[n].name


static func expand(design: Dictionary) -> Array:
	var result := []
	for row in design.rows:
		var line := ""
		for key in row:
			line += key.repeat(design.scale)
		for y in design.scale:
			result.append(line)
	return result


static func compose(n: int) -> Array:
	if n in DESIGNS:
		return expand(DESIGNS[n])
	var rows := source(n).duplicate()
	var blocks := 0
	for row in rows:
		blocks += row.length() - row.count(".")
	for rule in CUTS.get(n,[]):
		cut(rows,rule,blocks)
	return rows
