extends HSplitContainer

const QuadTree = preload("res://addons/quadtree/quadtree.gd")
const ColoredRect = preload("res://colored_rect.gd")

const icon = preload("res://icon.svg")

var rng : RandomNumberGenerator

func _rand(mean, std):
	var val = rng.randfn(mean, std) 
	return clamp(val, 0, 2*mean)


func on_canvas_resized():
	var quadtree = QuadTree.new(Rect2($Canvas.position, $Canvas.size), 1)
	$Canvas.quadtree = quadtree

	for child in $Canvas.get_children():
		$Canvas.remove_child(child)
		
	if $Canvas.get_child_count() == 0:	
		for i in 300:

			var p = Vector2(randf() * $Canvas.size.x, randf() * $Canvas.size.y)
			var s = Vector2(max(3,_rand(50, 25)), max(3, _rand(50, 40)))
			var c = Color(randf(), randf(), randf(), 0.3)
			var rect = ColoredRect.new(p, s, c)
			$Canvas.add_child(rect)
	
	print("Create new objects")
	for child in $Canvas.get_children():
		quadtree.add_object(child, child.get_bounding_box())
		
	queue_redraw()

func _ready():
	rng = RandomNumberGenerator.new()
	rng.randomize() 
	$Canvas.resized.connect(on_canvas_resized)

	
		
