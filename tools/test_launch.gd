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
	a.free()
	b.free()
	print("PASS launch")
	quit()
