extends PanelContainer

func is_supported(data):
	return typeof(data) == TYPE_RECT2 or typeof(data) == TYPE_RECT2I

func set_value(rect):
	$RectComponents/Position/Vector2.set_value(rect.position)
	$RectComponents/Size/Vector2.set_value(rect.size)
	
func get_value():	
	return Rect2($RectComponents/Position/Vector2.get_value(), $RectComponents/Size/Vector2.get_value())
