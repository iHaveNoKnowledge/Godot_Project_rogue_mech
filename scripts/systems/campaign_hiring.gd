class_name CampaignHiring
extends RefCounted

## ---------------------------------------------------------------------------
## SQUAD FORMATION — ADR 0005 step 1 (pilots only).
##
## The troops are pilots. A squad is formed from 1 to squad_max_grunts pilots
## from the pilot pool, on a base the player holds. The first pilot named is the
## squad leader: the squad takes that pilot's trait, so the leader's personality
## sets the squad's break point (ADR 0004). Each pilot's strength in a squad is
## grunt_strength (balance file) until pilot HP is built (ADR 0005 step 3).
##
## Owners: CampaignPilotPool (who is waiting), CampaignPlayerForce (the squad),
## CampaignBase (held bases), CampaignSquadPhase (leader and break point).
## Atomic: a rejected order changes nothing.
## ---------------------------------------------------------------------------

const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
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


## Forms a squad from the named pilots (ids from the pilot pool). pilot_ids[0] is
## the leader. Returns the new squad's force_id.
static func form_squad(base_id: String, pilot_ids: Array) -> Dictionary:
	var max_size := maxi(_balance().squad_max_grunts, 1)
	var n := pilot_ids.size()
	if n <= 0 or n > max_size:
		return {"ok": false, "reason": "invalid_squad_size", "max": max_size}
	var base := CampaignBase.get_base(base_id)
	if base.is_empty():
		return {"ok": false, "reason": "unknown_base"}
	if not held_bases().has(base):
		return {"ok": false, "reason": "base_not_held"}
	var node_id := str(base.get("node_id", ""))
	if node_id == "":
		return {"ok": false, "reason": "base_has_no_node"}
	# Every pilot must be waiting in the pool, and none may be named twice.
	var waiting := {}
	for p in CampaignPilotPool.get_pool():
		waiting[str((p as Dictionary).get("id", ""))] = p
	var seen := {}
	for pid in pilot_ids:
		var key := str(pid)
		if seen.has(key):
			return {"ok": false, "reason": "duplicate_pilot", "pilot_id": key}
		if not waiting.has(key):
			return {"ok": false, "reason": "unknown_pilot", "pilot_id": key}
		seen[key] = true
	var slug := "%s_%d" % [base_id, CampaignPlayerForce.get_detachments().size() + 1]
	var force_id := CampaignPlayerForce.make_detachment_id(slug)
	if force_id == "" or CampaignPlayerForce.has_detachment(force_id):
		return {"ok": false, "reason": "invalid_squad_id"}
	var strength := n * maxi(_balance().grunt_strength, 1)
	var registered := CampaignPlayerForce.register_detachment(force_id, node_id, base_id, n, strength)
	if registered == "":
		return {"ok": false, "reason": "registration_rejected"}
	var leader: Dictionary = waiting[str(pilot_ids[0])]
	CampaignSquadPhase.set_leader_pilot(registered, leader)
	CampaignSquadPhase.set_leader_trait(registered, str(leader.get("trait", "")))
	var crew_pilots: Array = []
	for pid in pilot_ids:
		crew_pilots.append(waiting[str(pid)])
	CampaignSquadPhase.set_crew(registered, crew_pilots)
	for pid in pilot_ids:
		CampaignPilotPool.take(str(pid))
	return {"ok": true, "reason": "squad_formed", "force_id": registered,
		"node_id": node_id, "base_id": base_id, "units": n, "strength": strength,
		"leader_id": str(leader.get("id", ""))}
