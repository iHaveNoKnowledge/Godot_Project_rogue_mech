extends Node

## Headless verification of the Spray Booth color picker (HangarSprayBooth):
##   - the color wheel is embedded in the booth (not hidden behind a popup button)
##   - picking a color updates the swatch preview and, debounced, the 3D preview
##   - a fast drag on the wheel does not rebuild the 3D part on every event
##   - the ADVANCED toggle shows the RGB / HSV sliders
##   - SPRAY writes the color and adds it to the RECENT row
##   - closing without spraying puts the saved color back on the 3D mech
## Run: godot --headless --path . res://test/unit/hangar_spray_booth_verify.tscn

var _fails: int = 0
var _checks: int = 0


class FakeGarage extends RefCounted:
	var applied: Array[Color] = []

	func apply_armor_preview(_slot: String, info: Dictionary) -> void:
		applied.append(info.get("color", Color.BLACK))

	func get_mecha_base() -> Node3D:
		return null


class FakeController extends Node:
	var root_control: Control = null
	var garage_panel: FakeGarage = null
	var _accent_color: Color = Color(0.3, 0.6, 1.0)
	var status_message_label: Label = null
	var refreshed: int = 0

	func show_toast(_msg: String, _is_error: bool) -> void:
		pass

	func refresh_after_part_mutation(_slot: String) -> void:
		refreshed += 1


func _ready() -> void:
	await get_tree().process_frame
	await _verify_booth()
	print("hangar_spray_booth_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		push_error("FAIL: " + label)
		print("FAIL: " + label)


func _wait_debounce() -> void:
	await get_tree().create_timer(HangarSprayBooth.PREVIEW_DEBOUNCE_SEC + 0.05).timeout
	await get_tree().process_frame


func _verify_booth() -> void:
	var ctrl := FakeController.new()
	add_child(ctrl)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ctrl.add_child(root)
	ctrl.root_control = root
	ctrl.garage_panel = FakeGarage.new()
	ctrl.status_message_label = Label.new()
	root.add_child(ctrl.status_message_label)

	var booth := HangarSprayBooth.new()
	booth.controller = ctrl
	var saved := Color(0.25, 0.40, 0.60)
	var info := {"uid": "test-uid-1", "name": "Test Plate", "color": saved, "part_color": saved}
	booth.open("body", info)
	await get_tree().process_frame

	_check(booth.is_open(), "booth opens for an owned armor instance")
	var picker := booth.booth_panel.find_child("SprayColorPicker", true, false) as ColorPicker
	_check(picker != null, "an embedded ColorPicker is in the booth")
	_check(booth.booth_panel.find_children("*", "ColorPickerButton", true, false).is_empty(),
		"no popup-only ColorPickerButton is left")
	if picker:
		_check(picker.picker_shape == ColorPicker.SHAPE_OKHSL_CIRCLE, "picker uses the color wheel shape")
		_check(not picker.sliders_visible, "sliders start hidden for a clean picker")
		_check(not picker.edit_alpha, "alpha cannot be edited (paint is opaque)")
		_check(picker.color.is_equal_approx(saved), "picker starts on the part's saved color")

	# Mono Tactical v2 look: chamfered near-black card, skewed mono buttons.
	var card := booth.booth_panel.find_child("SprayBoothCard", true, false) as PanelContainer
	var card_sb := card.get_theme_stylebox("panel") as MonoPanelStyle if card else null
	_check(card_sb != null and Color(card_sb.fill, 1.0).is_equal_approx(MonoTacticalStyle.BG), "card uses MonoTacticalStyle.BG")
	_check(card_sb != null and card_sb.cut > 0 and card_sb.cut_top_left and card_sb.cut_bottom_right, "card corners are chamfered along the button lean (top-left, bottom-right)")
	_check(card_sb != null and is_equal_approx(card_sb.fill.a, MonoTacticalStyle.PANEL_ALPHA) and card_sb.lift > 0.0, "card is see-through with a top-to-bottom fade")
	_check(card_sb != null and card_sb.border_color.is_equal_approx(MonoTacticalStyle.HAIRLINE_STRONG), "card border is a hairline")
	_check(booth.booth_panel.find_child("ValkyrionTag", true, false) == null, "ordinary part shows no Valkyrion tag")
	for btn_name in ["SprayButton", "UndoButton", "CloseButton"]:
		var b := booth.booth_panel.find_child(btn_name, true, false) as Button
		var hover := b.get_theme_stylebox("hover") as StyleBoxFlat if b else null
		_check(hover != null and hover.skew.x > 0.0, "%s is a skewed mono button" % btn_name)
	var spray_btn := booth.booth_panel.find_child("SprayButton", true, false) as Button
	var spray_hover := spray_btn.get_theme_stylebox("hover") as StyleBoxFlat
	_check(spray_hover.bg_color.is_equal_approx(MonoTacticalStyle.INVERT), "SPRAY inverts to white on hover")
	for lbl in booth.booth_panel.find_children("*", "Label", true, false):
		var c: Color = lbl.get_theme_color("font_color")
		if not (c.is_equal_approx(MonoTacticalStyle.TEXT_MAIN) or c.is_equal_approx(MonoTacticalStyle.TEXT_MUTED)):
			_check(false, "label '%s' uses a Mono Tactical text color" % lbl.text)

	# Pick one color: swatch preview now, 3D preview after the debounce.
	var red := Color(0.80, 0.20, 0.20)
	booth.select_color(red)
	_check(booth.get_selected_color().is_equal_approx(red), "select_color sets the selected color")
	if picker:
		_check(picker.color.is_equal_approx(red), "wheel follows a swatch pick")
	await _wait_debounce()
	var g := ctrl.garage_panel
	_check(g.applied.size() == 1 and g.applied[-1].is_equal_approx(red), "3D preview gets the picked color")

	# Fast drag on the wheel: many color events, few part rebuilds.
	var before := g.applied.size()
	for i in range(20):
		picker.color_changed.emit(Color(0.1 + i * 0.03, 0.5, 0.3))
	await _wait_debounce()
	var rebuilds := g.applied.size() - before
	_check(rebuilds >= 1 and rebuilds <= 2, "20 drag events cause 1-2 part rebuilds (got %d)" % rebuilds)
	_check(g.applied[-1].is_equal_approx(booth.get_selected_color()), "final 3D preview matches the last drag color")

	# ADVANCED toggle shows the sliders.
	var adv := booth.booth_panel.find_child("AdvancedSliders", true, false) as CheckButton
	_check(adv != null, "ADVANCED toggle exists")
	if adv and picker:
		adv.button_pressed = true
		_check(picker.sliders_visible, "ADVANCED shows the RGB / HSV sliders")

	# Spray: data written, color added to RECENT.
	var gold := Color(0.85, 0.70, 0.20)
	booth.select_color(gold)
	booth._on_spray_pressed()
	_check(Color(info["color"]).is_equal_approx(gold), "SPRAY writes the color into the part info")
	_check(Color(info["part_color"]).is_equal_approx(gold), "SPRAY writes part_color too")
	var recent := HangarSprayBooth.get_recent_colors()
	_check(not recent.is_empty() and recent[0].is_equal_approx(gold), "sprayed color is first in RECENT")
	var recent_row := booth.booth_panel.find_child("RecentRow", true, false) as HBoxContainer
	_check(recent_row != null and recent_row.get_child_count() >= 1, "RECENT row shows the sprayed color")
	await _wait_debounce()

	# Recent list dedupes and caps.
	for i in range(12):
		HangarSprayBooth.push_recent_color(Color(i / 12.0, 0.2, 0.2))
	HangarSprayBooth.push_recent_color(Color(0.0, 0.2, 0.2))
	recent = HangarSprayBooth.get_recent_colors()
	_check(recent.size() == HangarSprayBooth.RECENT_MAX, "RECENT is capped at %d" % HangarSprayBooth.RECENT_MAX)
	var dupes := 0
	for c in recent:
		if c.is_equal_approx(Color(0.0, 0.2, 0.2)):
			dupes += 1
	_check(dupes == 1 and recent[0].is_equal_approx(Color(0.0, 0.2, 0.2)), "RECENT moves a repeat to the front without duplicates")

	# Preview a color, then close without spraying: saved color comes back.
	booth.select_color(Color(0.1, 0.9, 0.9))
	await _wait_debounce()
	var count_before_close := g.applied.size()
	booth.close()
	_check(not booth.is_open(), "booth closes")
	_check(g.applied.size() == count_before_close + 1 and g.applied[-1].is_equal_approx(gold),
		"closing without spraying restores the saved color on the 3D mech")

	# Closing right after a spray does not rebuild the part again.
	booth.open("body", info)
	await get_tree().process_frame
	var count_reopen := g.applied.size()
	booth.close()
	_check(g.applied.size() == count_reopen, "closing with nothing previewed does not rebuild the part")

	# Valkyrion-grade part: a plain mono note, no cyan and no glow anywhere.
	var vk_info := {"uid": "test-uid-vk", "name": "Valkyrion Shoulder", "type": "Valkyrion", "color": saved, "part_color": saved}
	booth.open("shoulder_l", vk_info)
	await get_tree().process_frame
	_check(booth.booth_panel.find_child("ValkyrionTag", true, false) != null, "Valkyrion part shows the VALKYRION-GRADE note")
	var vk_card := booth.booth_panel.find_child("SprayBoothCard", true, false).get_theme_stylebox("panel") as MonoPanelStyle
	_check(vk_card != null and vk_card.glow_size == 0 and vk_card.border_color.is_equal_approx(MonoTacticalStyle.HAIRLINE_STRONG), "Valkyrion card has no glow and a grey hairline")
	var vk_spray := booth.booth_panel.find_child("SprayButton", true, false) as Button
	var vk_normal := vk_spray.get_theme_stylebox("normal") as StyleBoxFlat
	_check(not vk_normal.bg_color.is_equal_approx(MonoTacticalStyle.VALKYRION), "Valkyrion SPRAY button stays grey")
	for lbl in booth.booth_panel.find_children("*", "Label", true, false):
		var c: Color = lbl.get_theme_color("font_color")
		if not (c.is_equal_approx(MonoTacticalStyle.TEXT_MAIN) or c.is_equal_approx(MonoTacticalStyle.TEXT_MUTED)):
			_check(false, "Valkyrion booth label '%s' stays grey" % lbl.text)
	booth.close()

	ctrl.queue_free()
