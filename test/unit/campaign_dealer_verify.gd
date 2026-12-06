extends Node
## ARMS DEALER VERIFY (ADR 0006: parts bought from a dealer that appears on the map).
## A. A dealer appears on a block that is not a player base, and leaves after its days.
## B. Trading needs the convoy at the dealer's block; a purchase ends the visit (one part per visit).
## C. Install: the part is ready at once, paid in credits; at most one install per day.
## D. Research: paid in credits and data cores; it waits in production, and nobody can use it
##    until the research days have passed and the convoy is at a held base.
## E. Delivery: the cargo reaches the inventory only at a held base.
## F. A purchase the player cannot afford changes nothing.
## G. The dealer and its cargo survive a save round-trip.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignDealer = preload("res://scripts/systems/campaign_dealer.gd")
const CampaignPilotPoints = preload("res://scripts/systems/campaign_pilot_points.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("DEALER OK: " + name)
	else:
		_fails += 1
		printerr("DEALER FAIL: " + name)


func _is_base_node(node_id: String) -> bool:
	for b in CampaignBase.get_bases():
		if str((b as Dictionary).get("node_id", "")) == node_id and str((b as Dictionary).get("controller", "")) == FactionSystem.get_player_faction():
			return true
	return false


## Advances days until a dealer is out (a seeded roll, so the same days every run).
func _until_dealer() -> String:
	for i in range(80):
		CampaignDealer.process_turn(i + 1)
		if CampaignDealer.dealer_node() != "":
			return CampaignDealer.dealer_node()
	return ""


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignDealer.clear()
	CampaignDealer.set_rng_seed(4242)
	CampaignPilotPoints.clear()
	GlobalData.currency.credits = 5000
	GlobalData.currency.data_cores = 5
	var home := "blk_01"
	CampaignPlayerMovement.set_current_node_id(home)

	# A: a dealer appears away from the player's bases, and leaves after its days.
	var node := _until_dealer()
	_check(node != "", "A: a dealer appears within 80 days")
	_check(node != "" and not _is_base_node(node) and node != home, "A: the dealer is on a block that is not a player base (%s)" % node)
	var stay := maxi(CampaignC5Balance.load_default().dealer_stay_turns, 1)
	var offer := CampaignDealer.offer_at(node)
	_check(not offer.is_empty() and int(offer.get("price", 0)) == CampaignC5Balance.load_default().dealer_price, "A: the dealer offers one part at the balance price")
	for i in range(stay - 1):
		CampaignDealer.process_turn(900 + i)
	_check(CampaignDealer.dealer_node() == node, "A: the dealer stays for its days (%d)" % stay)
	CampaignDealer.process_turn(999)
	_check(CampaignDealer.dealer_node() == "", "A: the dealer leaves after its days")

	# B: trading needs the convoy at the dealer's block.
	var at := _until_dealer()
	_check(at != "", "B: a dealer appears again")
	var away := CampaignDealer.buy(at, "install")
	_check(str(away.get("reason", "")) == "convoy_not_here", "B: a convoy elsewhere cannot trade")
	CampaignPlayerMovement.set_current_node_id(at)
	var credits0 := GlobalData.currency.credits
	var points0 := CampaignPilotPoints.points_left()
	var bought := CampaignDealer.buy(at, "install")
	_check(bool(bought.get("ok", false)) and str(bought.get("mode", "")) == "install", "B: the convoy at the dealer buys a part")
	_check(CampaignDealer.dealer_node() == "" and CampaignDealer.offer_at(at).is_empty(), "B: one part per visit: the dealer leaves after a purchase")
	_check(GlobalData.currency.credits == credits0 - CampaignC5Balance.load_default().dealer_price, "B: the purchase is paid in credits")
	_check(CampaignPilotPoints.points_left() == points0 - 1, "B: the purchase costs one pilot action point")
	CampaignPlayerMovement.set_current_node_id(home)

	# C: install is limited to one per day; the second install that day is refused.
	var cargo := CampaignDealer.get_cargo()
	_check(cargo.size() == 1 and str((cargo[0] as Dictionary).get("mode", "")) == "install", "C: the bought part waits in the convoy's cargo")
	CampaignDealer._dealer = {"node_id": home, "turns_left": 2, "offer": {"kind": "armour", "part_id": "line_body", "name": "Test", "price": 10, "cores": 1}, "visit_turn": 0}
	CampaignPlayerMovement.set_current_node_id(home)
	var second := CampaignDealer.buy(home, "install")
	_check(str(second.get("reason", "")) == "install_limit", "C: a second install in the same day is refused")
	var research_again := CampaignDealer.buy(home, "research")
	_check(bool(research_again.get("ok", false)), "C: research is not limited by the install limit")
	CampaignDealer.clear()

	# D: research is paid in credits and data cores, and waits in production.
	CampaignDealer.set_rng_seed(777)
	var node_r := _until_dealer()
	CampaignPlayerMovement.set_current_node_id(node_r)
	var cores0 := GlobalData.currency.data_cores
	var cred1 := GlobalData.currency.credits
	var res := CampaignDealer.buy(node_r, "research")
	_check(bool(res.get("ok", false)) and GlobalData.currency.data_cores == cores0 - 1, "D: research costs one data core (the tier of the part)")
	_check(GlobalData.currency.credits == cred1 - CampaignC5Balance.load_default().dealer_price, "D: research is paid in credits too")
	var waiting := CampaignDealer.get_cargo()
	var research_days := maxi(CampaignC5Balance.load_default().dealer_research_turns, 0)
	_check(waiting.size() == 1 and int((waiting[0] as Dictionary).get("turns_left", -1)) == research_days, "D: the part is in production for %d days" % research_days)

	# E: delivery only at a held base, and only when the research is finished.
	CampaignPlayerMovement.set_current_node_id(home)
	var armour_before := GlobalData.weapons.armor_inventory.size() + GlobalData.weapons.weapon_inventory.size()
	var early := CampaignDealer.deliver_at(home)
	_check((early.get("delivered", []) as Array).is_empty() and CampaignDealer.get_cargo().size() == 1, "E: a part in production is not delivered yet")
	for i in range(research_days):
		CampaignDealer.process_turn(1000 + i)
	var done := CampaignDealer.deliver_at(home)
	_check((done.get("delivered", []) as Array).size() == 1 and CampaignDealer.get_cargo().is_empty(), "E: the finished part is delivered at a held base")
	var armour_after := GlobalData.weapons.armor_inventory.size() + GlobalData.weapons.weapon_inventory.size()
	_check(armour_after == armour_before + 1, "E: the delivered part is in the inventory")
	CampaignDealer.clear()
	CampaignDealer.set_rng_seed(9)
	var node_f := _until_dealer()
	CampaignPlayerMovement.set_current_node_id(node_f)
	CampaignDealer.buy(node_f, "install")
	var off_base := CampaignDealer.deliver_at(node_f)
	_check((off_base.get("delivered", []) as Array).is_empty() and CampaignDealer.get_cargo().size() == 1, "E: an install part is not delivered away from a base")
	CampaignPlayerMovement.set_current_node_id(home)
	_check((CampaignDealer.deliver_at(home).get("delivered", []) as Array).size() == 1, "E: the convoy delivers it at its base")

	# F: a purchase the player cannot afford changes nothing.
	CampaignDealer.clear()
	CampaignDealer.set_rng_seed(31)
	var node_p := _until_dealer()
	CampaignPlayerMovement.set_current_node_id(node_p)
	GlobalData.currency.credits = 1
	var poor := CampaignDealer.buy(node_p, "install")
	_check(str(poor.get("reason", "")) == "insufficient_credits" and CampaignDealer.dealer_node() == node_p and CampaignDealer.get_cargo().is_empty(), "F: an unaffordable purchase changes nothing (the dealer stays)")
	GlobalData.currency.credits = 5000

	# G: the dealer and its cargo survive a save round-trip.
	var before_dealer := str(CampaignDealer.get_dealer())
	var before_cargo := str(CampaignDealer.get_cargo())
	var data := CampaignDealer.serialize()
	CampaignDealer.clear()
	CampaignDealer.deserialize(data)
	_check(str(CampaignDealer.get_dealer()) == before_dealer and str(CampaignDealer.get_cargo()) == before_cargo, "G: the dealer and its cargo survive a save round-trip")

	if _save_backup != "":
		var fh := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if fh != null:
			fh.store_string(_save_backup)
			fh.close()
	print("CAMPAIGN_DEALER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
