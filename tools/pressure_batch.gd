extends "res://tools/campaign_batch.gd"

const LESSONS := [27, 30, 40, 41, 50, 55]
const INNER_COLORS := {
	21:"WY", 22:"ROYPG", 23:"GH", 24:"RYP", 25:"WV",
	26:"WB", 27:"YH", 28:"OR", 29:"WSB", 30:"BP",
	31:"W", 32:"YRG", 33:"WOTYR", 34:"WRM", 35:"WYO",
	36:"YN", 37:"WR", 38:"GHY", 39:"WY", 40:"WY",
	41:"ROY", 42:"RSGDM", 43:"OYNRW", 44:"STNW", 45:"BYT",
	46:"RMW", 47:"WTOY", 48:"WYTH", 49:"ONYW", 50:"YORW",
	51:"YNOW", 52:"YROW", 53:"RW", 54:"WDS", 55:"GYRNW",
	56:"WS", 57:"VTW", 58:"RSYW", 59:"PTYB", 60:"YOW",
}
const EDGE_COLORS := {
	21:"TB", 22:"VW", 23:"NV", 24:"VD", 25:"TB",
	26:"PS", 27:"BW", 28:"VN", 29:"NV", 30:"WT",
	31:"RG", 32:"OM", 33:"NV", 34:"NV", 35:"NV",
	36:"VP", 37:"BT", 38:"NV", 39:"PV", 40:"BV",
	41:"BT", 42:"NV", 43:"TVB", 44:"VB", 45:"MN",
	46:"SP", 47:"VN", 48:"NV", 49:"BG", 50:"HD",
	51:"BT", 52:"TBHV", 53:"NO", 54:"NTV", 55:"TBV",
	56:"NDY", 57:"DH", 58:"MG", 59:"NV", 60:"HTD",
}

# Меняем только цвет и заряд. Скрытые позиции, сцепки и первый ряд уроков фиксированы.
func proposal(source: Dictionary, n: int, slot: int, offset: int, k: int) -> Dictionary:
	var key := n*100000 + slot*10000 + offset + k
	var lesson := n in LESSONS
	var random := RandomNumberGenerator.new()
	random.seed = key
	var entry := source.duplicate(true)
	var guns := []
	for row in int(entry.columns.map(func(col): return col.size()).max()):
		for col in entry.columns:
			if row < col.size() and (row > 0 or not lesson):
				guns.append(col[row])
	var size := guns.size()
	var copies := guns.duplicate(true)
	# На филине чёрный и синий открывают доступ к центру с разных сторон.
	if n==29 and offset==3000:
		var locked := []
		var keys := []
		for gun in copies:
			if gun.color in "NV": keys.append(gun)
			else: locked.append(gun)
		for group in [locked,keys]:
			for i in group.size():
				var index := random.randi_range(i,group.size()-1)
				var tmp: Dictionary = group[i]
				group[i]=group[index]
				group[index]=tmp
		var depth := random.randi_range(1,3)
		var lane := random.randi_range(0,2)
		for j in size:
			for i in 3:
				if j>=entry.columns[i].size(): continue
				var gun: Dictionary=entry.columns[i][j]
				var useful: bool = (i==lane and j>=depth) or (key%2==1 and j==2 and i==(lane+1)%3)
				var src: Dictionary
				if locked.is_empty() or (useful and not keys.is_empty()): src=keys.pop_back()
				else: src=locked.pop_back()
				gun.color=src.color
				gun.ammo=src.ammo
		entry.erase("attempt")
		return entry
	var swaps := 1+key%size
	if offset==311: swaps=0
	if offset>=5000: swaps=1+key%4
	for i in swaps:
		var a := random.randi_range(0,size-1)
		var b := random.randi_range(0,size-1)
		var tmp: Dictionary = copies[a]
		copies[a] = copies[b]
		copies[b] = tmp
	# У части вариантов один путь к нужному цвету короче остальных.
	if n==22 and offset==311:
		# На радуге сначала открываем фон и облака, затем полосы.
		var order: String = ["VBW","VW","VB","VWB","VWB","VWB"][key%6]
		var ranks := []
		for i in size:
			var color: String = guns[i].color
			var amount := 0.0 if color in order else (1.3 if color in "PG" else 0.55)
			ranks.append([amount+random.randf_range(0.0,1.4),i])
		ranks.sort_custom(func(a,b):return a[0]<b[0])
		for j in size:
			guns[j].color=copies[ranks[j][1]].color
			guns[j].ammo=copies[ranks[j][1]].ammo
		entry.erase("attempt")
		return entry
	if offset >= 2000 and offset < 5000:
		# Поздние цвета попадают в начало, но одна колонка открывает путь к краю.
		var focus: String = INNER_COLORS[n]
		var ranked := []
		var width: int = entry.columns.size()
		var lane := random.randi_range(0,width-1)
		var weight := random.randf_range(0.35,1.35)
		for j in size:
			ranked.append([random.randf()+(0.0 if copies[j].color in focus else weight),copies[j]])
		ranked.sort_custom(func(a,b): return a[0]<b[0])
		for j in size: copies[j]=ranked[j][1]
		for j in range(lane,mini(width*3,size),width):
			var other := random.randi_range(size/2,size-1)
			var previous: Dictionary = copies[j]
			copies[j]=copies[other]
			copies[other]=previous
	elif offset >= 1000 and offset < 2000:
		var color: String = copies[random.randi_range(0,size-1)].color
		var ranked := []
		var lane := random.randi_range(0,entry.columns.size()-1)
		for j in size:
			var priority: float = random.randf()
			if copies[j].color==color:
				priority += random.randf_range(0.35,1.3)
			ranked.append([priority,copies[j]])
		ranked.sort_custom(func(a,b): return a[0]<b[0])
		for j in size: copies[j]=ranked[j][1]
		for j in range(size-1,lane,-1):
			if copies[j].color==color:
				var previous: Dictionary = copies[lane]
				copies[lane]=copies[j]
				copies[j]=previous
				break
	elif offset < 1000 and key%4 != 0:
		var color: String = copies[random.randi_range(0,size-1)].color
		var front := key%3 == 0
		var limit := random.randi_range(2,8)
		for j in size:
			if copies[j].color != color: continue
			var index := j
			var steps := random.randi_range(1,size)
			for i in steps:
				var next := index + (-1 if front else 1)
				if next < 0 or next >= size: break
				var tmp: Dictionary = copies[next]
				copies[next] = copies[index]
				copies[index] = tmp
				index = next
			limit -= 1
			if limit == 0: break
	for i in size:
		guns[i].color = copies[i].color
		guns[i].ammo = copies[i].ammo
	entry.erase("attempt")
	return entry


# Быстрая оценка риска остановки. В итоговый отчёт идут только полные партии.
func probe(board: Level, slot: int, trial: int) -> bool:
	var game := await start_match(board,id,slot,trial)
	var last := 0
	var destroyed := 0
	for frame in Spam.LIMIT:
		if game.finished or game.board_cleared: break
		if frame%Spam.TAP_FRAMES == 0:
			Spam.tap(game,false,rng,true)
		await process_frame
		if game.level.destroyed != destroyed:
			last = frame
			destroyed = game.level.destroyed
		if frame-last > 5*FPS: return false
	return game.board_cleared


# Переносим порядок открытия цветов с удачной очереди на другую.
# Заряды, число панд, скрытые места и связки остаются у исходной очереди.
func transfer(base: Dictionary, donor: Dictionary, n: int, slot: int, step: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = n*100000 + slot*1000 + step
	var entry := base.duplicate(true)
	var targets := []
	var shift := random.randi_range(0,base.columns.size()-1)
	var pattern := []
	var height := 0
	for layout in [base, donor]:
		for column in layout.columns:
			height = maxi(height, column.size())
	for j in range(1 if n in LESSONS else 0, height):
		for i in base.columns.size():
			var source: Array = donor.columns[(i+shift)%base.columns.size()]
			if j<source.size(): pattern.append(source[j].color)
			if j<entry.columns[i].size(): targets.append(entry.columns[i][j])
	var pool := targets.duplicate(true)
	var arranged := []
	if step>=11000:
		# Оставляем один ранний путь к цвету, открывающему другие участки.
		var focus: String = EDGE_COLORS[n]
		if step%3!=0: focus=focus[step%2]
		var width: int = base.columns.size()
		var weight := random.randf_range(0.55,1.8)
		var ranks := []
		for gun in pool:
			ranks.append([random.randf()+(weight if gun.color in focus else 0.0),gun])
		ranks.sort_custom(func(a,b):return a[0]<b[0])
		for pair in ranks: arranged.append(pair[1])
		var depth := random.randi_range(0,2)
		for j in range(depth*width+shift,mini((depth+2)*width,pool.size()),width):
			var other := random.randi_range(pool.size()/2,pool.size()-1)
			var prev: Dictionary = arranged[j]
			arranged[j]=arranged[other]
			arranged[other]=prev
	else:
		for color in pattern:
			var options := []
			for i in pool.size():
				if pool[i].color==color: options.append(i)
			if options:
				arranged.append(pool.pop_at(options[random.randi_range(0,options.size()-1)]))
		for gun in pool:
			arranged.insert(random.randi_range(0,arranged.size()),gun)
		for j in range(step%5):
			var a := random.randi_range(0,arranged.size()-1)
			var b := random.randi_range(0,arranged.size()-1)
			var temp: Dictionary = arranged[a]
			arranged[a]=arranged[b]
			arranged[b]=temp
	for i in targets.size():
		targets[i].color=arranged[i].color
		targets[i].ammo=arranged[i].ammo
	entry.erase("attempt")
	return entry


func run() -> void:
	Progress.test_config = ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if args.size()!=3:
		push_error("Нужны номер карты, индекс очереди и смещение")
		quit(1)
		return
	var n := int(args[0])
	var slot := int(args[1])
	var offset := int(args[2])
	assert(n in range(21,61) and slot in range(4))
	var board := Packs.new().open_playable(n)
	board.cache_lane_fronts()
	board.campaign_layouts = board.campaign_layouts.duplicate(true)
	var current: Dictionary = board.campaign_layouts[slot]
	var builder := Builder.new()
	var seen := {}
	var aim: float = Goals.profile(Goals.Schedule.generate()[n-1]).d_target
	for item in board.campaign_layouts: seen[str(item.columns)]=true
	var accepted := 0
	var budget := 32 if offset>=1000 else 70
	if offset==3000: budget=80
	if offset>=5000: budget=20
	var refine := offset>=10000
	var source_layouts := board.campaign_layouts.duplicate(true)
	if refine: budget=48 if offset>=11000 else 32
	for k in budget:
		var entry: Dictionary
		if refine:
			var donor: Dictionary = source_layouts[offset%4]
			entry = transfer(current,donor,n,slot,k+offset) if k%4!=3 else proposal(current,n,slot,5300,k)
		else:
			entry = proposal(current,n,slot,offset,k)
		var cols: Array[Array] = []
		cols.assign(entry.columns)
		if seen.has(str(cols)): continue
		seen[str(cols)]=true
		if not builder.solved(board,cols,0): continue
		entry.proof=0
		board.campaign_layouts[slot]=entry
		if refine:
			if await probe(board,slot,20400+k%4): continue
		elif offset>=5000:
			if await probe(board,slot,16000) and await probe(board,slot,16001): continue
		elif offset==3000:
			if await probe(board,slot,16001) or await probe(board,slot,16002): continue
		elif offset>=2000 and await probe(board,slot,16000): continue
		var estimates := []
		for tempo in [30,39,21,26,34]:
			var game := await start_match(board,n,slot,12000+tempo)
			var result := await measure_loaded(game,n,tempo)
			if not result: break
			estimates.append(result.raw)
			var estimate := Model.normalize(Model.mean(estimates),Balance.X31,Balance.X26)
			if estimates.size()==1 and absf(estimate-aim)>22: break
			if estimates.size()==2 and absf(estimate-aim)>12: break
		if estimates.size()!=5: continue
		var value := Model.normalize(Model.mean(estimates),Balance.X31,Balance.X26)
		if refine:
			if absf(value-aim)>7: continue
			var quick := 0
			for i in 5:
				if await probe(board,slot,20500+i): quick+=1
			var adaptive := 0
			if quick<=3:
				for i in 4:
					var attempt := await match_scene(board,slot,"break5",20500+i,Spam.TAP_FRAMES)
					adaptive+=int(attempt.outcome=="clear")
				print("candidate ",JSON.stringify([value,entry,quick,adaptive]))
				accepted+=1
			if (quick<=1 and adaptive<=1) or accepted>=2: break
			continue
		var wins := 4
		if absf(value-aim)<7:
			wins=0
			for i in range(3):
				if await probe(board,slot,16000+i): wins+=1
			accepted+=1
		print("option ",JSON.stringify([value,entry,wins]))
		if offset>=1000:
			if (wins==0 and absf(value-aim)<4) or accepted>=3: break
		elif (wins<=1 and absf(value-aim)<3) or accepted>=5: break
	if root.has_node("Soundtrack"): root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	print("PASS ",n," ",slot)
	quit()
