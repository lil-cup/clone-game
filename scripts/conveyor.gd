class_name Conveyor
extends Node3D

# Все размеры в единицах мира. Поле — квадрат со стороной field, блоки масштабируются под него.
@export var road_width := 2.8
@export var gap := 1.21
# Не больше gap + road_width / 2: иначе крайние ряды пазла окажутся напротив поворота и по ним не выстрелить.
@export var corner_radius := 2.59
@export var road_color := Color("2f2d4a")
@export var rail_color := Color("d5dbf2")
@export var stripe_color := Color("4d527e")

# «Ёлочки» на ленте показывают, что она едет: острие смотрит по ходу движения.
# Каждая — отдельная плоская фигурка, поэтому на поворотах не гнётся.
const CHEVRON_STEP := 7.2         # расстояние между ёлочками
const CHEVRON_HALF_WIDTH := 0.42  # половина ширины (поперёк ленты)
const CHEVRON_LENGTH := 0.4       # насколько крылья отходят назад от острия
const CHEVRON_THICKNESS := 0.2
const CHEVRON_SPEED := 1.0        # ёлочки едут вместе со стрелками: иначе стрелки «скользят» по ленте и кажется, что скорость скачет

const END_RADIUS := 0.72
const RAIL_HEIGHT := 0.45
const RAIL_WIDTH := 0.35
const ROAD_HEIGHT := 0.2  # стрелки на ленте едут по её верху

var field := 0.0     # сторона поля
var cells := 0       # клеток поля по стороне
var center := 0.0     # расстояние от центра поля до средней линии ленты
const EXTRA_DEPTH := 1.65
var straight := 0.0   # длина прямого участка
var arc := 0.0        # длина скругления
var length := 0.0     # длина всего круга
var exit_distance := 0.0  # конец полотна перед разрывом внизу слева
var scroll_offset := 0.0
var pads: MultiMesh
var chevrons: MultiMesh  # все ёлочки одним вызовом отрисовки


func configure(field_size: float, cell_count: int) -> void:
	field = field_size
	cells = cell_count
	center = field / 2.0 + gap + road_width / 2.0
	straight = 2.0 * (center - corner_radius)
	arc = PI / 2.0 * corner_radius
	length = 4.0 * (straight + arc + EXTRA_DEPTH)
	exit_distance = length - arc


func build(field_size: float, cell_count: int) -> void:
	configure(field_size, cell_count)
	for child in get_children():
		child.queue_free()
	# Объёмная лента: полотно чуть приподнято, по краям бортики повыше.
	add_strip(0.0, road_width, ROAD_HEIGHT, plain_material(road_color))
	var rail := plain_material(rail_color)
	# Подсветка, чтобы стенки бортиков в тени не темнели: тёмная стенка читается как часть
	# дороги, и ёлочки кажутся не по центру.
	rail.emission_enabled = true
	rail.emission = rail_color * 0.25
	add_strip(road_width / 2.0, RAIL_WIDTH, RAIL_HEIGHT, rail)
	add_strip(-road_width / 2.0, RAIL_WIDTH, RAIL_HEIGHT, rail)


	build_platforms()
	chevrons = MultiMesh.new()
	chevrons.transform_format = MultiMesh.TRANSFORM_3D
	chevrons.mesh = make_chevron_mesh()
	# Целое число ёлочек на круг: шаг чуть подгоняется под длину ленты.
	chevrons.instance_count = roundi(length / CHEVRON_STEP)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = chevrons
	instance.material_override = plain_material(stripe_color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	scroll(0.0)


# Двигает ёлочки вслед за стрелками.
func scroll(distance: float) -> void:
	scroll_offset = fmod(scroll_offset + distance * CHEVRON_SPEED, length)
	var step := length / chevrons.instance_count
	for i in chevrons.instance_count:
		var d := fposmod(scroll_offset + i * step, length)
		if d < CHEVRON_LENGTH + RAIL_WIDTH or d > exit_distance - RAIL_WIDTH:
			chevrons.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			continue
		var forward := (point(d + 0.05) - point(d - 0.05)).normalized()
		chevrons.set_instance_transform(i, Transform3D(Basis(forward, Vector3.UP, forward.cross(Vector3.UP)), point(d) + Vector3.UP * 0.01))


# Плоская «галочка» острием вдоль оси X: два крыла, расходящихся назад.
# Крылья — полоски со скруглёнными концами.
func make_chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [1.0, -1.0]:
		add_capsule(st, Vector2.ZERO, Vector2(-CHEVRON_LENGTH, CHEVRON_HALF_WIDTH * side), CHEVRON_THICKNESS / 2.0)
	return st.commit()


# Плоская полоска от a до b (в плоскости XZ) с круглыми концами радиуса r.
func add_capsule(st: SurfaceTool, a: Vector2, b: Vector2, r: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.orthogonal() * r
	add_flat_triangle(st, a + side, b + side, b - side)
	add_flat_triangle(st, a + side, b - side, a - side)
	for c in [a, b]:
		var segments := 10
		for i in segments:
			var p0: Vector2 = c + Vector2.from_angle(TAU * i / segments) * r
			var p1: Vector2 = c + Vector2.from_angle(TAU * (i + 1) / segments) * r
			add_flat_triangle(st, c, p0, p1)


# Треугольник на полу, всегда лицом вверх (иначе освещение делает его тёмным).
func add_flat_triangle(st: SurfaceTool, p0: Vector2, p1: Vector2, p2: Vector2) -> void:
	var points := [p0, p1, p2]
	if (p1 - p0).cross(p2 - p0) < 0.0:
		points = [p0, p2, p1]
	for p: Vector2 in points:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, 0, p.y))


# Позиция на ленте. Путь начинается слева снизу и идёт: низ вправо, право вверх, верх влево, лево вниз.
func side_start(side: int) -> float:
	return (side >> 1) * (length * 0.5) + (straight + arc if side % 2 else 0.0)


func side_at(d: float) -> int:
	var half := length * 0.5
	return (2 if d >= half else 0) + int(fmod(d, half) >= straight + arc)


func side_length(side: int) -> float:
	return straight + (2.0 * EXTRA_DEPTH if side % 2 else 0.0)


func lane_start(side: int) -> float:
	return side_start(side) + (side_length(side) - field) * 0.5


func point(d: float) -> Vector3:
	d = fposmod(d, length)
	var side := side_at(d)
	var t := d - side_start(side)
	var span := side_length(side)
	var depth := center + (0.0 if side % 2 else EXTRA_DEPTH)
	var p: Vector2
	if t < span:
		p = Vector2(t - span * 0.5, depth)
	else:
		var a := PI / 2.0 - (t - span) / corner_radius
		p = Vector2(span * 0.5, depth - corner_radius) + Vector2(cos(a), sin(a)) * corner_radius
	for i in side:
		p = Vector2(p.y, -p.x)
	return Vector3(p.x, ROAD_HEIGHT, p.y)


func rider_position(d: float) -> Vector3:
	d = fposmod(d, length)
	var pos := point(d) + Vector3.UP * 0.3
	# На повторном круге панда перепрыгивает разрыв между выездом и въездом.
	if d > exit_distance:
		pos.y += 1.5 * sin(PI * (d - exit_distance) / arc)
	return pos


func inward(d: float) -> Vector3:
	var t := (point(d + 0.05) - point(d - 0.05)).normalized()
	return Vector3(t.z, 0, -t.x)


# Сторона и полоса напротив точки d, либо (-1, -1) на углах.
func lane_at(d: float) -> Vector2i:
	d = fposmod(d, length)
	var side := side_at(d)
	var x := d - lane_start(side)
	if x < 0.0 or x >= field:
		return Vector2i(-1, -1)
	return Vector2i(side, mini(int(x / field * cells), cells - 1))


func plain_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


# Полоса вдоль ленты высотой height: верх и две боковые стенки до пола.
func add_strip(offset: float, width: float, height: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Прямые заканчиваются там, где бортики начинают огибать торцы.
	# Компенсируем проекцию высоты бортика, сохраняя траекторию панд.
	var tilt := deg_to_rad(Game.CAMERA_TILT)
	var clearance := corner_radius - road_width * 0.5 - RAIL_WIDTH
	var extension := clearance * (1.0 - sin(tilt)) + RAIL_HEIGHT * cos(tilt)
	var start := END_RADIUS - extension
	var span := exit_distance - END_RADIUS - start
	var steps := ceili(span / 0.16)
	for i in steps:
		var d0 := start + span * i / steps
		var d1 := start + span * (i + 1) / steps
		var n0 := inward(d0)
		var n1 := inward(d1)
		var p0 := point(d0) * Vector3(1, 0, 1) - n0 * offset
		var p1 := point(d1) * Vector3(1, 0, 1) - n1 * offset
		var up := Vector3.UP * height
		# Края полосы: a — внутренний (к полю), b — внешний.
		var a0 := p0 + n0 * width / 2.0
		var a1 := p1 + n1 * width / 2.0
		var b0 := p0 - n0 * width / 2.0
		var b1 := p1 - n1 * width / 2.0
		add_quad(st, [a0 + up, a1 + up, b1 + up, b0 + up], Vector3.UP)
		add_quad(st, [a0, a1, a1 + up, a0 + up], n0)
		add_quad(st, [b0 + up, b1 + up, b1, b0], -n0)

	# Замыкаем каждый торец в тех же мешах, что и полотно и внешний борт.
	if offset >= 0.0:
		add_end(st, point(0) + Vector3.LEFT * extension, Vector3.LEFT, height, offset > 0.0)
		add_end(st, point(exit_distance), Vector3.BACK, height, offset > 0.0)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	# Тени бортиков на полотне ложатся рваной «пилой» — без них чище.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func add_end(st: SurfaceTool, tip: Vector3, outward: Vector3, height: float, rail: bool) -> void:
	var base := Vector3(tip.x, 0, tip.z) - outward * END_RADIUS
	var across := outward.cross(Vector3.UP)
	var up := Vector3.UP * height
	var last := Vector3.ZERO
	var last_normal := Vector3.ZERO
	# Две четверти окружности соединены короткой прямой поперёк ленты.
	const STEPS := 10
	for side: int in [-1, 1]:
		var center := base + across * (road_width * 0.5 - END_RADIUS) * side
		for i in range(STEPS + 1):
			var angle := (i / float(STEPS) + (0 if side < 0 else 1)) * PI * 0.5
			var normal := outward * sin(angle) - across * cos(angle)
			var pos := center + normal * END_RADIUS
			if i > 0 or side > 0:
				if rail:
					var v := normal * RAIL_WIDTH * 0.5
					var u := last_normal * RAIL_WIDTH * 0.5
					# Обход по часовой стрелке, как у прямых бортиков: иначе Godot инвертирует освещение.
					add_quad(st, [last + u + up, pos + v + up, pos - v + up, last - u + up], Vector3.UP)
					for direction: int in [-1, 1]:
						var a := last + u * direction
						var b := pos + v * direction
						var wall := [a, b, b + up, a + up]
						if direction < 0:
							wall.reverse()
						add_quad(st, wall, normal * direction)
				else:
					for vertex in [base, last, pos]:
						st.set_normal(Vector3.UP)
						st.add_vertex(vertex + up)
			last = pos
			last_normal = normal


func add_quad(st: SurfaceTool, corners: Array, normal: Vector3) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.add_vertex(corners[k])


func build_platforms() -> void:
	var mesh := RoundedBox.make(Vector3(2.36, 1.86, 1.86), 0.92, 6)
	var mat := plain_material(Color("9ba9ee"))
	mat.roughness = 0.32
	pads = platform_batch(mesh, mat)


func platform_batch(mesh: Mesh, mat: Material) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch


func show_platforms(riders: Array, capacity: int) -> void:
	if pads.instance_count != capacity:
		pads.instance_count = capacity
	pads.visible_instance_count = riders.size()
	for i in riders.size():
		pads.set_instance_transform(i, platform_transform(riders[i]))


func platform_transform(panda: Node3D) -> Transform3D:
	var axes := Basis(Vector3.UP, panda.rotation.y).scaled(Vector3(1.17, 0.18, 1.17))
	return Transform3D(axes, panda.position - Vector3.UP * 0.12)
