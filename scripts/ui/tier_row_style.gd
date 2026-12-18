@tool
class_name TierRowStyle
extends StyleBox

## One part row in a list (style "B09"): the part's tier colour fades in from
## the left edge (bright) to nothing at ~72% of the row, then a short tier-colour
## bar and the tier code ("T3") sit in front of the name. The name itself stays
## in the normal text colour.
##
## A selected row keeps a dark fill (never inverts to white) with a white
## hairline, so every tier colour stays readable on it.
##
## Used as the Button style for tier rows (PartTierStyle.style_button) and drawn
## behind ItemList rows by TierListDecor (PartTierStyle.apply_itemlist_row).

enum State { NORMAL, HOVER, SELECTED, DISABLED }

## Room left of the text for the bar and code.
const BADGE_WIDTH := 46.0

## Fade stops: (position along the row 0-1, tier-colour alpha).
const FADE_STOPS := [[0.0, 0.26], [0.38, 0.09], [0.72, 0.0]]
const ROW_FILL := Color(1, 1, 1, 0.02)
const ROW_FILL_SELECTED := Color(0.149, 0.165, 0.188, 1.0)  # #262A30
const ROW_BORDER := Color(0.165, 0.180, 0.204, 1.0)          # #2A2E34
const CODE_FONT_SIZE := 11

@export var tier: int = 0:
	set(v): tier = v; emit_changed()
@export var state: State = State.NORMAL:
	set(v): state = v; emit_changed()


func _init() -> void:
	content_margin_left = BADGE_WIDTH + 6.0
	content_margin_right = 12
	content_margin_top = 6
	content_margin_bottom = 6


func tier_code() -> String:
	return "T%d" % maxi(tier, 0)


func border_color() -> Color:
	match state:
		State.SELECTED:
			return MonoTacticalStyle.TEXT_MAIN
		State.HOVER:
			return MonoTacticalStyle.HAIRLINE_STRONG
	return ROW_BORDER


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return
	var col := PartTierStyle.tier_color(tier)
	if state == State.DISABLED:
		col = Color(col, col.a * 0.5)

	# Row fill.
	RenderingServer.canvas_item_add_rect(to_canvas_item, rect, ROW_FILL_SELECTED if state == State.SELECTED else ROW_FILL)

	# Tier fade, bright on the left.
	for i in range(FADE_STOPS.size() - 1):
		var a: Array = FADE_STOPS[i]
		var b: Array = FADE_STOPS[i + 1]
		var x0 := rect.position.x + rect.size.x * float(a[0])
		var x1 := rect.position.x + rect.size.x * float(b[0])
		var y0 := rect.position.y
		var y1 := rect.end.y
		var ca := Color(col.r, col.g, col.b, float(a[1]))
		var cb := Color(col.r, col.g, col.b, float(b[1]))
		RenderingServer.canvas_item_add_polygon(to_canvas_item,
			PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]),
			PackedColorArray([ca, cb, cb, ca]))

	# Hairline.
	var r := rect.grow(-0.5)
	RenderingServer.canvas_item_add_polyline(to_canvas_item,
		PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]),
		PackedColorArray([border_color()]), 1.0)

	# Bar + code.
	var bar_h := minf(16.0, rect.size.y - 8.0)
	var cy := rect.position.y + rect.size.y * 0.5
	RenderingServer.canvas_item_add_rect(to_canvas_item, Rect2(rect.position.x + 12.0, cy - bar_h * 0.5, 3.0, bar_h), col)
	var font := MonoTacticalStyle.display_font_medium()
	var baseline := cy + (font.get_ascent(CODE_FONT_SIZE) - font.get_descent(CODE_FONT_SIZE)) * 0.5
	font.draw_string(to_canvas_item, Vector2(rect.position.x + 21.0, baseline), tier_code(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, CODE_FONT_SIZE, col)
