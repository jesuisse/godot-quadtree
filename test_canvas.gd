extends ColorRect



const QuadTree = preload("res://addons/quadtree/quadtree.gd")

const icon = preload("res://icon.svg")

var quadtree : QuadTree

var hovered_subtrees = null
var candidates = null
var mouse_bbox = null

var mouse_box_size = Vector2(50, 50)

func _dbg(id, value):
	get_tree().call_group("Inspector", "update_value", id, value)
	


func _draw_node(tree_node):
	#draw_rect(tree_node.bbox, Color(0.863, 0.0, 0.0, 0.251), true, -1, false)	
	if tree_node.has_children():
		_draw_node(tree_node.first)
		_draw_node(tree_node.second)
	draw_rect(tree_node.bbox, Color(0.336, 0.332, 0.335, 1.0), false, 1, false)
	

func _draw():
	# Draws the quadtree bounding boxes.
	_draw_node(quadtree._root)
	
	if hovered_subtrees:
		for subtree in hovered_subtrees:
			draw_rect(subtree.bbox, Color(0.863, 0.0, 0.0, 0.2), true, -1, false)	
				
		for subtree in hovered_subtrees:
			for element in subtree.elements:
				var r = quadtree.get_bounding_box(element)
				r.grow(1)
				if element in candidates:
					draw_rect(r, Color.MAGENTA, false, 2, false)
				elif subtree.has_children():
					draw_rect(r, Color.RED, false, 2, false)
				else:
					draw_rect(r, Color.CYAN, false, 2, false)
		
			
		draw_rect(mouse_bbox, Color.WHITE, false, 1, false)


func output_tree_stats():
	var agenda = [quadtree._root]
	var elements : Dictionary = {}
	var stored_in_leaf = 0
	var stored_in_branch = 0
	while agenda:
		var node = agenda.pop_front()
		if node.has_children():
			agenda.push_back(node.first)
			agenda.push_back(node.second)
		for element in node.elements:
			if not element in elements:
				elements[element] = 1
				if node.has_children():
					stored_in_branch += 1
				else:
					stored_in_leaf += 1
			else:
				elements[element] += 1					
	var count = 0
	for element in elements:
		count += 1
		print("Stored ", elements[element], " times")	
	print("Unique elements:", count)
	print("Leaf elements:", stored_in_leaf)
	print("Branch elements:", stored_in_branch)
	print("Tree nelements:", quadtree.nelements)
	
	

func _input(event):
	if event is InputEventKey:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			output_tree_stats()
			print("Escape")
	if event is InputEventMouseMotion:
		mouse_bbox = Rect2(event.position-mouse_box_size/2, mouse_box_size)		
		
		var subtrees = quadtree.find_touched_subtrees(mouse_bbox)
		hovered_subtrees = subtrees
		candidates = quadtree.get_candidate_objects(mouse_bbox)
		var n = 0
		for st in subtrees:
			n += st.elements.size()
		_dbg("Total count", n)
		_dbg("Found count", len(candidates))
		queue_redraw()
