class_name HangarNavPanel
extends RefCounted

const TemplateDesign = preload("res://scripts/systems/template_design.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
var _design_bar: HBoxContainer
var _preset_option: OptionButton
var _preset_apply_btn: Button
var _design_name_edit: LineEdit
var _design_save_btn: Button
var _design_close_btn: Button
# Owns the hangar's submenu (landing list) + page navigation:
#   * show_hangar()         — entry point: open the editor on the piloted mech
#   * show_hangar_menu()    — landing screen: the long vertical sub-menu list
#   * select_submenu(id)    — dispatch to roster / customize / upgrade / craft / catalog / emergency
#   * show_customize_page() — the mech center (garage left, part list left, stats right)
#   * switch_custom_mode()  — swap the left-side slot filter mode
#   * on_back_to_menu_pressed() — from any page back to the landing menu
#
# All scene nodes stay owned by the controller; this panel only reads/writes
# them through `controller.` so the seam matches the other Hangar*Panel scripts.

var controller # hangar_controller.gd


# "" = landing menu, otherwise the id of the active submenu page.
var current_submenu: String = ""


# Entry point: show the editor on the mech the player is currently piloting.
func show_hangar() -> void:
	controller.visible = true
	# NOTE: do NOT pause the SceneTree here. The hangar is a standalone scene
	# (change_scene_to_file from enter_hangar), not an overlay over the board.
	# Pausing used to prevent the board from ticking in the background, but now
	# there is no board — and leaving paused=true causes the board to load with
	# all input blocked when we return via return_to_board().
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Open the editor on the mech the player is currently piloting.
	controller._customize_mech_id = GlobalData.hangar.active_hangar_mech_id
	HangarManager.load_mech_state(GlobalData.hangar.active_hangar_mech_id)
	controller.stats_panel.update()
	AudioManager.play_hangar_music()
	controller.garage_panel.call_deferred("update_all_slots_preview")
	# Repaint the wounded-pilot warning from the live roster on entry.
	if controller.wounded_banner:
		controller.wounded_banner.refresh()
	# Entering the hangar shows the landing sub-menu first — the customize page
	# only appears once the driver picks a topic (CUSTOMIZE / UPGRADE / etc).
	if controller.get("is_realtime_war_mode"):
		show_customize_page()
	else:
		show_hangar_menu()


func switch_custom_mode(mode: String) -> void:
	controller.current_mode = mode
	if controller.header_panel and controller.header_panel.has_method("update_mode_highlights"):
		controller.header_panel.update_mode_highlights(mode)
	controller.part_list_panel.populate(controller.selected_slot)


# Build the sub-toggle bar: now managed directly by HangarHeaderPanel at the top of the screen.
func build_mode_toggles(_root: Control) -> void:
	if controller.header_panel and controller.header_panel.has_method("update_mode_highlights"):
		controller.header_panel.update_mode_highlights(controller.current_mode if "current_mode" in controller else "armor")


# Build the landing sub-menu rail (the long vertical list shown first after
# entering the hangar) into `root`. Each entry opens its own page.
func build_landing_rail(root: Control) -> void:
	# Hangar sub-menu rail: the landing screen. A long vertical list on the left
	# shown first after entering the hangar; each entry opens its own page.
	var submenu_panel = PanelContainer.new()
	submenu_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	submenu_panel.offset_top = 90
	submenu_panel.offset_bottom = -20
	submenu_panel.offset_left = 20
	submenu_panel.custom_minimum_size = Vector2(250, 0)
	controller.submenu_rail = submenu_panel
	submenu_panel.add_to_group(HangarHeaderPanel.BELOW_HEADER_GROUP)
	root.add_child(submenu_panel)

	var style_rail = StyleBoxFlat.new()
	style_rail.bg_color = Color(MonoTacticalStyle.SURFACE, 0.96)
	style_rail.corner_radius_top_left = 0
	style_rail.corner_radius_top_right = 0
	style_rail.corner_radius_bottom_left = 0
	style_rail.corner_radius_bottom_right = 0
	style_rail.content_margin_left = 14
	style_rail.content_margin_right = 14
	style_rail.content_margin_top = 14
	style_rail.content_margin_bottom = 14
	submenu_panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(style_rail))

	var rail_box = VBoxContainer.new()
	rail_box.add_theme_constant_override("separation", 8)
	submenu_panel.add_child(rail_box)

	var rail_title = Label.new()
	rail_title.text = "HANGAR MENU"
	# rail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rail_title.add_theme_font_size_override("font_size", 18)
	rail_title.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	rail_title.add_theme_font_override("font", MonoTacticalStyle.display_font_medium())
	rail_box.add_child(rail_title)

	var rail_sep = HSeparator.new()
	rail_box.add_child(rail_sep)

	var submenu_items = [
		{"id": "customize", "label": "Customize"},
		{"id": "roster", "label": "Roster"},
		{"id": "pilots", "label": "Pilots"},
		{"id": "sortie", "label": "Sortie"},
		{"id": "upgrade", "label": "Upgrade"},
		{"id": "emergency", "label": "Emergency Repair"},
		{"id": "craft", "label": "Craft"},
		{"id": "catalog", "label": "Catalog"},
		{"id": "template", "label": "Template Design"},
	]
	if controller.get("is_realtime_war_mode"):
		submenu_items = [
			{"id": "customize", "label": "Customize"},
			{"id": "upgrade", "label": "Upgrade"},
			{"id": "emergency", "label": "Emergency Repair"},
			{"id": "craft", "label": "Craft"},
			{"id": "catalog", "label": "Catalog"},
		]
	for item in submenu_items:
		var sbtn = Button.new()
		sbtn.text = item["label"]
		sbtn.custom_minimum_size = Vector2(0, 34)
		sbtn.focus_mode = Control.FOCUS_NONE
		sbtn.pressed.connect(func(): select_submenu(item["id"]))
		rail_box.add_child(sbtn)

	var rail_spacer = Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_box.add_child(rail_spacer)

	var rail_exit = Button.new()
	rail_exit.text = "EXIT HANGAR"
	rail_exit.custom_minimum_size = Vector2(0, 40)
	rail_exit.focus_mode = Control.FOCUS_NONE
	rail_exit.pressed.connect(func(): if controller.exit_panel: controller.exit_panel.close())
	rail_box.add_child(rail_exit)


# --- HANGAR SUB-MENU (landing list: CUSTOMIZE / EMERGENCY REPAIR / UPGRADE / CRAFT / CATALOG) ---

# Landing screen: the long vertical sub-menu list. Every page widget is hidden
# until the driver picks a topic.
func show_hangar_menu() -> void:
	current_submenu = ""
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	if controller.scrap_editor != null and is_instance_valid(controller.scrap_editor) and controller.scrap_editor.visible:
		controller.scrap_editor.close()
	if controller.submenu_rail:
		controller.submenu_rail.visible = true
	if controller.back_to_menu_button:
		controller.back_to_menu_button.visible = false
	if controller.tab_container:
		controller.tab_container.visible = false
	if controller.sub_toggle_container:
		controller.sub_toggle_container.visible = false
	if controller.left_panel:
		controller.left_panel.visible = false
	if controller.right_panel:
		controller.right_panel.visible = false
	if controller.roster_panel_ui:
		controller.roster_panel_ui.hide_page()
		# Leaving the hangar menu drops any in-progress frame assembly.
		controller.roster_panel_ui.close_pending_register()
		# The main hangar menu also offers the hangar mech switcher: the badge
		# + prev/next page between parked mechs (and preview them on the 3D
		# turntable) straight from the landing screen.
		controller.roster_panel_ui.set_badge_visible(true)
		controller.roster_panel_ui.refresh_badge()
	if controller.pilots_panel_ui:
		controller.pilots_panel_ui.hide_page()
	if controller.sortie_panel_ui:
		controller.sortie_panel_ui.hide_page()
	if controller.root_control:
		var label := controller.root_control.find_child("SelectionLabel", true, false) as Label
		if label:
			label.text = "HANGAR MENU"
	if controller.garage_panel:
		controller.garage_panel.clear_selection_blink()
		controller.garage_panel.update_camera_focus("")
		controller.garage_panel.update_selection_highlight("")
	# Sync the current working-set loadout back into the active roster entry so
	# browsing the roster (which calls load_mech_state) never reads stale data.
	HangarManager.save_active()


# The customize page (mech center, part list left, stats right). Also the base
# surface for upgrade/craft/catalog which open their windows over it.
func show_customize_page() -> void:
	current_submenu = "customize"
	if controller.submenu_rail:
		controller.submenu_rail.visible = false
	if controller.back_to_menu_button:
		controller.back_to_menu_button.visible = true
	if controller.tab_container:
		controller.tab_container.visible = true
	if controller.left_panel:
		controller.left_panel.visible = true
	if controller.right_panel:
		controller.right_panel.visible = true
	if controller.roster_panel_ui:
		controller.roster_panel_ui.set_panel_visible(false)
		controller.roster_panel_ui.set_badge_visible(true)
	if controller.pilots_panel_ui:
		controller.pilots_panel_ui.hide_page()
	if controller.sortie_panel_ui:
		controller.sortie_panel_ui.hide_page()
	if controller.sub_toggle_container:
		controller.sub_toggle_container.visible = not controller.selected_slot.begins_with("weapon")
	if controller.roster_panel_ui:
		controller.roster_panel_ui.refresh_badge()
	# Refresh the right-panel stats (incl. the PILOT line) so the page is never
	# shown with a stale driver readout.
	if controller.stats_panel:
		controller.stats_panel.update()
	controller.part_list_panel.populate(controller.selected_slot)
	controller.garage_panel.update_selection_highlight(controller.selected_slot)


func on_back_to_menu_pressed() -> void:
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	if controller.scrap_editor != null and is_instance_valid(controller.scrap_editor) and controller.scrap_editor.visible:
		controller.scrap_editor.close()
	show_hangar_menu()


## Opens the template design workspace over the customize page (ADR 0006).
func _open_template_design() -> void:
	var r := TemplateDesign.open_design()
	if not bool(r.get("ok", false)):
		_set_status("Could not open the design: %s" % str(r.get("reason", "")))
		return
	show_customize_page()
	_set_design_buttons(true)
	_rebuild_preset_options()
	_set_status("TEMPLATE DESIGN: edits are a draft. Pick a preset or fill slots by hand, then SAVE TEMPLATE. CLOSE DESIGN returns to your fielded mech.")


## The design toolbar sits under the customize page's status line.
func _ensure_design_bar() -> void:
	if _design_bar != null or controller == null or controller.status_message_label == null:
		return
	# Sits right under the status line (the top bar is already full and would clip it).
	var status: Node = controller.status_message_label
	var host: Node = status.get_parent()
	_design_bar = HBoxContainer.new()
	_design_bar.add_theme_constant_override("separation", 6)
	_design_bar.visible = false
	host.add_child(_design_bar)
	host.move_child(_design_bar, status.get_index() + 1)
	_preset_option = OptionButton.new()
	_preset_option.custom_minimum_size = Vector2(260, 30)
	_design_bar.add_child(_preset_option)
	_preset_apply_btn = Button.new()
	_preset_apply_btn.text = "APPLY PRESET"
	_preset_apply_btn.focus_mode = Control.FOCUS_NONE
	_preset_apply_btn.pressed.connect(_on_apply_preset_pressed)
	_design_bar.add_child(_preset_apply_btn)
	_design_name_edit = LineEdit.new()
	_design_name_edit.placeholder_text = "Template name"
	_design_name_edit.custom_minimum_size = Vector2(160, 30)
	_design_bar.add_child(_design_name_edit)
	_design_save_btn = Button.new()
	_design_save_btn.text = "SAVE TEMPLATE"
	_design_save_btn.focus_mode = Control.FOCUS_NONE
	_design_save_btn.pressed.connect(_on_save_template_pressed)
	_design_bar.add_child(_design_save_btn)
	_design_close_btn = Button.new()
	_design_close_btn.text = "CLOSE DESIGN"
	_design_close_btn.focus_mode = Control.FOCUS_NONE
	_design_close_btn.pressed.connect(_on_close_design_pressed)
	_design_bar.add_child(_design_close_btn)


## One entry per unlocked model and kind (frame, armour, full set) in the preset list.
func _rebuild_preset_options() -> void:
	_ensure_design_bar()
	if _preset_option == null:
		return
	_preset_option.clear()
	for model_id in CampaignResearch.get_unlocked():
		var model_name := str(CampaignResearch.MODELS[model_id]["name"])
		for kind in ["frame", "armour", "full"]:
			var label: String = {"frame": "FRAME SET", "armour": "ARMOUR SET", "full": "FULL SET"}[kind]
			_preset_option.add_item("%s: %s" % [label, model_name])
			_preset_option.set_item_metadata(_preset_option.item_count - 1, [model_id, kind])


func _on_apply_preset_pressed() -> void:
	if _preset_option == null or _preset_option.item_count == 0:
		return
	var meta: Array = _preset_option.get_item_metadata(_preset_option.selected)
	var model_id := str(meta[0])
	var kind := str(meta[1])
	var r: Dictionary
	match kind:
		"armour":
			r = TemplateDesign.apply_armour_preset(model_id)
		"full":
			r = TemplateDesign.apply_full_preset(model_id)
		_:
			r = TemplateDesign.apply_frame_preset(model_id)
	if bool(r.get("ok", false)):
		var note := ""
		if str(r.get("factory", "")) == "no_free_socket":
			note = " The factory module did not fit: its section has no free socket (take a module out first)."
		_set_status("%s applied. Factory armour is charged when you SAVE TEMPLATE.%s" % [_preset_option.get_item_text(_preset_option.selected), note])
		show_customize_page()
	else:
		_set_status("Preset not applied: %s" % str(r.get("reason", "")))


func _on_save_template_pressed() -> void:
	var typed := _design_name_edit.text.strip_edges() if _design_name_edit else ""
	var name := typed if typed != "" else "Template %d" % (CampaignTemplates.list().size() + 1)
	var r := TemplateDesign.save_live_as_template(name)
	if bool(r.get("ok", false)):
		_set_status("Saved %s (HP %d). Paid %d credits for factory parts." % [name, int(r.get("hp", 0)), int(r.get("paid", 0))])
	elif str(r.get("reason", "")) == "missing_slots":
		_set_status("Fill every frame slot first. Missing: %s" % ", ".join(r.get("missing", [])))
	elif str(r.get("reason", "")) == "insufficient_credits":
		_set_status("Not enough credits for the factory parts (%d needed)." % int(r.get("cost", 0)))
	else:
		_set_status("Could not save: %s" % str(r.get("reason", "")))


func _on_close_design_pressed() -> void:
	var r := TemplateDesign.close_design()
	_set_design_buttons(false)
	if bool(r.get("ok", false)):
		_set_status("Design closed. Your fielded mech is back.")
	else:
		_set_status("Could not close the design: %s" % str(r.get("reason", "")))
	show_hangar_menu()


func _set_design_buttons(on: bool) -> void:
	_ensure_design_bar()
	if _design_bar:
		_design_bar.visible = on
	if _design_name_edit and not on:
		_design_name_edit.text = ""


func _set_status(text: String) -> void:
	if controller and controller.get("status_message_label"):
		controller.status_message_label.text = text


func select_submenu(id: String) -> void:
	current_submenu = id
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	match id:
		"emergency":
			# Emergency scrap repair is a full-screen overlay opened straight from
			# the landing menu; the menu stays behind so closing the editor
			# returns the driver to the hangar menu.
			_init_scrap_editor()
			var first_slot := ""
			for slot in GlobalData.MECHA_SLOTS:
				if GlobalData.get_emergency_repair_scrap_cost(slot) > 0:
					first_slot = slot
					break
			controller.scrap_editor.open(first_slot)
		"upgrade":
			show_customize_page()
			switch_custom_mode("upgrade")
		"craft":
			show_customize_page()
			if not controller.armor_catalog.has(controller.selected_slot):
				controller.selected_slot = "body"
				controller.garage_panel.update_selection_highlight(controller.selected_slot)
				controller.part_list_panel.populate(controller.selected_slot)
			if controller.craft_panel:
				controller.craft_panel.open()
		"catalog":
			show_customize_page()
			if controller.catalog_panel:
				controller.catalog_panel.build_window()
		"roster":
			_show_roster_page()
		"pilots":
			_show_pilots_page()
		"sortie":
			_show_sortie_page()
		"template":
			_open_template_design()
		_:
			# "customize" (and any fallback): restore the standard editing view.
			show_customize_page()


func _show_roster_page() -> void:
	current_submenu = "roster"
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	if controller.scrap_editor != null and is_instance_valid(controller.scrap_editor) and controller.scrap_editor.visible:
		controller.scrap_editor.close()
	if controller.submenu_rail:
		controller.submenu_rail.visible = false
	if controller.back_to_menu_button:
		controller.back_to_menu_button.visible = true
	if controller.tab_container:
		controller.tab_container.visible = false
	if controller.sub_toggle_container:
		controller.sub_toggle_container.visible = false
	if controller.left_panel:
		controller.left_panel.visible = false
	if controller.right_panel:
		controller.right_panel.visible = false
	if controller.pilots_panel_ui:
		controller.pilots_panel_ui.hide_page()
	if controller.sortie_panel_ui:
		controller.sortie_panel_ui.hide_page()
	if controller.roster_panel_ui:
		controller.roster_panel_ui.show_page()
	controller.garage_panel.call_deferred("update_all_slots_preview")


# PILOTS page: full-panel list of every pilot in the convoy (see
# HangarPilotsPanel). Mirrors the roster page so the two never show together.
func _show_pilots_page() -> void:
	current_submenu = "pilots"
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	if controller.scrap_editor != null and is_instance_valid(controller.scrap_editor) and controller.scrap_editor.visible:
		controller.scrap_editor.close()
	if controller.submenu_rail:
		controller.submenu_rail.visible = false
	if controller.back_to_menu_button:
		controller.back_to_menu_button.visible = true
	if controller.tab_container:
		controller.tab_container.visible = false
	if controller.sub_toggle_container:
		controller.sub_toggle_container.visible = false
	if controller.left_panel:
		controller.left_panel.visible = false
	if controller.right_panel:
		controller.right_panel.visible = false
	if controller.roster_panel_ui:
		controller.roster_panel_ui.hide_page()
	if controller.sortie_panel_ui:
		controller.sortie_panel_ui.hide_page()
	if controller.pilots_panel_ui:
		controller.pilots_panel_ui.show_page()
	controller.garage_panel.call_deferred("update_all_slots_preview")


# SORTIE page: pick which piloted hangar mechs tag along into combat (see
# HangarSortiePanel). Mirrors the roster/pilots pages so only one shows at a time.
func _show_sortie_page() -> void:
	current_submenu = "sortie"
	if controller.craft_panel:
		controller.craft_panel.close_window()
	if controller.catalog_panel:
		controller.catalog_panel.close_window()
	if controller.scrap_editor != null and is_instance_valid(controller.scrap_editor) and controller.scrap_editor.visible:
		controller.scrap_editor.close()
	if controller.submenu_rail:
		controller.submenu_rail.visible = false
	if controller.back_to_menu_button:
		controller.back_to_menu_button.visible = true
	if controller.tab_container:
		controller.tab_container.visible = false
	if controller.sub_toggle_container:
		controller.sub_toggle_container.visible = false
	if controller.left_panel:
		controller.left_panel.visible = false
	if controller.right_panel:
		controller.right_panel.visible = false
	if controller.roster_panel_ui:
		controller.roster_panel_ui.hide_page()
	if controller.pilots_panel_ui:
		controller.pilots_panel_ui.hide_page()
	if controller.sortie_panel_ui:
		controller.sortie_panel_ui.show_page()
	controller.garage_panel.call_deferred("update_all_slots_preview")


func _init_scrap_editor() -> void:
	if controller.scrap_editor != null:
		return
	controller.scrap_editor = preload("res://scripts/ui/scrap_repair_editor.gd").new()
	controller.scrap_editor.applied.connect(func(_slot: String): if controller.scrap_panel: controller.scrap_panel.refresh())
	controller.scrap_editor.closed.connect(func(): if controller.scrap_panel: controller.scrap_panel.refresh())
	controller.add_child(controller.scrap_editor)
