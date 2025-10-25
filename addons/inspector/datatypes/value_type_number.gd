extends HBoxContainer

@export var default_precision := 7
	

func is_supported(data):
	return typeof(data) == TYPE_INT or typeof(data) == TYPE_FLOAT

func set_value(number):
	if typeof(number) == TYPE_FLOAT:		
		$Value.text = _float2str(number, default_precision)
	else:
		$Value.text = str(number)

func _float2str(f, precision):
	var s
	if abs(f) < 1e-12:
		if f > 0:
			s = "0.0..."
		else:
			s = "-0.0..."
	else:
		s = str(f)
		if len(s) > precision:
			var i = s.find(".")
			if i != -1:
				s = s.substr(0, precision+1)
	return s
	
func get_value():
	# currently not implemented!
	return null
	
