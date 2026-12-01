class_name CampaignTurfCombatBridge
extends RefCounted

## ---------------------------------------------------------------------------
## CAMPAIGN TURF COMBAT BRIDGE — Phase C5-H live wiring (OPEN_ISSUES C5-14).
##
## Correlates one Turf War Mecha engagement with its tactical result, the same
## way CampaignAttackBridge does for attacks. Exactly one pending slot exists:
## war_id -> {war_id, withdraw_heat}. Entry deploys the Mecha through the
## authoritative CampaignTurfWarManager.deploy_mecha, then the caller enters
## tactical combat. The result is mapped onto apply_tactical_result:
##
##   EventBus.combat_ended(true)      -> {winner: player, reason: victory}
##   EventBus.combat_ended(false)     -> {winner: enemy,  reason: destroyed}
##   EventBus.combat_escaped()        -> {winner: enemy,  reason: withdrew}
##   abandon_engagement() (exit funnel without a result signal) -> withdrew
##   recover_stranded() (deployed war with no live slot, e.g. after a crash)
##                                    -> withdrew
##
## Only withdrawal adds Strategic Heat. The Mecha can never re-enter the same
## war (enforced by the manager). Validation runs before any slot is cleared,
## and every combat exit clears the slot, so a stale slot never survives into a
## later, unrelated combat.
##
## Mutual exclusion: an engagement is refused while an attack or a base defence
## engagement is pending, and those entries refuse while this slot is live.
## ---------------------------------------------------------------------------

## Pending engagement keyed by war id (at most one entry is ever stored).
static var _pending: Dictionary = {}
static var _hook_connected: bool = false


## Clears the pending slot and hook flag. Wars in the manager are untouched.
static func clear_live_state() -> void:
	_pending.clear()
	_hook_connected = false


## Returns the war id of the live engagement, or "" when none is tracked.
static func get_pending_war_id() -> String:
	for wid in _pending:
		return str(wid)
	return ""


## Deploys the Mecha into a war and records the engagement. The caller enters
## tactical combat afterwards. config: {"withdraw_heat": int >= 0}.
## Refused (with no state change) while another engagement is live, while an
## attack or defence engagement is pending, or when the manager refuses the
## deployment.
static func begin_engagement(war_id: String, config: Dictionary) -> Dictionary:
	if get_pending_war_id() != "":
		return {"ok": false, "reason": "engagement_already_live", "war_id": war_id}
	if CampaignAttackBridge.get_pending_attack_battle_id() != "" \
			or CampaignBaseDefense.get_pending_defense_battle_id() != "":
		return {"ok": false, "reason": "other_engagement_live", "war_id": war_id}
	var heat := int(config.get("withdraw_heat", 0))
	if heat < 0:
		return {"ok": false, "reason": "invalid_heat", "war_id": war_id}
	var deployed := CampaignTurfWarManager.deploy_mecha(war_id)
	if not bool(deployed.get("ok", false)):
		return {"ok": false, "reason": str(deployed.get("reason", "deploy_refused")), "war_id": war_id}
	_pending[war_id] = {"war_id": war_id, "withdraw_heat": heat}
	ensure_result_hook()
	return {"ok": true, "reason": "mecha_deployed", "war_id": war_id}


## Subscribes the result applier to the tactical result signals. Idempotent.
static func ensure_result_hook() -> void:
	if _hook_connected:
		return
	var ended_hook := Callable(CampaignTurfCombatBridge, "_on_turf_combat_ended")
	if not EventBus.combat_ended.is_connected(ended_hook):
		EventBus.combat_ended.connect(ended_hook)
	var escaped_hook := Callable(CampaignTurfCombatBridge, "_on_turf_combat_escaped")
	if not EventBus.combat_escaped.is_connected(escaped_hook):
		EventBus.combat_escaped.connect(escaped_hook)
	_hook_connected = true


## Applier for combat_ended. A tactical victory ends the Turf War in the
## player's favour. A defeat costs the Mecha as one unit and the war goes on.
static func _on_turf_combat_ended(victory: bool) -> void:
	if victory:
		_settle({"winner": "player", "reason": "victory"})
	else:
		_settle({"winner": "enemy", "reason": "destroyed"})


## Escape is a withdrawal: it adds Strategic Heat and the Mecha is lost.
static func _on_turf_combat_escaped() -> void:
	_settle({"winner": "enemy", "reason": "withdrew"})


## Exit funnel for combat exits that emit no result signal (pause abandon).
## Treated as a withdrawal so the war can never be left stuck in "deployed".
## Returns true when a live engagement was settled.
static func abandon_engagement() -> bool:
	if get_pending_war_id() == "":
		return false
	_settle({"winner": "enemy", "reason": "withdrew"})
	return true


## Settles every war still marked "deployed" that has no live slot. Such a war
## can only come from an exit that skipped every funnel (a crash or forced
## quit). Withdrawal is the safe default. Returns the number of wars settled.
static func recover_stranded() -> int:
	var settled := 0
	var config := CampaignC5Balance.load_default().tactical_config()
	for w in CampaignTurfWarManager.get_wars():
		var wid := str((w as Dictionary).get("id", ""))
		if str((w as Dictionary).get("mecha_status", "none")) != "deployed":
			continue
		if _pending.has(wid):
			continue
		var r := CampaignTurfWarManager.apply_tactical_result(
			wid, {"winner": "enemy", "reason": "withdrew"}, config)
		if bool(r.get("ok", false)):
			settled += 1
	return settled


## Consumes the live slot and applies the result. The slot is cleared even if
## the manager rejects the result, so a dead engagement can never block entry.
static func _settle(result: Dictionary) -> Dictionary:
	var wid := get_pending_war_id()
	if wid == "":
		return {}
	var ctx: Dictionary = _pending[wid]
	_pending.erase(wid)
	return CampaignTurfWarManager.apply_tactical_result(
		wid, result, {"withdraw_heat": int(ctx.get("withdraw_heat", 0))})
