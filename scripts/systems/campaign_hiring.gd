class_name CampaignHiring
extends RefCounted

## ---------------------------------------------------------------------------
## HIRING AND SQUAD FORMATION — ADR 0004 step 1.
##
## Hire Grunts with credits, from anywhere, as long as the player holds at least
## one base. Total Grunts (manpower pool + Grunts already in player squads) may
## not exceed grunt_cap_per_base times the number of bases the player holds.
## Form a squad from pool Grunts (1 to squad_max_grunts) on a base the player
## holds; the squad stands on that base's block as a player detachment.
##
## Owners: CampaignPlayerManpowerPool (the pool), CampaignPlayerForce (squads),
## CampaignBase (who holds bases), CampaignC5Balance (numbers). This file only
## checks and calls them; it owns no state. Atomic: a rejected order changes
## nothing.
## ---------------------------------------------------------------------------

const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## Bases the player holds (controller is the player faction, not destroyed).
static func held_bases() -> Array:
	var out: Array = []
	var player := FactionSystem.get_player_faction()
	for b in CampaignBase.get_bases():
		var d: Dictionary = b
		if str(d.get("controller", "")) != player:
			continue
		if int(d.get("state", CampaignBase.BaseState.DESTROYED)) == CampaignBase.BaseState.DESTROYED:
			continue
		out.append(d)
	return out


## Grunts the player has in total: pool (available + committed) plus every
## active player squad's units.
static func total_grunts() -> int:
	var total := int(CampaignPlayerManpowerPool.get_state()["total"])
	for d in CampaignPlayerForce.get_detachments():
		if int((d as Dictionary).get("state", -1)) == CampaignPlayerForce.ForceState.ACTIVE:
			total += int((d as Dictionary).get("unit_count", 0))
	return total


## Most Grunts the player may hold: the cap of every held base added together.
static func capacity() -> int:
	return held_bases().size() * maxi(_balance().grunt_cap_per_base, 0)


## Hires `count` Grunts at the configured price. Anywhere, but needs a held base.
static func hire(count: int) -> Dictionary:
	if count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	if held_bases().is_empty():
		return {"ok": false, "reason": "no_base_held"}
	var cap := capacity()
	if total_grunts() + count > cap:
		return {"ok": false, "reason": "over_capacity", "capacity": cap, "total": total_grunts()}
	var cost := _balance().hire_cost_per_grunt
	var r := CampaignPlayerManpowerPool.hire(count, cost)
	r["capacity"] = cap
	return r


## Forms a squad of `count` pool Grunts on a base the player holds. The squad is
## a player detachment on that base's block, with strength per Grunt from the
## balance file. Returns the new squad's force_id.
static func form_squad(base_id: String, count: int) -> Dictionary:
	var bal := _balance()
	if count <= 0 or count > maxi(bal.squad_max_grunts, 1):
		return {"ok": false, "reason": "invalid_squad_size", "max": bal.squad_max_grunts}
	var base := CampaignBase.get_base(base_id)
	if base.is_empty():
		return {"ok": false, "reason": "unknown_base"}
	if not held_bases().has(base):
		return {"ok": false, "reason": "base_not_held"}
	var node_id := str(base.get("node_id", ""))
	if node_id == "":
		return {"ok": false, "reason": "base_has_no_node"}
	var available := int(CampaignPlayerManpowerPool.get_state()["available"])
	if count > available:
		return {"ok": false, "reason": "not_enough_grunts", "available": available}
	var slug := "%s_%d" % [base_id, CampaignPlayerForce.get_detachments().size() + 1]
	var force_id := CampaignPlayerForce.make_detachment_id(slug)
	if force_id == "" or CampaignPlayerForce.has_detachment(force_id):
		return {"ok": false, "reason": "invalid_squad_id"}
	var strength := count * maxi(bal.grunt_strength, 1)
	var registered := CampaignPlayerForce.register_detachment(force_id, node_id, base_id, count, strength)
	if registered == "":
		return {"ok": false, "reason": "registration_rejected"}
	var took := CampaignPlayerManpowerPool.assign_to_squad(count)
	if not bool(took.get("ok", false)):
		CampaignPlayerForce.remove_detachment(registered)
		return {"ok": false, "reason": str(took.get("reason", "pool_rejected"))}
	return {"ok": true, "reason": "squad_formed", "force_id": registered,
		"node_id": node_id, "base_id": base_id, "units": count, "strength": strength}
