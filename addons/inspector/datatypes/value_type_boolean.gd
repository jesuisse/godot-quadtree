extends CheckBox

func is_supported(data):
	return typeof(data) == TYPE_BOOL

func set_value(state : bool):
	button_pressed = state
	if button_pressed:
		text = "True"
	else:
		text = "False"
		
func get_value():
	return button_pressed
	
	
