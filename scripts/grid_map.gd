class_name Board
extends Node3D

# Каждый цвет рисуем одним вызовом. В начале буфера держим только оставшиеся блоки.
const BLOCK_SIZE := Vector3(0.9, 0.6, 0.9)
const BLOCK_RADIUS := 0.14

const ObstacleIcon = preload("res://scripts/obstacle_icon.gd")
var key_icons: Dictionary[Vector2i, Sprite3D] = {}
var cover_cells: Dictionary[Vector2i, Label3D] = {}
var counters: Dictionary[Vector2i, Label3D] = {}
var masks: Dictionary[Vector2i, int] = {}
var mask_layer: MultiMesh
var question_layer: MultiMesh
const BarrierView = preload("res://scripts/barrier_view.gd")
var barriers: BarrierView
const Serpent = preload("res://scripts/serpent_view.gd")

class SnakeView:
	var model: Serpent
	var path: Array[Vector2i]

var snakes: Array[SnakeView] = []
var snake_cells := {}
const EggTray := preload("res://scripts/egg_tray.gd")
var trays: Dictionary[Rect2i, EggTray] = {}
var pockets: Dictionary[Vector2i, Rect2i] = {}
var eggs_left: Dictionary[Rect2i, int] = {}
var rail_gap := Conveyor.DEFAULT_GAP
var frost: Dictionary[Vector2i, int] = {}
var ice_layers: Dictionary[Vector2i, int] = {}
var ice_rims: MultiMesh
var ice_marks: MultiMesh
var big_blocks: Dictionary[Vector2i, MeshInstance3D] = {}
var glacier_view: Node3D
var glacier_number: Label3D
var level: Level
var blocks := {}  # клетка -> [MultiMesh, индекс, исходный оттенок], у яиц свой слой
var batch_cells: Dictionary[MultiMesh, Array] = {}


# field — сторона поля в мире: она постоянная, а блоки масштабируются, чтобы влезть в неё.
func build_level(new_level: Level, field: float, gap := Conveyor.DEFAULT_GAP) -> void:
	rail_gap = gap
	level = new_level
	for child in get_children():
		child.queue_free()
	blocks.clear()
	batch_cells.clear()

	scale = Vector3.ONE * field / level.size
	# Клетка (0, 0) в левом верхнем углу, центр поля в начале координат.
	position = Vector3(-field / 2.0, 0, -field / 2.0)

	var cells_by_color := {}
	for row in level.size:
		for col in level.size:
			var color := level.get_cell(col, row)
			if color != "" and not level.egg_cells.has(Vector2i(col, row)) and not level.plates.has(Vector2i(col, row)):
				if not cells_by_color.has(color):
					cells_by_color[color] = []
				cells_by_color[color].append(Vector2i(col, row))

	var mesh := RoundedBox.make(BLOCK_SIZE, BLOCK_RADIUS, 1)
	for color in cells_by_color:
		var cells: Array = cells_by_color[color]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.use_colors = true
		multimesh.instance_count = cells.size()
		batch_cells[multimesh] = cells
		for i in cells.size():
			multimesh.set_instance_transform(i, Transform3D(Basis(), cell_center(cells[i])))
			var tint := block_tint(cells[i], color)
			multimesh.set_instance_color(i, tint)
			blocks[cells[i]] = [multimesh, i, tint]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.set_meta("base_color", Level.COLORS[color])
		instance.material_override = block_material(Level.COLORS[color])
		add_child(instance)
	build_barriers()
	build_walls()
	build_eggs()
	build_ice()
	build_masks(mesh)
	build_snake()
	build_covers()
	counters.clear()
	for span in level.gates:
		build_counter(span, level.gates[span], false)
	for cell in level.generators:
		build_counter(level.outlets.get(cell, Rect2i(cell, Vector2i.ONE)), level.generators[cell], true)
	key_icons.clear()
	for cell in level.keys:
		var pocket := level.vaults.has(cell)
		var icon := ObstacleIcon.make(level.keys[cell], false, 2.15 if pocket else 1.15)
		icon.position = cell_center(cell) + (Vector3(0.5, 0.4, 0.5) if pocket else Vector3.UP * 0.4)
		icon.set_meta("key_id", level.keys[cell])
		key_icons[cell] = icon
		add_child(icon)


# Счётчик меняется при попадании, даже если следующий выстрел уже рассчитан.
func build_covers() -> void:
	cover_cells.clear()
	big_blocks.clear()
	for cell in level.covers:
		if level.egg_cells.has(cell):
			continue
		var span: Rect2i = level.plates.get(cell, Rect2i(cell, Vector2i.ONE))
		var center := cell_center(cell) + Vector3(span.size.x - 1, 0, span.size.y - 1) * 0.5
		if span.get_area() > 1:
			var block := MeshInstance3D.new()
			block.mesh = RoundedBox.make(Vector3(span.size.x - 0.09, 0.65, span.size.y - 0.09), BLOCK_RADIUS, 2)
			block.position = center
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Level.COLORS[level.get_cell(cell.x, cell.y)]
			mat.roughness = 0.25
			block.material_override = mat
			add_child(block)
			big_blocks[cell] = block
		var number := Label3D.new()
		number.text = str(span.get_area() + level.covers[cell])
		number.font = Shooter.NUMBERS_FONT
		number.font_size = 80
		number.outline_size = 19
		number.outline_modulate = Color("20192e")
		number.no_depth_test = true
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.pixel_size = 0.025 if span.get_area() >= 9 else (0.020 if span.get_area() == 4 else 0.015)
		number.position = center + Vector3.UP * 0.35
		number.set_meta("span", span)
		add_child(number)
		for y in range(cell.y, span.end.y):
			for x in range(cell.x, span.end.x):
				cover_cells[Vector2i(x, y)] = number


func remove_cover(cell: Vector2i) -> void:
	if pockets.has(cell):
		trays[pockets[cell]].crack(cell)
		return
	if cover_cells.has(cell):
		var label := cover_cells[cell]
		label.text = str(maxi(1, int(label.text) - 1))


# Свет сверху слева. Границы цветовых пятен подчёркиваем один раз при сборке поля.
func block_tint(cell: Vector2i, key: String) -> Color:
	# На широких участках мягко меняем тон от освещённого угла к противоположному.
	var diagonal := cell.x + cell.y - (level.size - 1)
	var light := -signi(diagonal) if absi(diagonal) > level.size * 0.32 else 0
	# Те же четыре соседа без временных массивов и прямоугольников на каждый блок.
	var n := level.size
	var i := cell.y * n + cell.x
	light += int(cell.y + 1 < n and level.cells[i + n] == key)
	light -= int(cell.y > 0 and level.cells[i - n] == key)
	light += int(cell.x + 1 < n and level.cells[i + 1] == key)
	light -= int(cell.x > 0 and level.cells[i - 1] == key)
	light = clampi(light, -2, 2)
	var base: Color = Level.COLORS[key]
	if light > 0:
		return base.lightened(0.085 * light)
	return base.darkened(-0.055 * light)


# Сравнение без пересборки поля, даже когда блоки уже в процессе удаления.
func toggle_shading() -> void:
	level.shaded_blocks = not level.shaded_blocks
	for batch in get_children():
		if batch.has_meta("base_color") and not batch.is_queued_for_deletion():
			batch.material_override = block_material(batch.get_meta("base_color"))


func block_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if level.shaded_blocks:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
	else:
		mat.albedo_color = color
	# Лёгкий глянец: блики на скруглённых краях (без clearcoat — на телефонах он дорогой).
	mat.roughness = 0.25
	mat.metallic_specular = 0.4
	return mat


func remove_block(cell: Vector2i) -> void:
	if cover_cells.has(cell):
		var label := cover_cells[cell]
		var span: Rect2i = label.get_meta("span")
		for y in range(span.position.y, span.end.y):
			for x in range(span.position.x, span.end.x):
				cover_cells.erase(Vector2i(x, y))
		label.queue_free()
		if big_blocks.has(span.position):
			big_blocks[span.position].queue_free()
			big_blocks.erase(span.position)
			return
	if pockets.has(cell):
		empty_pocket(cell)
		return
	if not blocks.has(cell):
		return
	var entry: Array = blocks[cell]
	blocks.erase(cell)
	var multimesh: MultiMesh = entry[0]
	var cells := batch_cells[multimesh]
	var index: int = entry[1]
	var last: Vector2i = cells.pop_back()
	if last != cell:
		cells[index] = last
		var moved: Array = blocks[last]
		moved[1] = index
		var place := Transform3D(Basis(), cell_center(last))
		if masks.has(last) or snake_cells.has(last):
			place = place.scaled_local(Vector3.ZERO)
		multimesh.set_instance_transform(index, place)
		multimesh.set_instance_color(index, moved[2])
	multimesh.visible_instance_count = cells.size()


# remove_block уплотняет MultiMesh. При восстановлении используем свободный хвост.
func restore_block(cell: Vector2i, batch: MultiMesh, key: String) -> void:
	var cells := batch_cells[batch]
	var index := cells.size()
	assert(not blocks.has(cell) and index < batch.instance_count)
	var tint := block_tint(cell, key)
	cells.append(cell)
	batch.set_instance_transform(index, Transform3D(Basis(), cell_center(cell)))
	batch.set_instance_color(index, tint)
	batch.visible_instance_count = cells.size()
	blocks[cell] = [batch, index, tint]

func build_barriers() -> void:
	barriers = null
	if level.barrier_keys.is_empty():
		return
	barriers = BarrierView.new()
	barriers.position = Vector3(level.size * 0.5, 0, level.size * 0.5)
	add_child(barriers)
	var specs := []
	for side in 4:
		var key := level.barrier_keys[side]
		if not key.is_empty():
			specs.append({"side": Level.BARRIER_SIDES[side], "color": Level.COLORS[key],
				"reverse": level.barrier_reversed[side], "offset": level.barrier_offsets[side],
				"length": level.barrier_spans[side]})
	var configured := barriers.configure(Vector2i.ONE * level.size, specs)
	assert(configured)
	# Восстановление уже начатого поля не должно возвращать сбитые участки.
	for side in 4:
		for i in level.barrier_spans[side] - level.barrier_lengths[side]:
			barriers.hit(Level.BARRIER_SIDES[side], Level.COLORS[level.barrier_keys[side]])
	barriers.advance(1.0)


func cell_to_world(cell: Vector2i) -> Vector3:
	if cell.x >= level.size:
		var side := cell.x - level.size
		var lane := level.barrier_lane(side, cell.y) + 0.5
		var outward: Vector3 = BarrierView.OUTWARD[Level.BARRIER_SIDES[side]]
		var point := barriers.position + outward * (level.size * 0.5 + BarrierView.OFFSET * barriers.thickness)
		point.y = BarrierView.AXLE_HEIGHT * barriers.thickness
		if side % 2 == 0:
			point.x = lane
		else:
			point.z = lane
		return to_global(point)
	return to_global(cell_center(cell))


# Середина клетки в координатах поля (как было у GridMap с клеткой 1×1×1).
func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.5, cell.y + 0.5)


func part(parent: Node3D, size: Vector3, pos: Vector3, tint: Color, radius: float) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = RoundedBox.make(size, radius, 2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.32
	piece.material_override = mat
	piece.position = pos
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece


func digits(parent: Node3D, count: int, width: float) -> Label3D:
	var label := Label3D.new()
	label.font = Shooter.NUMBERS_FONT
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 80
	label.pixel_size = width
	label.outline_size = 18
	label.outline_modulate = Color("20192e")
	label.text = str(count)
	parent.add_child(label)
	return label


# Подвижная часть ворот складывается к приводу. Линии открываются с противоположного конца.
func build_counter(span: Rect2i, count: int, refill: bool) -> void:
	var center := cell_center(span.position) + Vector3(span.size.x - 1, 0, span.size.y - 1) * 0.5
	var tint: Color = Level.COLORS[level.get_cell(span.position.x, span.position.y)]
	var device := Node3D.new()
	device.position = center + Vector3.UP * 0.46
	add_child(device)
	var label := digits(device, count, 0.023 if refill else 0.019)
	label.set_meta("span", span)
	label.set_meta("count", count)
	label.set_meta("total", count)
	label.set_meta("refill", refill)
	if refill:
		var w := float(span.size.x)
		var shell := part(device, Vector3.ONE * w, Vector3.ZERO, tint.darkened(0.19), w * 0.31)
		shell.scale.y = 0.39
		var lid := part(device, Vector3.ONE * w * 0.93, Vector3.UP * 0.24, tint, w * 0.27)
		lid.scale.y = 0.34
		var top := Vector3(0, w * 0.21, -w * 0.30)
		oval(device, Vector3(0.65, 0.28, 0.57) * w, top, tint.darkened(0.48))
		oval(device, Vector3(0.54, 0.26, 0.47) * w, top + Vector3.UP * 0.13, tint.lightened(0.17))
		oval(device, Vector3(0.24, 0.07, 0.09) * w, top + Vector3(-0.06, 0.16 + w * 0.12, -0.08), tint.lightened(0.65))
		part(device, Vector3(0.53, 0.12, 0.09) * w, Vector3(0, w * 0.14, w * 0.39), tint.darkened(0.55), w * 0.04)
		label.position = Vector3(0, w * 0.34, w * 0.12)
		label.pixel_size = 0.009 * maxf(1.7, w)
	else:
		var width := float(span.get_area())
		if span.size.x == 1:
			device.rotation.y = -PI / 2
		var bar := Node3D.new()
		bar.position.x = width / 2.0
		device.add_child(bar)
		label.set_meta("bar", bar)
		part(bar, Vector3(width, 0.42, 1.20), Vector3(-width * 0.5, 0, 0), tint, 0.16)
		for i in range(1, span.get_area(), 2):
			part(bar, Vector3(0.82, 0.13, 1.05), Vector3(-i - 0.5, 0.18, 0), Color("fff3dc"), 0.04)
		part(device, Vector3(1.72, 0.77, 1.72), Vector3(width * 0.5 - 0.5, 0.23, 0), tint.darkened(0.15), 0.27)
		label.position = Vector3(width * 0.5 - 0.5, 0.68, 0)
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			counters[Vector2i(x, y)] = label


func tick_device(cell: Vector2i) -> void:
	var label := counters[cell]
	var span: Rect2i = label.get_meta("span")
	var left := int(label.get_meta("count")) - 1
	var device := label.get_parent() as Node3D
	label.set_meta("count", left)
	label.text = str(left)
	if label.has_meta("motion"):
		var previous: Tween = label.get_meta("motion")
		previous.kill()
	var motion := device.create_tween()
	label.set_meta("motion", motion)
	if label.get_meta("refill"):
		device.scale = Vector3(0.9, 1.18, 0.90)
		motion.tween_property(device, "scale", Vector3.ONE, 0.10)
	else:
		var bar: Node3D = label.get_meta("bar")
		var opened := Level.gate_open_lanes(span, left, label.get_meta("total"))
		var fraction := 1.0 - float(opened) / span.get_area()
		motion.tween_property(bar, "scale:x", maxf(0.001, fraction), 0.08)
	if left > 0:
		return
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			counters.erase(Vector2i(x, y))
	label.hide()
	motion.tween_property(device, "scale", Vector3.ONE * 0.01, 0.08)
	motion.tween_callback(device.queue_free)


func obstacle_layer(mesh: Mesh, count: int, color: Color, tinted := false, parent: Node3D = null) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = tinted
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = tinted
	material.vertex_color_is_srgb = tinted
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(node)
	return batch


# Два общих слоя для всех масок. Под ними настоящие блоки сжаты до нуля,
# поэтому переключение освещения не выдаёт их цвет.
func build_masks(mesh: Mesh) -> void:
	masks.clear()
	mask_layer = null
	question_layer = null
	if level.hidden_blocks.is_empty():
		return
	var glyph := TextMesh.new()
	glyph.font = Shooter.NUMBERS_FONT
	glyph.text = "?"
	glyph.pixel_size = 0.012
	glyph.font_size = 72
	glyph.depth = 0.04
	mask_layer = obstacle_layer(mesh, level.hidden_blocks.size(), Shooter.MYSTERY)
	question_layer = obstacle_layer(glyph, level.hidden_blocks.size(), Color("adfff1"))
	for cell in level.hidden_blocks:
		var index := masks.size()
		masks[cell] = index
		var place := Transform3D(Basis(), cell_center(cell))
		mask_layer.set_instance_transform(index, place)
		question_layer.set_instance_transform(index, Transform3D(Basis(Vector3.RIGHT, -PI / 2), place.origin + Vector3.UP * 0.37))
		blocks[cell][0].set_instance_transform(blocks[cell][1], place.scaled_local(Vector3.ZERO))


func reveal_block(cell: Vector2i) -> void:
	if not masks.has(cell):
		return
	var index := masks[cell]
	masks.erase(cell)
	var place := Transform3D(Basis(), cell_center(cell))
	mask_layer.set_instance_transform(index, place.scaled_local(Vector3.ZERO))
	question_layer.set_instance_transform(index, place.scaled_local(Vector3.ZERO))
	if blocks.has(cell):
		blocks[cell][0].set_instance_transform(blocks[cell][1], place)


func oval(parent: Node3D, size: Vector3, pos: Vector3, tint: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radial_segments = 24
	shape.rings = 12
	piece.mesh = shape
	piece.scale = size
	piece.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.31
	piece.material_override = mat
	parent.add_child(piece)
	return piece


func build_snake() -> void:
	snakes.clear()
	snake_cells.clear()
	for path in [level.snake, level.second_snake]:
		if not path.is_empty():
			build_serpent(path)


func build_serpent(path: Array[Vector2i]) -> void:
	var view := SnakeView.new()
	view.path = path.duplicate()
	snakes.append(view)
	for cell in path:
		snake_cells[cell] = view
		var segment: Array = blocks[cell]
		var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell))
		segment[0].set_instance_transform(segment[1], hidden)
	view.model = Serpent.new()
	add_child(view.model)
	view.model.setup(path, level.get_cell(path[0].x, path[0].y))


func retreat_snake(cell: Vector2i) -> void:
	# Попадания залпа могут прийти в обратном порядке. Убираем по одной клетке у головы.
	var view: SnakeView = snake_cells[cell]
	remove_block(view.path.pop_back())
	view.model.retreat(view.path.size())


# Нумерация по ходу ленты. Дерево остаётся между краем поля и поручнем.
func wall_depth() -> float:
	var size := level.wall_section if level.wall_section else 2
	return minf(size, (rail_gap - Conveyor.RAIL_WIDTH * 0.5 - 0.02) / scale.x)


func wall_center(lane: Vector2i) -> Vector3:
	var center := Vector3(level.size * 0.5, 0, level.size * 0.5)
	var turn := Basis(Vector3.UP, lane.x * PI * 0.5)
	var half := wall_depth() * 0.5
	return center + turn * Vector3(lane.y + 0.5 - center.x, half, center.z + half)


# На старых картах делим пролёт поровну, например пять линий на три бруска.
# Края совпадают с первой и последней закрытыми линиями даже при нечётной длине.
func wall_section_poses() -> Array[Array]:
	var size := level.wall_section if level.wall_section else 2
	var depth := wall_depth()
	var poses: Array[Array] = [[], [], [], []]
	for start in level.walls:
		if level.walls.has(start - Vector2i.DOWN):
			continue
		var length := 1
		while level.walls.has(start + Vector2i.DOWN * length):
			length += 1
		var count := ceili(float(length) / size)
		var width := float(length) / count
		var origin := wall_center(start)
		origin.y = 0.0
		var dir := Basis(Vector3.UP, start.x * PI * 0.5) * Vector3.RIGHT
		var stretch := Vector3(width, depth, depth) / size
		if start.x % 2:
			stretch = Vector3(depth, depth, width) / size
		for i in count:
			var pos := origin + dir * ((i + 0.5) * width - 0.5)
			poses[(start.x + i) % poses.size()].append(Transform3D(Basis.from_scale(stretch), pos))
	return poses


func build_walls() -> void:
	if level.walls.is_empty():
		return
	var size := level.wall_section if level.wall_section else 2
	var kit: Node3D = load("res://models/wall_kit.glb").instantiate()
	var poses := wall_section_poses()
	for i in poses.size():
		if poses[i].is_empty():
			continue
		var source := kit.get_node("Брусок %d×%d · %d" % [size, size, i + 1]) as MeshInstance3D
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = source.mesh
		batch.instance_count = poses[i].size()
		for j in batch.instance_count:
			batch.set_instance_transform(j, poses[i][j])
		var layer := MultiMeshInstance3D.new()
		layer.name = "WallWood%d" % (i + 1)
		layer.multimesh = batch
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(layer)
	kit.free()


# Для старых карт сохраняем по одной цели на клетку. Под лотком кубиков нет.
func build_eggs() -> void:
	trays.clear()
	pockets = level.egg_cells.duplicate()
	eggs_left = level.egg_counts.duplicate()
	for box in eggs_left:
		var tray := EggTray.new()
		add_child(tray)
		tray.build(level, box)
		trays[box] = tray


func empty_pocket(cell: Vector2i) -> void:
	var box := pockets[cell]
	var tray := trays[box]
	if not tray.break_shell(cell):
		return
	eggs_left[box] -= 1
	if eggs_left[box] > 0:
		return
	eggs_left.erase(box)
	trays.erase(box)
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			pockets.erase(Vector2i(x, y))
	tray.finish()



# Рамка оставляет видимым цвет цели. Снизу по одному кристаллу на слой.
func build_ice() -> void:
	frost.clear()
	ice_layers = level.ice.duplicate()
	ice_rims = null
	ice_marks = null
	if level.glacier.has_area():
		var span := level.glacier
		glacier_view = Node3D.new()
		add_child(glacier_view)
		var center := cell_center(span.position) + Vector3(span.size.x - 1, 0, span.size.y - 1) * 0.5
		glacier_number = digits(glacier_view, ice_layers[span.position], 0.060)
		glacier_number.position = center + Vector3.UP
		var tiles := obstacle_layer(RoundedBox.make(Vector3(0.99, 0.41, 0.99), 0.14, 2), span.get_area(), Color.WHITE, true, glacier_view)
		var glints := obstacle_layer(RoundedBox.make(Vector3(0.14, 0.08, 0.85), 0.035, 1), span.get_area(), Color("c3fbff"), false, glacier_view)
		var i := 0
		for x in range(span.position.x, span.end.x):
			for y in range(span.position.y, span.end.y):
				var pos := cell_center(Vector2i(x, y)) + Vector3.UP * 0.57
				tiles.set_instance_transform(i, Transform3D(Basis(), pos))
				tiles.set_instance_color(i, Color("22c6ef").lightened(0.08 * ((x * 7 + y * 3) % 5)))
				var turn := -0.85 + (i * 13 % 9) * 0.19
				glints.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn), pos + Vector3(-0.15, 0.22, -0.09)))
				i += 1
		return
	if ice_layers.is_empty():
		return
	var edge := RoundedBox.make(Vector3(0.94, 0.13, 0.135), 0.045, 1)
	ice_rims = obstacle_layer(edge, 4 * ice_layers.size(), Level.COLORS.T)
	var crystal := RoundedBox.make(Vector3(0.14, 0.09, 0.14), 0.025, 1)
	ice_marks = obstacle_layer(crystal, 4 * ice_layers.size(), Level.COLORS.W)
	for cell in ice_layers:
		var first := frost.size() * 4
		frost[cell] = first
		var center := cell_center(cell)
		for i in 4:
			var turn := Basis(Vector3.UP, i * PI * 0.5)
			var pos := center + turn * Vector3(0, 0.36, 0.41)
			ice_rims.set_instance_transform(first + i, Transform3D(turn, pos))
			var mark := Transform3D(Basis.from_scale(Vector3.ZERO), center)
			if i < ice_layers[cell]:
				var offset := 0.21 * (i - (ice_layers[cell] - 1) * 0.5)
				mark = Transform3D(Basis(Vector3.UP, PI / 4), center + Vector3(offset, 0.46, 0.32))
			ice_marks.set_instance_transform(first + i, mark)


func melt_ice(cell: Vector2i) -> void:
	if is_instance_valid(glacier_view) and not glacier_view.is_queued_for_deletion():
		ice_layers[cell] -= 1
		glacier_number.text = str(ice_layers[cell])
		if ice_layers[cell] == 0:
			ice_layers.clear()
			glacier_number.hide()
			var burst := glacier_view.create_tween()
			burst.tween_property(glacier_view, "position:y", 0.5, 0.055)
			burst.tween_property(glacier_view, "position:y", -1.6, 0.085)
			burst.tween_callback(glacier_view.queue_free)
		return
	var first := frost[cell]
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell))
	ice_layers[cell] -= 1
	ice_marks.set_instance_transform(first + ice_layers[cell], gone)
	if ice_layers[cell] == 0:
		for i in 4:
			ice_rims.set_instance_transform(first + i, gone)
		frost.erase(cell)
		ice_layers.erase(cell)
