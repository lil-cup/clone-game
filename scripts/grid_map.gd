class_name Board
extends Node3D

# Каждый цвет рисуем одним вызовом. В начале буфера держим только оставшиеся блоки.
const BLOCK_SIZE := Vector3(0.9, 0.6, 0.9)
const BLOCK_RADIUS := 0.14

const Trials = preload("res://scripts/trials.gd")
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
	var joints: MultiMesh
	var head: MeshInstance3D
	var nest: MeshInstance3D
	var retreat: Tween

var snakes: Array[SnakeView] = []
var snake_cells := {}
var trays: Dictionary[Rect2i, int] = {}
var pockets: Dictionary[Vector2i, Rect2i] = {}
var socket_indices: Dictionary[Vector2i, int] = {}
var eggs_left: Dictionary[Rect2i, int] = {}
var tray_layer: MultiMesh
var socket_layer: MultiMesh
var wall_layer: MultiMesh
var frost: Dictionary[Vector2i, int] = {}
var ice_layers: Dictionary[Vector2i, int] = {}
var ice_rims: MultiMesh
var ice_marks: MultiMesh
var big_blocks: Dictionary[Vector2i, MeshInstance3D] = {}
var cracks: Dictionary[Vector2i, Node3D] = {}
var glacier_view: Node3D
var glacier_number: Label3D
var level: Level
var blocks := {}  # клетка -> [MultiMesh, индекс, исходный оттенок], у яиц свой слой
var batch_cells: Dictionary[MultiMesh, Array] = {}


# field — сторона поля в мире: она постоянная, а блоки масштабируются, чтобы влезть в неё.
func build_level(new_level: Level, field: float) -> void:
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
		crack_shell(cell)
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
	if not blocks.has(cell):
		return
	var entry: Array = blocks[cell]
	blocks.erase(cell)
	if pockets.has(cell):
		empty_pocket(cell)
	var multimesh: MultiMesh = entry[0]
	if not batch_cells.has(multimesh):
		# У яиц индексы привязаны к ячейкам лотка.
		multimesh.set_instance_transform(entry[1], Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell)))
		return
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
	if pockets.has(cell):
		return to_global(egg_center(cell))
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
	for view in snakes:
		if view.retreat:
			view.retreat.kill()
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
	var start := view.path[0]
	var tint: Color = Level.COLORS[level.get_cell(start.x, start.y)]
	if (Trials.active >= 0 and Trials.point == Trials.PREVIEW) or (Trials.active < 0 and level.index in [103, 107, 112, 116]):
		for cell in path:
			var segment: Array = blocks[cell]
			segment[0].set_instance_transform(segment[1], Transform3D(Basis.from_scale(Vector3.ZERO),cell_center(cell)))
		view.model = Serpent.new()
		add_child(view.model)
		view.model.setup(path,level.get_cell(start.x,start.y))
		return
	var ring := TorusMesh.new()
	ring.inner_radius = 0.73
	ring.outer_radius = 1.09
	ring.rings = 24
	ring.ring_segments = 8
	view.nest = MeshInstance3D.new()
	view.nest.mesh = ring
	view.nest.position = cell_center(start) + Vector3.UP * 0.71
	var rim := StandardMaterial3D.new()
	rim.albedo_color = tint.lightened(0.35)
	view.nest.material_override = rim
	add_child(view.nest)
	oval(view.nest, Vector3(1.63, 0.28, 1.63), Vector3.ZERO, Color("231e3a"))
	for cell in view.path:
		var block: Array = blocks[cell]
		block[0].set_instance_transform(block[1], Transform3D(Basis().scaled(Vector3.ZERO), cell_center(cell)))
	# Скруглённые звенья перекрываются на поворотах.
	var stripe := tint.darkened(0.18) if tint.get_luminance() > 0.65 else tint.lightened(0.29)
	var tube := CapsuleMesh.new()
	tube.radius = 0.64
	tube.height = 1.0 + tube.radius * 2.0
	tube.radial_segments = 16
	tube.rings = 5
	view.joints = obstacle_layer(tube, view.path.size() - 1, stripe)
	for i in range(1, view.path.size()):
		var a := cell_center(view.path[i-1])
		var b := cell_center(view.path[i])
		var turn := Basis(Vector3.RIGHT if a.x == b.x else Vector3.FORWARD, PI / 2.0)
		view.joints.set_instance_transform(i - 1, Transform3D(turn, (a + b) * 0.5 + Vector3.UP * 0.35))
	# Голова проходит весь шаг вместе с мордочкой, даже если исходный блок уже убран.
	view.head = oval(self, Vector3.ONE, cell_center(view.path.back()), tint)
	oval(view.head, Vector3(2.15, 1.4, 2.02), Vector3.UP * 0.27, tint)
	var face := Node3D.new()
	view.head.add_child(face)
	for side in [-1, 1]:
		var eye := Vector3(0.43 * side, 0.72, 0.03)
		oval(face, Vector3(0.65, 0.32, 0.78), eye + Vector3.UP * 0.29, Color.WHITE)
		oval(face, Vector3(0.43, 0.27, 0.52), eye + Vector3(0, 0.51, 0.05), Color("302543"))
		oval(face, Vector3.ONE * 0.17, eye + Vector3(-0.09, 0.67, -0.02), Color.WHITE)
	oval(face, Vector3(0.38, 0.12, 0.35), Vector3(0, 0.78, 0.85), Color("ff617a"))


func retreat_snake(cell: Vector2i) -> void:
	var view: SnakeView = snake_cells[cell]
	# Залп одного кадра может прилететь в обратном порядке. Маршрут закреплён за змейкой до конца раунда.
	if view.retreat:
		view.retreat.kill()
	remove_block(view.path.pop_back())
	if view.model:
		view.model.retreat(view.path.size())
		return
	if view.path.is_empty():
		view.retreat = create_tween().set_parallel()
		view.retreat.tween_property(view.head, "position", view.nest.position, 0.13)
		view.retreat.tween_property(view.head, "scale", Vector3.ZERO, 0.13)
		view.retreat.tween_property(view.nest, "scale", Vector3.ZERO, 0.10).set_delay(0.10)
		view.retreat.chain().tween_callback(view.head.queue_free)
		view.retreat.tween_callback(view.nest.queue_free)
		return
	view.joints.visible_instance_count = view.path.size() - 1
	view.retreat = create_tween()
	view.retreat.tween_property(view.head, "position", cell_center(view.path.back()), 0.09)


# Нумерация по ходу ленты. Поворот переносит нижний ряд на остальные стороны.
func wall_center(lane: Vector2i) -> Vector3:
	var center := Vector3(level.size * 0.5, 0.45, level.size * 0.5)
	var turn := Basis(Vector3.UP, lane.x * PI * 0.5)
	return center + turn * Vector3(lane.y + 0.5 - center.x, 0, center.z + 0.44)


func build_walls() -> void:
	wall_layer = null
	if level.walls.is_empty():
		return
	var count := level.walls.size()
	wall_layer = obstacle_layer(RoundedBox.make(Vector3(1.035, 1.15, 1.49), 0.2, 4), count, Color("8f5134"))
	var index := 0
	for lane in level.walls:
		var turn := Basis(Vector3.UP, lane.x * PI * 0.5)
		var pos := wall_center(lane)
		wall_layer.set_instance_transform(index, Transform3D(turn, pos))
		if not level.walls.has(lane - Vector2i.DOWN):
			var length := 1
			while level.walls.has(lane + Vector2i(0, length)):
				length += 1
			var middle := pos + turn * Vector3((length - 1) * 0.5, 0.49, 0)
			var rail := part(self, Vector3(length - 0.45, 0.59, 1.26), middle, Color("de9350"), 0.29)
			rail.basis = turn
			for i in range(3, length - 1, 3):
				var band := part(self, Vector3(0.19, 0.65, 1.37), pos + turn * Vector3(i - 0.5, 0.49, 0), Color("ffcb79"), 0.09)
				band.basis = turn
		for end in [-1, 1]:
			if not level.walls.has(lane + Vector2i(0, end)):
				var cap := part(self, Vector3(0.37, 1.43, 1.63), pos + turn * Vector3(end * 0.36, 0, 0), Color("78442e"), 0.17)
				cap.basis = turn
		index += 1


# Отдельные слои для коробок, лунок и всех цветов яиц. Визуальный остаток
# меняется при прилёте, даже если на поле уже рассчитан следующий выстрел.
# Коробка стоит у левого края рисунка. Расширяем лунки в сторону ленты.
func egg_center(cell: Vector2i) -> Vector3:
	var box := pockets[cell]
	var offset := Vector3(cell.x - box.end.x + 0.5, 0, cell.y - box.position.y - 0.5)
	return cell_center(cell) + offset * 0.39


func build_eggs() -> void:
	cracks.clear()
	trays.clear()
	socket_indices.clear()
	pockets = level.egg_cells.duplicate()
	eggs_left = level.egg_counts.duplicate()
	tray_layer = null
	socket_layer = null
	if pockets.is_empty():
		return
	tray_layer = obstacle_layer(RoundedBox.make(Vector3(1, 0.26, 1), 0.10, 2), eggs_left.size(), Color("dce5ff"))
	for box in eggs_left:
		var center := (egg_center(box.position) + egg_center(box.end - Vector2i.ONE)) * 0.5 + Vector3.UP * 0.27
		var shape := Basis.from_scale(Vector3(box.size.x * 1.39 + 0.23, 1, box.size.y * 1.39 + 0.23))
		tray_layer.set_instance_transform(trays.size(), Transform3D(shape, center))
		trays[box] = trays.size()
	var socket := CylinderMesh.new()
	socket.top_radius = 0.46
	socket.bottom_radius = 0.42
	socket.height = 0.08
	socket.radial_segments = 16
	socket_layer = obstacle_layer(socket, pockets.size(), Level.COLORS.N)
	var shell := SphereMesh.new()
	shell.radial_segments = 20
	shell.rings = 12
	var arrays := shell.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var v := points[i]
		points[i] = Vector3(v.x * (0.84 + 0.25 * v.z), v.y * 0.85, v.z * 0.91)
	arrays[Mesh.ARRAY_VERTEX] = points
	var egg := ArrayMesh.new()
	egg.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var eggs := obstacle_layer(egg, pockets.size(), Level.COLORS.W, true)
	var index := 0
	for cell in pockets:
		var pos := egg_center(cell) + Vector3.UP * 0.54
		socket_indices[cell] = index
		socket_layer.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 1.43), pos - Vector3.UP * 0.09))
		eggs.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 1.34), pos + Vector3.UP * 0.12))
		eggs.set_instance_color(index, Level.COLORS[level.get_cell(cell.x, cell.y)])
		blocks[cell] = [eggs, index]
		index += 1


func crack_shell(cell: Vector2i) -> void:
	if not cracks.has(cell):
		var fissure := Node3D.new()
		fissure.position = egg_center(cell) + Vector3.UP * 1.29
		fissure.scale = Vector3.ONE * 1.46
		add_child(fissure)
		cracks[cell] = fissure
	var mark := cracks[cell]
	var offset := 0.14 if mark.get_child_count() else -0.05
	for i in 3:
		var line := part(mark, Vector3(0.105, 0.06, 0.31), Vector3(offset, 0, (i - 1) * 0.21), Color("39233a"), 0.02)
		line.rotation.y = -0.52 if i == 1 else 0.52


func empty_pocket(cell: Vector2i) -> void:
	if cracks.has(cell):
		cracks[cell].queue_free()
		cracks.erase(cell)
	var box := pockets[cell]
	eggs_left[box] -= 1
	if eggs_left[box] > 0:
		return
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	tray_layer.set_instance_transform(trays[box], gone)
	trays.erase(box)
	eggs_left.erase(box)
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var pocket := Vector2i(x, y)
			socket_layer.set_instance_transform(socket_indices[pocket], gone)
			socket_indices.erase(pocket)
			pockets.erase(pocket)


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
