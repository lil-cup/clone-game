extends Node3D
# Центр поля в начале координат, одна единица на клетку, ряды направлены вдоль +Z.
# Локальная ось +X идёт от привода к свободному концу перекладины.

const OUTWARD := {
	"top": Vector3.FORWARD, "bottom": Vector3.BACK,
	"left": Vector3.LEFT, "right": Vector3.RIGHT,
}
const OFFSET := 0.86
const EDGE_GAP := OFFSET - 0.83
const OVERHANG := OFFSET + 0.66 # Оставляем место скруглению внутреннего борта ленты.
const AXLE_HEIGHT := 0.855
const RAIL_START := 2.18
const MOUTH := 2.25 # Передний край втулки.
const CAP_WIDTH := 0.64
const BAND_OFFSET := 0.73
const RAIL_INSET := 0.60
const SLICES := 72
const HALF_BEVEL := 6
const BEVEL_STEPS := HALF_BEVEL * 2

class Barrier extends Node3D:
	var orientation: Basis
	var color: Color
	var reverse: bool
	var offset: int
	var length: int
	var remaining: int
	var reach: float
	var tip: float
	var from: float
	var elapsed: float
	var duration: float
	var rail: MeshInstance3D
	var band: MeshInstance3D
	var cap: MeshInstance3D
	var ivory: Material
	var meshes: Dictionary

var _gates: Dictionary[String, Barrier] = {}
var _parts: Dictionary = {}
var thickness := 1.0


# По одному шлагбауму на сторону.
# Без разворота направлен вправо или вниз.
# Ошибочная раскладка не меняет предыдущую.
func configure(size: Vector2i, specs: Array) -> bool:
	if size.x < 1 or size.y < 1 or specs.is_empty() or specs.size() > 4:
		return false
	# В мире зазор до ленты постоянный. На сетках мельче 32×32
	# ограничиваем толщину привода и вынос заглушки, сохраняя шаг линий.
	var width := minf(1.0, mini(size.x, size.y) / 32.0)
	var placements := {}
	var tips := {}
	for spec in specs:
		if not spec is Dictionary or not spec.get("color") is Color \
				or not spec.get("reverse", false) is bool:
			return false
		var side: String = str(spec.get("side", ""))
		if not OUTWARD.has(side) or placements.has(side):
			return false
		var outside: Vector3 = OUTWARD[side]
		var horizontal := outside.z != 0
		var capacity := size.x if horizontal else size.y
		if not spec.get("offset", 0) is int or not spec.get("length", capacity) is int:
			return false
		var offset: int = spec.get("offset", 0)
		var length: int = spec.get("length", capacity)
		if offset < 0 or length < 3 or length > capacity or offset > capacity - length:
			return false
		var across := size.y if horizontal else size.x
		var axis := Vector3.RIGHT if horizontal else Vector3.BACK
		var reverse: bool = spec.get("reverse", false)
		var direction := -axis if reverse else axis
		var anchor := offset + (length if reverse else 0)
		var start := outside * (across * 0.5 + OFFSET * width) + axis * (anchor - capacity * 0.5)
		var corner := outside + direction
		var at_corner := offset == 0 if reverse else offset == capacity - length
		if at_corner:
			tips[corner] = tips.get(corner, 0) + 1
		placements[side] = {
			"basis": Basis(direction, Vector3.UP * width, direction.cross(Vector3.UP) * width),
			"start": start, "corner": corner, "length": length, "color": spec.color,
			"reverse": reverse, "offset": offset, "at_corner": at_corner,
		}

	# Свободный угол занимает только одна заглушка.
	# Две встречные заглушки останавливаются на границах поля.
	for entry in placements.values():
		var reach: float = entry.length + (OVERHANG * width if entry.at_corner and tips[entry.corner] == 1 else 0.0)
		if reach < 3.0: # Привод и заглушка занимают три клетки.
			return false
		entry.reach = reach
	thickness = width
	for old in _gates.values():
		old.free()
	_gates.clear()
	if _parts.is_empty():
		_build_parts()
	var rails := {}
	for side in placements:
		var entry: Dictionary = placements[side]
		var gate := Barrier.new()
		gate.name = str(side).capitalize()
		gate.orientation = entry.basis
		gate.transform = Transform3D(gate.orientation, entry.start)
		gate.color = entry.color
		gate.offset = entry.offset
		gate.length = entry.length
		gate.reverse = entry.reverse
		gate.reach = entry.reach
		_assemble(gate, rails)
		add_child(gate)
		_gates[side] = gate
	reset()
	return true


func get_gate(side: String) -> Node3D:
	return _gates.get(side)


# Номер столбца или ряда в координатах мозаики.
func blocks(side: String, lane: int) -> bool:
	var gate: Barrier = _gates.get(side)
	if gate == null:
		return false
	lane -= gate.offset
	if lane < 0 or lane >= gate.length:
		return false
	var distance := gate.length - 1 - lane if gate.reverse else lane
	return distance < gate.remaining


func remaining(side: String) -> int:
	return _gates[side].remaining if _gates.has(side) else 0


# Игра резервирует попадания при выстреле. При подлёте снаряда линия
# уже может быть свободна, поэтому для готового попадания передаём -1.
func hit(side: String, color: Color, lane: int = -1) -> bool:
	var gate: Barrier = _gates.get(side)
	if gate == null or gate.remaining == 0 or gate.color != color:
		return false
	if lane != -1 and not blocks(side, lane):
		return false
	gate.remaining -= 1
	gate.from = gate.tip
	gate.elapsed = 0.0
	gate.duration = minf(0.45, 0.13 + 0.03 * (gate.from - gate.remaining))
	set_process(true)
	return true


func reset() -> void:
	set_process(false)
	for gate: Barrier in _gates.values():
		gate.remaining = gate.length
		gate.duration = 0.0
		_pose(gate, gate.reach)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	var moving := false
	for gate: Barrier in _gates.values():
		if gate.duration == 0.0:
			continue
		gate.elapsed += delta
		if gate.elapsed >= gate.duration:
			_pose(gate, gate.remaining)
			gate.duration = 0.0
		else:
			var t := gate.elapsed / gate.duration
			_pose(gate, lerpf(gate.from, gate.remaining, t * (2.0 - t)))
			moving = true
	set_process(moving)


func _pose(gate: Barrier, tip: float) -> void:
	gate.tip = tip
	gate.visible = tip > 0.0
	if not gate.visible:
		return
	# После первого попадания конец перекладины
	# совпадает с краем закрытой линии.
	# Когда заглушка уходит в привод, уменьшаем сам привод вокруг точки крепления.
	gate.basis = gate.orientation * minf(1.0, tip / MOUTH)
	gate.cap.visible = tip > MOUTH
	gate.band.visible = tip > MOUTH + BAND_OFFSET - 0.18
	gate.rail.visible = tip > MOUTH + BAND_OFFSET
	if not gate.cap.visible:
		return
	var radius := lerpf(0.70, 1.0, smoothstep(MOUTH, MOUTH + CAP_WIDTH, tip))
	gate.cap.scale = Vector3(1.0, radius, radius)
	gate.cap.position.x = tip - CAP_WIDTH
	gate.band.position.x = tip - BAND_OFFSET
	if not gate.rail.visible:
		return
	# Цилиндр и заглушка втягиваются вместе, длина полос не меняется.
	# Убираем полосу, когда она полностью скрывается во втулке.
	var length := gate.reach - RAIL_INSET - RAIL_START
	var width := length / _stripe_count(length)
	var travel := gate.reach - tip
	var first := floori(travel / width)
	if not gate.meshes.has(first):
		gate.meshes[first] = _striped_rail(length, first)
	if gate.rail.mesh != gate.meshes[first]:
		gate.rail.mesh = gate.meshes[first]
		if gate.rail.mesh.get_surface_count() == 2:
			gate.rail.set_surface_override_material(1, gate.ivory)
	gate.rail.position.x = RAIL_START + first * width - travel


func _build_parts() -> void:
	_parts = {
		"Plate": _rounded_box(Vector3(2.10, 0.26, 1.66), 0.09),
		"Skirt": _rounded_box(Vector3(2.06, 0.34, 1.62), 0.11),
		"Motor": _rounded_box(Vector3(2.00, 1.31, 1.58), 0.205),
		"Guide": _collar(0.29, 0.716, 0.08),
		"Bushing": _collar(0.15, 0.64, 0.05),
		"EndBand": _collar(0.18, 0.606, 0.04),
		"EndCap": _collar(CAP_WIDTH, 0.805, 0.118),
	}


func _assemble(gate: Barrier, rails: Dictionary) -> void:
	var paint := _material(gate.color)
	var trim := _material(gate.color.darkened(0.43))
	_mount(gate, "Plate", 1.05, 0.12, _material(Color("202842")))
	_mount(gate, "Skirt", 1.03, 0.33, trim)
	_mount(gate, "Motor", 1.0, 0.945, paint)
	_mount(gate, "Guide", 1.88, AXLE_HEIGHT, trim)
	_mount(gate, "Bushing", 2.10, AXLE_HEIGHT, _material(Color("263352")))
	var length := gate.reach - RAIL_INSET - RAIL_START
	if not rails.has(length):
		rails[length] = {0: _striped_rail(length, 0)}
	gate.meshes = rails[length]
	gate.ivory = _material(Color("fff9ed"))
	var rail := MeshInstance3D.new()
	rail.name = "Rail"
	rail.mesh = gate.meshes[0]
	rail.set_surface_override_material(0, paint)
	rail.set_surface_override_material(1, gate.ivory)
	rail.position = Vector3(RAIL_START, AXLE_HEIGHT, 0)
	gate.add_child(rail)
	gate.rail = rail
	gate.band = _mount(gate, "EndBand", gate.reach - BAND_OFFSET, AXLE_HEIGHT, trim)
	gate.cap = _mount(gate, "EndCap", gate.reach - CAP_WIDTH, AXLE_HEIGHT, paint)


func _mount(gate: Node3D, part: String, x: float, y: float, finish: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part
	instance.mesh = _parts[part]
	instance.material_override = finish
	instance.position = Vector3(x, y, 0)
	gate.add_child(instance)
	return instance


static func _material(tint: Color) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.roughness = 0.31
	finish.metallic_specular = 0.28
	return finish


# У соседних скруглённых граней совпадают координаты и нормали.
static func _rounded_box(size: Vector3, radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var inner := size * 0.5 - Vector3.ONE * radius
	var count := BEVEL_STEPS + 2
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for sign_value in [-1, 1]:
			for i in count:
				for j in count:
					var point := Vector3.ZERO
					point[axis] = sign_value * size[axis] * 0.5
					point[u] = _sample_edge(i, HALF_BEVEL, inner[u], radius)
					point[v] = sign_value * _sample_edge(j, HALF_BEVEL, inner[v], radius)
					var core := point.clamp(-inner, inner)
					var normal := (point - core).normalized()
					var index := vertices.size()
					vertices.append(core + normal * radius)
					normals.append(normal)
					if i > 0 and j > 0:
						indices.append_array(PackedInt32Array([
							index - count - 1, index - count, index,
							index - count - 1, index, index - 1,
						]))
	var mesh := ArrayMesh.new()
	_surface(mesh, vertices, normals, indices)
	return mesh


static func _sample_edge(i: int, steps: int, inner: float, radius: float) -> float:
	var offset := steps - i if i <= steps else i - steps - 1
	var distance := inner + radius * tan(PI * 0.25 * offset / steps)
	return -distance if i <= steps else distance


# Вращаем профиль цилиндра со скруглениями вокруг +X.
static func _collar(length: float, radius: float, bevel: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for end in 2:
		var center := bevel if end == 0 else length - bevel
		for step in BEVEL_STEPS + 1:
			var angle := PI - (end + float(step) / BEVEL_STEPS) * PI * 0.5
			var x := center + bevel * cos(angle)
			var r := radius - bevel + bevel * sin(angle)
			_ring(vertices, normals, x, r, cos(angle), sin(angle))
			if end > 0 or step > 0:
				_join(indices, vertices.size() - 2 * SLICES)
	var last_ring := vertices.size() - SLICES
	for end in 2:
		var hub := vertices.size()
		vertices.append(Vector3(0 if end == 0 else length, 0, 0))
		normals.append(Vector3.LEFT if end == 0 else Vector3.RIGHT)
		var first := 0 if end == 0 else last_ring
		for j in SLICES:
			var a := first + j
			var b := first + (j + 1) % SLICES
			indices.append_array(PackedInt32Array([hub, a, b] if end == 0 else [hub, b, a]))
	_surface(mesh, vertices, normals, indices)
	return mesh


static func _stripe_count(length: float) -> int:
	return maxi(3, 2 * roundi(length / 2.75) + 1)


static func _striped_rail(length: float, first: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var spans := _stripe_count(length)
	for tone in 2:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		for i in range((tone + first) % 2, spans - first, 2):
			_join(indices, vertices.size())
			_ring(vertices, normals, length * i / spans, 0.579, 0, 1)
			_ring(vertices, normals, length * (i + 1) / spans, 0.579, 0, 1)
		if not vertices.is_empty():
			_surface(mesh, vertices, normals, indices)
	return mesh


static func _ring(vertices: PackedVector3Array, normals: PackedVector3Array,
		x: float, radius: float, axial: float, radial: float) -> void:
	for j in SLICES:
		var angle := TAU * j / SLICES
		var y := cos(angle)
		var z := sin(angle)
		vertices.append(Vector3(x, radius * y, radius * z))
		normals.append(Vector3(axial, radial * y, radial * z))


static func _join(indices: PackedInt32Array, first: int) -> void:
	for j in SLICES:
		var a := first + j
		var b := first + (j + 1) % SLICES
		indices.append_array(PackedInt32Array([a, a + SLICES, b, b, a + SLICES, b + SLICES]))


static func _surface(mesh: ArrayMesh, vertices: PackedVector3Array,
		normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
