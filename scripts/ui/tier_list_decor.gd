class_name TierListDecor
extends Control

## Draws TierRowStyle rows behind an ItemList's text (ItemList can't draw a
## gradient row or a per-row style itself).
##
## It is an internal child of the list with show_behind_parent, so the list's
## own text and icons paint on top of it. The list's panel, selection and hover
## boxes are moved here so they don't cover the rows. A row's tier is read from
## its spacer icon (PartTierStyle.tier_spacer), so clearing and refilling the
## list needs no bookkeeping.
##
## Attach with TierListDecor.attach(list); PartTierStyle.apply_itemlist_row does
## it for you.

const META := &"tier_list_decor"
const ROW_GAP := 14

var list: ItemList = null
var _panel: StyleBox = null
var _plain_hover: StyleBox = null
var _plain_selected: StyleBox = null


static func attach(target: ItemList) -> TierListDecor:
	if target == null:
		return null
	if target.has_meta(META):
		var existing = target.get_meta(META)
		if is_instance_valid(existing):
			return existing
	var d := TierListDecor.new()
	d.name = "TierListDecor"
	d.list = target
	target.add_child(d, false, Node.INTERNAL_MODE_FRONT)
	target.set_meta(META, d)
	return d


func _ready() -> void:
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true

	# Take the list's own boxes so they don't paint over the rows.
	_panel = list.get_theme_stylebox("panel")
	var hollow := StyleBoxEmpty.new()
	if _panel != null:
		hollow.content_margin_left = _panel.get_margin(SIDE_LEFT)
		hollow.content_margin_right = _panel.get_margin(SIDE_RIGHT)
		hollow.content_margin_top = _panel.get_margin(SIDE_TOP)
		hollow.content_margin_bottom = _panel.get_margin(SIDE_BOTTOM)
	list.add_theme_stylebox_override("panel", hollow)
	_plain_hover = list.get_theme_stylebox("hovered")
	_plain_selected = list.get_theme_stylebox("selected")
	for key in ["hovered", "selected", "selected_focus", "hovered_selected", "hovered_selected_focus", "cursor", "cursor_unfocused"]:
		list.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	# Taller rows, like the style mock (the fade needs a little height to read).
	list.add_theme_constant_override("v_separation", ROW_GAP)
	for key in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		list.add_theme_color_override(key, MonoTacticalStyle.TEXT_MAIN)

	list.draw.connect(queue_redraw)
	list.get_v_scroll_bar().value_changed.connect(func(_v): queue_redraw())
	list.mouse_exited.connect(queue_redraw)


func _draw() -> void:
	if list == null:
		return
	if _panel != null:
		draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	var vs := list.get_v_scroll_bar()
	var scroll := vs.value if vs.visible else 0.0
	var hovered := -1
	var mouse := list.get_local_mouse_position()
	if Rect2(Vector2.ZERO, list.size).has_point(mouse):
		hovered = list.get_item_at_position(mouse, true)
	for i in range(list.item_count):
		var r := list.get_item_rect(i, true)
		r.position.y -= scroll
		if r.end.y < 0.0 or r.position.y > size.y:
			continue
		var state := TierRowStyle.State.NORMAL
		if list.is_item_disabled(i):
			state = TierRowStyle.State.DISABLED
		elif list.is_selected(i):
			state = TierRowStyle.State.SELECTED
		elif i == hovered:
			state = TierRowStyle.State.HOVER
		var tier := PartTierStyle.tier_of_spacer(list.get_item_icon(i))
		if tier >= 0:
			PartTierStyle.row_style(tier, state).draw(get_canvas_item(), r.grow_individual(0, -2, 0, -2))
		elif state == TierRowStyle.State.SELECTED and _plain_selected != null:
			draw_style_box(_plain_selected, r)
		elif state == TierRowStyle.State.HOVER and _plain_hover != null:
			draw_style_box(_plain_hover, r)
