extends Control
## Brush footprint layer for the 2D top view.
##
## The raster and the object markers are expensive; pointer motion used to redraw all
## of it. This overlay owns the footprint only, so moving the mouse repaints two arcs
## instead of the whole map.

var host: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func _draw() -> void:
	if host == null or host.document == null:
		return
	var cursor: Vector2 = host.cursor
	if cursor.x < 0:
		return
	draw_set_transform_matrix(host.turned())
	var rect: Rect2 = host.view_rect()
	var scale: Vector2 = rect.size / Vector2(host.document.package.terrain.dimensions)
	var center: Vector2 = rect.position + cursor * scale
	var radius: float = maxf(0.0, float(host.radius_m) / float(host.document.package.terrain.SPACING) * scale.x)
	var color: Color = host.palette.get("borderHighlight", Color.WHITE)
	if bool(host.square_brush):
		draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color, false, 1.0)
	else:
		draw_arc(center, radius, 0.0, TAU, 48, color, 1.0)
	draw_circle(center, 2.0, color)
