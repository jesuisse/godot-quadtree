extends Resource
## (c) 2025 by Pascal Schuppli
## QuadTree implementation
##
## There's two use cases: In the first, we have a number of preexisting, static
## objects which do not move and we want to add them to the quad tree. In that
## case, we can optimize the tree.
## In the second, we have a quad tree that needs to accomondate any number of
## objects which might move at any time. 
## In order to deal with both use cases at once, we first build a tree that
## starts with a given bounding box and then starts each bounding box exactly
## in the middle, along the longer axis, to create two children. That's use
## case 2. No matter where you add objects, the splits stay the same. We then 
## provide optimizations for building a more efficient tree when we already 
## have pre-existing objects.


## QuadTreeNode
##
## This is a node in the quad tree graph. It represents a bounding box on the screen
## and the node collects all objects which fall entirely into this rectangle.
##

class QuadTreeNode extends Resource:

	@export var bbox : Rect2 
	## first child QuadTreeElement
	@export var first : QuadTreeNode
	## second child QuadTreeElement
	@export var second : QuadTreeNode
	## and the list of objects that are fully contained in the QuadTree. 
	@export var elements: Array
	
	

	func _init(bounding_box: Rect2):
		bbox = bounding_box
		first = null
		second = null
		elements = []

	func has_children():
		# one test is enough because if we have one, then we have the other, too
		return first != null
		

	func find_touched_subtrees(obj_bounding_box: Rect2):
		var obj_bb = obj_bounding_box
		var nodes = []
		if bbox.intersects(obj_bb):
			# reduce the bounding box to the area we enclose
			obj_bb = bbox.intersection(obj_bb)	
		
		if elements.size() > 0:
			nodes.append(self)
		
		if not has_children():
			return nodes
		
		if first.bbox.encloses(obj_bb):	
			nodes.append_array(first.find_touched_subtrees(obj_bb))
			return nodes
		elif second.bbox.encloses(obj_bb):
			nodes.append_array(second.find_touched_subtrees(obj_bb))
			return nodes
		else:
			nodes.append_array(first.find_touched_subtrees(obj_bb))
			nodes.append_array(second.find_touched_subtrees(obj_bb))
		
		return nodes
		

	# Returns the QuadTreeElement which encloses the given bounding box.
	func find_enclosing_subtree(obj_bounding_box: Rect2):
		if not bbox.encloses(obj_bounding_box):
			return null
		var r
		if has_children():
			r = first.find_enclosing_subtree(obj_bounding_box)
			if r != null:
				return r
			r = second.find_enclosing_subtree(obj_bounding_box)
			if r != null:
				return r
		return self

	# Returns the QuadTreeElement which encloses the given bounding box.
	func find_enclosing_subtree2(obj_bounding_box: Rect2):
		if not bbox.encloses(obj_bounding_box):
			obj_bounding_box = bbox.intersection(obj_bounding_box)
		var r
		if has_children():
			r = first.find_enclosing_subtree(obj_bounding_box)
			if r != null:
				return r
			r = second.find_enclosing_subtree(obj_bounding_box)
			if r != null:
				return r
		return self

	"""
	func _recursive_add(object: Object, obj_bbox: Rect2, capacity: int):
		if not bbox.encloses(obj_bbox):
			# if the object does not fit into our bounding box, we shrink its
			# bounding box so that it fits...
			obj_bbox = bbox.intersection(obj_bbox)
		if has_children():
			if first.bbox.encloses(obj_bbox):
				_recursive_add(object, obj_bbox, capacity)
			elif second.bbox.encloses(obj_bbox):
				_recursive
			
		else:
			elements.append(object)
			if elements.size() > capacity:
				tree_node.split_in_the_middle(self)
	"""		
			



	func split_in_the_middle(tree):	
		var size
		var start
		if bbox.size.x > bbox.size.y:
			size = Vector2(bbox.size.x/2, bbox.size.y)
			start = Vector2(size.x, 0)
			
		else:
			size = Vector2(bbox.size.x, bbox.size.y/2)
			start = Vector2(0, size.y)
		first = QuadTreeNode.new(Rect2(bbox.position, size)) 
		second = QuadTreeNode.new(Rect2(bbox.position+start, size))
		
		# sort elements into children. currently we leave all children which do not entirely fit
		# into either of the child bounding boxes in the current node. This leads to inefficiencies
		# when you have small objects that cross one of the toplevel boundaries - these are stored
		# very high up in the tree and are returned for almost every query.
		# we *could* store objects that don't fit into either child in both children instead, but
		# for big objects, this would then mean that they would be stored multiple times. What we
		# need, I think, is a heuristic to decide whether to store an object at the current tree
		# depth or send it down to both child nodes, and the heuristic that comes to hand is to 
		# use the area of the bounding box.
		var j = elements.size()		
		while j > 0:
			j=j-1
			var element = elements[j]			
			var element_bbox = tree.get_bounding_box(element)
			# we need this in case we're dealing with an element that isn't entirely enclosed by 
			# this node's bounding box. In that case, we find the part of the element that lies 
			# inside this node's bounding box to make it possible for either the first or the second
			# child to fully contain it.
			element_bbox = bbox.intersection(element_bbox)
			if first.bbox.encloses(element_bbox):
				first.elements.append(element)		
				elements.remove_at(j)
			elif second.bbox.encloses(element_bbox):
				second.elements.append(element)
				elements.remove_at(j)
			else:
				pass
				# This would add an object that doesn't fit in either child into both children
				#first.elements.append(element)
				#second.elements.append(element)
				#elements.remove_at(j)

## This will be returned by get_bounding_box if it can't determine the bounding box
## of an object.			
const UNKNOWN_BOUNDING_BOX = Rect2(-INF, -INF, INF, INF)


## The root of our quad tree
@export var _root : QuadTreeNode

## This gives us a hint about when to split a QuadTreeElement in two.  The preset
## of 1 means that as soon as there are two objects in a node of the tree, the
## node tries to find a split (This won't work in case the objects overlap each
## other)
@export var _box_capacity: int = 1

## If you set this callable, it will override the default behaviour of the quadtree
## to determine the bounding box of the objects that are inserted into it.
@export var _bbox_func : Callable


func _init(bounding_box: Rect2, box_capacity : int):
	_root = QuadTreeNode.new(bounding_box)
	_box_capacity = box_capacity

## Adds an object to the tree. 
# Note: If we want to change the algorithm so that small objects are not stored in the top
# nodes, we need to rewrite this to not just find a single tree node to add the element but 
# recursively determine the nodes where it ends up. 
func add_object(object: Object) -> bool:
	var obj_bbox = get_bounding_box(object)
	if obj_bbox == UNKNOWN_BOUNDING_BOX:
		push_warning("Can't add object: Could not determine it's bounding box: ", object)
		return false
		
	var tree_node = _root.find_enclosing_subtree(obj_bbox)	
	if tree_node == null:
		push_warning("Can't add object: It's not inside the bounding box: ", get_bounding_box(object))
		return false
	
	tree_node.elements.append(object)
	
	if tree_node.elements.size() > _box_capacity and not tree_node.has_children():		
		tree_node.split_in_the_middle(self)
	return true


## Given a bounding box, this finds all the subtrees which contain elements 
## which must be checked.
func find_touched_subtrees(bounding_box: Rect2):
	return _root.find_touched_subtrees(bounding_box)


## Returns the subtree that fully contains the bounding box.
func find_enclosing_subtree(bounding_box: Rect2):
	return 	_root.find_enclosing_subtree(bounding_box)


# This is a helper function to get an object's bounding box. This is a bit more
# involved, since we want to support CanvasItem descendants, e.g. Control and
# Node2d, out of the box, but they can have a complicated transform and we will
# first have to transform them into "our" coordinate space. That's a job for 
# later, though, but it will go in here.
# For now, we only support untransformed Sprite2Ds and untransformed other objects
# which have g get_bounding_box method.
func get_bounding_box(object) -> Rect2:
	if _bbox_func:
		return _bbox_func.call(object)
	elif object.has_method("get_bounding_box"):
		return object.get_bounding_box()
	elif object is Sprite2D:
		var sprite = (object as Sprite2D)		
		var obj_bbox = sprite.get_rect()
		return Rect2(sprite.position + obj_bbox.position * sprite.scale, obj_bbox.size*sprite.scale)
	else:
		return UNKNOWN_BOUNDING_BOX
