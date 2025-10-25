extends HBoxContainer

## This is a class used to handle most display elements. 
## 
## We assume that the actual data display is the *second* child of this node
## (the first being the label).

@onready var vnode = $Value

func set_label(readable_name: StringName):
	$Label.text = readable_name

## Checks whether we can stick our data value into this display
func is_supported(data) -> bool:
	return vnode.is_supported(data)

## Sets the value to be displayed by this data element	
func set_value(value):	
	if vnode.is_supported(value):
		vnode.set_value(value)
	else:
		push_warning("cannot display data of the given type")
