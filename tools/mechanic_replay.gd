extends RefCounted

# Контрольный расчёт при ×1, 60 Гц. Входом служат порядок въезда и
# позиции до кадра. Попадания, расход, возвраты и итог считаем на копии.
const Model = preload("res://tools/difficulty_model.gd")
const DT := 1.0/60
var board: Level
var block_pipe: Variant
var pipe_shots := []
var total: int
var clock: float
var ammo := {}
var parked := []
var overflow := false
var launches := 0
var returns := 0
var concurrent := 0
var linked := 0
var largest := 0
var dispensed := 0


func _init(game: Game) -> void:
	board = game.level.copy_board()
	if not board.sources.is_empty():
		block_pipe = Game.GeneratorBank.new()
		block_pipe.load_field(board)
	elif board.pipe_extra:
		block_pipe = Game.BlockPipe.new(board)
	total = game.blocks_remaining
	clock = game.time_left
	parked = game.slots.filter(func(s): return s != null)


static func describe(s: Shooter, field: Level) -> Dictionary:
	var item := {"id":s.get_instance_id(),"color":s.color,"ammo":s.ammo,
		"hidden":s.hidden,"lock":s.lock_id}
	# Ключ уже снят с поля, а анимация попадания ещё не открыла замок.
	if s.lock_id != "" and not field.is_locked(s.lock_id):
		item.waiting_key = true
	if s.linked:
		var team := s.linked.duplicate()
		team.append(s)
		item.pair = team.map(func(m): return m.get_instance_id()).min()
		item.link_order = s.link_order
		item.group_size = team.size()
	return item


static func state(game: Game) -> Dictionary:
	var cols := []
	for c in game.columns.size():
		var lane := []
		for s in game.columns[c]:
			lane.append(describe(s,game.level))
		# На трубе написано только количество. В прогноз цвет не попадает.
		if game.pipes.has(c):
			for i in game.pipes[c].stock.size():
				lane.append({"hidden":true,"color":"","ammo":0,"lock":"","pipe":true})
		cols.append(lane)
	var slots := []
	var seen := {}
	for s in game.slots:
		if not s or seen.has(s): continue
		var team := game.launch_order(s)
		if team.any(func(m): return m.state != Shooter.State.IN_SLOT): continue
		var group := []
		for m in team:
			seen[m] = true
			group.append(describe(m,game.level))
		slots.append(group)
	return {"cols":cols,"slots":slots,"free":game.belt_limit-game.on_belt_count()}


# Перед нажатием сравниваем множество доступных ходов и порядок участников.
func options(game: Game, sim) -> Dictionary:
	var view := state(game)
	var predicted := {}
	for action in Model.actions(sim,board,view.cols,view.slots,view.free):
		var ids: Array = action.group.map(func(s): return s.id)
		predicted[ids] = action
	var actual := {}
	var choices := game.slots.filter(func(s): return s != null)
	for col in game.columns:
		if col: choices.append(col[0])
	for s in choices:
		var team := game.launch_order(s)
		if team.size() <= view.free and team.all(func(m): return game.can_go(m,team)):
			actual[team.map(func(m): return m.get_instance_id())] = true
	if actual.size() != predicted.size() or not actual.has_all(predicted.keys()):
		return {}
	return {"actions":predicted,"pending":game.pending.size(),"pipe":game.pipe_stock,"outlets":game.pipes.keys(),
		"sizes":game.columns.map(func(c): return c.size())}


func launched(game: Game, before: Dictionary) -> bool:
	var team := game.pending.slice(before.pending)
	var ids := team.map(func(s): return s.get_instance_id())
	if not before.actions.has(ids): return false
	var action: Dictionary = before.actions[ids]
	for i in team.size():
		var s: Shooter = team[i]
		var item: Dictionary = action.group[i]
		if item.ammo != s.ammo or item.color != s.color: return false
		if parked.has(s) != (action.slot >= 0): return false
		parked.erase(s)
		ammo[s] = item.ammo
	for c in action.columns:
		before.sizes[c] -= 1
	for c in before.sizes.size():
		if before.sizes[c] == 0 and c in before.outlets:
			dispensed += 1
			before.pipe -= 1
			before.sizes[c] += 1
		if before.sizes[c] != game.columns[c].size(): return false
	launches += 1
	linked += int(team.size() > 1)
	largest = maxi(largest,team.size())
	return game.pipe_stock == before.pipe and game.slots.filter(func(s): return s != null) == parked


func advance(game: Game) -> void:
	if block_pipe:
		block_pipe.advance(DT)
		for i in range(pipe_shots.size() - 1, -1, -1):
			var shot: Array = pipe_shots[i]
			shot[1] += DT
			if shot[1] >= Game.BULLET_TIME:
				block_pipe.impact(shot[0])
				pipe_shots.remove_at(i)
		block_pipe.commit()
	if game.time_label:
		clock = maxf(0.0,clock-DT)
		if clock == 0.0: return
	var waiting := game.pipe_stock
	for col in game.columns:
		waiting += col.size()
	var boost := waiting+ammo.size() <= Game.ENDGAME_SHOOTERS
	var speed := move_toward(game.belt_speed,Game.SPEED*(Game.ENDGAME_BOOST if boost else 1.0),Game.ACCELERATION*DT)
	concurrent += int(game.belt.size() > 1)
	for s in game.belt:
		if not ammo.has(s): continue
		var distance: float = s.distance
		var lane: Vector2i = s.last_lane
		var delta := speed*DT
		while delta > 0.0:
			var step := minf(delta,minf(0.5,Game.FIELD/board.size))
			delta -= step
			distance += step
			if distance >= game.conveyor.exit_distance:
				if waiting > 0 or ammo.size() > Game.ENDGAME_SHOOTERS or s.linked.any(func(m): return parked.has(m)):
					if parked.size() == Level.SLOTS:
						overflow = true
						return
					parked.append(s)
					returns += 1
					break
			if distance >= game.conveyor.length:
				distance -= game.conveyor.length
			var next := game.conveyor.lane_at(distance)
			if next == lane: continue
			lane = next
			if lane.x < 0 or ammo[s] <= 0: continue
			var target := board.first_block(lane.x, lane.y)
			var impact := board.hit(target, s.color)
			if impact == Level.Hit.MISS: continue
			if block_pipe and impact == Level.Hit.BLOCK:
				pipe_shots.append([target, 0.0])
			ammo[s] -= 1
			if ammo[s] == 0 and s.linked.all(func(m): return ammo[m] == 0):
				for member in s.linked:
					ammo.erase(member)
					parked.erase(member)
				ammo.erase(s)
				break


func agrees(game: Game) -> bool:
	if block_pipe:
		if game.block_pipe == null or block_pipe.reserved != game.block_pipe.reserved: return false
		if not board.sources.is_empty():
			if board.pipe_bodies != game.level.pipe_bodies or board.pipe_cost() != game.level.pipe_cost(): return false
			for i in block_pipe.ports.size():
				var a = block_pipe.ports[i]
				var b = game.block_pipe.ports[i]
				if a.stock != b.stock or a.pending != b.pending: return false
		elif block_pipe.stock != game.block_pipe.stock or block_pipe.pending != game.block_pipe.pending: return false
		if board.pipe_extra != game.level.pipe_extra or board.pipe_area != game.level.pipe_area: return false
		if board.cells != game.level.cells: return false
	if board.barrier_lengths != game.level.barrier_lengths: return false
	if not is_equal_approx(game.time_left,clock): return false
	if game.finished != (overflow or (game.time_label != null and clock == 0.0)): return false
	if game.board_cleared != (total == board.destroyed) or game.blocks_remaining != total-board.destroyed:
		return false
	if game.slots.filter(func(s): return s != null) != parked: return false
	if not overflow and game.on_belt_count()+parked.size() != ammo.size(): return false
	for s in ammo:
		if not is_instance_valid(s) or s.ammo != ammo[s] or s.slot != parked.find(s): return false
	return true
