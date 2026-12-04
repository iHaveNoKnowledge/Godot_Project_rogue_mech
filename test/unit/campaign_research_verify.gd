extends Node
## RESEARCH LINES VERIFY (ADR 0006 skeleton).
## A. Only Standard is unlocked at the start; the default model is Standard.
## B. A step needs its previous step; the first step of a line needs nothing else.
## C. A step costs data cores, rising by step; a short purse refuses and unlocks nothing.
## D. The default model is the highest tier unlocked; lines are independent.
## E. Unlocks survive a save round trip; malformed saves fall back to Standard.

const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("RESEARCH OK: " + name)
	else:
		_fails += 1
		printerr("RESEARCH FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	CampaignResearch.reset()
	GlobalData.currency.data_cores = 100
	_check(CampaignResearch.get_unlocked() == ["standard"] and CampaignResearch.default_model() == "standard", "A: only Standard is unlocked at the start, and it is the default")

	_check(not bool(CampaignResearch.research("bastion_2").get("ok", true)), "B: MKII cannot be researched before BASTION")
	var step1 := CampaignResearch.research("bastion_1")
	_check(bool(step1.get("ok", false)), "B: BASTION (first step) can be researched from Standard")
	_check(not bool(CampaignResearch.research("bastion_1").get("ok", true)), "B: an unlocked step cannot be researched twice")

	var before := GlobalData.currency.data_cores
	var step2 := CampaignResearch.research("bastion_2")
	_check(bool(step2.get("ok", false)) and int(step2.get("cost", 0)) == 2, "C: BASTION MKII costs 2 data cores")
	_check(GlobalData.currency.data_cores == before - 2, "C: the cost is taken from data cores")
	GlobalData.currency.data_cores = 0
	_check(str(CampaignResearch.research("bastion_3").get("reason")) == "insufficient_data_cores" and not CampaignResearch.is_unlocked("bastion_3"), "C: a short purse refuses the step and unlocks nothing")

	GlobalData.currency.data_cores = 100
	_check(bool(CampaignResearch.research("raptor_1").get("ok", false)), "D: RAPTOR's first step is independent of BASTION")
	_check(CampaignResearch.default_model() == "bastion_2", "D: the default is the highest tier unlocked (BASTION MKII, tier 2)")
	_check(CampaignResearch.next_step("raptor") == "raptor_2", "D: RAPTOR's next step is MKII")

	var data := CampaignResearch.serialize()
	CampaignResearch.reset()
	CampaignResearch.deserialize(data)
	_check(CampaignResearch.is_unlocked("bastion_2") and CampaignResearch.is_unlocked("raptor_1"), "E: unlocks survive a save round trip")
	CampaignResearch.deserialize({"unlocked": ["nonsense", "bastion_3"]})
	_check(CampaignResearch.get_unlocked() == ["standard"], "E: a malformed save falls back to Standard (bastion_3 needs its steps)")
	CampaignResearch.reset()

	print("CAMPAIGN_RESEARCH_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
