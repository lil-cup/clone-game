extends Node3D
# Поперечные сечения модели Eyes 104 + 108 в единицах клетки.
# Продольная координата, полуширина и высота относительно оси.
const PROFILE := [
	Vector3(-1.35,.65,.65), Vector3(-1,.68,.67), Vector3(-.68,.818,.728),
	Vector3(-.39,.898,.764), Vector3(-.19,.906,.783), Vector3(.08,.862,.774),
	Vector3(.36,.730,.728), Vector3(.65,.546,.592), Vector3(.88,.352,.419),
	Vector3(1,.194,.255), Vector3(1.05,.07,.10), Vector3(1.07,.001,.001)
]
const SIDES := 16
const STEP := 6
var spine := Curve3D.new()
var distances := PackedFloat32Array()
var skin := MeshInstance3D.new()
var face := Node3D.new()
var socket := Node3D.new()
var length_now := 0.0
var motion: Tween
var direction: Vector3
var trunk := PackedVector3Array()
var normals := PackedVector3Array()
var indices := PackedInt32Array()
var circle := PackedVector2Array()

func setup(path: Array[Vector2i], key: String) -> void:
	var color := Color({"V":"6375ee","G":"8ada53","B":"42bfee"}.get(key,Level.COLORS[key].to_html()))
	var rim := Color({"V":"859bff","G":"b4ee63","B":"50ddff"}.get(key,color.lightened(.25).to_html()))
	for i in SIDES:
		circle.append(Vector2.from_angle(TAU * i / SIDES))
	var points: Array[Vector3] = []
	for cell in path:
		points.append(Vector3(cell.x+.5,1.08,cell.y+.5))
	direction = points[0].direction_to(points[1])
	var corners := [0]
	for i in range(1,points.size()-1):
		if points[i]-points[i-1] != points[i+1]-points[i]:
			corners.append(i)
	corners.append(points.size()-1)
	spine.bake_interval = .07
	spine.add_point(points[0])
	# Дуга Безье между двумя прямыми, касательные совпадают на стыках.
	for j in range(1,corners.size()-1):
		var i: int = corners[j]
		var r := minf(1.38,.48*mini(i-corners[j-1],corners[j+1]-i))
		var a := (points[i]-points[i-1])*r
		var b := (points[i+1]-points[i])*r
		spine.add_point(points[i]-a,Vector3.ZERO,a*.552285)
		spine.add_point(points[i]+b,-b*.552285)
	spine.add_point(points.back())
	for p in points:
		distances.append(spine.get_closest_offset(p))
	add_child(socket)
	socket.position = points[0]
	socket.rotation.y = atan2(direction.x,direction.z)
	sleeve([[-.92,.74],[-.89,.81],[-.84,.85],[.36,.85],[.41,.8],[.41,.715],[-.91,.715]],color)
	sleeve([[.22,.84],[.24,.92],[.29,.96],[.54,.96],[.61,.91],[.57,.71],[.28,.71]],rim)
	sleeve([[-.91,.71],[.56,.71],[.56,.69],[-.91,.69]],Color("221f3c"))
	add_child(skin)
	skin.mesh = ArrayMesh.new()
	skin.material_override = material(color)
	add_child(face)
	for side in [-1,1]:
		var eye := sphere(Vector3(.35*side,.674,.083),Vector3(.167,.069,.17),Color("101123"))
		eye.basis = Basis(Quaternion(Vector3.UP,Vector3(.375*side,.915,.15).normalized())).scaled_local(eye.scale)
		eye.material_override.roughness = .57
		sphere(Vector3(.375*side-.04,.735+.016*side,.044),Vector3(.036,.015,.036),Color("e3ebff"))
		var fork := sphere(Vector3(.098*side,.22,1.385),Vector3(.069,.065,.22),Color("f02246"))
		fork.rotation.y = side*.59
	sphere(Vector3(0,.22,1.03),Vector3(.074,.073,.29),Color("f02246"))
	# При отступлении меняется только профиль у головы. Оставляем готовую сетку спины.
	var count := ceili(spine.get_baked_length()*STEP)
	for i in count:
		var s := float(i)/STEP
		var center := point(s)
		var right := Vector3.UP.cross(tangent(s))
		for v in circle:
			var normal := right*v.x+Vector3.UP*v.y
			trunk.append(center+normal*.65)
			normals.append(normal)
	for i in count+PROFILE.size():
		for k in SIDES:
			var a := i*SIDES+k
			var b := i*SIDES+(k+1)%SIDES
			indices.append_array(PackedInt32Array([a,a+SIDES,b,b,a+SIDES,b+SIDES]))
	draw_length(spine.get_baked_length())

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = .34
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func sphere(pos: Vector3, radii: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radial_segments = 16
	shape.rings = 8
	part.mesh = shape
	part.position = pos
	part.scale = radii*2
	part.material_override = material(color)
	face.add_child(part)
	return part

func sleeve(profile: Array, color: Color) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in profile:
		for v in circle:
			mesh.add_vertex(Vector3(v.x*p[1],v.y*p[1],p[0]))
	for i in profile.size():
		connect_rows(mesh,i,(i+1)%profile.size())
	mesh.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = mesh.commit()
	part.material_override = material(color)
	socket.add_child(part)

func connect_rows(mesh: SurfaceTool, i: int, j: int) -> void:
	for k in SIDES:
		var next := (k+1)%SIDES
		for index in [i*SIDES+k,j*SIDES+k,i*SIDES+next,i*SIDES+next,j*SIDES+k,j*SIDES+next]:
			mesh.add_index(index)

func point(s: float) -> Vector3:
	if s < 0:
		return socket.position + direction*s
	if s > spine.get_baked_length():
		var end := spine.get_point_count()-1
		var tip := spine.get_point_position(end)
		return tip+spine.get_point_position(end-1).direction_to(tip)*(s-spine.get_baked_length())
	return spine.sample_baked(s)

func tangent(s: float) -> Vector3:
	return point(s-.1).direction_to(point(s+.1))

func draw_length(distance: float) -> void:
	length_now = distance
	var rows := maxi(0,ceili((distance-1.35)*STEP))
	var shrink := clampf((distance+.8)/1.45,.001,1)
	var vertices := trunk.slice(0,rows*SIDES)
	var directions := normals.slice(0,rows*SIDES)
	for i in PROFILE.size():
		var section: Vector3 = PROFILE[i]
		var s := distance+section.x
		# Убираем хвост внутрь патрубка, не выпуская его с обратной стороны.
		if distance < 1.35:
			s = distance+section.x*shrink
		var center := point(s)
		var along := tangent(s)
		var right := Vector3.UP.cross(along)
		var delta: Vector3 = PROFILE[mini(i+1,PROFILE.size()-1)]-PROFILE[maxi(i-1,0)]
		for v in circle:
			vertices.append(center+(right*v.x*section.y+Vector3.UP*v.y*section.z)*shrink)
			var slope := (delta.y*v.x*v.x+delta.z*v.y*v.y)/delta.x
			directions.append((right*v.x+Vector3.UP*v.y-along*slope).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = directions
	arrays[Mesh.ARRAY_INDEX] = indices.slice(0,(rows+PROFILE.size()-1)*SIDES*6)
	var surface := skin.mesh as ArrayMesh
	surface.clear_surfaces()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	face.position = point(distance)
	var forward := tangent(distance)
	face.rotation.y = atan2(forward.x,forward.z)
	face.scale = Vector3.ONE*shrink

func retreat(remaining: int) -> void:
	if motion:
		motion.kill()
	motion = create_tween()
	var target := distances[remaining-1] if remaining else -.8
	motion.tween_method(draw_length,length_now,target,.09 if remaining else .14)
	if not remaining:
		motion.tween_property(socket,"scale",Vector3.ZERO,.1)
		motion.tween_callback(queue_free)
