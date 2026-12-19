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
## A row can also carry a short grey info text (meta) drawn right-aligned, like
## "HP 150 · 28.0 KG". The list's text column is narrowed so names never run
## under it, and clicks on the info area still select the row.
##
## Attach with TierListDecor.attach(list); PartTierStyle.apply_itemlist_row does
## it for you.

const META := &"tier_list_decor"
const ROW_GAP := 18
const FONT_SIZE := 14
const META_FONT_SIZE := 11
const META_PAD := 14.0
const META_SELECTED := Color(0.773, 0.788, 0.812, 1.0)  # #C5C9CF

var list: ItemList = null
var _panel: StyleBox = null
var _plain_hover: StyleBox = null
var _plain_selected: StyleBox = null
## row -> [row text, meta text]; a row whose text changed is ignored (stale).
var _metas: Dictionary = {}
var _meta_reserve: float = 0.0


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
	# Row size like the style mock: 14px names, taller rows.
	list.add_theme_constant_override("v_separation", ROW_GAP)
	list.add_theme_font_size_override("font_size", FONT_SIZE)
	list.add_theme_font_override("font", MonoTacticalStyle.FONT_MEDIUM)
	for key in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		list.add_theme_color_override(key, MonoTacticalStyle.TEXT_MAIN)

	list.draw.connect(queue_redraw)
	list.get_v_scroll_bar().value_changed.connect(func(_v): queue_redraw())
	list.mouse_exited.connect(queue_redraw)
	list.resized.connect(_apply_width)
	list.gui_input.connect(_on_list_input)


## Sets the grey info text shown at the right of a row.
func set_row_meta(row: int, meta: String) -> void:
	if row < 0 or row >= list.item_count:
		return
	if meta == "":
		_metas.erase(row)
	else:
		_metas[row] = [list.get_item_text(row), meta]
	var font := MonoTacticalStyle.FONT_MEDIUM
	var widest := 0.0
	for k in _metas:
		widest = maxf(widest, font.get_string_size(str(_metas[k][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, META_FONT_SIZE).x)
	_meta_reserve = widest + META_PAD * 2.0 if widest > 0.0 else 0.0
	_apply_width()
	queue_redraw()


## The info text of a row, or "" (also when the row was refilled since).
func row_meta(row: int) -> String:
	if not _metas.has(row) or row >= list.item_count:
		return ""
	var entry: Array = _metas[row]
	return str(entry[1]) if str(entry[0]) == list.get_item_text(row) else ""


func _content_right() -> float:
	var right := list.size.x
	if _panel != null:
		right -= _panel.get_margin(SIDE_RIGHT)
	var vs := list.get_v_scroll_bar()
	if vs.visible:
		right -= vs.size.x
	return right


func _content_left() -> float:
	return _panel.get_margin(SIDE_LEFT) if _panel != null else 0.0


## Narrows the list's text column so names stop before the info text.
func _apply_width() -> void:
	if list == null:
		return
	if _meta_reserve <= 0.0:
		list.fixed_column_width = 0
		return
	var inner := _content_right() - _content_left()
	var reserve := minf(_meta_reserve, inner * 0.45)
	list.fixed_column_width = int(maxf(120.0, inner - reserve))


## The full-width rect of a row (its text column plus the info area).
func row_rect(i: int) -> Rect2:
	var r := list.get_item_rect(i, true)
	var vs := list.get_v_scroll_bar()
	r.position.y -= vs.value if vs.visible else 0.0
	r.size.x = _content_right() - r.position.x
	return r


func _row_at(pos: Vector2) -> int:
	for i in range(list.item_count):
		if row_rect(i).has_point(pos):
			return i
	return -1


## Clicks on the info area select the row too (ItemList only knows its
## narrowed text column).
func _on_list_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		queue_redraw()
		return
	if not (ev is InputEventMouseButton) or not ev.pressed or ev.button_index != MOUSE_BUTTON_LEFT:
		return
	if list.get_item_at_position(ev.position, true) != -1:
		return
	var i := _row_at(ev.position)
	if i < 0 or list.is_item_disabled(i) or not list.is_item_selectable(i):
		return
	list.select(i)
	list.item_selected.emit(i)
	list.item_clicked.emit(i, ev.position, MOUSE_BUTTON_LEFT)
	if ev.double_click:
		list.item_activated.emit(i)
	list.accept_event()


func _draw() -> void:
	if list == null:
		return
	if _panel != null:
		draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	var hovered := -1
	var mouse := list.get_local_mouse_position()
	if Rect2(Vector2.ZERO, list.size).has_point(mouse):
		hovered = _row_at(mouse)
	var meta_font := MonoTacticalStyle.FONT_MEDIUM
	for i in range(list.item_count):
		var r := row_rect(i)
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
			var meta := row_meta(i)
			if meta != "":
				var w := meta_font.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, META_FONT_SIZE).x
				var cy := r.position.y + r.size.y * 0.5
				var baseline := cy + (meta_font.get_ascent(META_FONT_SIZE) - meta_font.get_descent(META_FONT_SIZE)) * 0.5
				draw_string(meta_font, Vector2(r.end.x - META_PAD - w, baseline), meta, HORIZONTAL_ALIGNMENT_LEFT, -1, META_FONT_SIZE,
					META_SELECTED if state == TierRowStyle.State.SELECTED else MonoTacticalStyle.TEXT_MUTED)
		elif state == TierRowStyle.State.SELECTED and _plain_selected != null:
			draw_style_box(_plain_selected, r)
		elif state == TierRowStyle.State.HOVER and _plain_hover != null:
			draw_style_box(_plain_hover, r)
