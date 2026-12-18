@tool
class_name MonoPanelStyle
extends StyleBox

## The Mono Tactical v2 panel surface ("style 13"): a chamfered card whose fill
## fades from a lighter top-left to a darker bottom-right, slightly see-through,
## with a 1px hairline and an optional glow (Valkyrion).
##
## StyleBoxFlat can't draw gradients, so panels and cards use this instead.
## Build them through MonoTacticalStyle (panel(), card(), to_panel()), which
## owns the colours.

## Base fill. Its alpha is the panel's opacity (style 13 uses 0.8).
@export var fill: Color = Color(0.082, 0.090, 0.102, 0.8):
	set(v): fill = v; emit_changed()
## How much lighter the top-left of the fill is than its bottom-right.
@export_range(0.0, 0.3, 0.005) var lift: float = 0.06:
	set(v): lift = v; emit_changed()
@export var border_color: Color = Color(0.227, 0.247, 0.275, 1.0):
	set(v): border_color = v; emit_changed()
@export_range(0, 8) var border_width: int = 1:
	set(v): border_width = v; emit_changed()
## Chamfer size in px on the top-left and bottom-right corners ("/" like the
## skewed buttons). Shrinks on small panels so chips and badges stay tidy.
@export_range(0, 64) var cut: int = 10:
	set(v): cut = v; emit_changed()
## Horizontal run of the cut per pixel of vertical run. 1.0 = 45 degrees.
## MonoTacticalStyle.BUTTON_SKEW makes the cut lean exactly like a button side.
@export_range(0.05, 2.0, 0.01) var cut_slope: float = 1.0:
	set(v): cut_slope = v; emit_changed()
## Corners to cut: top-left and bottom-right.
@export var cut_top_left: bool = true:
	set(v): cut_top_left = v; emit_changed()
@export var cut_bottom_right: bool = true:
	set(v): cut_bottom_right = v; emit_changed()
## Blur what is behind the panel (frosted glass) while it is see-through.
## Added by the MonoFrost autoload; set false to keep a panel plain.
@export var frost: bool = true:
	set(v): frost = v; emit_changed()
@export var glow_color: Color = Color(0, 0, 0, 0):
	set(v): glow_color = v; emit_changed()
@export_range(0, 32) var glow_size: int = 0:
	set(v): glow_size = v; emit_changed()


func _init() -> void:
	content_margin_left = 16
	content_margin_right = 16
	content_margin_top = 12
	content_margin_bottom = 12


## The chamfer actually used for a rect of this size, as (horizontal, vertical).
## Shrinks on small panels so chips and badges stay tidy.
func cut_size(size: Vector2) -> Vector2:
	var cy := minf(float(cut), size.y * 0.25)
	var cx := cy * cut_slope
	if cx > size.x * 0.25:
		cx = size.x * 0.25
		cy = cx / cut_slope
	return Vector2(floorf(cx), floorf(cy))


## Vertical size of the chamfer (kept for callers that think in one number).
func cut_for(size: Vector2) -> float:
	return cut_size(size).y


func outline(rect: Rect2) -> PackedVector2Array:
	var c := cut_size(rect.size)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var on := c.x >= 1.0 and c.y >= 2.0
	var pts := PackedVector2Array()
	if cut_top_left and on:
		pts.append(Vector2(x0, y0 + c.y))
		pts.append(Vector2(x0 + c.x, y0))
	else:
		pts.append(Vector2(x0, y0))
	pts.append(Vector2(x1, y0))
	if cut_bottom_right and on:
		pts.append(Vector2(x1, y1 - c.y))
		pts.append(Vector2(x1 - c.x, y1))
	else:
		pts.append(Vector2(x1, y1))
	pts.append(Vector2(x0, y1))
	return pts


func fill_top() -> Color:
	return Color(minf(fill.r + lift, 1.0), minf(fill.g + lift * 1.05, 1.0), minf(fill.b + lift * 1.15, 1.0), fill.a)


func fill_bottom() -> Color:
	return Color(maxf(fill.r - lift * 0.25, 0.0), maxf(fill.g - lift * 0.25, 0.0), maxf(fill.b - lift * 0.2, 0.0), fill.a)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var pts := outline(rect)

	# Glow first, behind everything (a few widening, fading outlines).
	if glow_size > 0 and glow_color.a > 0.0:
		var steps := 4
		for i in range(steps, 0, -1):
			var grown := Geometry2D.offset_polygon(pts, float(glow_size) * float(i) / float(steps), Geometry2D.JOIN_MITER)
			if grown.is_empty():
				continue
			var ring: PackedVector2Array = grown[0]
			ring.append(ring[0])
			var a := glow_color.a * (1.0 - float(i - 1) / float(steps)) * 0.45
			RenderingServer.canvas_item_add_polyline(to_canvas_item, ring, PackedColorArray([Color(glow_color, a)]), float(glow_size) / float(steps) + 1.0, true)

	# Gradient fill: lighter top-left, darker bottom-right (mostly vertical).
	if fill.a > 0.0:
		var top := fill_top()
		var bottom := fill_bottom()
		var cols := PackedColorArray()
		for p in pts:
			var t := clampf(((p.y - rect.position.y) / rect.size.y) * 0.75 + ((p.x - rect.position.x) / rect.size.x) * 0.25, 0.0, 1.0)
			cols.append(top.lerp(bottom, t))
		RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, cols)

	# Hairline border, inset by half its width so it stays inside the rect.
	if border_width > 0 and border_color.a > 0.0:
		var inset := Geometry2D.offset_polygon(pts, -float(border_width) * 0.5, Geometry2D.JOIN_MITER)
		var line: PackedVector2Array = inset[0] if not inset.is_empty() else pts
		line.append(line[0])
		RenderingServer.canvas_item_add_polyline(to_canvas_item, line, PackedColorArray([border_color]), float(border_width), true)
