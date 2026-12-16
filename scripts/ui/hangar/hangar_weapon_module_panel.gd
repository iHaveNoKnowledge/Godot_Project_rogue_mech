class_name HangarWeaponModulePanel
extends RefCounted

## WEAPON MODULES box in the hangar's left sidebar, shown for the L.HAND / R.HAND tabs. Lists the sockets of
## the weapon held in that hand and the owned modules that fit it, each with a FIT / REMOVE button.
##
## The module goes onto that physical weapon and stays with it (FrameModuleSystem). Frame and backpack modules
## keep their own page (FRAME PROPERTIES & MODS). Fitting and removing follow CampaignModuleTransplant: at a
## held base during a campaign, removal costs credits.

var controller: Node
var box: VBoxContainer = null
var _rows: VBoxContainer = null
var _title: Label = null


func build(parent_box: VBoxContainer) -> void:
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.visible = false
	parent_box.add_child(box)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 12)
	_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_title)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 3)
	box.add_child(_rows)


func refresh(slot: String) -> void:
	if box == null:
		return
	box.visible = slot == "weapon_left" or slot == "weapon_right"
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if not box.visible:
		return

	var weapon := _held_weapon(slot)
	if weapon == null:
		_title.text = "WEAPON MODULES"
		_add_note("Equip a weapon to this hand first.")
		return
	var sockets := FrameModuleSystem.get_socket_count(slot)
	var fitted := FrameModuleSystem.installed_entries_for_slot(slot)
	_title.text = "WEAPON MODULES (%d/%d): %s" % [fitted.size(), sockets, weapon.weapon_name]
	if sockets <= 0:
		_add_note("This weapon has no module socket.")
		return

	for entry in fitted:
		var socket := int(entry.get("socket", 0))
		_add_row("[E] %s" % str(entry.get("name", "Module")), str(entry.get("desc", "")), _remove_label(), "",
			func(): remove(slot, socket))
	for module_id in FrameModuleSystem.compatible_ids(slot):
		var owned := FrameModuleSystem.owned_count(module_id)
		if owned <= 0:
			continue
		var info := FrameModuleSystem.view(module_id)
		var blocked := blocked_reason(slot, module_id)
		_add_row("%s x%d" % [str(info.get("name", module_id)), owned], str(info.get("desc", "")), "FIT", blocked,
			func(): fit(slot, module_id))
	if _rows.get_child_count() == 0:
		_add_note("No weapon module owned.")
	var size := FrameModuleSystem.magazine_size(weapon)
	if size != weapon.max_ammo:
		_add_note("MAGAZINE: %d (base %d)" % [size, weapon.max_ammo])


## Why a module cannot go on the held weapon now, or "" when it can.
func blocked_reason(slot: String, module_id: String) -> String:
	if _open_socket(slot) < 0:
		return "All sockets of this weapon are full. Remove a module first."
	var effects: Dictionary = FrameModuleSystem.get_module(module_id).get("effects", {})
	var weapon := _held_weapon(slot)
	if effects.has("mag_size_pct") and (weapon == null or weapon.max_ammo <= 0 or weapon.max_ammo >= 999):
		return "This weapon has no magazine."
	return ""


func fit(slot: String, module_id: String) -> void:
	var blocked := blocked_reason(slot, module_id)
	if blocked != "":
		_status(blocked)
		return
	var module_name := str(FrameModuleSystem.view(module_id).get("name", module_id))
	var out := CampaignModuleTransplant.fit_module(module_id, slot, _open_socket(slot))
	if not bool(out.get("ok", false)):
		_status("Could not fit %s: %s" % [module_name, str(out.get("reason", ""))])
		return
	_status("Fitted %s on %s." % [module_name, _held_weapon(slot).weapon_name])
	_after_change(slot)


func remove(slot: String, socket: int) -> void:
	var module_id := FrameModuleSystem.get_installed_module_id(slot, socket)
	var module_name := str(FrameModuleSystem.view(module_id).get("name", module_id))
	var out := CampaignModuleTransplant.remove_module(slot, socket)
	if not bool(out.get("ok", false)):
		if str(out.get("reason", "")) == "insufficient_credits":
			_status("Removing %s costs %d cr." % [module_name, int(out.get("cost", 0))])
		else:
			_status("Could not remove %s: %s" % [module_name, str(out.get("reason", ""))])
		return
	_status("Removed %s (%d cr)." % [module_name, int(out.get("cost", 0))])
	_after_change(slot)


func _after_change(slot: String) -> void:
	if controller.persist_panel:
		controller.persist_panel.commit_and_save()
	if controller.stats_panel:
		controller.stats_panel.update()
	refresh(slot)


func _held_weapon(slot: String) -> WeaponPart:
	return LoadoutSystem.get_equipped_weapon("left" if slot == "weapon_left" else "right")


func _open_socket(slot: String) -> int:
	for i in range(FrameModuleSystem.get_socket_count(slot)):
		if FrameModuleSystem.get_installed_module_id(slot, i) == "":
			return i
	return -1


func _remove_label() -> String:
	var cost := CampaignModuleTransplant.removal_cost()
	return "REMOVE (%d cr)" % cost if cost > 0 else "REMOVE"


func _status(text: String) -> void:
	if controller.status_message_label:
		controller.status_message_label.text = text


func _add_note(text: String) -> void:
	var note := Label.new()
	note.text = text
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", Color(0.6, 0.68, 0.78))
	_rows.add_child(note)


func _add_row(text: String, tooltip: String, action: String, blocked: String, on_pressed: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	var label := Label.new()
	label.text = text
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_STOP # a Label ignores the mouse, so no tooltip otherwise
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 11)
	row.add_child(label)
	var button := Button.new()
	button.text = action
	button.custom_minimum_size = Vector2(90, 26)
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = blocked != ""
	button.tooltip_text = blocked if blocked != "" else tooltip
	button.pressed.connect(on_pressed)
	row.add_child(button)
