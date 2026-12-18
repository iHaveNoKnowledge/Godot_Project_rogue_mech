class_name HangarStatsPanel
extends RefCounted

const PartPenaltySystem = preload("res://scripts/systems/part_penalty_system.gd")
const FrameSetSys = preload("res://scripts/systems/frame_set_system.gd")

## Total mech stats aggregation for the hangar right sidebar: sums frame/armor/
## attachment/weapon weights and HP, then repaints the weight bar and the
## total-stats label. Extracted from hangar_controller.gd.
##
## Pure read of GlobalData plus two controller-owned UI nodes (weight_bar and
## total_stats_label); call update() after any equip/unequip/craft/repair.

var controller: Node


# The pilot driving the mech currently open in the editor (the berth whose
# state is loaded into the working set), e.g. "YOU (driver)" or "(no pilot)".
# The berth->pilot lookup lives in HangarManager (shared with the badge).
func _editing_pilot_name() -> String:
	var editing_id: String = ""
	if controller and controller.has_method("get_editing_mech_id"):
		editing_id = controller.get_editing_mech_id()
	return HangarManager.get_mech_pilot_name(editing_id)


func update() -> void:
	var chassis_info = GlobalData.chassis_catalog.get(GlobalData.weapons.chassis_id, GlobalData.chassis_catalog["standard"])
	var max_weight = chassis_info["max_weight"] + LoadoutSystem.get_frame_upgrade_weight_bonus()

	var total_frame_weight = 0.0
	var total_armor_weight = 0.0
	var total_frame_hp = 0.0
	var total_max_frame_hp = 0.0
	var total_armor_hp = 0.0
	var total_max_armor_hp = 0.0
	var total_attachment_weight = 0.0

	for slot in GlobalData.weapons.equipped_frames:
		var f = GlobalData.weapons.equipped_frames[slot]
		var max_fhp = float(f.get("hp", 0.0)) + LoadoutSystem.get_frame_upgrade_hp_bonus() + LoadoutSystem.get_frame_set_hp_bonus(slot)
		total_frame_weight += float(f.get("weight", 0.0))
		total_max_frame_hp += max_fhp
		var dur := 1.0 - clampf(GlobalData.weapons.part_damage.get(slot + "_frame", 0.0), 0.0, 1.0)
		total_frame_hp += max_fhp * dur

	for slot in GlobalData.weapons.equipped_parts:
		var p = GlobalData.weapons.equipped_parts[slot]
		if p and p.get("weight") != null:
			total_armor_weight += float(p.weight)
		if p and (p.get("hp") != null or p.get("max_hp") != null):
			var max_ahp = float(p.get("hp", p.get("max_hp", 0.0)))
			total_max_armor_hp += max_ahp
			var dur := 1.0 - clampf(GlobalData.weapons.part_damage.get(slot, 0.0), 0.0, 1.0)
			total_armor_hp += max_ahp * dur

	for module_entry in FrameModuleSystem.installed_entries():
		total_attachment_weight += float(module_entry.get("weight", 0.0))

	var total_weight = LoadoutSystem.get_total_mecha_weight()

	var field_pack_weight = LoadoutSystem.get_field_pack_weight()
	var field_pack_capacity = LoadoutSystem.get_field_pack_capacity()

	if "weight_bar" in controller and controller.weight_bar:
		controller.weight_bar.max_value = max_weight
		controller.weight_bar.value = total_weight

	if "currency_label" in controller and controller.currency_label:
		controller.currency_label.text = "[color=#e7eaee]%d CR[/color]   [color=#3a3f46]|[/color]   [color=#e7eaee]%d SCRAP[/color]" % [GlobalData.currency.credits, GlobalData.currency.scrap]

	var penalty_text := ""
	var active_penalties := PartPenaltySystem.active_penalties()
	if not active_penalties.is_empty():
		penalty_text = " [color=#ff5555](" + ", ".join(active_penalties) + ")[/color]"

	# Frame HP format
	var fhp_str: String
	var lost_fhp: float = total_max_frame_hp - total_frame_hp
	if lost_fhp > 0.5:
		var f_ratio: float = (total_frame_hp / total_max_frame_hp) if total_max_frame_hp > 0.0 else 0.0
		var f_col := "#ff4444" if f_ratio <= 0.35 else "#ffaa33"
		fhp_str = "[color=%s]%.0f/%.0f (-%.0f)[/color]" % [f_col, total_frame_hp, total_max_frame_hp, lost_fhp]
	else:
		fhp_str = "[color=#44ff77]%.0f/%.0f[/color]" % [total_frame_hp, total_max_frame_hp]

	# Armor HP format
	var ahp_str: String
	var lost_ahp: float = total_max_armor_hp - total_armor_hp
	if lost_ahp > 0.5:
		var a_ratio: float = (total_armor_hp / total_max_armor_hp) if total_max_armor_hp > 0.0 else 0.0
		var a_col := "#ff4444" if a_ratio <= 0.35 else "#ffaa33"
		ahp_str = "[color=%s]%.0f/%.0f (-%.0f)[/color]" % [a_col, total_armor_hp, total_max_armor_hp, lost_ahp]
	else:
		ahp_str = "[color=#44ff77]%.0f/%.0f[/color]" % [total_armor_hp, total_max_armor_hp]

	if "header_mech_summary_label" in controller and controller.header_mech_summary_label:
		controller.header_mech_summary_label.text = "[b]PILOT:[/b] %s  |  [b]FRAME HP:[/b] %s  |  [b]ARMOR HP:[/b] %s  |  [b]PACK:[/b] %.1f/%.1fkg" % [
			_editing_pilot_name(), fhp_str, ahp_str, field_pack_weight, field_pack_capacity
		]

	if "diagnostic_button" in controller and controller.diagnostic_button:
		if not active_penalties.is_empty():
			controller.diagnostic_button.text = "▲ %d DEBUFFS [DIAGNOSE]" % active_penalties.size()
			controller.diagnostic_button.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		else:
			controller.diagnostic_button.text = "DIAGNOSE (OPTIMAL)"
			controller.diagnostic_button.add_theme_color_override("font_color", Color(0.4, 0.9, 0.6))

	if "header_panel" in controller and controller.header_panel and controller.header_panel.has_method("update_slot_indicators"):
		controller.header_panel.update_slot_indicators()

	if "weight_label" in controller and controller.weight_label:
		controller.weight_label.text = "WEIGHT: %.1f/%.1fkg" % [total_weight, max_weight]
		if total_weight > max_weight:
			controller.weight_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		else:
			controller.weight_label.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)

	if "total_stats_label" in controller and controller.total_stats_label:
		var total_penalties := ""
		if not active_penalties.is_empty():
			total_penalties = "\n[color=#ff5555]" + "\n".join(active_penalties) + "[/color]"

		var set_summary := ""
		var active_bonuses := FrameSetSys.get_active_set_bonuses()
		if not active_bonuses.is_empty():
			var counts := FrameSetSys.get_equipped_set_counts()
			var set_tags: Array[String] = []
			for sid in counts:
				var def := FrameSetSys.get_set_definition(sid)
				var sname: String = str(def.get("name", sid.capitalize()))
				var tiers := FrameSetSys.get_active_set_tiers(sid)
				if not tiers.is_empty():
					var tier_strs: Array[String] = []
					for t in tiers:
						tier_strs.append("%dP" % t)
					set_tags.append("[color=#e7eaee]%s (%d/6: %s)[/color]" % [sname, counts[sid], "+".join(tier_strs)])
			if not set_tags.is_empty():
				set_summary = "\nFRAME SETS: " + ", ".join(set_tags)

		controller.total_stats_label.text = "PILOT: %s\nFRAME LVL: %d | FRAME HP: %s | ARMOR HP: %s\nTOTAL WEIGHT: %.1f / %.1f kg\nFIELD PACK: %.1f / %.1f kg\nCREDITS: %d cr   |   SCRAP: %d%s%s" % [
			_editing_pilot_name(), GlobalData.weapons.frame_upgrade_level, fhp_str, ahp_str,
			total_weight, max_weight,
			field_pack_weight, field_pack_capacity,
			GlobalData.currency.credits, GlobalData.currency.scrap,
			total_penalties,
			set_summary
		]
