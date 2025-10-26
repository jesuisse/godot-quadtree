extends ColorRect

const QuadTree = preload("addons/quadtree/quadtree.gd")
const ColoredRect = preload("colored_rect.gd")

## The total size of the canvas. 
##
## Note: Changing the size is an expensive operation and currently not
## implemented!
@export var canvas_rect : Rect2 = Rect2(-50000, -50000, 100000, 100000):
	set(x):
		canvas_rect = x
		# TODO: we need to recreate the quadtree!!!

## This is the parent node of all objects the quadtree manages.
@onready var origin = $Origin2D

# holds the quadtree which manages the objects
var quadtree

# used while we are panning the view
var _pan_origin_offset = null

var mouse_bb : Rect2

# a dictionary of all managed objects which are currently in the scene tree
var current_objects : Dictionary


## Sets the view back to the origin
func set_origin_to_view_center() -> void:
	if not origin:
		return
	set_origin(Vector2(size.x/2, size.y/2))

## Pans the view	
func set_origin(origin_position: Vector2) -> void:
	origin.position = origin_position
	origin.set_view_rect(Rect2(-origin.position, size))
	origin.queue_redraw()	

## This figures out which objects are currently in the tree and which ones *should*
## be in the tree, and synchronizes the scene tree with the should-be state.
func swap_objects_in_tree():
	var view_rect = Rect2(-origin.position, size)

	var new_objects = quadtree.dictionary_query(view_rect)
	for obj in current_objects.keys():
		if not obj in new_objects:
			# remove objects from the tree
			origin.remove_child(obj)
			current_objects.erase(obj)		
		else:
			# identified a preexisting object, so avoid processing it again
			new_objects.erase(obj)
	for obj in new_objects.keys():
		# add new objects to the tree
		current_objects[obj] = true
		origin.add_child(obj)			


func _gui_input(event):	
	
	if event is InputEventMouseButton:			
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.is_pressed():
				_pan_origin_offset = event.position	- origin.position			
			else:
				_pan_origin_offset = null
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			print("List count: ", QuadTree.PreAllocatedList._list_count)			
			print("Resize Ops: ", QuadTree.PreAllocatedList._resize_ops_count)			
	elif event is InputEventMouseMotion:		
		if _pan_origin_offset != null:			
			set_origin(event.position - _pan_origin_offset)
			swap_objects_in_tree()
		
		mouse_bb = Rect2(event.position - origin.position - Vector2(200, 200), Vector2(500, 400))						
		queue_redraw()
			

func _draw():
	draw_rect(Rect2(origin.position+mouse_bb.position, mouse_bb.size), Color(0.6, 0.6, 0.6, 0.4), true, -1, false)	
	var mouse_objs = quadtree.query(mouse_bb)
		
	for obj in mouse_objs:
		var r = obj.get_bounding_box()
		draw_rect(Rect2(origin.position+r.position, r.size), Color.MAGENTA, false, 2, false)

	draw_string(ThemeDB.fallback_font, Vector2(20, 20), str(current_objects.size()) + " objects on screen")
	draw_string(ThemeDB.fallback_font, Vector2(20, 50), str(mouse_objs.size()) + " objects in mouse window")
	draw_string(ThemeDB.fallback_font, Vector2(20, 80), str(quadtree._last_query_duration_msecs) + " msec for last quadtree query")
	
	draw_string(ThemeDB.fallback_font, Vector2(size.x/2, 20), "hold middle mouse button to pan", HORIZONTAL_ALIGNMENT_CENTER)
	
	draw_string(ThemeDB.fallback_font, Vector2(20, size.y-30), str(-(origin.position.x-size.x/2)) + "," + str(-(origin.position.y-size.y/2)))
	

	
func _on_resized() -> void:
	set_origin_to_view_center()
	if origin:
		swap_objects_in_tree()
	

var objects_created = 0

var rng : RandomNumberGenerator

func _rand(mean, std):
	var val = rng.randfn(mean, std) 
	return clamp(val, 0, 2*mean)

func _create_boxes(n : int, limit = null):	
	for i in n:
		if not limit:
			limit = Vector2(canvas_rect.size)
		var p = Vector2(randf() * limit.x + canvas_rect.position.x, randf() * limit.y + canvas_rect.position.y)
		var s = Vector2(max(4,_rand(50, 40)), max(4, _rand(40, 30)))
		var c = Color(randf(), randf(), randf(), 0.3)
		var rect = ColoredRect.new(p, s, c)		
		quadtree.add_object(rect, rect.get_bounding_box())


func _ready():
	rng = RandomNumberGenerator.new()
		
	set_origin_to_view_center()	
	
	quadtree = QuadTree.new(canvas_rect, 1)
	_create_boxes(1000, Vector2(1000.0, 1000.0))
	print("Depth of the tree: ", quadtree.get_depth())
	
	swap_objects_in_tree()
	queue_redraw()
	$SetupTimer.start()
		
func _on_setup_timer_timeout():
	# create a million boxes piece by piece
	_create_boxes(1000)	
	swap_objects_in_tree()
	queue_redraw()
	objects_created += 1000
	if objects_created > 1000000:
		var timer = $SetupTimer
		timer.stop()
		remove_child(timer)
		timer.queue_free()
		print("Depth of the tree: ", quadtree.get_depth())
	
	
	
	
	
