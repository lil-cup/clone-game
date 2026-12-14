class_name CoinIcon
extends Control

# Золотая монетка, нарисованная кодом: тёмный ободок, светлое кольцо внутри и блик.
# Может вращаться вокруг вертикальной оси: тогда сжимается по ширине и показывает ребро.

const RIM := Color("c97a12")
const GOLD := Color("ffc21f")
const LIGHT := Color("ffe36b")
const EDGE := Color("e0960f")

var phase := 0.0       # угол поворота: 0 — монетка смотрит на нас лицом
var spin_speed := 0.0  # радиан в секунду; 0 — монетка не крутится


static func make(diameter: float) -> CoinIcon:
	var coin := CoinIcon.new()
	coin.custom_minimum_size = Vector2.ONE * diameter
	coin.size = coin.custom_minimum_size
	coin.pivot_offset = coin.size / 2.0
	coin.mouse_filter = MOUSE_FILTER_IGNORE
	return coin


func spin(speed: float) -> void:
	spin_speed = speed
	phase = randf() * TAU
	set_process(true)


func _ready() -> void:
	set_process(spin_speed != 0.0)


func _process(delta: float) -> void:
	phase += spin_speed * delta
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) / 2.0
	var c := size / 2.0
	var width := maxf(absf(cos(phase)), 0.1)
	var side := r * 0.22 * sin(phase)
	if absf(side) > 0.01:
		draw_set_transform(c + Vector2(side, 0), 0, Vector2(width, 1))
		draw_circle(Vector2.ZERO, r, RIM, true, -1, true)
	draw_set_transform(c, 0, Vector2(width, 1))
	draw_circle(Vector2.ZERO, r, Color("48213b"), true, -1, true)
	draw_circle(Vector2.ZERO, r * 0.88, Color("e9820b"), true, -1, true)
	draw_circle(Vector2.UP * r * 0.06, r * 0.82, GOLD, true, -1, true)
	draw_circle(Vector2.ZERO, r * 0.65, Color("ed8d11"), true, -1, true)
	draw_arc(Vector2.ZERO, r * 0.68, 0, TAU, 40, LIGHT, r * 0.09, true)
	draw_arc(Vector2.ZERO, r * 0.78, 3.64, 4.55, 12, Color("fff7c0"), r * 0.14, true)
	var star := PackedVector2Array()
	for i in 10:
		var ray := Vector2.UP.rotated(i * TAU / 10.0)
		star.append(ray * r * (0.53 if i % 2 == 0 else 0.28))
	UI.smooth_polygon(self, star, Color("fff39b"), r * 0.045)
	draw_set_transform(Vector2.ZERO)
