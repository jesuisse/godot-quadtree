extends Node2D


var view_rect: Rect2

func set_view_rect(view_bounding_box : Rect2):
	view_rect = view_bounding_box
	
func _draw():	
	if view_rect.position.y < 0 and view_rect.position.y + view_rect.size.y > 0:
		draw_line(Vector2(view_rect.position.x, 0), Vector2(view_rect.position.x+view_rect.size.x, 0), Color.DARK_RED, 1, false)
	if view_rect.position.x < 0 and view_rect.position.x + view_rect.size.x > 0:
		draw_line(Vector2(0, view_rect.position.y), Vector2(0, view_rect.position.y+view_rect.size.y), Color.DARK_GREEN, 1, false)
	draw_circle(Vector2.ZERO, 3, Color.GRAY, false, 1, true)
		
	
	
