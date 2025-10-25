extends Resource
## (c) 2025 by Pascal Schuppli
## QuadTree implementation
##
## This implementation assumes that we need to accomodate any number of objects
##
## The quadtree is actually implemented as a binary tree internally which 
## always splits along the longer axis, which, in practice, means that the 
## direction of the splits alternates unless you have a perfect square, in 
## which case this implementation fails. 
##
## Objects are always stored in the tree node that fully contains them.
##
## Objects which cross boundaries could be pushed down into both children, 
## which would move them away from the toplevel and keep us from doing an
## intersection test for them on every single query. We could use a heuristic
## to determine how far down we want to push an object before we store it in 
## a node. However, profiling the performance of this solution shows that the
## simpler solution of always storing an object in the node that fully encloses
## it, even if it's the top node, performs much better, most likely because 
## there are much less subtrees to traverse while querying the tree, and this
## outweights any benefits we'll get from having to perform less intersection
## tests in get_objects.


## This is a helper class that encapsulates a pre-allocated Array which will
## accept elements one by one and grow at the end. It can also be iterated over.
class PreAllocatedList extends Resource:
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

## This is used to store an object and it's bounding box in the QuadTree.  
class QuadTreeElement:
	var object
	var bbox : Rect2
	
	func _init(a_object, a_bbox: Rect2):
		object = a_object
		bbox = a_bbox


## QuadTreeNode
##
## This is a node in the quad tree. It represents a bounding box on the screen
## and the node collects all objects which fall entirely into this rectangle.
## The node can be split in the middle and then has two child nodes, which will
## split vertically if their parent split horizontally, and vice versa.
class QuadTreeNode extends Resource:

	var bbox : Rect2 
	## first child (left or top half of bbox)
	var first : QuadTreeNode
	## second child (right or bottom half of bbox)
	var second : QuadTreeNode
	## and the list of objects that are fully contained in the QuadTree. 
	var elements: Array[QuadTreeElement]
		
		

	func _init(bounding_box: Rect2):
		bbox = bounding_box
		first = null
		second = null
		elements = []
		

	func has_children():
		# one test is enough because if we have one, then we have the other, too
		return first != null


	## Heart of the query algorithm. Given a bounding box, this finds all the quadtree subtrees which
	## contain elements which might fulfill the query (e.g. contain objects which may be at least partly
	## in the query bounding box).
	## Note: This is performance critical and has been profiled and optimized. Yes, parts of it are
	## ugly, but they are ugly for a reason. For example, we pass in a PreAllocatedList which will 
	## collect the resulting list of subtrees. This has much better performance than dynamically 
	## constructing and returning a result array.
	func find_touched_subtrees(query_bounding_box: Rect2, results: PreAllocatedList):
		
		if elements.size() > 0:
			results.push_back(self)
				
		# if not has_children() (but we're saving the function call to gain some performance)
		if first == null:
			return
		
		if first.bbox.encloses(query_bounding_box):	
			first.find_touched_subtrees(query_bounding_box, results)
		elif second.bbox.encloses(query_bounding_box):
			second.find_touched_subtrees(query_bounding_box, results)
		else:
			# TODO: See if we can beat Rect2.intersection in performance. We actually don't need
			# to perform two full intersections, we might get better results with our own, simpler 
			# implementation
			first.find_touched_subtrees(first.bbox.intersection(query_bounding_box), results)
			second.find_touched_subtrees(second.bbox.intersection(query_bounding_box), results)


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
		if has_children():
			# see if we can add the object to one of our children
			if first.bbox.encloses(obj_bbox):
				first._recursive_add(object, obj_bbox, tree)
			elif second.bbox.encloses(obj_bbox):
				second._recursive_add(object, obj_bbox, tree)
			else:
				elements.append(QuadTreeElement.new(object, obj_bbox))				
		else:
			elements.append(QuadTreeElement.new(object, obj_bbox))			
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
			var element_bbox = element.bbox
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
func add_object(object, obj_bounding_box: Rect2) -> bool:			
	if not _root.bbox.encloses(obj_bounding_box):
		obj_bounding_box = _root.bbox.intersection(obj_bounding_box)
			
	_root._recursive_add(object, obj_bounding_box, self)
	return true
	
	

## Returns a list of all objects which are at least partly in the bounding box 
func get_objects(query_bounding_box: Rect2) -> PreAllocatedList:
	var nodes = find_touched_subtrees(query_bounding_box)
	#var duplicates = {}
	var objects = PreAllocatedList.new()
	for node in nodes:
		for element in node.elements:		
			if query_bounding_box.intersects(element.bbox):
				objects.push_back(element.object)
	return objects

## Returns a Dictionary of all objects which are at least partly in the given
## bounding box, with the objects being the keys.
func get_objects_as_dictionary(query_bounding_box: Rect2) -> Dictionary:
	var nodes = find_touched_subtrees(query_bounding_box)	
	var objects = {}
	for node in nodes:
		for element in node.elements:		
			if query_bounding_box.intersects(element.bbox):
				objects[element.object] = true
	return objects





## Given a bounding box, this finds all the subtrees which contain elements 
## which must be checked.
func find_touched_subtrees(query_bounding_box: Rect2):
	var results = PreAllocatedList.new()
	if not _root.bbox.encloses(query_bounding_box):
		# make sure we have a valid bounding box
		query_bounding_box = _root.bbox.intersection(query_bounding_box)
	# TODO: we should now check whether the intersection is not empty	
	_root.find_touched_subtrees(query_bounding_box, results)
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
