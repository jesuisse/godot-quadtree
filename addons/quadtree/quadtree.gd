extends Resource
## (c) 2025-present by Pascal Schuppli
## QuadTree implementation. This code is licensed to you under the MIT license.
##
## This implementation assumes that we need to accomodate a number of objects
## we don't know in advance, and so there is no attempt to optimize the tree.
## Nodes are always split halfway.
##
## The quadtree is actually implemented as a binary tree internally which 
## always splits along the longer axis, which, in practice, means that the 
## direction of the splits alternates unless you have a perfect square, in 
## which case you might get striped partitions with the current implementation.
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
##
## Performance metrics: These will vary depending on your hardware and what you
## want to achieve with the tree, but if you have a reasonably sparse distribution
## of objects, you can expect queries to perform adequately with several hundred
## thousand objects in the tree.


## This is a helper class that encapsulates a pre-allocated Array which will
## accept elements one by one and grow at the end. It can also be iterated over.
class PreAllocatedList extends Resource:
	var list
	var first_free
	# keep some statistics about container use
	static var _list_count := 0
	static var _resize_ops_count := 0
	
	func _init(size:=-1):
		if size <= 0:
			size = 32
		list = []
		list.resize(size)
		first_free = 0
		_list_count += 1
	
	## Add one element at the end 
	func push_back(item):
		if first_free == list.size():
			# double our size if we've run out of preallocated space
			list.resize(first_free * 2)
			_resize_ops_count += 1
		list[first_free] = item
		first_free += 1
	
	## Returns the number of elements in the list
	func size():
		return first_free
		
	func _should_continue(arg):
		return arg[0] < first_free
	
	func _iter_init(arg):
		arg[0] = 0
		return _should_continue(arg)
	
	func _iter_next(arg):
		arg[0] += 1
		return _should_continue(arg)
	
	func _iter_get(current):
		return list[current]


## Helper class to record various sample data and store it in a small hash table.
## Started life as a debugging tool, but is now used as a bit of premature optimization
## to determine how many elements to preallocate for storing query intermediate
## and final results, to reduce list resizing operations.
class History:
	var samples
	var sample_size : int
	var hashtable_size : int
	
	func _init(recorded_sample_size : int, the_hashtable_size := 11):
		samples = []
		hashtable_size = the_hashtable_size
		samples.resize(hashtable_size)
		sample_size = recorded_sample_size		
		for i in samples.size():
			samples[i] = []
			samples[i].resize(sample_size+2)
			samples[i][0] = null

	func record_sample(hashable_value: int, data):
		var hash = hashable_value % hashtable_size
		if samples[hash][0] == hashable_value:
			var idx = samples[hash][1]
			samples[hash][2+idx] = data
			samples[hash][1] = (idx + 1) % sample_size
		else:
			samples[hash][0] = hashable_value
			samples[hash][1] = 0
			for i in sample_size:
				samples[hash][2+i] = null

	func get_average(hashable_value: int):
		var hash = hashable_value % hashtable_size
		var total : float = 0
		var count = 0
		for i in sample_size:
			var d = samples[hash][2+i]
			if d != null:
				total += d
				count += 1
		if count == 0:
			return -1
		else:
			return total/count
	
	func get_max(hashable_value: int):
		var hash = hashable_value % hashtable_size
		var largest = null		
		for i in sample_size:
			var d = samples[hash][2+i]
			if d == null or largest == null or d > largest:
				largest = d
		return largest
		

## This is used to store an object and it's bounding box in the QuadTree.  
class QuadTreeElement:
	var object
	var bbox : Rect2
	
	func _init(a_object, a_bbox: Rect2):
		object = a_object
		bbox = a_bbox


## QuadTreeNode
##
## This is a node in the quad tree. It represents a rectangular area on the screen
## and the node collects all objects which fall entirely into this rectangle.
## The node can be split in the middle and then has two child nodes, which will
## split vertically if their parent split horizontally, and vice versa.
class QuadTreeNode extends Resource:

	# bounding box of this tree node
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
	# Note: This is performance critical and has been profiled and optimized. Parts of it are
	# ugly, but ugly for a reason. For example, we pass in a PreAllocatedList which will 
	# collect the resulting list of subtrees. This has much better performance than dynamically 
	# constructing and returning a result array.
	func find_touched_subtrees(query_bounding_box: Rect2, results: PreAllocatedList):
		
		if elements.size() > 0:
			results.push_back(self)
				
		# if not has_children() (but we're saving the function call to gain a sliver of performance)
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


	func _recursive_add(object: Object, obj_bbox: Rect2, tree, depth):
		#if has_children():
		if first != null:
			# see if we can add the object to one of our children
			if first.bbox.encloses(obj_bbox):
				first._recursive_add(object, obj_bbox, tree, depth+1)
			elif second.bbox.encloses(obj_bbox):
				second._recursive_add(object, obj_bbox, tree, depth+1)
			else:
				elements.append(QuadTreeElement.new(object, obj_bbox))
		else:
			elements.append(QuadTreeElement.new(object, obj_bbox))
			if elements.size() > tree._box_capacity:
				split_in_the_middle(tree, depth+1)
	


	func split_in_the_middle(tree, depth):	
		var size
		var start
		# TODO: We need to fix the split direction in a perfect square!
		if bbox.size.x > bbox.size.y:
			size = Vector2(bbox.size.x/2, bbox.size.y)
			start = Vector2(size.x, 0)			
		else:
			size = Vector2(bbox.size.x, bbox.size.y/2)
			start = Vector2(0, size.y)
		first = QuadTreeNode.new(Rect2(bbox.position, size)) 
		second = QuadTreeNode.new(Rect2(bbox.position+start, size))
		
		# sort elements into children. We leave all children which do not entirely fit into
		# either of the child bounding boxes in the current node. This leads to inefficiencies
		# when you have small objects that cross one of the toplevel boundaries - these are stored
		# very high up in the tree and thus need to be checked for intersection with the query 
		# rectangle (increasing the time we spend in get_objects)
		# We *could* store objects that don't fit into either child in both children instead, 
		# splitting their bounding boxes, but for big objects, this would then mean that they would 
		# be stored multiple times needlessly. We could improve this by using a heuristic (the area
		# of the rectangles involved) to determine whether to keep an ojbect in the current node or
		# push it down into its child nodes. However, I've implemented and profiled this and the
		# overall performance seems to be worse.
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
		
		tree._max_depth = max(tree._max_depth, depth)


## The root of our quad tree
@export var _root : QuadTreeNode

## This gives us a hint about when to split a QuadTreeElement in two.  The preset
## of 1 means that as soon as there are two objects in a node of the tree, the
## node tries to find a split (this isn't guaranteed to split the objects into 
## one child each, as the objects might overlap)
@export var _box_capacity: int = 1

var _max_depth : int

var _touched_subtree_history : History

# keep some statistics about query boundary areas 
var _query_result_history : History
 
## Timing stats about the duration of the last query
var _last_query_duration_msecs : float

## Create a new quadtree with the given bounding box and box capacity.
func _init(bounding_box: Rect2, box_capacity : int):
	_root = QuadTreeNode.new(bounding_box)
	_max_depth = 0						# 0 is the root node level
	_box_capacity = box_capacity
	_touched_subtree_history = History.new(5)
	_query_result_history = History.new(5)
	


## Adds an object to the tree. For each object you want to add, you also need
## to provide it's rectangular, axis-aligned bounding box.
## Returns true if the object was added into the tree, false if not. Currently
## the only reason we won't add an object is because it lies entirely outside
## the quadtree's boundaries.
func add_object(object, obj_bounding_box: Rect2) -> bool:
	if not _root.bbox.encloses(obj_bounding_box):
		obj_bounding_box = _root.bbox.intersection(obj_bounding_box)
	if obj_bounding_box.size == Vector2.ZERO:
		# immedeiately reject this object as it lies outside the tree boundary
		return false
	else:
		_root._recursive_add(object, obj_bounding_box, self, 0)
		return true


## Returns a list of all objects which are at least partly in the bounding box
func query(query_bounding_box: Rect2) -> PreAllocatedList:
	var start = Time.get_ticks_usec()
	var nodes = find_touched_subtrees(query_bounding_box)
	var expected_size = int(_query_result_history.get_average(query_bounding_box.get_area())*1.2)
	var objects = PreAllocatedList.new(expected_size)
	for node in nodes:
		for element in node.elements:
			if query_bounding_box.intersects(element.bbox):
				objects.push_back(element.object)
	var end = Time.get_ticks_usec()	
	_query_result_history.record_sample(query_bounding_box.get_area(), objects.size())
	_last_query_duration_msecs = (end-start)/1000.0
	return objects


## Returns a Dictionary of all objects which are at least partly in the given
## bounding box, with the objects being the keys.
func dictionary_query(query_bounding_box: Rect2) -> Dictionary:
	var start = Time.get_ticks_usec()
	var nodes = find_touched_subtrees(query_bounding_box)	
	var objects = {}
	for node in nodes:
		for element in node.elements:		
			if query_bounding_box.intersects(element.bbox):
				objects[element.object] = true
	var end = Time.get_ticks_usec()
	_query_result_history.record_sample(query_bounding_box.get_area(), objects.size())
	_last_query_duration_msecs = (end-start)/1000.0
	return objects


## Given a bounding box, this finds all the subtrees which contain elements 
## which must be checked.
func find_touched_subtrees(query_bounding_box: Rect2):
	var area = query_bounding_box.get_area()
	var expected_size = _touched_subtree_history.get_max(int(area))
	if expected_size == null:
		expected_size = 3*_max_depth
	var results = PreAllocatedList.new(int(expected_size))
	if not _root.bbox.encloses(query_bounding_box):
		# make sure we have a valid bounding box
		query_bounding_box = _root.bbox.intersection(query_bounding_box)
	# TODO: we should now check whether the intersection is not empty	
	_root.find_touched_subtrees(query_bounding_box, results)	
	_touched_subtree_history.record_sample(area, results.size())	
	return results

func get_depth():
	return self._max_depth


	
