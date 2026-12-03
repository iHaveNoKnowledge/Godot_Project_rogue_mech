extends Node
## SQUAD PHASE VERIFY (ADR 0004 step 1: readiness, relief, walking into wars).
##
## A. Readiness = HP 50 + ammo 30 + energy 20; a new squad is 100.
## B. Thresholds and locks validate their input.
## C. A squad below its threshold on a held base refills, paying SUPPLY.
## D. With no SUPPLY the refill is short and reported.
## E. A squad below its threshold walks one hop toward the nearest held base.
## F. A locked squad is never moved by the AI.
## G. A ready squad on a block with the player's war joins the attackers.
## H. Rows survive save and load; the turn executive runs the phase.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")

const GARRISON := "player_force_home_garrison"

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("SQUAD_PHASE OK: " + name)
	else:
		_fails += 1
		printerr("SQUAD_PHASE FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignSquadPhase.reset()

	_test_a_readiness()
	_test_b_validation()
	_test_c_refill_paid()
	_test_d_refill_short()
	_test_e_walk_to_base()
	_test_f_locked()
	_test_g_join_war()
	_test_h_save_and_turn()

	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	print("CAMPAIGN_SQUAD_PHASE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_a_readiness() -> void:
	CampaignSquadPhase.reset()
	_check(CampaignSquadPhase.readiness(GARRISON) == 100, "A: a new squad is fully ready")
	CampaignSquadPhase.set_parts(GARRISON, 100, 0, 0)
	_check(CampaignSquadPhase.readiness(GARRISON) == 50, "A: HP alone gives 50 (weight 50%)")
	CampaignSquadPhase.set_parts(GARRISON, 0, 100, 100)
	_check(CampaignSquadPhase.readiness(GARRISON) == 50, "A: ammo 30 + energy 20 gives 50")
	CampaignSquadPhase.set_parts(GARRISON, 100, 100, 100)


func _test_b_validation() -> void:
	_check(not CampaignSquadPhase.set_threshold(GARRISON, 101), "B: a threshold above 100 is refused")
	_check(CampaignSquadPhase.set_threshold(GARRISON, 55) and int(CampaignSquadPhase.get_parts(GARRISON)["threshold"]) == 55, "B: a valid threshold is stored")
	_check(not CampaignSquadPhase.set_locked("player_force_nope", true), "B: an unknown squad cannot be locked")
	_check(CampaignSquadPhase.set_threshold(GARRISON, 40), "B: threshold reset to the default 40")


func _test_c_refill_paid() -> void:
	# Garrison sits on blk_01, which holds the player's home base.
	CampaignSquadPhase.set_parts(GARRISON, 20, 20, 20)
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 50)
	var before := int(CampaignSquadPhase.get_parts(GARRISON)["readiness"])
	var r := CampaignSquadPhase.run(99)
	var after := int(CampaignSquadPhase.get_parts(GARRISON)["readiness"])
	_check(after > before, "C: a squad at a held base refills (%d -> %d)" % [before, after])
	_check(CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY) < 50, "C: the refill is paid in SUPPLY")
	_check(r["refilled"].size() == 1 and int(r["refilled"][0]["points"]) == 90, "C: a refill of 30 points per part (90 total)")


func _test_d_refill_short() -> void:
	CampaignSquadPhase.set_parts(GARRISON, 20, 20, 20)
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 0)
	var r := CampaignSquadPhase.run(99)
	_check(r["supply_short"].has(GARRISON), "D: with no SUPPLY the refill is reported as short")
	_check(int(CampaignSquadPhase.get_parts(GARRISON)["hp"]) == 20, "D: nothing is refilled without SUPPLY")
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, 100)


func _test_e_walk_to_base() -> void:
	# Move the garrison two hops from blk_01, then ask it to walk home.
	var start := "blk_01"
	var far := ""
	for n1 in CampaignNodeRegistry.get_connected_node_ids(start):
		for n2 in CampaignNodeRegistry.get_connected_node_ids(str(n1)):
			if str(n2) != start and not CampaignNodeRegistry.get_connected_node_ids(start).has(str(n2)):
				far = str(n2)
				break
		if far != "":
			break
	_check(far != "", "E: the map has a block two hops from blk_01")
	CampaignPlayerForce.set_node(GARRISON, far)
	CampaignSquadPhase.set_parts(GARRISON, 10, 10, 10)
	var r := CampaignSquadPhase.run(99)
	var now := str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", ""))
	# At 10 readiness the squad is broken, so it falls back (a fall-back is a walk toward base).
	_check(r["fell_back"].size() + r["moved"].size() == 1 and CampaignNodeRegistry.get_connected_node_ids(far).has(now), "E: the squad walks one hop toward the base")
	_check(now != far and CampaignNodeRegistry.get_connected_node_ids(now).has(start) or now == start, "E: the hop brings it closer to blk_01")
	CampaignPlayerForce.set_node(GARRISON, start)
	CampaignSquadPhase.set_parts(GARRISON, 100, 100, 100)


func _test_f_locked() -> void:
	var far := ""
	for n1 in CampaignNodeRegistry.get_connected_node_ids("blk_01"):
		for n2 in CampaignNodeRegistry.get_connected_node_ids(str(n1)):
			if str(n2) != "blk_01" and not CampaignNodeRegistry.get_connected_node_ids("blk_01").has(str(n2)):
				far = str(n2)
				break
		if far != "":
			break
	CampaignPlayerForce.set_node(GARRISON, far)
	CampaignSquadPhase.set_parts(GARRISON, 10, 10, 10)
	CampaignSquadPhase.set_locked(GARRISON, true)
	CampaignSquadPhase.run(99)
	_check(str(CampaignPlayerForce.get_detachment(GARRISON).get("node_id", "")) == far, "F: a locked squad is never moved by the AI")
	CampaignSquadPhase.set_locked(GARRISON, false)
	CampaignPlayerForce.set_node(GARRISON, "blk_01")
	CampaignSquadPhase.set_parts(GARRISON, 100, 100, 100)


func _test_g_join_war() -> void:
	# blk_05 is next to blk_01. Make its territory a Zeon one and start a war there.
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var started := CampaignTurfWarManager.start_war("terr_blk_05", 3, 1)
	_check(bool(started.get("ok", false)), "G: a Turf War starts on blk_05")
	var wid := str(started.get("war_id", ""))
	CampaignPlayerForce.set_node(GARRISON, "blk_05")
	CampaignSquadPhase.set_parts(GARRISON, 100, 100, 100)
	var units := int(CampaignPlayerForce.get_detachment(GARRISON).get("unit_count", 0))
	var attackers_before := int(CampaignTurfWarManager.get_war(wid).get("attacker_units", 0))
	var r := CampaignSquadPhase.run(99)
	_check(r["joined"].size() == 1, "G: a ready squad on the war's block joins the attackers")
	_check(int(CampaignTurfWarManager.get_war(wid).get("attacker_units", 0)) == attackers_before + units, "G: its Grunts count in the war")
	_check(CampaignPlayerForce.has_detachment(GARRISON) and CampaignTurfWarManager.squad_war(GARRISON) == wid, "G: the squad stays on the map and is recorded in the war")
	# Round check: the war's losses are shared back onto the joined squad.
	var sq_before := int(CampaignPlayerForce.get_detachment(GARRISON).get("unit_count", 0))
	CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 0.5})
	var sq_after := int(CampaignPlayerForce.get_detachment(GARRISON).get("unit_count", 0))
	_check(sq_after < sq_before, "G: a round's losses come back out of the joined squad (%d -> %d)" % [sq_before, sq_after])
	CampaignTurfWarManager.resolve_round(wid, {"loss_rate": 0.5})


func _test_h_save_and_turn() -> void:
	CampaignSquadPhase.reset()
	# Test G sent the garrison into the war, so H uses its own squad.
	var fid := "player_force_aux_save"
	CampaignPlayerForce.register_detachment(fid, "blk_01", "", 2, 20)
	CampaignSquadPhase.set_parts(fid, 33, 44, 55)
	CampaignSquadPhase.set_locked(fid, true)
	var data := CampaignSquadPhase.serialize()
	CampaignSquadPhase.reset()
	CampaignSquadPhase.deserialize(data)
	var parts := CampaignSquadPhase.get_parts(fid)
	_check(int(parts["hp"]) == 33 and int(parts["ammo"]) == 44 and int(parts["energy"]) == 55 and bool(parts["locked"]), "H: squad rows survive a save round trip")
	CampaignSquadPhase.deserialize({"rows": {fid: {"hp": 500, "ammo": "x"}}})
	_check(int(CampaignSquadPhase.get_parts(fid)["hp"]) == 100, "H: a malformed row loads clamped and safe")
	CampaignSquadPhase.reset()
	var receipt := CampaignTurnExecutive.advance_campaign_turn("squad_phase_test")
	_check(receipt.get("squad_phase", {}).has("turn"), "H: the turn executive runs the squad phase")
	_test_i_panel_controls()
	_test_j_supply_line()
	_test_k_break_and_withdraw()


func _test_i_panel_controls() -> void:
	# The panel's LOCK and RELIEF buttons change the squad rows through the owner.
	var panel := CampaignPlayerForcePanel.new()
	add_child(panel)
	var fid := "player_force_aux_save"
	CampaignSquadPhase.set_locked(fid, false)
	CampaignSquadPhase.set_threshold(fid, 40)
	panel.select_detachment(fid)
	panel._on_lock_pressed()
	_check(bool(CampaignSquadPhase.get_parts(fid)["locked"]), "I: the panel's LOCK button locks the squad")
	panel._on_lock_pressed()
	_check(not bool(CampaignSquadPhase.get_parts(fid)["locked"]), "I: pressing it again unlocks the squad")
	panel._on_relief_pressed()
	_check(int(CampaignSquadPhase.get_parts(fid)["threshold"]) == 50, "I: RELIEF steps the threshold up by 10")
	CampaignSquadPhase.set_threshold(fid, 100)
	panel._on_relief_pressed()
	_check(int(CampaignSquadPhase.get_parts(fid)["threshold"]) == 0, "I: RELIEF wraps from 100 back to 0")
	panel.queue_free()


func _test_j_supply_line() -> void:
	# J. Supply line: a squad on a held block that reaches a base is supplied; on
	# an enemy block it is cut off and loses CUT_OFF_WEAR_PER_TURN per part.
	CampaignSquadPhase.reset()
	CampaignTurfWarManager.reset()
	# Test G wiped the garrison out, so J uses its own squad.
	var probe := "player_force_supply_probe"
	CampaignPlayerForce.register_detachment(probe, "blk_01", "", 2, 20)  # test G's war is still open; J is about supply, not war
	CampaignPlayerForce.set_node(probe, "blk_01")
	CampaignSquadPhase.set_parts(probe, 100, 100, 100)
	CampaignSquadPhase.set_threshold(probe, 0)
	var supplied := CampaignSquadPhase.run(99)
	_check(not supplied["cut_off"].has(probe), "J: a squad on the home base is supplied")
	CampaignPlayerForce.set_node(probe, "blk_24")
	CampaignSquadPhase.set_parts(probe, 100, 100, 100)
	var cut := CampaignSquadPhase.run(99)
	_check(cut["cut_off"].has(probe), "J: a squad on the enemy block (blk_24) is cut off")
	_check(int(CampaignSquadPhase.get_parts(probe)["readiness"]) == 95, "J: a cut-off squad loses 5 per part each turn")
	CampaignPlayerForce.set_node(probe, "blk_01")
	CampaignSquadPhase.set_parts(probe, 100, 100, 100)
	CampaignSquadPhase.set_threshold(probe, 40)


func _test_k_break_and_withdraw() -> void:
	# K. Break point comes from the leader's trait; a broken squad leaves its war.
	CampaignSquadPhase.reset()
	CampaignTurfWarManager.reset()
	var fid := "player_force_break_probe"
	CampaignPlayerForce.register_detachment(fid, "blk_01", "", 4, 40)
	CampaignSquadPhase.set_leader_trait(fid, "aggressive")
	_check(CampaignSquadPhase.break_point(fid) == 10, "K: an aggressive leader breaks at 10% readiness")
	CampaignSquadPhase.set_leader_trait(fid, "cautious")
	_check(CampaignSquadPhase.break_point(fid) == 45, "K: a cautious leader breaks at 45% readiness")
	CampaignSquadPhase.set_leader_trait(fid, "")
	_check(CampaignSquadPhase.break_point(fid) == 25, "K: with no leader the standard break is 25%")

	# A squad at 30% is fine for the standard leader but broken for a cautious one.
	CampaignSquadPhase.set_threshold(fid, 0)
	CampaignSquadPhase.set_parts(fid, 30, 30, 30)
	var ok := CampaignSquadPhase.run(99)
	_check(not ok["broken"].has(fid), "K: 30% is not broken for the standard leader")
	CampaignSquadPhase.set_leader_trait(fid, "cautious")
	CampaignSquadPhase.set_parts(fid, 30, 30, 30)
	var broke := CampaignSquadPhase.run(99)
	_check(broke["broken"].has(fid), "K: a cautious leader at 30% is broken")

	# A broken squad inside a war leaves that war.
	CampaignTerritory.set_controlled("terr_blk_05", "zeon")
	var wid := str(CampaignTurfWarManager.start_war("terr_blk_05", 6, 1).get("war_id", ""))
	CampaignPlayerForce.set_node(fid, "blk_05")
	CampaignSquadPhase.set_leader_trait(fid, "")
	CampaignSquadPhase.set_parts(fid, 100, 100, 100)
	CampaignSquadPhase.set_threshold(fid, 0)
	CampaignSquadPhase.run(99)
	_check(CampaignTurfWarManager.squad_war(fid) == wid, "K: a healthy squad on the war's block joins it")
	var attackers := int(CampaignTurfWarManager.get_war(wid).get("attacker_units", 0))
	CampaignSquadPhase.set_parts(fid, 5, 5, 5)
	var w := CampaignSquadPhase.run(99)
	_check(w["withdrew"].has(fid) and CampaignTurfWarManager.squad_war(fid) == "", "K: a broken squad withdraws from the war")
	_check(int(CampaignTurfWarManager.get_war(wid).get("attacker_units", 0)) < attackers, "K: its units leave the war's attackers")
