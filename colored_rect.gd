extends Node2D

@export var size: Vector2

@export var color: Color

func _init(a_position: Vector2, a_size: Vector2, a_color: Color):
	self.position = a_position
	self.size = a_size
	self.color = a_color


func get_bounding_box():
	return Rect2(position, size)

func _draw():
	draw_rect(Rect2(Vector2(0,0), size), color, true, -1, false)

	
