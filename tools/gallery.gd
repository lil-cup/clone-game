extends RefCounted

const Art = preload("res://tools/mosaics.gd")
const THEMES := {
	"предмет":[1,8,19,26,30,31,33,35,40,45,50,53,57,59,60,68,72,73,77,80],
	"еда":[2,3,5,13,18,28,32,34,46,56,58,62,67,71,74],
	"животное":[4,7,9,14,15,17,20,23,25,29,38,43,47,54,55,61,66,76],
	"природа":[6,11,22,27,42,48,64,70],
	"транспорт":[12,21,41,49,65,78],
	"космос":[10,16,39,44,69],
	"сцена":[24,36,37,51,52,63,75,79]
}
# Long side in cells. Keep the aspect ratio of the source art.
const SIZE := {
	6:23,8:22,9:25,12:24,14:24,17:28,20:27,
	21:24,22:30,23:25,25:29,27:26,29:34,31:29,32:34,33:30,34:24,
	36:32,37:29,38:32,39:27,40:25,43:31,45:30,46:29,47:24,48:29,49:24,
	51:31,54:31,55:25,56:32,58:32,59:26,60:31,61:28,62:24,
	64:28,65:31,66:34,67:25,68:31,69:32,70:28,71:27,72:29,73:34,
	74:24,75:36,76:24,77:34,78:26,79:30
}
const MERGE := {
	36:{"D":"V"},49:{"H":"G"},20:{"B":"T"},22:{"S":"P"},32:{"P":"R"},44:{"O":"R"},45:{"V":"B"},75:{"M":"R"}
}
const SCENES := {
	36:{"name":"Ночной мост","rows":[
		"VVVVVVVVVVVVVVVV",
		"VVYVVVVVVVYYYVVV",
		"VYYYVVVVVYYYYYVV",
		"VVYVVVVVVYYYYYVV",
		"PPPPPVVVVYYYYYVV",
		"PPPPPPPPPPYYYPPP",
		"PPPRRPPPPPPRRPPP",
		"PPRRRRPPPPRRRRPP",
		"PRPRRPRPPRPRRPRP",
		"RPPRRPPRRPPRRPPR",
		"OOORROOOOOORROOO",
		"NNNNNNNNNNNNNNNN",
		"BBBRRBBBBBBRRBBB",
		"TBBRRBBTTBBRRBBT",
		"BBTBBBTBBBBBBTBB",
		"DDDDDDDDDDDDDDDD",
	]},
	49:{"name":"Красный биплан","rows":[
		"BBBBBBBBBBBBBBBB",
		"BBWWBBBBBBBBBBBB",
		"BWWWWBBBBBBBBWWB",
		"BBBBBOOOOOOOOWWW",
		"BBBBBBNBBBNBBBBB",
		"RRBBBNNNBBNBBYBB",
		"RROOORRRRRRNNYBB",
		"BRRRRWWRRRRNNYYB",
		"TTTRRWWRRRRNNYTT",
		"TTTTOOOOOOOOTYTT",
		"TTTTTNTTTNTTTTTT",
		"TTTTNNNTNNNTTTTT",
		"GGGGTNTTTNTTTTGG",
		"GGGGGGTTTTTGGGGG",
		"HHHHGGGGGGGGGGHH",
		"HHHHHHHHGGGHHHHH",
	]},
	66:{"name":"Медуза","rows":[
		"VVVVVVVVVVVVVVVV",
		"VVTTVVPPPPVVVVVV",
		"VVTTVPPSSPPVVVVV",
		"VVVVPSWWSSSPVVVV",
		"VVVPSWWSSSSSPVVV",
		"BBBPSSSSSSSSPBBB",
		"BBPSNNSSSSNNSPBB",
		"BBPSNNSSSSNNSPBB",
		"BBPSRRSSSSRRSPBB",
		"BBPPPPPPPPPPPPBB",
		"BBBPBBPBBPBBPBBB",
		"BBPSBPSBBSPBSPBB",
		"DDPSDSPDDPSDSPDD",
		"DDDPDDPDDPDDPDDD",
		"TTDDDDDDDDDDDTTD",
		"DDDDTTDDDDDDDDDD",
	]},
	79:{"name":"Закат в горах","rows":[
		"VVVVVVVVVVVVVVVV",
		"VVVVVVVVVVVVVVVV",
		"PPPPPPYYYYPPPPPP",
		"PPPPPYYYYYYPPPPP",
		"MMMMYYYYYYYYMMMM",
		"MMMMYYYYYYYYMMMM",
		"OOOWWYYYYYYYOOOO",
		"OOWWWWYYYYYWOOOO",
		"OWWVVWWYYOWWWOOO",
		"VVVVVVVOOWWVWWOO",
		"VVVVVNNNNVVVVVVV",
		"VNNNNNNTTNNNNVVV",
		"NNNNNTTTTTTNNNNN",
		"TTTTTTYYYYTTTTTT",
		"BBBBBBOOOOBBBBBB",
		"BBBBBBBBBBBBBBBB",
	]},
}


# Small motifs are placed after scaling so thin features survive resampling.
const DETAILS := {
	33:[[7,9,["WTTTT","WWTTT","TTNNT","TTNNT","TTNNT"]],
		[18,9,["WTTTT","WWTTT","TTNNT","TTNNT","TTNNT"]]],
	36:[[4,27,["TTTT","..TT","TTT."]],[23,27,["TTT","..TT","TTT"]]],
	45:[[10,12,["TTTBBBBBBN","TWWTBBBBBB","TWWTBBBBBB","TTTBBBBBBB",
		"TBBBBBBBTB","BBBBBBBTTB","BBBBBBTTBB","NBBBBBBBBN"]]],
	63:[[21,27,["TTTTTTT","...TTTTTTT"]],[6,30,["TTTTT"]]],
	66:[[10,13,["WW.","W.."]],[21,13,["WW.","W.."]]],
	76:[[6,8,["WW","W."]],[14,8,["WW","W."]]],
	80:[[21,12,["TTTYYYTTTTTT","TTTYYYTTTTTT","TTTYYYTTTTTT",
		"RRRTTTRRRTTT","RRRTTTRRRTTT","RRRTTTRRRTTT"]],
		[14,17,["NN.NN","NN.NN"]]]
}


static func card(n: int) -> Dictionary:
	assert(n >= 1 and n <= 80)
	var title := Art.title(n)
	var rows := Art.compose(n)
	if n == 44:
		rows = rows.slice(1) # Expose the star on the upper edge.
	if n == 52:
		rows = rows.slice(1,35)
	if n == 63:
		rows = rows.slice(2,36) # Keep the duck’s eye intact, trim sky and water.
	if n in SCENES:
		title = SCENES[n].name
		rows = SCENES[n].rows
	var theme := ""
	for category in THEMES:
		if n in THEMES[category]:
			theme = category
	var palette: Dictionary = MERGE.get(n,{})
	var side := maxi(rows.size(),rows[0].length())
	var ratio := float(SIZE.get(n,side))/side
	var result := []
	var height := roundi(rows.size()*ratio)
	var width := roundi(rows[0].length()*ratio)
	for y in height:
		var line := ""
		for x in width:
			var key: String = rows[int((y+0.5)*rows.size()/height)][int((x+0.5)*rows[0].length()/width)]
			line += palette.get(key,key)
		result.append(line)
	for motif in DETAILS.get(n,[]):
		var patch: Array = motif[2]
		for y in patch.size():
			for x in patch[y].length():
				var key: String = patch[y][x]
				if key != ".":
					result[motif[1]+y][motif[0]+x] = key
	return {"name":title,"map":result,"theme":theme}
