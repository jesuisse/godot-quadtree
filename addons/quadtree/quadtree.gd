extends Resource
## (c) 2025 by Pascal Schuppli
## QuadTree implementation
##
## This implementation assumes that we need to accomodate any number of objects
## which may move at any time.
## There is a heuristic to handle objects which cross boundaries. It is used
## to decide whether to store the object in the node that fully encloses it or
## push it down into both child nodes in the hope of not creating too many 
## duplicate references.
##
## The quadtree is actually implemented as a binary tree internally which 
## always splits along the longer axis, which, in practice, means that the 
## direction of the splits alternates unless you have a perfect square, in 
## which case this implementation fails.


## This is a helper class that encapsulates a pre-allocated Array which will
## accept elements one by one and grow at the end. It can also be iterated over.
class SubtreeList extends Resource:	
	var list
	var first_free

	func _init(size:=64):
		list = []
		list.resize(size)
		first_free = 0
	
	## Add one element at the end 
	func push_back(item):
		if first_free == list.size():
			# double our size if we've run out of preallocated space
			list.resize(first_free * 2)
		list[first_free] = item
		first_free += 1
	
	func should_continue(arg):
		return arg[0] < first_free
	
	func _iter_init(arg):
		arg[0] = 0
		return should_continue(arg)
	
	func _iter_next(arg):
		arg[0] += 1
		return should_continue(arg)
	
	func _iter_get(current):
		return list[current]


## QuadTreeNode
##
## This is a node in the quad tree. It represents a bounding box on the screen
## and the node collects all objects which fall entirely into this rectangle.
## The node can be split in the middle and then has two child nodes, which will
## split vertically if their parent split horizontally, and vice versa.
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


	func find_touched_subtrees(obj_bounding_box: Rect2, results: SubtreeList):
		var obj_bb = obj_bounding_box
		
		if bbox.intersects(obj_bb):
			# reduce the bounding box to the area we enclose
			obj_bb = bbox.intersection(obj_bb)	
		
		if elements.size() > 0:
			results.push_back(self)
			
		
		if not has_children():
			return
		
		if first.bbox.encloses(obj_bb):	
			first.find_touched_subtrees(obj_bb, results)
		elif second.bbox.encloses(obj_bb):
			second.find_touched_subtrees(obj_bb, results)
		else:
			first.find_touched_subtrees(obj_bb, results)
			second.find_touched_subtrees(obj_bb, results)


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


	func _recursive_add(object: Object, obj_bbox: Rect2, tree):
		if not bbox.encloses(obj_bbox):
			# if the object does not fit into our bounding box, we shrink its
			# bounding box so that it fits...
			obj_bbox = bbox.intersection(obj_bbox)
		if has_children():
			# see if we can add the object to one of our children
			if first.bbox.encloses(obj_bbox):
				first._recursive_add(object, obj_bbox, tree)		
			elif second.bbox.encloses(obj_bbox):
				second._recursive_add(object, obj_bbox, tree)		
			elif bbox.get_area() > tree.pushdown_factor * obj_bbox.get_area():
				# An object that lies on the boundary will get pushed down into
				# both child subtrees if it takes less than the given 
				# area. This is a heuristic to avoid pushing very large objects
				# too far down into the tree.
				first._recursive_add(object, obj_bbox, tree)
				second._recursive_add(object, obj_bbox, tree)				
			else:
				elements.append(object)
		else:			
			elements.append(object)
			if elements.size() > tree._box_capacity:
				split_in_the_middle(tree)
	


	func split_in_the_middle(tree):	
		var size
		var start
		# TODO: We need to figure out how to determine the split direction in a perfect square!		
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

## Objects that cross the middle of a node's box will be pushed down into both
## subtrees if the node's box is pushdown_factor times the size of the object's
## bounding box. Set this to a very large number if you want to always keep an 
## object in a box that completely contains it.
@export var pushdown_factor : int = 4


## If you set this callable, it will override the default behaviour of the quadtree
## to determine the bounding box of the objects that are inserted into it.
@export var _bbox_func : Callable


func _init(bounding_box: Rect2, box_capacity : int):
	_root = QuadTreeNode.new(bounding_box)
	_box_capacity = box_capacity

## Adds an object to the tree. 
# Note: This tries to add elements as leaves. If an element crosses a border, it
# is generally added to both child nodes of the tree to push it further down the
# tree. This is to avoid having to check against objects that cross top-level 
# boundaries, but it has the drawback that large objects will be referenced in
# lots of subtrees. We need to find a heuristic that can help decide whether to
# push an object further down in the tree or keep it at the current level.
func add_object(object: Object) -> bool:
	var obj_bbox = get_bounding_box(object)
	if obj_bbox == UNKNOWN_BOUNDING_BOX:
		push_warning("Can't add object: Could not determine it's bounding box: ", object)
		return false
		
	if _root.bbox.encloses(obj_bbox) or _root.bbox.intersects(obj_bbox):
		_root._recursive_add(object, obj_bbox, self)		
		return true
	else:
		push_warning("Won't add object: It's entirely outside the bounding box: ", get_bounding_box(object))
		return false

## Returns a set of all objects which are at least partly in the bounding box 
## Note: The returned value is a Dictionary with the objects stored in the keys.
func get_candidate_objects(obj_bounding_box: Rect2):
	var nodes = find_touched_subtrees(obj_bounding_box)
	var objects = {}	
	for node in nodes:
		for obj in node.elements:
			if obj in objects:
				continue
			if obj_bounding_box.intersects(get_bounding_box(obj)):
				objects[obj] = true
	return objects


## Given a bounding box, this finds all the subtrees which contain elements 
## which must be checked.
func find_touched_subtrees(bounding_box: Rect2):
	var results = SubtreeList.new(500)
	_root.find_touched_subtrees(bounding_box, results)
	return results
	


## Returns the subtree that fully contains the bounding box.
func find_enclosing_subtree(bounding_box: Rect2):
	return 	_root.find_enclosing_subtree(bounding_box)

# Counts all objects in the tree by doing a breath first search
func dbg_count_objects_in_tree():
	var agenda = [_root]
	var elements = {}
	var count = 0
	while agenda:
		var node = agenda.pop_front()
		if node.has_children():
			agenda.append(node.first)
			agenda.append(node.second)
		for element in node.elements:
			if not elements.has(element):
				elements[element] = 1
				count += 1
			elements[element] += 1
	return count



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
