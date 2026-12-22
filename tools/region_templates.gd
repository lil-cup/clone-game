extends RefCounted

const Trials = preload("res://scripts/trials.gd")
const Regions = preload("res://tools/color_regions.gd")

# Слева направо — от внешнего слоя к центру. Дефис сохраняет исходный цвет.
# Пустой вариант (сохранить всю область) автоматически добавляется к каждой маске.
static func band(rect: Rect2i, inks: String, stripes: Array) -> Dictionary:
	return {"rect":rect, "inks":inks, "stripes":stripes}


static func trial(id: int) -> RefCounted:
	var rules := []
	match id:
		0: # Закат, полосы прибоя и край острова. Башня, птицы и фонарь защищены.
			rules = [
				band(Rect2i(1,1,33,16),"OY",["O","OO","OYY"]),
				band(Rect2i(2,23,31,3),"TW",["W","WW","TT"]),
				band(Rect2i(4,26,27,3),"BN",["N","NN"]),
				band(Rect2i(4,29,27,5),"BVT",["V","VV","B","BB"]),
			]
		1: # Верхние крылья и нижняя кайма, без тела, усиков и глазков.
			rules = [
				band(Rect2i(1,4,35,5),"PYT",["Y","PY","PT"]),
				band(Rect2i(1,9,35,8),"PT",["T","PT","PTT"]),
				band(Rect2i(3,28,31,7),"PBS",["S","P","PS","PB"]),
			]
		2: # Три дуги фона вокруг мордочки.
			rules = [
				band(Rect2i(0,0,35,10),"VBT",["VBT","VTT","VVVT"]),
				band(Rect2i(0,10,35,13),"VBT",["VTB","VVB","VBB"]),
				band(Rect2i(0,23,35,12),"VBT",["VVT","VVBBT","VBBT"]),
			]
		3: # Верхняя и нижняя грани и боковые ступени оправы. Блик неизменен.
			rules = [
				band(Rect2i(0,0,35,10),"PTVBM",["PTBM","PTTM","PVTB"]),
				band(Rect2i(0,10,35,15),"PTVBM",["PVT","PTTB","PTVM"]),
				band(Rect2i(0,25,35,10),"PTVBM",["PBT","PTVV","PTVBM"]),
			]
		4: # Боковые части обода и нижняя дуга. Не меняем стрелки и деления.
			rules = [
				band(Rect2i(0,11,33,13),"RYB",["YRB","YBR","BYR","BRY"]),
				band(Rect2i(0,24,33,8),"RYB",["YRB","RBY","RRB","BRY"]),
			]
	return Regions.new(Trials.CARDS[id].map,rules)
