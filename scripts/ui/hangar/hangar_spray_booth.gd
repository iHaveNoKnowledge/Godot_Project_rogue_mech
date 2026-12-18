class_name HangarSprayBooth
extends RefCounted

## Hangar Spray Booth — immersive paint shop for armor parts.
## Opens as a modal docked to the right of the hangar so the 3D mech stays visible.
## Styled with MonoTacticalStyle (the project's Mono Tactical look): near-black
## surfaces, 1px hairlines, square corners, buttons that invert to white.
## Shows a 16-color military palette, an embedded color wheel (always on screen,
## not hidden behind a small popup button), a row of recently sprayed colors,
## live preview on the 3D mech, spray can VFX and undo.
## The actual color is written to the same fields as the old PAINT button
## (`info["color"]` + `info["part_color"]` + equipped copy) so saves stay compatible.

var controller: Node = null
var booth_panel: Control = null

var _current_slot: String = ""
var _current_info: Dictionary = {}
var _selected_color: Color = Color(0.25, 0.40, 0.60)
var _original_color: Color = Color(0.25, 0.40, 0.60)
var _history: Array[Color] = []

# Expanded military palette — 16 swatches covering Valkyrion / Zaku / Ace tones
const PALETTE: Array[Color] = [
	Color(0.25, 0.40, 0.60), # Navy Blue
	Color(0.80, 0.20, 0.20), # Crimson Red
	Color(0.90, 0.90, 0.95), # Valkyrion White
	Color(0.20, 0.65, 0.35), # Zaku Green
	Color(0.85, 0.70, 0.20), # Gold Trim
	Color(0.20, 0.22, 0.26), # Dark Steel
	Color(0.55, 0.55, 0.58), # Titanium Grey
	Color(0.75, 0.35, 0.10), # Desert Sand / Rust
	Color(0.10, 0.55, 0.75), # Sky Blue
	Color(0.45, 0.15, 0.65), # Royal Purple
	Color(0.15, 0.75, 0.60), # Teal Aqua
	Color(0.90, 0.55, 0.10), # Safety Orange
	Color(0.30, 0.30, 0.32), # Gunmetal
	Color(0.60, 0.80, 0.20), # Lime Camo
	Color(0.85, 0.85, 0.80), # Off-White
	Color(0.05, 0.05, 0.08), # Jet Black
]

const FONT_REGULAR: Font = preload("res://resources/fonts/ChakraPetch-Regular.ttf")
const FONT_MEDIUM: Font = preload("res://resources/fonts/ChakraPetch-Medium.ttf")
const FONT_SEMIBOLD: Font = preload("res://resources/fonts/ChakraPetch-SemiBold.ttf")

## Most recently sprayed colors, newest first. Static so the row survives
## closing and reopening the booth during a session.
const RECENT_MAX: int = 8
## Delay before the 3D part is rebuilt while the wheel is being dragged.
## build_part_for_slot rebuilds the mesh, so doing it on every drag event stalls.
const PREVIEW_DEBOUNCE_SEC: float = 0.08
static var _recent_colors: Array[Color] = []

var _swatch_buttons: Array[Button] = []
var _preview_rect: ColorRect = null
var _spray_btn: Button = null
var _undo_btn: Button = null
var _custom_picker: ColorPicker = null
var _advanced_toggle: CheckButton = null
var _recent_row: HBoxContainer = null
var _preview_pending: bool = false
var _preview_dirty: bool = false


func is_open() -> bool:
	return booth_panel != null and is_instance_valid(booth_panel)


func close() -> void:
	var was_open := is_open()
	if booth_panel and is_instance_valid(booth_panel):
		booth_panel.queue_free()
	booth_panel = null
	_swatch_buttons.clear()
	_preview_rect = null
	_spray_btn = null
	_undo_btn = null
	_custom_picker = null
	_advanced_toggle = null
	_recent_row = null
	_preview_pending = false
	# A color picked but never sprayed must not stay on the 3D mech.
	if was_open and _preview_dirty:
		_restore_saved_preview()
	_preview_dirty = false


## Selected (previewed, not yet sprayed) color. Used by tests and other UI.
func get_selected_color() -> Color:
	return _selected_color


## Picks a color as if the player chose it on the wheel or a swatch.
func select_color(col: Color) -> void:
	col.a = 1.0
	_selected_color = col
	if _custom_picker and not _custom_picker.color.is_equal_approx(col):
		_custom_picker.color = col
	_refresh_preview()


static func get_recent_colors() -> Array[Color]:
	return _recent_colors.duplicate()


static func push_recent_color(col: Color) -> void:
	for i in range(_recent_colors.size() - 1, -1, -1):
		if _recent_colors[i].is_equal_approx(col):
			_recent_colors.remove_at(i)
	_recent_colors.push_front(col)
	while _recent_colors.size() > RECENT_MAX:
		_recent_colors.pop_back()


func open(slot: String, info: Dictionary) -> void:
	if info.is_empty():
		return
	# Only armor instances can be painted (same gate as old PAINT button)
	if not info.has("uid"):
		if controller and controller.has_method("show_toast"):
			controller.show_toast("Craft or acquire this part before painting!", true)
		return
	close()
	_current_slot = slot
	_current_info = info
	_selected_color = info.get("color", info.get("part_color", PALETTE[0]))
	if _selected_color == Color.TRANSPARENT or _selected_color.a < 0.05:
		_selected_color = PALETTE[0]
	_original_color = _selected_color
	_history.clear()
	_history.append(_original_color)
	_build_modal()


func _build_modal() -> void:
	var root = controller.root_control if controller and controller.root_control else controller
	if root == null:
		return

	# Full-screen click blocker with a light dim: the 3D mech behind must stay
	# visible for the live preview.
	var overlay = PanelContainer.new()
	overlay.name = "SprayBoothModal"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := StyleBoxFlat.new()
	dim.bg_color = Color(0, 0, 0, 0.35)
	overlay.add_theme_stylebox_override("panel", dim)
	root.add_child(overlay)
	booth_panel = overlay

	# Dock the booth card on the right; the left side shows the mech.
	var dock = HBoxContainer.new()
	dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.add_child(dock)
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(spacer)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(560, 0)
	dock.add_child(scroll)
	var center = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var edge_gap = Control.new()
	edge_gap.custom_minimum_size = Vector2(24, 0)
	edge_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(edge_gap)

	var card = PanelContainer.new()
	card.name = "SprayBoothCard"
	card.custom_minimum_size = Vector2(540, 0)
	var card_style := MonoTacticalStyle.box(MonoTacticalStyle.BG, MonoTacticalStyle.HAIRLINE_STRONG)
	card_style.content_margin_left = 20
	card_style.content_margin_right = 20
	card_style.content_margin_top = 16
	card_style.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	# ── Header ──
	var part_name = str(_current_info.get("name", _current_info.get("part_name", _current_slot)))
	vbox.add_child(_mono_label("SPRAY BOOTH", FONT_SEMIBOLD, 18, MonoTacticalStyle.TEXT_MAIN))
	vbox.add_child(_mono_label("%s  /  %s" % [part_name.to_upper(), _current_slot.to_upper()], FONT_MEDIUM, 11, MonoTacticalStyle.TEXT_MUTED))
	vbox.add_child(_rule())

	# ── Preview swatch + hex ──
	var top_row = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	vbox.add_child(top_row)

	var preview_box = VBoxContainer.new()
	preview_box.add_theme_constant_override("separation", 4)
	top_row.add_child(preview_box)
	preview_box.add_child(_section_label("PREVIEW"))
	var preview_frame = PanelContainer.new()
	var pf_style := MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE_STRONG)
	pf_style.content_margin_left = 0
	pf_style.content_margin_right = 0
	pf_style.content_margin_top = 0
	pf_style.content_margin_bottom = 0
	preview_frame.add_theme_stylebox_override("panel", pf_style)
	preview_box.add_child(preview_frame)
	var inner_rect = ColorRect.new()
	inner_rect.color = _selected_color
	inner_rect.custom_minimum_size = Vector2(160, 90)
	preview_frame.add_child(inner_rect)
	_preview_rect = inner_rect
	var hex_lbl = _mono_label("#" + _selected_color.to_html(false).to_upper(), FONT_MEDIUM, 11, MonoTacticalStyle.TEXT_MUTED)
	hex_lbl.set_meta("is_hex_label", true)
	preview_box.add_child(hex_lbl)

	var info_box = VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 4)
	top_row.add_child(info_box)
	info_box.add_child(_section_label("HOW TO"))
	var desc = _mono_label("เลือกสีจากแผง สีล่าสุด หรือวงล้อ สีจะขึ้นบนหุ่นทันที\nกด SPRAY เพื่อพ่นจริง  •  ปิดโดยไม่พ่น สีจะกลับเป็นเดิม", FONT_REGULAR, 11, MonoTacticalStyle.TEXT_MAIN)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(desc)
	info_box.add_child(_mono_label("COST: FREE IN HANGAR  •  UNDO ×%d" % 8, FONT_MEDIUM, 10, MonoTacticalStyle.TEXT_MUTED))

	vbox.add_child(_rule())

	# ── Palette grid ──
	vbox.add_child(_section_label("MILITARY PALETTE"))
	var grid = GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(grid)
	for col in PALETTE:
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(58, 28)
		btn.tooltip_text = "#" + col.to_html(false).to_upper()
		_style_swatch(btn, col, col.is_equal_approx(_selected_color))
		btn.pressed.connect(_on_palette_pressed.bind(col, btn))
		grid.add_child(btn)
		_swatch_buttons.append(btn)

	# ── Recently sprayed colors ──
	vbox.add_child(_section_label("RECENT"))
	var recent_row = HBoxContainer.new()
	recent_row.name = "RecentRow"
	recent_row.add_theme_constant_override("separation", 4)
	vbox.add_child(recent_row)
	_recent_row = recent_row
	_rebuild_recent_row()

	vbox.add_child(_rule())

	# ── Embedded color wheel (always visible, no popup) ──
	vbox.add_child(_section_label("CUSTOM COLOR"))
	var picker = ColorPicker.new()
	picker.name = "SprayColorPicker"
	picker.theme = _mono_subtheme()
	picker.edit_alpha = false
	picker.picker_shape = ColorPicker.SHAPE_OKHSL_CIRCLE
	picker.sliders_visible = false
	picker.color_modes_visible = false
	picker.presets_visible = false
	picker.can_add_swatches = false
	picker.sampler_visible = false
	picker.hex_visible = true
	picker.color = _selected_color
	picker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picker.color_changed.connect(_on_custom_color_changed)
	vbox.add_child(picker)
	_custom_picker = picker

	var adv = CheckButton.new()
	adv.name = "AdvancedSliders"
	adv.text = "ADVANCED  —  RGB / HSV"
	adv.theme = _mono_subtheme()
	adv.add_theme_font_override("font", FONT_MEDIUM)
	adv.add_theme_font_size_override("font_size", 11)
	adv.toggled.connect(func(on: bool):
		if _custom_picker:
			_custom_picker.sliders_visible = on
			_custom_picker.color_modes_visible = on
	)
	vbox.add_child(adv)
	_advanced_toggle = adv

	vbox.add_child(_rule())

	# ── Action buttons ──
	var action_row = HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	vbox.add_child(action_row)

	var spray = _mono_button("SPRAY", "primary")
	spray.name = "SprayButton"
	spray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spray.pressed.connect(_on_spray_pressed)
	action_row.add_child(spray)
	_spray_btn = spray

	var undo = _mono_button("UNDO", "normal")
	undo.name = "UndoButton"
	undo.custom_minimum_size = Vector2(110, 40)
	undo.disabled = true
	undo.pressed.connect(_on_undo_pressed)
	action_row.add_child(undo)
	_undo_btn = undo

	var close_btn = _mono_button("CLOSE", "ghost")
	close_btn.name = "CloseButton"
	close_btn.custom_minimum_size = Vector2(110, 40)
	close_btn.pressed.connect(close)
	action_row.add_child(close_btn)

	# ESC also closes (handled by hangar_controller._input pause gate, so add direct)
	overlay.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			close()
	)


# ── Mono Tactical helpers (tokens come from MonoTacticalStyle only) ──

func _mono_label(text: String, font: Font, size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _section_label(text: String) -> Label:
	return _mono_label(text, FONT_MEDIUM, 10, MonoTacticalStyle.TEXT_MUTED)


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = MonoTacticalStyle.HAIRLINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _mono_button(text: String, kind: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 40)
	btn.add_theme_font_override("font", FONT_SEMIBOLD)
	btn.add_theme_font_size_override("font_size", 13)
	MonoTacticalStyle.style_button(btn, kind)
	return btn


## A swatch is the only place colour fills a surface: the paint itself.
## Frame is a hairline; the active one and hover use the INVERT white.
func _style_swatch(btn: Button, col: Color, active: bool) -> void:
	var normal := MonoTacticalStyle.box(col, MonoTacticalStyle.INVERT if active else MonoTacticalStyle.HAIRLINE)
	if active:
		normal.set_border_width_all(2)
	var hover := MonoTacticalStyle.box(col, MonoTacticalStyle.INVERT)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Theme for the ColorPicker's and CheckButton's own internals (hex field,
## mode buttons, slider labels), so they match the mono look too.
func _mono_subtheme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT_MEDIUM
	t.default_font_size = 12
	var field := MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE)
	var field_focus := MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE_STRONG)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_color("font_color", "LineEdit", MonoTacticalStyle.TEXT_MAIN)
	t.set_color("caret_color", "LineEdit", MonoTacticalStyle.TEXT_MAIN)
	t.set_color("selection_color", "LineEdit", MonoTacticalStyle.HAIRLINE_STRONG)
	t.set_color("font_color", "Label", MonoTacticalStyle.TEXT_MUTED)
	var btn_normal := MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE)
	var btn_hover := MonoTacticalStyle.box(MonoTacticalStyle.INVERT, MonoTacticalStyle.INVERT)
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type_name, btn_normal)
		t.set_stylebox("hover", type_name, btn_hover)
		t.set_stylebox("pressed", type_name, btn_hover)
		t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
		t.set_color("font_color", type_name, MonoTacticalStyle.TEXT_MAIN)
		t.set_color("font_hover_color", type_name, MonoTacticalStyle.INVERT_TEXT)
		t.set_color("font_pressed_color", type_name, MonoTacticalStyle.INVERT_TEXT)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(state, "CheckButton", empty)
	t.set_color("font_color", "CheckButton", MonoTacticalStyle.TEXT_MUTED)
	t.set_color("font_hover_color", "CheckButton", MonoTacticalStyle.TEXT_MAIN)
	t.set_color("font_pressed_color", "CheckButton", MonoTacticalStyle.TEXT_MAIN)
	t.set_color("font_hover_pressed_color", "CheckButton", MonoTacticalStyle.TEXT_MAIN)
	t.set_color("font_focus_color", "CheckButton", MonoTacticalStyle.TEXT_MAIN)
	return t


func _on_palette_pressed(col: Color, _btn: Button) -> void:
	select_color(col)


func _on_custom_color_changed(col: Color) -> void:
	col.a = 1.0
	_selected_color = col
	_refresh_preview()


func _rebuild_recent_row() -> void:
	if _recent_row == null or not is_instance_valid(_recent_row):
		return
	for child in _recent_row.get_children():
		_recent_row.remove_child(child)
		child.queue_free()
	if _recent_colors.is_empty():
		_recent_row.add_child(_mono_label("—  NO SPRAYS YET", FONT_MEDIUM, 10, MonoTacticalStyle.TEXT_MUTED))
		return
	for col in _recent_colors:
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(40, 24)
		btn.tooltip_text = "#%s" % col.to_html(false).to_upper()
		_style_swatch(btn, col, false)
		btn.pressed.connect(select_color.bind(col))
		_recent_row.add_child(btn)


func _refresh_preview() -> void:
	if _preview_rect:
		_preview_rect.color = _selected_color
	if booth_panel:
		for lbl in booth_panel.find_children("*", "Label", true, false):
			if lbl.has_meta("is_hex_label"):
				lbl.text = "#" + _selected_color.to_html(false).to_upper()
				break
	# Highlight the active swatch with the INVERT frame
	for i in range(_swatch_buttons.size()):
		var btn = _swatch_buttons[i]
		if not is_instance_valid(btn):
			continue
		var col = PALETTE[i] if i < PALETTE.size() else Color.WHITE
		_style_swatch(btn, col, col.is_equal_approx(_selected_color))
	_queue_3d_preview()


# Live 3D preview: tint the mech part in the garage without saving yet.
# Debounced, because rebuilding the part on every wheel-drag event stalls.
func _queue_3d_preview() -> void:
	if controller == null or controller.garage_panel == null:
		return
	if _preview_pending:
		return
	_preview_pending = true
	var tree = controller.get_tree() if controller is Node else null
	if tree == null:
		_flush_3d_preview()
		return
	tree.create_timer(PREVIEW_DEBOUNCE_SEC).timeout.connect(_flush_3d_preview)


func _flush_3d_preview() -> void:
	if not _preview_pending:
		return
	_preview_pending = false
	if not is_open() or controller == null or controller.garage_panel == null:
		return
	var preview_info = _current_info.duplicate(true)
	preview_info["color"] = _selected_color
	preview_info["part_color"] = _selected_color
	controller.garage_panel.apply_armor_preview(_current_slot, preview_info)
	var saved: Color = _current_info.get("color", _current_info.get("part_color", _selected_color))
	_preview_dirty = not saved.is_equal_approx(_selected_color)


func _restore_saved_preview() -> void:
	if controller == null or controller.garage_panel == null or _current_info.is_empty():
		return
	controller.garage_panel.apply_armor_preview(_current_slot, _current_info)


func _on_spray_pressed() -> void:
	# Apply to data
	var prev_color: Color = _current_info.get("color", _current_info.get("part_color", _original_color))
	_history.append(prev_color)
	if _history.size() > 8:
		_history.remove_at(0)
	if _undo_btn:
		_undo_btn.disabled = false

	_current_info["color"] = _selected_color
	_current_info["part_color"] = _selected_color

	# Sync equipped copy if this instance is mounted (same uid gate as old PAINT)
	var equipped = GlobalData.weapons.equipped_parts.get(_current_slot)
	if equipped is Dictionary and _current_info.has("uid") and equipped.get("uid", "") == str(_current_info["uid"]):
		equipped["color"] = _selected_color
		equipped["part_color"] = _selected_color

	GlobalData.save_run()

	if controller:
		controller.status_message_label.text = "SPRAYED: %s → #%s" % [_current_slot.to_upper(), _selected_color.to_html(false).to_upper()]
		if controller.has_method("show_toast"):
			controller.show_toast("Spray paint applied!", false)
		controller.refresh_after_part_mutation(_current_slot)

	_preview_dirty = false
	push_recent_color(_selected_color)
	_rebuild_recent_row()
	_spawn_spray_vfx()
	_original_color = _selected_color


func _on_undo_pressed() -> void:
	if _history.is_empty():
		return
	var undo_color: Color = _history.pop_back()
	_selected_color = undo_color
	_current_info["color"] = undo_color
	_current_info["part_color"] = undo_color
	var equipped = GlobalData.weapons.equipped_parts.get(_current_slot)
	if equipped is Dictionary and _current_info.has("uid") and equipped.get("uid", "") == str(_current_info["uid"]):
		equipped["color"] = undo_color
		equipped["part_color"] = undo_color
	if _custom_picker:
		_custom_picker.color = undo_color
	_refresh_preview()
	GlobalData.save_run()
	if controller:
		controller.refresh_after_part_mutation(_current_slot)
		controller.status_message_label.text = "Undo: restored previous color"
	if _history.is_empty() and _undo_btn:
		_undo_btn.disabled = true
	_spawn_spray_vfx(true)


func _spawn_spray_vfx(is_undo: bool = false) -> void:
	if controller == null or controller.garage_panel == null:
		return
	var mecha = controller.garage_panel.get_mecha_base()
	if mecha == null:
		return
	# Find world position of the painted slot for the puff
	var slot_node = mecha.get_node_or_null(GlobalData.SLOT_TO_NODE.get(_current_slot, ""))
	var puff_pos := Vector3(0, 1.2, 0)
	if slot_node and slot_node is Node3D:
		puff_pos = (slot_node as Node3D).global_position + Vector3(0, 0.5, 0.6)
	else:
		puff_pos = mecha.global_position + Vector3(0, 1.2, 0.8)

	var tree = controller.get_tree()
	if tree == null:
		return
	var col = _selected_color
	if is_undo:
		col = Color(0.7, 0.72, 0.75)
	# Quick spray cone particles using EffectFactory flashes + dust
	EffectFactory.spawn_flash(tree, puff_pos, col, 0.55, 0.35, 4.0, true, 1.8)
	EffectFactory.spawn_dust_puffs(tree, puff_pos, 6, 0.12, 0.22, 0.6, 1.1, Color(col.r, col.g, col.b, 0.55), 0.35)
	# Extra sparkle for the can nozzle
	EffectFactory.spawn_flash(tree, puff_pos + Vector3(0.4, 0.3, 0.5), Color.WHITE, 0.18, 0.15, 6.0, true, 2.0)
	if AudioManager:
		AudioManager.play_sfx("spray_paint" if AudioManager.sfx._sound_cache.has("spray_paint") else "ui_confirm", puff_pos, -2.0)
		AudioManager.play_ui_confirm()
