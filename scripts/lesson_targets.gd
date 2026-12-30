extends RefCounted

# На разных вариантах очереди подходящая панда и положение цели меняются.
const GROUPS := {"pair":2, "triple":3, "quad":4, "quint":5}


static func around(game: Game, point: Vector3, extent: float) -> Rect2:
	var center := game.camera.unproject_position(point)
	var radius := maxf(31, extent * game.get_viewport().get_visible_rect().size.x / game.camera.size)
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)


static func frame(game: Game, key: String) -> Rect2:
	var board := game.level
	var area := Rect2()
	if GROUPS.has(key) or key == "hidden":
		for column in game.columns:
			for panda: Shooter in column:
				if key == "hidden" and panda.hideable and panda.visible:
					return around(game, panda.global_position, Game.BIG)
				if panda.linked.size() + 1 == GROUPS.get(key, 0) and panda.visible:
					area = around(game, panda.global_position, Game.BIG)
					for other in panda.linked:
						area = area.merge(around(game, other.global_position, Game.BIG))
					return area
		return area
	if key == "pipes":
		for pipe in game.pipes.values():
			if pipe.visible:
				return around(game, pipe.global_position + Vector3.UP, Game.BIG)
		return area
	if key == "walls" and not board.walls.is_empty():
		# Показываем одну стену крупно, без рамки вокруг всего рисунка.
		var side: int = board.walls.keys()[0].x
		for lane in board.walls:
			if board.wall_section > 0 and lane.x != side:
				continue
			var point := game.grid.to_global(game.grid.wall_center(lane))
			var part := around(game, point, game.grid.scale.x)
			area = area.merge(part) if area.has_area() else part
		return area
	if key == "gates" and not board.barrier_keys.is_empty():
		# В уроке подсвечиваем планку, в которую выбранная панда действительно попадёт.
		var first := action(game, key)
		if first == null:
			return area
		var after := board.copy_board()
		after.simulate_lap(first.color, first.ammo)
		for side in 4:
			if after.barrier_lengths[side] == board.barrier_lengths[side]:
				continue
			for lane in board.size:
				if not board.barrier_blocks(side, lane):
					continue
				var pos := game.grid.cell_to_world(Vector2i(board.size + side, lane))
				var region := around(game, pos, game.grid.scale.x)
				area = area.merge(region) if area.has_area() else region
			return area
		return area
	var cells := []
	match key:
		"durability":
			# В разных очередях доступна защита разных цветов.
			cells = board.covers.keys().slice(0, 1)
			var selected := action(game, key)
			if selected:
				var preview := board.copy_board()
				preview.simulate_lap(selected.color, selected.ammo)
				for covered in board.covers:
					if preview.covers.get(covered, 0) < board.covers[covered]:
						cells = [covered]
						break
		"keys": cells = board.keys.keys().slice(0, 1)
		"generators":
			if not board.sources.is_empty():
				var box: Rect2i = board.sources[0].area
				cells = [box.position, box.end - Vector2i.ONE]
			else:
				cells = board.generators.keys().slice(0, 1)
		"hidden_blocks": cells = board.hidden_blocks.keys().slice(0, 1)
		"ice": cells = board.ice.keys().slice(0, 1)
		"snake": cells = board.snake
		"egg_boxes", "gates":
			var boxes := board.egg_counts if key == "egg_boxes" else board.gates
			if not boxes.is_empty():
				var box: Rect2i = boxes.keys()[0]
				cells = [box.position, box.end - Vector2i.ONE]
	for cell in cells:
		var span: Rect2i = board.plates.get(cell, board.vaults.get(cell, Rect2i(cell, Vector2i.ONE)))
		if board.outlets.has(cell):
			span = board.outlets[cell]
		if board.glacier.has_area() and board.ice.has(cell):
			span = board.glacier
		var patch := around(game, game.grid.cell_to_world(cell), game.grid.scale.x * 0.78)
		if span.get_area() > 1:
			patch = patch.merge(around(game, game.grid.cell_to_world(span.end - Vector2i.ONE), game.grid.scale.x * 0.78))
		area = area.merge(patch) if area.has_area() else patch
	return area


# Не предлагаем ход наугад. Проверяем, изменится ли нужное препятствие за круг.
static func action(game: Game, key: String) -> Shooter:
	var board := game.level
	for column in game.columns:
		if column.is_empty():
			continue
		var panda: Shooter = column[0]
		var group := game.launch_order(panda)
		if group.size() > game.belt_limit or not group.all(func(s): return game.can_go(s, group)):
			continue
		if GROUPS.has(key):
			if group.size() == GROUPS[key]:
				return panda
			continue
		if key == "pipes":
			if column.size() == 1 and game.pipes.has(panda.column):
				return panda
			continue
		if group.size() != 1:
			continue
		var preview := board.copy_board()
		if preview.simulate_lap(panda.color, panda.ammo) == 0:
			continue
		match key:
			"durability":
				if preview.covers != board.covers: return panda
			"keys":
				if preview.keys != board.keys: return panda
			"gates":
				if preview.barrier_lengths != board.barrier_lengths or preview.gates != board.gates: return panda
			"generators":
				if not preview.sources.is_empty():
					preview.settle_block_pipe()
					if preview.pipe_extra < board.pipe_extra:
						return panda
				elif preview.generators != board.generators: return panda
			"hidden_blocks":
				if preview.hidden_blocks != board.hidden_blocks: return panda
			"snake":
				if preview.snake != board.snake: return panda
			"walls": return panda
			"egg_boxes":
				if preview.covers != board.covers or preview.egg_counts != board.egg_counts: return panda
			"ice":
				if not board.ice.is_empty():
					var cell: Vector2i = board.ice.keys()[0]
					if preview.ice.get(cell, 0) < board.ice[cell]: return panda
	return null
