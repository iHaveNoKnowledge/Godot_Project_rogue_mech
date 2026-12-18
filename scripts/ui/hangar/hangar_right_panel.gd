class_name HangarRightPanel
extends RefCounted
# Owns the hangar's right sidebar (stats & frame core power panel) build:
#   * the per-slot stats label + hover preview (catalog panel builds its label)
#   * the FRAME VS ARMOR weight bar + total stats label (HangarStatsPanel paints)
#   * the repair buttons (route to HangarRepairPanel)
#   * the roster page root build (HangarRosterPanel)
#   * the status message label + EXIT HANGAR button (routes to the controller)
#
# All node handles stay owned by the controller; this panel only builds them
# and wires the signals through `controller.`.

var controller  # hangar_controller.gd


# Build the right sidebar into `root` (the full-rect RootControl).
func build(root: Control) -> void:
	# Right Sidebar (Stats & Valkyrion Frame Core Power Panel)
	var right_panel = PanelContainer.new()
	right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right_panel.offset_top = 128
	right_panel.offset_bottom = -20
	right_panel.offset_right = -20
	right_panel.offset_left = -370
	right_panel.custom_minimum_size = Vector2(350, 0)
	controller.right_panel = right_panel
	right_panel.add_to_group(HangarHeaderPanel.BELOW_HEADER_GROUP)
	root.add_child(right_panel)

	var style_right = StyleBoxFlat.new()
	style_right.bg_color = Color(MonoTacticalStyle.SURFACE, 0.96)
	style_right.corner_radius_top_right = 0
	style_right.corner_radius_bottom_right = 0
	style_right.content_margin_left = 14
	style_right.content_margin_right = 14
	style_right.content_margin_top = 14
	style_right.content_margin_bottom = 14
	right_panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(style_right))

	# Scrolls when the selected part's specs are taller than the screen.
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "RightScroll"
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(right_scroll)

	# Keeps text clear of the scrollbar.
	var right_pad := MarginContainer.new()
	right_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_pad.add_theme_constant_override("margin_right", MonoTacticalStyle.GAP + 4)
	right_scroll.add_child(right_pad)

	var right_box = VBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.add_theme_constant_override("separation", 10)
	right_pad.add_child(right_box)

	var stats_title = Label.new()
	stats_title.text = "PART SPECIFICATIONS & INTEGRITY"
	stats_title.add_theme_font_size_override("font_size", 14)
	stats_title.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	stats_title.add_theme_font_override("font", MonoTacticalStyle.display_font_medium())
	right_box.add_child(stats_title)

	var rtl_stats := RichTextLabel.new()
	rtl_stats.bbcode_enabled = true
	rtl_stats.fit_content = true
	rtl_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl_stats.text = "Select a chassis, frame, or armor to view specifications"
	controller.stats_label = rtl_stats
	right_box.add_child(rtl_stats)

	var hp_bar_box = VBoxContainer.new()
	hp_bar_box.add_theme_constant_override("separation", 5)
	controller.stats_hp_bar_box = hp_bar_box
	right_box.add_child(hp_bar_box)

	# TIER box — the selected part's upgrade tier on the 1 -> 1.1 -> ... -> 2
	# ladder with four progress pips (filled toward the next whole tier).
	var tier_panel = PanelContainer.new()
	var tier_style = StyleBoxFlat.new()
	tier_style.bg_color = Color(MonoTacticalStyle.SURFACE, 0.96)
	tier_style.border_width_left = 1
	tier_style.border_width_top = 1
	tier_style.border_width_right = 1
	tier_style.border_width_bottom = 1
	tier_style.border_color = Color(MonoTacticalStyle.HAIRLINE_STRONG, 0.8)
	tier_style.corner_radius_top_left = 0
	tier_style.corner_radius_top_right = 0
	tier_style.corner_radius_bottom_left = 0
	tier_style.corner_radius_bottom_right = 0
	tier_style.content_margin_left = 10
	tier_style.content_margin_right = 10
	tier_style.content_margin_top = 8
	tier_style.content_margin_bottom = 8
	tier_panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(tier_style))
	right_box.add_child(tier_panel)

	var tier_row = HBoxContainer.new()
	tier_row.add_theme_constant_override("separation", 14)
	tier_panel.add_child(tier_row)

	var tier_left = VBoxContainer.new()
	tier_row.add_child(tier_left)

	var tier_caption = Label.new()
	tier_caption.text = "TIER"
	tier_caption.add_theme_font_size_override("font_size", 10)
	tier_caption.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	tier_left.add_child(tier_caption)

	controller.tier_label = Label.new()
	controller.tier_label.text = "—"
	controller.tier_label.add_theme_font_size_override("font_size", 24)
	controller.tier_label.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	tier_left.add_child(controller.tier_label)

	controller.tier_pips_label = Label.new()
	controller.tier_pips_label.text = "○○○○"
	controller.tier_pips_label.add_theme_font_size_override("font_size", 15)
	controller.tier_pips_label.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	tier_left.add_child(controller.tier_pips_label)

	controller.tier_effect_label = Label.new()
	controller.tier_effect_label.text = ""
	controller.tier_effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controller.tier_effect_label.custom_minimum_size = Vector2(90, 0)
	controller.tier_effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controller.tier_effect_label.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	controller.tier_effect_label.add_theme_font_size_override("font_size", 11)
	tier_row.add_child(controller.tier_effect_label)

	# Hover preview (title + stat card) lives in the catalog panel.
	controller.catalog_panel.build_hover_stats_label(right_box)

	var sep = HSeparator.new()
	right_box.add_child(sep)

	# Slot Actions Box (Repair Slot, Overhaul Slot, Full Repair)
	var actions_title = Label.new()
	actions_title.text = "SLOT MAINTENANCE & ACTIONS"
	actions_title.add_theme_font_size_override("font_size", 12)
	actions_title.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	right_box.add_child(actions_title)

	var actions_grid = GridContainer.new()
	actions_grid.columns = 2
	actions_grid.add_theme_constant_override("h_separation", 8)
	actions_grid.add_theme_constant_override("v_separation", 6)
	right_box.add_child(actions_grid)

	controller.repair_part_button = Button.new()
	controller.repair_part_button.text = "Repair Slot"
	controller.repair_part_button.custom_minimum_size = Vector2(150, 32)
	controller.repair_part_button.pressed.connect(func(): if controller.repair_panel: controller.repair_panel.repair_part())
	actions_grid.add_child(controller.repair_part_button)

	controller.overhaul_part_button = Button.new()
	controller.overhaul_part_button.text = "Overhaul Slot"
	controller.overhaul_part_button.custom_minimum_size = Vector2(150, 32)
	controller.overhaul_part_button.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	controller.overhaul_part_button.pressed.connect(func():
		var slot: String = controller.selected_slot
		if slot != "":
			var item_dur: float = 1.0
			if slot.begins_with("weapon") or slot.begins_with("shoulder"):
				var hand := "left" if slot == "weapon_left" else ("right" if slot == "weapon_right" else ("shoulder_left" if slot == "shoulder_left" else "shoulder_right"))
				var w_item = LoadoutSystem.get_equipped_shoulder("left" if slot == "shoulder_left" else "right") if slot.begins_with("shoulder") else LoadoutSystem.get_equipped_weapon(hand)
				item_dur = GlobalData.get_durability_ratio(w_item) if w_item else 1.0
			elif controller.current_mode == "frame":
				item_dur = GlobalData.get_frame_durability(slot)
			else:
				item_dur = GlobalData.get_part_durability(slot)

			if item_dur >= 0.999:
				controller.show_toast("%s is already at 100%% Durability!" % slot.to_upper(), false)
				return

			var lost_pct := 1.0 - item_dur
			var oh_cr: int = int(lost_pct * 80.0) + 20
			var oh_scrap: int = int(lost_pct * 15.0) + 5
			if GlobalData.currency.credits < oh_cr:
				controller.show_toast("Need %d credits for overhaul!" % oh_cr, true)
				return
			if GlobalData.currency.scrap < oh_scrap:
				controller.show_toast("Need %d scrap for overhaul!" % oh_scrap, true)
				return

			GlobalData.currency.try_spend_credits(oh_cr)
			GlobalData.currency.try_spend_scrap(oh_scrap)
			if slot.begins_with("weapon") or slot.begins_with("shoulder"):
				var hand := "left" if slot == "weapon_left" else ("right" if slot == "weapon_right" else ("shoulder_left" if slot == "shoulder_left" else "shoulder_right"))
				GlobalData.restore_weapon_durability(hand, 1.0)
			elif controller.current_mode == "frame":
				GlobalData.restore_frame_durability(slot, 1.0)
			else:
				GlobalData.restore_part_durability(slot, 1.0)

			GlobalData.weapons.part_damage.erase(slot)
			GlobalData.weapons.part_damage.erase(slot + "_frame")
			GlobalData.weapons.part_hit_meta.erase(slot)
			controller.show_toast("%s Overhauled to 100%% Durability!" % slot.to_upper(), false)
			GlobalData.save_run()
			controller.refresh_after_part_mutation(slot)
	)
	actions_grid.add_child(controller.overhaul_part_button)

	var hatch_btn = Button.new()
	hatch_btn.text = "Cockpit Hatch"
	hatch_btn.custom_minimum_size = Vector2(150, 32)
	hatch_btn.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	hatch_btn.pressed.connect(func():
		var pmm = controller.garage_panel.get_part_mesh_manager() if controller.garage_panel else null
		if pmm and pmm.has_method("set_cockpit_open"):
			pmm.set_cockpit_open(not pmm.is_cockpit_open, true)
			var state_txt := "OPEN" if pmm.is_cockpit_open else "CLOSED"
			controller.show_toast("Cockpit Hatch %s" % state_txt, false)
	)
	actions_grid.add_child(hatch_btn)

	var pilot_btn = Button.new()
	pilot_btn.text = "Pilot Seated"
	pilot_btn.custom_minimum_size = Vector2(150, 32)
	pilot_btn.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	pilot_btn.pressed.connect(func():
		var pmm = controller.garage_panel.get_part_mesh_manager() if controller.garage_panel else null
		if pmm and pmm.has_method("set_cockpit_pilot_seated"):
			pmm.set_cockpit_pilot_seated(not pmm.is_cockpit_pilot_seated)
			var state_txt := "SEATED" if pmm.is_cockpit_pilot_seated else "VACATED"
			controller.show_toast("Cockpit Pilot %s" % state_txt, false)
	)
	actions_grid.add_child(pilot_btn)

	var stance_btn = Button.new()
	var cur_mode: String = GlobalData.selected_stance_mode if "selected_stance_mode" in GlobalData else "combat_crouch"
	var label_map := {"combat_crouch": "Crouch", "upright_formal": "Upright", "wide_squat": "Wide Squat"}
	stance_btn.text = "Stance: %s" % label_map.get(cur_mode, "Crouch")
	stance_btn.custom_minimum_size = Vector2(150, 32)
	stance_btn.add_theme_color_override("font_color", Color(0.95, 0.65, 1.0))
	stance_btn.pressed.connect(func():
		var anim = controller.garage_panel.get_mecha_animation() if controller.garage_panel and controller.garage_panel.has_method("get_mecha_animation") else null
		var modes := ["combat_crouch", "upright_formal", "wide_squat"]
		var active_mode: String = anim.stance_mode if (anim and "stance_mode" in anim) else GlobalData.selected_stance_mode
		var current_idx := modes.find(active_mode)
		var next_mode: String = modes[(current_idx + 1) % modes.size()]
		GlobalData.selected_stance_mode = next_mode
		if anim and anim.has_method("set_stance_mode"):
			anim.set_stance_mode(next_mode)
		stance_btn.text = "Stance: %s" % label_map.get(next_mode, next_mode)
		controller.show_toast("Stance Mode: %s" % label_map.get(next_mode, next_mode), false)
	)
	actions_grid.add_child(stance_btn)

	controller.full_repair_button = Button.new()
	controller.full_repair_button.text = "Full Fleet Repair"
	controller.full_repair_button.custom_minimum_size = Vector2(0, 32)
	controller.full_repair_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controller.full_repair_button.pressed.connect(func(): if controller.repair_panel: controller.repair_panel.full_repair())
	right_box.add_child(controller.full_repair_button)

	# Mech roster page (parking grid) lives in the roster panel.
	controller.roster_panel_ui.build(root)

	controller.status_message_label = Label.new()
	controller.status_message_label.text = ""
	controller.status_message_label.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
	right_box.add_child(controller.status_message_label)

	if "ammo_panel" in controller and controller.ammo_panel:
		controller.ammo_panel.status_label = controller.status_message_label

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_box.add_child(spacer)

	controller.close_button = Button.new()
	controller.close_button.text = "EXIT HANGAR"
	controller.close_button.custom_minimum_size = Vector2(0, 44)
	controller.close_button.pressed.connect(func(): if "exit_panel" in controller and controller.exit_panel: controller.exit_panel.close())
	right_box.add_child(controller.close_button)
