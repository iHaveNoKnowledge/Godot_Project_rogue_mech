extends Node
## MECH STATS VERIFY (ADR 0006 stats direction): a base per model or chassis, percentage bonuses from modules,
## a cap on the bonus, and a model's factory module that is only its default fit.
## A. The fielded mech: its speed grows with the stride servos fitted in its legs, and its chassis reports it.
## B. The bonus on one stat is capped (six servos give no more than the cap).
## C. A model squad: its base and its factory module (RAPTOR speed with its drive; BASTION load).
## D. A template squad: it uses Standard and its design's modules; any module counts wherever it is fitted.
## E. Hops follow the squad's speed: a RAPTOR MKIII squad moves 2 hops; six servos on a template lift Standard to 2.
## F. A model's frame comes with its factory module, which can be taken out again.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")
const LoadoutSystem = preload("res://scripts/systems/loadout_system.gd")
const MechStats = preload("res://scripts/systems/mech_stats.gd")
const TemplateDesign = preload("res://scripts/systems/template_design.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MECH_STATS OK: " + name)
	else:
		_fails += 1
		printerr("MECH_STATS FAIL: " + name)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01


func _squad() -> String:
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var take: Array = ids.slice(0, 3)
	return str(CampaignHiring.form_squad(base_id, take).get("force_id", ""))


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignPilotPool.reset()
	CampaignResearch.reset()
	CampaignTemplates.reset()
	GlobalData.currency.credits = 9000
	GlobalData.currency.data_cores = 10
	CampaignResearch.research("bastion_1")
	CampaignResearch.research("raptor_1")
	GlobalData.weapons.frame_modules = {}
	GlobalData.weapons.module_placements = {}
	FrameModuleSystem.init_slots_if_needed()

	# A: the fielded mech.
	_check(_near(MechStats.fielded_multiplier("speed"), 1.0), "A: a mech with no modules has no speed bonus")
	var base_speed := float(GlobalData.chassis_catalog.get(GlobalData.weapons.chassis_id, GlobalData.chassis_catalog["standard"]).get("speed", 0.0))
	FrameModuleSystem.install_module("leg", 0, "stride_servo_l")
	_check(_near(MechStats.fielded_multiplier("speed"), 1.10), "A: one stride servo in a leg gives +10% speed")
	FrameModuleSystem.install_module("leg", 1, "stride_servo_r")
	_check(_near(MechStats.fielded_multiplier("speed"), 1.20), "A: two stride servos give +20% speed")
	_check(_near(float(LoadoutSystem.get_chassis_stats().get("speed", 0.0)), base_speed * 1.20), "A: the chassis reports the bonus-adjusted speed (%.2f)" % float(LoadoutSystem.get_chassis_stats().get("speed", 0.0)))

	# B: the cap.
	var servo := FrameModuleSystem.view("stride_servo_l")
	var six: Array = []
	for i in range(6):
		six.append(servo)
	_check(_near(MechStats.bonus_share("speed", six), CampaignC5Balance_cap()), "B: six servos are capped at the balance cap (50%)")

	# C: model squads.
	var fid := _squad()
	_check(fid != "", "setup: a three-pilot squad forms at the home base")
	CampaignSquadPhase.set_model(fid, "raptor_1")
	_check(_near(MechStats.squad_hops("raptor_1", ""), 2) and _near(CampaignSquadPhase.hops_of(fid), 2), "C: a RAPTOR squad moves 2 hops (its drive lifts its speed)")
	_check(_near(MechStats.squad_stat("speed", "raptor_1", ""), 150.0 * 1.15), "C: a RAPTOR squad's speed is its base plus the drive (172.5)")
	CampaignSquadPhase.set_model(fid, "bastion_1")
	_check(_near(MechStats.squad_stat("max_load", "bastion_1", ""), 140.0 * 1.20), "C: a BASTION squad's load is its base plus its plate servos (168)")
	_check(_near(MechStats.squad_stat("speed", "bastion_1", ""), 85.0), "C: the BASTION drive does not touch speed")
	CampaignSquadPhase.set_model(fid, "standard")
	_check(_near(CampaignSquadPhase.hops_of(fid), 1), "C: a Standard squad moves 1 hop")

	# D: template squads use Standard and their design's modules; a line-bound module does not count.
	var stride := CampaignTemplates.create("Striders", {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}, "frame_modules": {"leg": ["stride_servo_l", "stride_servo_r"]}})
	var drive := CampaignTemplates.create("Drive Only", {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}, "frame_modules": {"leg": ["raptor_stride_drive"]}})
	var sid := str(stride.get("template_id", ""))
	var did := str(drive.get("template_id", ""))
	CampaignSquadPhase.set_template(fid, sid)
	_check(_near(MechStats.squad_stat("speed", "", sid), 120.0), "D: a template squad is Standard plus its two servos (120)")
	CampaignSquadPhase.set_template(fid, did)
	_check(_near(MechStats.squad_stat("speed", "", did), 115.0), "D: a RAPTOR drive counts in any squad: modules are not tied to a line (115)")

	# F: a model's frame comes with its factory module, which can be taken out again.
	TemplateDesign._open = true
	# The legs hold the servos from section A: take them out, so the factory module has a free socket.
	FrameModuleSystem.unequip_at("leg", 0)
	FrameModuleSystem.unequip_at("leg", 1)
	var preset := TemplateDesign.apply_frame_preset("raptor_1")
	_check(bool(preset.get("ok", false)) and str(preset.get("factory", "")) == "fitted" and FrameModuleSystem.find_fitted("raptor_stride_drive", "leg") >= 0, "F: a RAPTOR frame preset fits the RAPTOR factory module in a leg socket")
	_check(str(TemplateDesign.apply_frame_preset("raptor_1").get("factory", "")) == "present", "F: applying the preset again does not double the factory module")
	var copies := 0
	for slot in ["body", "leg", "arm_left", "arm_right"]:
		var arr: Array = GlobalData.weapons.frame_modules.get(slot, [])
		for id in arr:
			if str(id) == "raptor_stride_drive":
				copies += 1
	_check(copies == 1, "F: the factory module is on the mech once")
	_check(bool(FrameModuleSystem.unequip_at("leg", FrameModuleSystem.find_fitted("raptor_stride_drive", "leg")).get("ok", false)), "F: the factory module can be taken out like any other")
	# A BASTION preset on top replaces the RAPTOR factory module; a module the player fitted stays.
	TemplateDesign.apply_frame_preset("raptor_1")
	FrameModuleSystem.install_module("arm_left", 0, "mod_recoil_gyro_l")
	var bastion := TemplateDesign.apply_frame_preset("bastion_1")
	_check(str(bastion.get("factory", "")) == "fitted" and FrameModuleSystem.find_fitted("raptor_stride_drive", "leg") == -1 and FrameModuleSystem.find_fitted("bastion_plate_servos", "body") >= 0, "F: a BASTION preset replaces the RAPTOR factory module with its own")
	_check(FrameModuleSystem.find_fitted("mod_recoil_gyro_l", "arm_left") >= 0, "F: a module the player fitted stays on the mech")
	# G: a hangar frame brings its family's factory module, and a new frame replaces the old one's.
	_check(TemplateDesign.factory_for_frame_type("Medium Frame") == "raptor_stride_drive" and TemplateDesign.factory_for_frame_type("High-Mobility") == "raptor_stride_drive", "G: a Medium or High-Mobility frame comes with the RAPTOR factory module")
	_check(TemplateDesign.factory_for_frame_type("Heavy Frame") == "bastion_plate_servos" and TemplateDesign.factory_for_frame_type("Standard Frame") == "", "G: a Heavy frame comes with the BASTION module; a Standard frame has none")
	_check(TemplateDesign.fit_factory_module("raptor_stride_drive") == "fitted", "G: a frame change fits the new family's factory module")
	_check(FrameModuleSystem.find_fitted("bastion_plate_servos", "body") == -1 and FrameModuleSystem.find_fitted("raptor_stride_drive", "leg") >= 0, "G: the old family's factory module is taken out")
	_check(TemplateDesign.fit_factory_module("bastion_plate_servos") == "fitted" and FrameModuleSystem.find_fitted("raptor_stride_drive", "leg") == -1, "G: switching back takes the RAPTOR module out again")
	# H: load limits a squad's refill per turn: a RAPTOR (light) carries less than a Standard squad.
	GlobalData.currency.credits = 9000
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 1000)
	var refill_fid := _squad()
	var gained := {}
	for m in ["standard", "raptor_1"]:
		CampaignSquadPhase.set_model(refill_fid, m)
		CampaignSquadPhase.set_threshold(refill_fid, 100)
		CampaignSquadPhase.set_parts(refill_fid, 0, 0, 0)
		CampaignSquadPhase.run(50)
		var parts := CampaignSquadPhase.get_parts(refill_fid)
		gained[m] = int(parts["hp"]) + int(parts["ammo"]) + int(parts["energy"])
	_check(gained["standard"] == 90, "H: a Standard squad refills 90 points a turn (%d)" % gained["standard"])
	_check(gained["raptor_1"] == 63 and gained["raptor_1"] < gained["standard"], "H: a RAPTOR squad (load 70) refills 63 points a turn (%d)" % gained["raptor_1"])
	# I: the same part in another grade gives another bonus: a generic servo +5%, a genuine one +10%.
	FrameModuleSystem.unequip_at("leg", 0)
	FrameModuleSystem.unequip_at("leg", 1)
	FrameModuleSystem.install_module("leg", 0, "stride_servo_basic_l")
	_check(_near(MechStats.fielded_multiplier("speed"), 1.05), "I: a generic stride servo gives +5%")
	_check(FrameModuleSystem.view("stride_servo_basic_l")["level"] == 1 and FrameModuleSystem.view("stride_servo_l")["level"] == 2, "I: the grade is part of the module entry (1 generic, 2 genuine)")
	FrameModuleSystem.unequip_at("leg", 0)
	# J: the mech's name is a property of the mech, not of its parts.
	GlobalData.weapons.equipped_frames["body"] = {"name": "Heavy Frame", "type": "Heavy Frame", "hp": 20.0}
	_check(HangarManager.default_mech_name(3) == "BASTION 03", "J: a Heavy body names the mech BASTION 03 (%s)" % HangarManager.default_mech_name(3))
	GlobalData.weapons.equipped_frames["body"] = {"name": "Odd Frame", "type": "Odd Frame"}
	_check(HangarManager.default_mech_name(2) == "Mech 02", "J: an unknown body falls back to Mech 02")
	GlobalData.weapons.equipped_frames["body"] = {"name": "Medium Frame", "type": "Medium Frame"}
	var roster_mech := {"id": "j_mech", "name": "BASTION 03", "slot": 3, "frames": {}, "parts": {}}
	GlobalData.hangar.hangar_mechs = [roster_mech]
	var part_before := {"name": "Medium Frame", "type": "Medium Frame"}
	GlobalData.weapons.equipped_frames["body"] = part_before
	HangarManager.rename_mech("j_mech", "Ghost")
	_check(str(roster_mech["name"]) == "Ghost", "J: renaming sets the mech's name")
	_check(GlobalData.weapons.equipped_frames["body"]["name"] == "Medium Frame", "J: the part's name does not change when the mech is renamed")
	HangarManager.rename_mech("j_mech", "  ")
	_check(str(roster_mech["name"]) == "RAPTOR 03", "J: a blank name falls back to the body's model name (%s)" % str(roster_mech["name"]))
	# K: THANATOS is a research line of its own; its frame, factory module and HP come from its model.
	_check(CampaignResearch.line_of("thanatos_1") == "thanatos" and CampaignResearch.can_research("thanatos_1")["ok"], "K: THANATOS is the first step of its own line")
	_check(TemplateDesign.model_for_frame_type("Thanatos Frame") == "thanatos_1", "K: a Thanatos body stands for the THANATOS model")
	_check(TemplateDesign.factory_for_frame_type("Thanatos Frame") == "thanatos_core_servo", "K: a Thanatos body brings the core servo as its factory module")
	_check(CampaignResearch.mech_hp("thanatos_1") == 150 + 210, "K: THANATOS mech HP = frame 150 + line armour 210 (%d)" % CampaignResearch.mech_hp("thanatos_1"))
	_check(FrameModuleSystem.view("thanatos_core_servo").get("slot", "") == "body", "K: the core servo is a body module")
	# L: genuine modules need a blueprint; generic ones do not. Researching a model grants its factory blueprint.
	CampaignResearch.reset()
	GlobalData.weapons.module_inventory = []
	GlobalData.currency.data_cores = 10
	_check(CampaignResearch.is_genuine("stride_servo_l") and not CampaignResearch.is_genuine("stride_servo_basic_l"), "L: genuine is level 2, generic is level 1")
	_check(CampaignResearch.fabricate_genuine("stride_servo_l")["reason"] == "no_blueprint", "L: a genuine module without its blueprint is refused")
	_check(CampaignResearch.research_blueprint("stride_servo_l")["ok"] and GlobalData.currency.data_cores == 9, "L: researching a blueprint spends data cores")
	_check(CampaignResearch.research_blueprint("stride_servo_l")["reason"] == "already_owned", "L: a blueprint is researched once")
	_check(CampaignResearch.fabricate_genuine("stride_servo_l")["ok"] and FrameModuleSystem.owned_count("stride_servo_l") == 1, "L: with the blueprint a genuine module is fabricated into the inventory")
	_check(CampaignResearch.fabricate_genuine("stride_servo_basic_l")["reason"] == "not_genuine", "L: generic modules are not fabricated")
	CampaignResearch.research("raptor_1")
	_check(CampaignResearch.has_blueprint("raptor_stride_drive"), "L: researching RAPTOR grants its factory blueprint")
	var saved := CampaignResearch.serialize()
	CampaignResearch.reset()
	CampaignResearch.deserialize(saved)
	_check(CampaignResearch.has_blueprint("stride_servo_l") and CampaignResearch.has_blueprint("raptor_stride_drive"), "L: blueprints survive a save and load")
	TemplateDesign._open = false

	# E: hops follow speed. Six servos on a template lift Standard to 150, which is one more hop.
	var six_tpl := CampaignTemplates.create("Six Servos", {"frames": {"body": {"id": "frame_body_04"}}, "parts": {}, "frame_modules": {"leg": ["stride_servo_l", "stride_servo_r", "stride_servo_l", "stride_servo_r", "stride_servo_l", "stride_servo_r"]}})
	var six_id := str(six_tpl.get("template_id", ""))
	CampaignSquadPhase.set_template(fid, six_id)
	_check(_near(float(MechStats.hops_for_speed(MechStats.squad_stat("speed", "", six_id))), 2), "E: a template with six servos (capped at 150) moves 2 hops")
	CampaignResearch.research("raptor_2")
	CampaignResearch.research("raptor_3")
	CampaignSquadPhase.set_model(fid, "raptor_3")
	_check(_near(MechStats.squad_stat("speed", "raptor_3", ""), 160.0 * 1.15) and _near(CampaignSquadPhase.hops_of(fid), 2), "E: a RAPTOR MKIII squad moves 2 hops (184 speed)")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_MECH_STATS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func CampaignC5Balance_cap() -> float:
	return float(preload("res://scripts/data/campaign_c5_balance.gd").load_default().stat_bonus_cap_pct)
