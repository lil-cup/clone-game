class_name Board
extends Node3D

# Поле из блоков. Все блоки одного цвета — один MultiMesh: рисуются одним вызовом,
# а сбитый блок просто сжимается в ноль. Раньше поле было GridMap, и он при каждом
# удалении пересобирал меш целого куска поля — когда стреляли несколько пушек сразу,
# игра подлагивала (особенно в браузере).

const BLOCK_SIZE := Vector3(0.9, 0.6, 0.9)
const BLOCK_RADIUS := 0.14

const ObstacleIcon = preload("res://scripts/obstacle_icon.gd")
var key_icons: Dictionary[Vector2i, Sprite3D] = {}
var cover_cells: Dictionary[Vector2i, Array] = {}
var counters: Dictionary[Vector2i, Label3D] = {}
var masks: Dictionary[Vector2i, int] = {}
var mask_layer: MultiMesh
var question_layer: MultiMesh
var snake_path: Array[Vector2i] = []
var joints: MultiMesh
var snake_head: MeshInstance3D
var face: Sprite3D
var nest: MeshInstance3D
var retreat: Tween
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
var cover_mesh: MultiMesh
var level: Level
var blocks := {}  # клетка -> [MultiMesh, номер блока в нём]


# field — сторона поля в мире: она постоянная, а блоки масштабируются, чтобы влезть в неё.
func build_level(new_level: Level, field: float) -> void:
	level = new_level
	for child in get_children():
		child.queue_free()
	blocks.clear()

	scale = Vector3.ONE * field / level.size
	# Клетка (0, 0) в левом верхнем углу, центр поля в начале координат.
	position = Vector3(-field / 2.0, 0, -field / 2.0)

	var cells_by_color := {}
	for row in level.size:
		for col in level.size:
			var color := level.get_cell(col, row)
			if color != "" and not level.egg_cells.has(Vector2i(col, row)):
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
		for i in cells.size():
			multimesh.set_instance_transform(i, Transform3D(Basis(), cell_center(cells[i])))
			multimesh.set_instance_color(i, block_tint(cells[i], color))
			blocks[cells[i]] = [multimesh, i]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.set_meta("base_color", Level.COLORS[color])
		instance.material_override = block_material(Level.COLORS[color])
		add_child(instance)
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
		build_counter(Rect2i(cell, Vector2i.ONE), level.generators[cell], true)
	key_icons.clear()
	for cell in level.keys:
		var protected := level.covers.has(cell)
		var icon := ObstacleIcon.make(level.keys[cell], false, 0.76 if protected else 1.05)
		icon.position = cell_center(cell) + Vector3(0, 0.4, -0.10 if protected else 0.0)
		icon.set_meta("key_id", level.keys[cell])
		key_icons[cell] = icon
		add_child(icon)


# Один общий слой с контрастными отметками защиты. На обычных картах ничего не создаём.
func build_covers() -> void:
	cover_cells.clear()
	cover_mesh = null
	if level.covers.is_empty():
		return
	cover_mesh = MultiMesh.new()
	cover_mesh.transform_format = MultiMesh.TRANSFORM_3D
	cover_mesh.use_colors = true
	cover_mesh.mesh = RoundedBox.make(Vector3.ONE, 0.22, 2)
	cover_mesh.instance_count = level.covers.size() * 4
	for cell in level.covers:
		var first := cover_cells.size() * 4
		cover_cells[cell] = [first]
		if level.covers[cell] == 2:
			cover_cells[cell].append(first + 1)
		cover_mesh.set_instance_color(first + 3, Level.COLORS[level.get_cell(cell.x, cell.y)])
		draw_armor(cell, first, level.covers[cell])
	var layer := MultiMeshInstance3D.new()
	layer.multimesh = cover_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	layer.material_override = material
	add_child(layer)


# Тёмная кромка отделяет броню от мозаики, середина сохраняет цвет цели.
func draw_armor(cell: Vector2i, first: int, layers: int) -> void:
	var widths := [2.26, 1.92, 1.36, 1.07] if layers == 2 else [2.12, 1.78, 1.31, 1.02]
	var colors := [Level.COLORS.N, Level.COLORS.Y if layers == 2 else Level.COLORS.W,
		Level.COLORS.N]
	for i in 4:
		var width: float = widths[i]
		var pos := cell_center(cell) + Vector3.UP * (0.34 + 0.052 * i)
		if i < 3:
			cover_mesh.set_instance_color(first + i, colors[i])
		cover_mesh.set_instance_transform(first + i, Transform3D(Basis.from_scale(Vector3(width, 0.045, width)), pos))


func remove_cover(cell: Vector2i) -> void:
	if not cover_cells.has(cell):
		return
	var first: int = cover_cells[cell][0]
	cover_cells[cell].pop_back()
	if not cover_cells[cell].is_empty():
		draw_armor(cell, first, 1)
		return
	for i in 4:
		cover_mesh.set_instance_transform(first + i, Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell)))
	cover_cells.erase(cell)


# Свет сверху слева. Границы цветовых пятен подчёркиваем один раз при сборке поля.
func block_tint(cell: Vector2i, key: String) -> Color:
	# На широких участках мягко меняем тон от освещённого угла к противоположному.
	var diagonal := cell.x + cell.y - (level.size - 1)
	var light := -signi(diagonal) if absi(diagonal) > level.size * 0.32 else 0
	for direction in [Vector2i.UP, Vector2i.LEFT]:
		light += int(same_color(cell - direction, key)) - int(same_color(cell + direction, key))
	light = clampi(light, -2, 2)
	var base: Color = Level.COLORS[key]
	if light > 0:
		return base.lightened(0.085 * light)
	return base.darkened(-0.055 * light)


func same_color(cell: Vector2i, key: String) -> bool:
	return Rect2i(0, 0, level.size, level.size).has_point(cell) and level.get_cell(cell.x, cell.y) == key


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
	if not blocks.has(cell):
		return
	var entry: Array = blocks[cell]
	blocks.erase(cell)
	if pockets.has(cell):
		empty_pocket(cell)
	var multimesh: MultiMesh = entry[0]
	multimesh.set_instance_transform(entry[1], Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell)))


func cell_to_world(cell: Vector2i) -> Vector3:
	return to_global(cell_center(cell))


# Середина клетки в координатах поля (как было у GridMap с клеткой 1×1×1).
func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.5, cell.y + 0.5)


# Счётчик живёт до прилёта последнего снаряда, независимо от прогноза в Level.
func build_counter(span: Rect2i, count: int, refill: bool) -> void:
	var center := cell_center(span.position) + Vector3(span.size.x - 1, 0, span.size.y - 1) * 0.5
	var rail := MeshInstance3D.new()
	var width := 1.15 if refill else 0.68
	rail.mesh = RoundedBox.make(Vector3(span.size.x - 1 + width, 0.18, span.size.y - 1 + width), 0.08, 2)
	rail.position = center + Vector3.UP * 0.38
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Level.COLORS.N
	rail.material_override = mat
	add_child(rail)
	var label := Label3D.new()
	label.font = Shooter.NUMBERS_FONT
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 72
	# Сохраняем читаемость счётчика при уменьшении клеток на плотных картах.
	label.pixel_size = (0.018 if refill else 0.021) * clampf(level.size / 25.0, 0.8, 1.6)
	label.outline_size = 18
	label.position.y = 0.12
	label.modulate = Level.COLORS.T if refill else Level.COLORS.W
	label.text = ("+" if refill else "") + str(count)
	label.set_meta("span", span)
	label.set_meta("count", count)
	rail.add_child(label)
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			counters[Vector2i(x, y)] = label


func tick_device(cell: Vector2i) -> void:
	var label := counters[cell]
	var span: Rect2i = label.get_meta("span")
	var left := int(label.get_meta("count")) - 1
	if left > 0:
		label.set_meta("count", left)
		label.text = ("+" if span.size == Vector2i.ONE else "") + str(left)
		return
	for y in range(span.position.y, span.end.y):
		for x in range(span.position.x, span.end.x):
			counters.erase(Vector2i(x, y))
	label.get_parent().queue_free()


func obstacle_layer(mesh: Mesh, count: int, color: Color, tinted := false) -> MultiMesh:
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
	add_child(node)
	return batch


# Два общих слоя для всех масок. Под ними настоящие блоки сжаты до нуля,
# поэтому переключение освещения не выдаёт их цвет.
const QUESTION := ["01110", "10001", "00001", "00010", "00100", "00000", "00100"]


func build_masks(mesh: Mesh) -> void:
	masks.clear()
	mask_layer = null
	question_layer = null
	if level.hidden_blocks.is_empty():
		return
	var glyph := SurfaceTool.new()
	glyph.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in QUESTION.size():
		for col in QUESTION[row].length():
			if QUESTION[row][col] == "1":
				var dot := BoxMesh.new()
				dot.size = Vector3(0.113, 0.045, 0.11)
				glyph.append_from(dot, 0, Transform3D(Basis(), Vector3((col - 2) * 0.11, 0.32, (row - 3) * 0.105)))
	mask_layer = obstacle_layer(mesh, level.hidden_blocks.size(), Level.COLORS.P)
	question_layer = obstacle_layer(glyph.commit(), level.hidden_blocks.size(), Level.COLORS.W)
	for cell in level.hidden_blocks:
		var index := masks.size()
		masks[cell] = index
		var place := Transform3D(Basis(), cell_center(cell))
		mask_layer.set_instance_transform(index, place)
		question_layer.set_instance_transform(index, place)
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


func build_snake() -> void:
	if retreat:
		retreat.kill()
	snake_path = level.snake.duplicate()
	if snake_path.is_empty():
		return
	var start := snake_path[0]
	var tint: Color = Level.COLORS[level.get_cell(start.x, start.y)]
	var ring := TorusMesh.new()
	ring.inner_radius = 0.38
	ring.outer_radius = 0.68
	ring.rings = 24
	ring.ring_segments = 8
	nest = MeshInstance3D.new()
	nest.mesh = ring
	nest.position = cell_center(start) + Vector3.UP * 0.36
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Level.COLORS.N
	nest.material_override = rim
	add_child(nest)
	# Полосы поверх соседних блоков показывают изгибы даже на сплошном фоне.
	var stripe: Color = Level.COLORS.N if tint.get_luminance() > 0.5 else Level.COLORS.W
	joints = obstacle_layer(RoundedBox.make(Vector3(0.27, 0.14, 0.84), 0.06, 2), snake_path.size() - 1, stripe)
	for i in range(1, snake_path.size()):
		var a := cell_center(snake_path[i - 1])
		var b := cell_center(snake_path[i])
		var turn := Basis(Vector3.UP, PI / 2.0 if a.x == b.x else 0.0)
		joints.set_instance_transform(i - 1, Transform3D(turn, (a + b) * 0.5 + Vector3.UP * 0.35))
	# Голова проходит весь шаг вместе с мордочкой, даже если исходный блок уже убран.
	snake_head = MeshInstance3D.new()
	snake_head.mesh = RoundedBox.make(Vector3(1.43, 0.95, 1.43), 0.43, 3)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = tint
	snake_head.material_override = skin
	snake_head.position = cell_center(snake_path.back())
	add_child(snake_head)
	face = Sprite3D.new()
	face.texture = ObstacleIcon.draw_icon([
		"...............", "...............", ".####.....####.", ".####.....####.",
		".##.......##...", ".##.......##...", "...............", "...............",
		"...............", "....#.....#....", ".....#####.....", "...............",
	], Level.COLORS.W)
	face.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	face.pixel_size = 0.084
	face.no_depth_test = true
	face.position = Vector3(0, 0.35, 0.18)
	snake_head.add_child(face)


func retreat_snake() -> void:
	if retreat:
		retreat.kill()
	remove_block(snake_path.pop_back())
	if snake_path.is_empty():
		snake_head.queue_free()
		nest.queue_free()
		return
	joints.visible_instance_count = snake_path.size() - 1
	retreat = create_tween()
	retreat.tween_property(snake_head, "position", cell_center(snake_path.back()), 0.09)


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
	wall_layer = obstacle_layer(RoundedBox.make(Vector3(0.98, 0.62, 0.62), 0.09, 2), count, Level.COLORS.N)
	var stripes := obstacle_layer(RoundedBox.make(Vector3(0.28, 0.06, 0.52), 0.03, 1), count, Level.COLORS.Y)
	var index := 0
	for lane in level.walls:
		var turn := Basis(Vector3.UP, lane.x * PI * 0.5)
		var pos := wall_center(lane)
		wall_layer.set_instance_transform(index, Transform3D(turn, pos))
		stripes.set_instance_transform(index, Transform3D(turn * Basis(Vector3.UP, -0.5), pos + Vector3.UP * 0.32))
		index += 1


# Отдельные слои для коробок, лунок и всех цветов яиц. Визуальный остаток
# меняется при прилёте, даже если на поле уже рассчитан следующий выстрел.
func build_eggs() -> void:
	trays.clear()
	socket_indices.clear()
	pockets = level.egg_cells.duplicate()
	eggs_left = level.egg_counts.duplicate()
	tray_layer = null
	socket_layer = null
	if pockets.is_empty():
		return
	tray_layer = obstacle_layer(RoundedBox.make(Vector3(1, 0.26, 1), 0.10, 2), eggs_left.size(), Level.COLORS.O)
	for box in eggs_left:
		var center := cell_center(box.position) + Vector3(box.size.x - 1, -0.54, box.size.y - 1) * 0.5
		var shape := Basis.from_scale(Vector3(box.size.x - 0.04, 1, box.size.y - 0.04))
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
		points[i] = Vector3(v.x * (0.73 + 0.32 * v.z), v.y * 0.85, v.z * 0.91)
	arrays[Mesh.ARRAY_VERTEX] = points
	var egg := ArrayMesh.new()
	egg.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var eggs := obstacle_layer(egg, pockets.size(), Level.COLORS.W, true)
	var index := 0
	for cell in pockets:
		var pos := cell_center(cell)
		socket_indices[cell] = index
		socket_layer.set_instance_transform(index, Transform3D(Basis(), pos - Vector3.UP * 0.12))
		eggs.set_instance_transform(index, Transform3D(Basis(), pos + Vector3.UP * 0.12))
		eggs.set_instance_color(index, Level.COLORS[level.get_cell(cell.x, cell.y)])
		blocks[cell] = [eggs, index]
		index += 1


func empty_pocket(cell: Vector2i) -> void:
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
	var first := frost[cell]
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), cell_center(cell))
	ice_layers[cell] -= 1
	ice_marks.set_instance_transform(first + ice_layers[cell], gone)
	if ice_layers[cell] == 0:
		for i in 4:
			ice_rims.set_instance_transform(first + i, gone)
		frost.erase(cell)
		ice_layers.erase(cell)
