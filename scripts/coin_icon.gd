class_name CoinIcon
extends Control

# PNG-иконка монеты. При вращении изображение сжимается по ширине.
const TEXTURE := preload("res://assets/coin.png")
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
	var diameter := minf(size.x, size.y)
	var width := diameter * maxf(absf(cos(phase)), 0.1)
	var extent := Vector2(width, diameter)
	var rect := Rect2((size - extent) / 2.0, extent)
	var edge := sin(phase) * diameter * 0.08
	if absf(edge) > 0.5:
		draw_texture_rect(TEXTURE, Rect2(rect.position + Vector2(edge, 0), extent),
			false, Color("a96d38"))
	draw_texture_rect(TEXTURE, rect, false)
