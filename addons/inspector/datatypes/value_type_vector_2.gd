extends HBoxContainer

@export var vector : Vector2 :
	set(x):
		set_value(x)
	get():
		return get_value()

func is_supported(data):
	return typeof(data) == TYPE_VECTOR2 or typeof(data) == TYPE_VECTOR2I

func set_value(vector : Vector2):
	$ValueXComponent.text = str(vector.x)
	$ValueYComponent.text = str(vector.y)
	
func get_value() -> Vector2:
	# currently not implemented!
	return Vector2.INF
