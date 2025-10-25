extends PanelContainer
## An extensible data inspector for in-game data inspection and debugging.
##
## The recommended way to add data to the inspector is to call the 
## add_data_element(...) method. The inspector also supports adding
## data on the fly when you call update_value directly. 
##
## There is a third method. You can register values that will be polled
## multiple times per second instead of relying on a callback via the 
## add_polled_data_element method.
##
## If you do not need polling, disable processing for this node, as polling
## is inefficient.
##
## To access the DataInspector from anywhere in your project, you can either
## add a reference to it in a singleton/autoload or create a global node group
## which contains it and then use get_tree().call_group(...).


## Default datatypes the inspector supports natively 
const BooleanData := preload("datatypes/ValueTypeBoolean.tscn")
const NumberData := preload("datatypes/ValueTypeNumber.tscn")
const Vector2Data := preload("datatypes/ValueType_Vector2.tscn")
const Vector3Data := preload("datatypes/ValueType_Vector3.tscn")
const Transform2DData := preload("datatypes/ValueType_Transform2D.tscn")
const Rect2Data := preload("datatypes/ValueType_Rect2.tscn")

## This contains the value displays for the supported data types. It's
## extensible...
var supported_types = {
	TYPE_BOOL: BooleanData,
	TYPE_INT: NumberData,
	TYPE_FLOAT: NumberData,
	TYPE_VECTOR2: Vector2Data,
	TYPE_VECTOR2I: Vector2Data,
	TYPE_VECTOR3: Vector3Data,
	TYPE_VECTOR3I: Vector3Data,
	TYPE_TRANSFORM2D: Transform2DData,
	TYPE_RECT2: Rect2Data
}

## Default Data Element
const DataElementDefault := preload("data_element_default.tscn")

# Arrows
const close_icon := preload("icons/Close.svg")
const down_arrow_icon := preload("icons/ArrowDown.svg")


## The index of the category where unregistered "on the fly" values will appear
@export var unregistered_category_index : int = 1

## Number of times per second to update polled values (approximately!)
@export var update_frequency : int = 10

@export_range(10, 250, 5, "suffix:ms") var animation_duration = 100.0
	
		


var _polled_watches = []

var _time_since_last_update := 0.0

# stores the ids of unsupported on-the-fly registrations so we don't try to 
# register them multiple times per second and only output a warning once (a
# better idea might be to add them to the inspector with an "unsupported" hint)
var id_unsupported = {}

var categories: Array[StringName] = []

enum Idx { CONTROL=0, CATEGORY=1 }
var _data_elements: Dictionary = {}

var category_container_node = null

@onready var history_node = $VBoxContainer/HistoryItems

var _history_node_max_size := Vector2.ZERO
	

## Call this to update a data value. You need to provide the id of the element
## you created for it. If you didn't create an element beforehand, one will be
## created for you automatically.
func update_value(id, data):	
	if not id in _data_elements and not id in id_unsupported:
		if not _register_on_the_fly(id, data):
			return
	_data_elements[id][Idx.CONTROL].set_value(data)
	

## Registers a data element that will be polled by the inspector instead of updated via callback. This is 
## inefficient and you should use this with care.
func add_polled_data_element(id: StringName, node : Object, property_name : StringName, datatype, category_idx : int):
	# null is a placeholder for the old value which we store in order to be
	# able to compare, so we only call the more expensive inspector setter
	# code when there's actually been a change.	
	_polled_watches.append([node, property_name, null, id])
	add_data_element(id, property_name, datatype, category_idx)



## This is the main way to create a new element in the inspector. 
func add_data_element(id : StringName, label: StringName, datatype, category_idx: int):
	if not datatype in supported_types:
		push_warning("cannot create element with unsupported type")
		return

	var dataelement = DataElementDefault.instantiate()
	dataelement.set_label(label)
	dataelement.remove_child(dataelement.get_node("Value"))
	var vnode = _build_node_for_type(datatype)
	vnode.name = "Value"
	dataelement.add_child(vnode, true)
		
	_data_elements[id] = [dataelement, category_idx]
	
	if not category_container_node:		
		category_container_node = $VBoxContainer/ScrollContainer/CategoryContainer
	var category = category_container_node.get_child(category_idx).get_child(0)
	category.add_child(dataelement)


## Creates a new category in the inspector. 
func create_category(label : String):
	categories.append(label)
	# TODO: This remains unfinished!
	assert(false, "Not yet implemented")


func remove_polled_element(node : Node, property_name: StringName):
	assert(false, "Not yet implemented")
	for i in _polled_watches.size():
		var watch = _polled_watches[i]
		if watch[0] == node and watch[1] == property_name:
			_polled_watches.remove_at(i)
			return
	push_warning("cannot remove " + property_name + "from given node")
	

## Add a custom datatype to the inspector. 
## You need to add a typeid and a PackedScene containing a control to 
## display your datatype. See the .tscn and corresponding .gd files in
## datatypes for details.
##
## For example, if you want to add inspecting capability for the type
## TYPE_AABB, typeid would be TYPE_AABB. If you want to add the same for
## the Timer class, typeid would be "Timer". 
## If you want to add your own custom class, override the get_class()
## method in your custom class to return the name you wish, and then
## use that name as the typeid.
func add_custom_datatype(typeid, data_display_scene : PackedScene):
	supported_types[typeid] = data_display_scene


## Given a piece of data, this returns the node which will handle it, or n
## null.
func get_supported_type(data):
	# this just works for the base types for now
	var type = typeof(data)
	if type == TYPE_OBJECT:
		type = data.get_class()
		
	if type in supported_types:
		return type
	else:
		return null

	
func _register_on_the_fly(id, data) -> bool:
	var supported_type = get_supported_type(data)
	if supported_type != null:
		add_data_element(id, str(id), supported_type, unregistered_category_index)
		return true
	else:
		id_unsupported[id] = true
		push_warning("Inspector doesn't support the datatype you're trying to register on the fly with id " + str(id))
		return false


func _poll_for_updated_values():
	var value
	for watch in _polled_watches:
		value = watch[0].get(watch[1])
		if value == watch[2]:
			continue
		watch[2] = value
		update_value(watch[3], value)
		get_class()

func _build_node_for_type(datatype):
	if datatype not in supported_types:
		# TODO: we should instead return a node that just says "unsupported"...
		return null
	return supported_types[datatype].instantiate()
	
func _on_toggle_history_button_pressed():
	var history_button : Button = $VBoxContainer/Header/ToggleHistoryButton		
	var tween = get_tree().create_tween()
	if history_node.visible:			
		history_node.custom_minimum_size = _history_node_max_size
		history_node.auto_height = false				
		tween.tween_property(history_node, "custom_minimum_size", Vector2(_history_node_max_size.x, 0), animation_duration/1000.0)
		tween.tween_callback(func (): 
			history_node.hide()
			history_node.auto_height = true
			history_button.icon = down_arrow_icon
			)
	else:		
		history_node.custom_minimum_size=Vector2.ZERO
		history_node.auto_height=false
		history_node.show()
		tween.tween_property(history_node, "custom_minimum_size", _history_node_max_size, animation_duration/1000)		
		tween.tween_callback(func ():
			history_node.auto_height = true
			history_button.icon = close_icon
			history_node.custom_minimum_size = Vector2.ZERO
			)
		

# We need this to determine the maximum auto-computed height for the opening animation
func _on_history_node_resized():	
	if history_node.auto_height and history_node.visible:		
		_history_node_max_size = history_node.size
	
	
func _process(dt: float):
	# it might be slightly more efficient to use a timer instead of _process?
	_time_since_last_update += dt
	if _time_since_last_update > 1.0/update_frequency:
		_poll_for_updated_values()
		_time_since_last_update = 0


func _ready():
	var history_button : Button = $VBoxContainer/Header/ToggleHistoryButton
	history_button.pressed.connect(_on_toggle_history_button_pressed)
	history_node.resized.connect(_on_history_node_resized)
	#history_node.minimum_size_changed.connect(_on_history_node_resized)
	history_node.hide()
	
	
	
