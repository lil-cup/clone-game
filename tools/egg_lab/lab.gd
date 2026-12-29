extends Node3D
## Отдельная сцена проверки коробок. Нет доступа к профилю или картам кампании.
signal sound_cue(kind: String, moment: float, volume_db: float)
const KIT := preload("res://models/egg_kit.glb")
const CRACK := preload("res://sounds/egg_crack.wav")
const BREAK := preload("res://sounds/egg_break.wav")
const COLORS := {2:"RY", 4:"BYTR", 6:"VYRSTG", 8:"YBRGSOTV"}
# Число попаданий по местам слева направо, начиная с верхнего ряда.
const LEFT_STRENGTH := {
	2: [4, 2],
	4: [3, 4, 2, 3],
	6: [2, 4, 3, 4, 3, 2],
	8: [4, 2, 3, 4, 2, 3, 2, 4],
}
const RIGHT_STRENGTH := [3, 2, 3, 4]
const ANGLE := 1.22
const PICTURE := [
	"...TTBBBBBTTTTTTBBBBB...",
	".BBBBBBBBBBBBBBBRRBBBBB.",
	".BBBBBBBBBBBBBBRRRRBBBB.",
	"BBBBBBBBBBBBBBRRRRRRBBBB",
	"BBBBBBBBBBBBBBRWWSRRBBBB",
	"BTBBBBBBBBBBTBWWWSSBBBBT",
	"TWBBBBBTTTTTTWWWMMWWTTTT",
	"TWSTTTTTTTTTWWWWMMWWOTTT",
	"TSSWTTTTTTTTWWWSMMWWOOTT",
	"TSSWWTTTSSWWWWWSSWWWOOOO",
	"TTWWWWWSYYYYWWSSWWWWOTTT",
	"TTWWWWWYYYYYYWSSWWWWTTTT",
	"TTWWWWYYYYYYYYSWWWWTTTTT",
	"TTWWWWYYYYYYYYSWWWWTTTTT",
	"TTTTWSSSYYYSSYWWSSWTTTTT",
	"TTTTWSSSSOSSSSOSSSSTTTTT",
	"GGGOOSSSSOSSSSOSSSSOGGGG",
	"HHOOOOSSOOOSSOOOSSOOOHHH",
	"HMMOOOOOOOOOOOOOOOOOMMHH",
	"GGMMMMOOOOOOOOOOOMMMMGGG",
	"GGGMMMMMMMMMMMMMMMMMGGGG",
	".GGGGGMMMMMMMMMMMGGGGGG.",
	".GGGGGGGGGGGGGGGGGGGGGG.",
	"...GGGGGGGHHHHGGGGGGG...",
]
var meshes := {}
var paint := {}
var cells := {}
var footprints := {}
var shells: Array[Dictionary] = []
var trays: Array[Dictionary] = []
var orders: Array = []
var clock := 0.0
var showing := false
var capacity := 2
var field: Node3D
var cam := Camera3D.new()
var info := Label.new()
var caption := Label.new()
var demo_button: Button
var cleanup_time := -1.0
var sfx := true
var last_target := -1

func _ready() -> void:
	if get_tree().current_scene == self:
		get_window().content_scale_size = Vector2i(960,1080)
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var kit := KIT.instantiate()
	for part in kit.find_children("*","MeshInstance3D",true,false):
		meshes[part.name] = part.mesh
	kit.free()
	assert(meshes.size()==22)
	for k in Level.COLORS:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Level.COLORS[k]
		mat.roughness = 0.245
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint[k] = mat
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 27.0
	cam.position = Vector3(0,0.65,0) + Vector3(0,sin(ANGLE),cos(ANGLE))*44.0
	cam.rotation.x = -ANGLE
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("373b5b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f6f7ff")
	env.ambient_light_energy = 0.52
	cam.environment = env
	for side in [-1,1]:
		var light := DirectionalLight3D.new()
		add_child(light)
		light.rotation = Vector3(-1.03,0.64*side,0)
		light.light_energy = 0.94 if side<0 else 0.31
		if side>0: light.light_color = Color("c6deff")
	controls()
	reset(2,false)

func controls() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	for label in [info,caption]:
		layer.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size = Vector2(960,46)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size",27 if label==info else 22)
	info.position.y = 16
	caption.position.y = 64
	var row := HBoxContainer.new()
	row.position = Vector2(0,986)
	row.size = Vector2(960,64)
	row.add_theme_constant_override("separation",10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	layer.add_child(row)
	for n in [2,4,6,8]:
		button(row,str(n),reset.bind(n,false))
	button(row,"Убрать мозаику",clear_mosaic)
	demo_button = button(row,"Автопоказ",toggle_demo)
	button(row,"Сначала",func(): reset(capacity,false))

func button(row: HBoxContainer, text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(max(62,text.length()*14+26),60)
	b.add_theme_font_size_override("font_size",22)
	b.pressed.connect(handler)
	row.add_child(b)
	return b

func toggle_demo() -> void:
	reset(capacity,not showing)

func item(parent: Node3D, key: String, at: Vector3, color := "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = meshes[key]
	m.name = key
	m.position = at
	if color!="":m.material_override=paint[color]
	parent.add_child(m)
	return m

func reset(n: int, auto: bool) -> void:
	if is_instance_valid(field):
		remove_child(field)
		field.queue_free()
	field = Node3D.new()
	add_child(field)
	trays.clear()
	shells.clear()
	cells.clear()
	footprints.clear()
	orders.clear()
	cleanup_time = -1.0
	clock = 0
	capacity = n
	showing = auto
	demo_button.text = "Остановить" if auto else "Автопоказ"
	last_target = -1
	place(LEFT_STRENGTH[n],0)
	place(RIGHT_STRENGTH,20)
	# Сначала резервируем лотки. Под лунками никогда нет обычных кубиков.
	for y in 24:
		for x in 24:
			var cell := Vector2i(x,y)
			var key: String = PICTURE[y][x]
			if key=="." or footprints.has(cell):continue
			cells[cell] = item(field,"Block",Vector3(x-11.5,0.31,y-11.5),key)
	if auto:
		var due := 1.45
		for i in shells.size():
			for hit in shells[i].strength:
				if hit>0:
					due += 0.62 if i==0 else 0.47
				orders.append([due,i])
			due += 1.9 if i==n-1 else 0.63
	update_status()

func place(strengths: Array, x0: int) -> void:
	var n := strengths.size()
	assert(COLORS.has(n))
	var cols := 2 if n==2 else n/2
	var rows := n/cols
	var area := Rect2i(x0,24-rows*2,cols*2,rows*2)
	var base := Node3D.new()
	field.add_child(base)
	base.position = Vector3(x0+cols-12,0,12-rows)
	item(base,"Tray"+str(n),Vector3.ZERO)
	var tray := {"base":base,"left":n,"last":-1.0,"area":area}
	trays.append(tray)
	for i in n:
		var slot := Vector2i(i%cols,i/cols)
		var at := Vector3(2*slot.x+1-cols,0,2*slot.y+1-rows)
		var key: String = COLORS[n][i]
		var whole := item(base,"Egg",at,key)
		var scar: Array = []
		for j in 6:
			var piece := item(whole,"Scar"+str(j),Vector3.ZERO)
			piece.hide()
			scar.append(piece)
		for dx in 2:
			for dy in 2:
				var c := area.position+slot*2+Vector2i(dx,dy)
				assert(not footprints.has(c))
				footprints[c] = shells.size()
		var strength: int = strengths[i]
		assert(strength in [2,3,4])
		shells.append({"node":whole,"key":key,"hits":strength,"strength":strength,"tray":tray,"at":at,
			"scar":scar,"last":-10.0,"parts":[]})

func eggs_left() -> int:
	var total := 0
	for tray in trays:total += int(tray.left)
	return total

func won() -> bool:
	return cells.is_empty() and eggs_left()==0

func blocked(c: Vector2i) -> bool:
	return footprints.has(c) and shells[footprints[c]].tray.left>0

func cue_volume(e: Dictionary) -> float:
	# Усиливаем треск по мере роста трещины. Хруст слышен только при расколе.
	if e.hits == 0:
		return -5.0
	return -4.0 - 2.0 * (e.hits - 1)

func strike(i: int, color: String) -> bool:
	if i<0 or i>=shells.size():return false
	var e := shells[i]
	if e.hits<=0 or color!=e.key or clock-e.last<0.24:return false
	e.hits -= 1
	e.last = clock
	last_target = i
	var cracked: bool = e.hits>0
	sound_cue.emit("crack" if cracked else "break",clock,cue_volume(e))
	if sfx:
		var player := AudioStreamPlayer.new()
		player.stream = CRACK if cracked else BREAK
		player.volume_db = cue_volume(e)
		add_child(player)
		player.finished.connect(player.queue_free)
		player.play()
	if not cracked:
		e.node.hide()
		e.tray.left -= 1
		if e.tray.left==0:e.tray.last=clock
		for j in 10:
			var f := item(e.tray.base,"Piece"+str(j),e.at,e.key)
			e.parts.append(f)
	update_status()
	return true

func clear_mosaic() -> void:
	if cleanup_time<0:cleanup_time=clock

func update_status() -> void:
	info.text = "Коробка с яйцами      •      Осталось яиц  %d      •      Блоков  %d" % [eggs_left(),cells.size()]
	if won():
		info.text = "Уровень пройден"
		caption.text = "Все яйца разбиты. Мозаика очищена."
	elif not eggs_left():
		caption.text = "Все яйца разбиты. Теперь убери оставшиеся блоки."
	elif last_target >= 0 and shells[last_target].hits > 0:
		var e := shells[last_target]
		var state := "Мозаика очищена. " if cells.is_empty() else ""
		caption.text = state + "Попадание %d из %d. До раскола ещё %d." % [e.strength-e.hits,e.strength,e.hits]
	elif cells.is_empty():
		caption.text = "Мозаика очищена. Разбей оставшиеся яйца."
	else:
		caption.text = "Для раскола нужно 2, 3 или 4 попадания. Следи за трещиной." if showing else "На яйцо нужно от 2 до 4 ударов. Цифры меняют размер левого лотка."

func _unhandled_input(event: InputEvent) -> void:
	if showing or not (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT):return
	var p: Vector2 = event.position
	for i in shells.size():
		var e := shells[i]
		if e.hits>0 and cam.unproject_position(e.node.global_position+Vector3.UP*1.45).distance_to(p)<32.0:
			strike(i,e.key)
			return
	var ray := cam.project_ray_normal(p)
	var origin := cam.project_ray_origin(p)
	var cell := origin+ray*((0.6-origin.y)/ray.y)
	var v := Vector2i(floori(cell.x+12),floori(cell.z+12))
	if not blocked(v) and cells.has(v):
		cells[v].queue_free()
		cells.erase(v)
		update_status()

func _process(delta: float) -> void:
	advance(clock+delta)

func advance(now: float) -> void:
	# Обрабатываем удары по их времени, даже если на один кадр пришлись два события.
	while not orders.is_empty() and now+0.00001>=orders[0][0]:
		var event: Array = orders.pop_front()
		clock = event[0]
		var i: int = event[1]
		strike(i,shells[i].key)
		if i==shells.size()-2 and shells[i].hits==0:
			clear_mosaic()
	clock=now
	if showing and orders.is_empty() and won():
		showing=false
		demo_button.text="Автопоказ"
	if cleanup_time>=0 and not cells.is_empty():
		for cell in cells.keys():
			var q: float = (now-cleanup_time-cell.y*0.016)/0.31
			if q>=1:
				cells[cell].hide()
				cells[cell].queue_free()
				cells.erase(cell)
			elif q>0:cells[cell].scale = Vector3.ONE*maxf(0.001,1.0-q*q)
		update_status()
	for e in shells:
		var t: float = now-e.last
		if e.hits>0 and e.hits<e.strength:
			# Шесть участков раскрываются за один, два или три удара.
			# Старые ветви трещины остаются на месте во время следующего удара.
			var step: int = e.scar.size() / (e.strength-1)
			var previous: int = (e.strength-e.hits-1) * step
			for j in e.scar.size():
				e.scar[j].visible = j < previous + step and (j-previous)*0.028 <= t
			var flex := sin(t*30)*exp(-t*10)
			e.node.scale = Vector3(1+.068*flex,1-.115*flex,1+.068*flex)
			e.node.rotation.z = .102*flex
		elif e.hits==0 and not e.parts.is_empty():
			var q := minf(1.0,t/.55)
			for j in e.parts.size():
				var f: MeshInstance3D = e.parts[j]
				var center := f.mesh.get_aabb().get_center()
				var dir := Vector3(center.x,0,center.z).normalized()
				var displacement: Vector3 = dir*q*(.72+.1*(j%3))+Vector3.UP*(q*(2.5+.32*(j%4))-5.0*q*q)
				var spin := Basis(Vector3.UP.cross(dir).normalized(),q*(2.9+.35*(j%5)))
				var size := maxf(.001,(1.0-smoothstep(.4,1.0,q))*(1.0-.54*smoothstep(0,.52,q)))
				f.transform=Transform3D(spin.scaled(Vector3.ONE*size),e.at+center+displacement-spin*center*size)
				if q>=1:
					f.hide()
					f.queue_free()
			if q>=1:e.parts.clear()
	for tray in trays:
		if tray.left>0:continue
		var fade := smoothstep(.49,.81,now-tray.last)
		tray.base.scale=Vector3.ONE*maxf(.001,1-fade)
		tray.base.visible=fade<1
