extends SceneTree

# Проверяем ход ленты на неравномерных кадрах без доступа к сохранениям.
func _init() -> void:
	var game := Game.new()
	var elapsed := 0.0
	var peak := 0.0
	for i in 600:
		var step := game.steady_delta(1.0 / 30 if i % 10 == 9 else 1.0 / 60)
		elapsed += step
		peak = maxf(step, peak)
	assert(absf(elapsed - 11.0) < 0.03)
	assert(peak < 0.025)
	for i in 60:
		game.steady_delta(1.0 / 30)
	assert(is_equal_approx(game.steady_delta(1.0 / 30), 1.0 / 30))
	game.free()
	var track := Conveyor.new()
	track.configure(Game.FIELD, 32)
	for i in 1024:
		var d := track.length * i / 1024
		var forward := (track.point(d + 0.01) - track.point(d - 0.01)).normalized()
		assert(track.inward(d).dot(Vector3(forward.z, 0, -forward.x)) > 0.9999)
		assert(track.point(d).distance_to(track.point(d + track.length)) < 0.0001)
	track.free()
	print("PASS motion")
	quit()
