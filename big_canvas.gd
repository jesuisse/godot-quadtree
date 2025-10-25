extends ColorRect

const QuadTree = preload("addons/quadtree/quadtree.gd")
const ColoredRect = preload("colored_rect.gd")

## The total size of the canvas. 
##
## Note: Changing the size is an expensive operation and currently not
## implemented!
@export var canvas_rect : Rect2 = Rect2(-30000, -30000, 60000, 60000):
	set(x):
		canvas_rect = x
		# TODO: we need to recreate the quadtree!!!

@onready var origin = $Origin2D

var quadtree

var _pan_origin_offset = null

var mouse_bb : Rect2


func set_origin_to_view_center() -> void:
	if not origin:
		return
	set_origin(Vector2(size.x/2, size.y/2))
	
func set_origin(origin_position: Vector2) -> void:
	origin.position = origin_position
	origin.set_view_rect(Rect2(-origin.position, size))
	origin.queue_redraw()	

func _gui_input(event):	
	
	if event is InputEventMouseButton:			
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.is_pressed():
				_pan_origin_offset = event.position	- origin.position			
			else:
				_pan_origin_offset = null
	elif event is InputEventMouseMotion:		
		if _pan_origin_offset != null:			
			set_origin(event.position - _pan_origin_offset)
		
		mouse_bb = Rect2(event.position - origin.position - Vector2(200, 200), Vector2(500, 400))
		queue_redraw()
			

func _draw():
	draw_rect(Rect2(origin.position+mouse_bb.position, mouse_bb.size), Color(0.6, 0.6, 0.6, 0.4), true, -1, false)
	var objects = quadtree.get_objects(mouse_bb)
	for obj in objects:
		var r = obj.get_bounding_box()
		draw_rect(Rect2(origin.position+r.position, r.size), Color.MAGENTA, false, 2, false)
	
func _on_resized() -> void:
	set_origin_to_view_center()



var rng : RandomNumberGenerator

func _rand(mean, std):
	var val = rng.randfn(mean, std) 
	return clamp(val, 0, 2*mean)

func _create_boxes(n : int):
	quadtree = QuadTree.new(canvas_rect, 1)	
	for i in n:
		var p = Vector2(randf() * canvas_rect.size.x + canvas_rect.position.x, randf() * canvas_rect.size.y + canvas_rect.position.y)
		var s = Vector2(max(3,_rand(50, 40)), max(3, _rand(40, 30)))
		var c = Color(randf(), randf(), randf(), 0.3)
		var rect = ColoredRect.new(p, s, c)
		#origin.add_child(rect)
		quadtree.add_object(rect, rect.get_bounding_box())


func _ready():
	rng = RandomNumberGenerator.new()
	#rng.randomize() 
	
	set_origin_to_view_center()	
	_create_boxes(500000)
	
	
	
	
	
	
