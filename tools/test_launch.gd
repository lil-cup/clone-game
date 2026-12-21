extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Progress.test_config = ConfigFile.new()
	var a := Conveyor.new()
	var b := Conveyor.new()
	a.build(Game.FIELD, 18)
	b.build(Game.FIELD, 30)
	assert(a.get_child(0).mesh == b.get_child(0).mesh)
	assert(a.chevrons != b.chevrons)
	var pipe := preload("res://scripts/panda_pipe.gd").new()
	root.add_child(pipe)
	assert(pipe.get_child(0).mesh == pipe.get_child(1).mesh)
	assert(is_equal_approx(pipe.get_child(0).get_aabb().size.x * pipe.get_child(0).scale.x, 2.56))
	assert(RoundedBox.make(Game.SLOT_SIZE, 0.89, 5) == RoundedBox.make(Game.SLOT_SIZE, 0.89, 5))
	assert(RoundedBox.make(Vector3.ONE, 0.15, 2) != RoundedBox.make(Vector3.ONE, 0.15, 3))
	pipe.free()
	a.free()
	b.free()
	print("PASS launch")
	quit()
