class_name CampaignTurfWarManager
extends RefCounted

const CampaignPlayerManpowerPool = preload("res://scripts/systems/campaign_player_manpower_pool.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignStrategicHeat = preload("res://scripts/systems/campaign_strategic_heat.gd")
const CampaignAutoBattle = preload("res://scripts/systems/campaign_auto_battle.gd")
const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")

## ---------------------------------------------------------------------------
## TURF WAR LIFECYCLE OWNER — Phase C5-F (plan §4.3).
##
## Owns active Turf Wars: start, persistence across day boundaries, and
## read-only queries. A war never flips ownership by time passing. Ownership
## changes only through resolution in C5-G.
##
## Start prerequisites (all enforced, atomic):
##   - Target territory exists and is controlled by a non-player faction.
##   - Target is adjacent to a territory the player controls.
##   - Target is not already CONTESTED (one war per territory).
##   - Defender Force Count > 0.
##
## Authority boundaries:
##   - Territory control is written only through CampaignTerritory.
##   - Grunt commitment belongs to CampaignPlayerManpowerPool (C5-E), not here.
##   - No combat math here (C5-G). No tactical bridge here (C5-H).
## ---------------------------------------------------------------------------

const STATE_ACTIVE := "active"
const STATE_RESOLVED_WON := "resolved_won"
const STATE_RESOLVED_LOST := "resolved_lost"
const STATE_RESOLVED_MUTUAL := "resolved_mutual"

static var _wars: Dictionary = {}
static var _next_id: int = 1


static func reset() -> void:
	_wars.clear()
	_next_id = 1


## Read-only precheck for starting a war on `territory_id` (no state change).
## Returns {ok, reason}. Mirrors start_war's prerequisites.
static func can_start_war(territory_id: String) -> Dictionary:
	var tid := territory_id.strip_edges()
	if tid == "" or not CampaignTerritory.has_territory(tid):
		return {"ok": false, "reason": "unknown_territory"}
	var player := FactionSystem.get_player_faction()
	var defender := CampaignTerritory.get_controller(tid)
	if CampaignTerritory.get_control_state(tid) == CampaignTerritory.ControlState.CONTESTED:
		return {"ok": false, "reason": "already_contested"}
	if defender == "" or defender == player:
		return {"ok": false, "reason": "not_enemy_controlled"}
	if not _adjacent_to_player(tid, player):
		return {"ok": false, "reason": "not_adjacent"}
	return {"ok": true, "reason": ""}


## Starts a Turf War against `territory_id` with `defender_units` defenders.
## Returns {ok, reason, war_id}. Atomic: nothing changes on rejection.
static func start_war(territory_id: String, defender_units: int, segment_days: int = 1) -> Dictionary:
	var tid := territory_id.strip_edges()
	if tid == "" or not CampaignTerritory.has_territory(tid):
		return {"ok": false, "reason": "unknown_territory", "war_id": ""}
	if defender_units <= 0:
		return {"ok": false, "reason": "no_defenders", "war_id": ""}
	if segment_days < 1:
		return {"ok": false, "reason": "invalid_segment", "war_id": ""}
	var player := FactionSystem.get_player_faction()
	var defender := CampaignTerritory.get_controller(tid)
	if CampaignTerritory.get_control_state(tid) == CampaignTerritory.ControlState.CONTESTED:
		return {"ok": false, "reason": "already_contested", "war_id": ""}
	if defender == "" or defender == player:
		return {"ok": false, "reason": "not_enemy_controlled", "war_id": ""}
	if get_war_for_territory(tid).size() > 0:
		return {"ok": false, "reason": "already_contested", "war_id": ""}
	if not _adjacent_to_player(tid, player):
		return {"ok": false, "reason": "not_adjacent", "war_id": ""}
	if not CampaignTerritory.set_contested(tid, [player, defender]):
		return {"ok": false, "reason": "control_update_failed", "war_id": ""}

	var war_id := "war_%03d" % _next_id
	_next_id += 1
	_wars[war_id] = {
		"id": war_id,
		"territory_id": tid,
		"attacker_faction": player,
		"defender_faction": defender,
		"defender_units": defender_units,
		"state": STATE_ACTIVE,
		"elapsed_days": 0,
		"committed_grunts": 0,
		"attacker_units": 0,
		"rounds": 0,
		"mecha_status": "none",
		"segment_length": segment_days,
		"segment_days_elapsed": 0,
		"segments_elapsed": 0,
		"pending": [],
		"pending_grunts": 0,
	}
	return {"ok": true, "reason": "", "war_id": war_id}


## Day-boundary tick. Active wars age one day and stay CONTESTED. Ownership is
## never changed here.
static func advance_day() -> int:
	var aged := 0
	for wid in _wars:
		var w: Dictionary = _wars[wid]
		if str(w.get("state", "")) != STATE_ACTIVE:
			continue
		w["elapsed_days"] = int(w.get("elapsed_days", 0)) + 1
		aged += 1
		_tick_segment(w)
	return aged


static func get_war(war_id: String) -> Dictionary:
	if not _wars.has(war_id):
		return {}
	return (_wars[war_id] as Dictionary).duplicate(true)


## Returns every war record, sorted by id, as copies.
static func get_wars() -> Array:
	var ids := _wars.keys()
	ids.sort()
	var out: Array = []
	for wid in ids:
		out.append((_wars[wid] as Dictionary).duplicate(true))
	return out


static func get_active_wars() -> Array:
	var out: Array = []
	for w in get_wars():
		if str((w as Dictionary).get("state", "")) == STATE_ACTIVE:
			out.append(w)
	return out


## Returns the active war record(s) for a territory (empty when none).
static func get_war_for_territory(territory_id: String) -> Array:
	var out: Array = []
	for w in get_wars():
		var d: Dictionary = w
		if str(d.get("territory_id", "")) == territory_id and str(d.get("state", "")) == STATE_ACTIVE:
			out.append(d)
	return out


## Serialization for SaveGameIO (C5-J). Legacy-safe restore.
static func serialize() -> Dictionary:
	return {"wars": get_wars(), "next_id": _next_id}


static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var raw = d.get("wars", [])
	if raw is Array:
		for entry in raw:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) != "":
				var rec: Dictionary = (entry as Dictionary).duplicate(true)
				_wars[str(rec["id"])] = rec
	_next_id = maxi(int(d.get("next_id", 1)), 1)


static func _adjacent_to_player(territory_id: String, player: String) -> bool:
	for n in CampaignTerritory.get_neighbors(territory_id):
		var nid := str(n)
		if CampaignTerritory.is_controlled(nid) and CampaignTerritory.get_controller(nid) == player:
			return true
	return false


## Commits `count` Grunts from the manpower pool to an active war (C5-G). The
## pool moves them to committed; the war carries them as attacker units.
static func commit_grunts(war_id: String, count: int, travel_days: int = 0) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if travel_days < 0 or count <= 0:
		return {"ok": false, "reason": "invalid_amount"}
	var r := CampaignPlayerManpowerPool.commit(count)
	if not bool(r.get("ok", false)):
		return r
	if travel_days == 0:
		w["committed_grunts"] = int(w.get("committed_grunts", 0)) + count
		w["attacker_units"] = int(w.get("attacker_units", 0)) + count
	else:
		# Committed Grunts leave the pool now and fight only after they arrive at a
		# Battle Segment boundary. If the war is decided first, they return in full.
		_pending(w).append({"kind": "grunt", "count": count, "days_left": travel_days})
		w["pending_grunts"] = int(w.get("pending_grunts", 0)) + count
	return {"ok": true, "reason": "", "committed_grunts": int(w.get("committed_grunts", 0)),
		"pending_grunts": int(w.get("pending_grunts", 0))}


## A player squad on the war's block joins the attackers and STAYS on the map
## (ADR 0004 step 1). Its units count in attacker_units; the war's round and
## auto-battle losses are shared back onto the squad (_apply_attacker_losses).
## The squad leaves the war when the war is decided (_finish clears the ledger).
static func join_squad(war_id: String, force_id: String, units: int) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if units <= 0 or force_id == "":
		return {"ok": false, "reason": "invalid_amount"}
	if squad_war(force_id) != "":
		return {"ok": false, "reason": "already_in_war"}
	_squad_ledger(w)[force_id] = units
	w["attacker_units"] = int(w.get("attacker_units", 0)) + units
	return {"ok": true, "reason": "", "attacker_units": int(w["attacker_units"])}


## The war a squad is fighting in, or "" when it is not in one.
static func squad_war(force_id: String) -> String:
	for wid in _wars:
		var w: Dictionary = _wars[wid]
		if str(w.get("state", "")) == STATE_ACTIVE and _squad_ledger(w).has(force_id):
			return str(wid)
	return ""


## Takes a squad out of a war it is fighting in (a broken squad falls back).
## Its remaining units leave attacker_units. Atomic.
static func withdraw_squad(war_id: String, force_id: String) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	var ledger := _squad_ledger(w)
	if not ledger.has(force_id):
		return {"ok": false, "reason": "not_in_war"}
	var units := int(ledger[force_id])
	ledger.erase(force_id)
	w["attacker_units"] = maxi(0, int(w.get("attacker_units", 0)) - units)
	return {"ok": true, "reason": "", "units": units}


static func squads_in_war(war_id: String) -> Dictionary:
	if not _wars.has(war_id):
		return {}
	return _squad_ledger(_wars[war_id]).duplicate()


static func _squad_ledger(w: Dictionary) -> Dictionary:
	if not (w.get("squads") is Dictionary):
		w["squads"] = {}
	return w["squads"]


## Shares attacker losses between joined squads and the grunts. Each squad loses
## its share of the total (rounded up) through CampaignPlayerForce.apply_casualties.
## A squad wiped out leaves the ledger.
static func _apply_attacker_losses(w: Dictionary, before: int, after: int) -> void:
	var loss := before - after
	var ledger := _squad_ledger(w)
	if loss <= 0 or before <= 0 or ledger.is_empty():
		return
	var ids := ledger.keys()
	ids.sort()
	for fid in ids:
		var units := int(ledger[fid])
		var share := mini(units, int(ceil(float(loss) * float(units) / float(before))))
		if share <= 0:
			continue
		var d := CampaignPlayerForce.get_detachment(fid)
		var have := int(d.get("unit_count", 0))
		var strength := int(d.get("strength", 0))
		if have <= 0:
			ledger.erase(fid)
			continue
		var strength_loss := int(round(float(share) * float(strength) / float(have)))
		CampaignPlayerForce.apply_casualties(fid, strength_loss)
		var left := int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0))
		if left <= 0 or int(CampaignPlayerForce.get_detachment(fid).get("state", 0)) == CampaignPlayerForce.ForceState.DISABLED:
			ledger.erase(fid)
		else:
			ledger[fid] = left


## Settles a round from counts that were worked out elsewhere (pilot rounds,
## ADR 0005 step 4). Same outcome rules as resolve_round. Also tidies the squad
## ledger: squads that died or left are dropped; the rest carry their unit count.
static func settle_counts(war_id: String, attackers: int, defenders: int) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	var a := maxi(attackers, 0)
	var d := maxi(defenders, 0)
	w["attacker_units"] = a
	w["defender_units"] = d
	w["rounds"] = int(w.get("rounds", 0)) + 1
	var ledger := _squad_ledger(w)
	for fid in ledger.keys():
		if not CampaignPlayerForce.has_detachment(fid) or int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0)) <= 0 				or int(CampaignPlayerForce.get_detachment(fid).get("state", 0)) == CampaignPlayerForce.ForceState.DISABLED:
			ledger.erase(fid)
		else:
			ledger[fid] = int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0))
	var tid := str(w.get("territory_id", ""))
	var outcome := "ongoing"
	if d <= 0 and a > 0:
		outcome = "victory"
		CampaignTerritory.set_controlled(tid, str(w.get("attacker_faction", "")))
		_finish(w, STATE_RESOLVED_WON, a)
	elif d <= 0 and a <= 0:
		outcome = "mutual"
		CampaignTerritory.set_uncontrolled(tid)
		_finish(w, STATE_RESOLVED_MUTUAL, 0)
	elif a <= 0:
		outcome = "defeat"
		CampaignTerritory.set_controlled(tid, str(w.get("defender_faction", "")))
		_finish(w, STATE_RESOLVED_LOST, 0)
	return {"ok": true, "reason": "", "outcome": outcome, "attacker_units": a, "defender_units": d}


## Queues an NPC reinforcement. It joins the defender at a Battle Segment
## boundary after travel_days. Zero travel joins immediately.
static func queue_npc_reinforcement(war_id: String, count: int, travel_days: int = 0) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if count <= 0 or travel_days < 0:
		return {"ok": false, "reason": "invalid_amount"}
	if travel_days == 0:
		w["defender_units"] = int(w.get("defender_units", 0)) + count
	else:
		_pending(w).append({"kind": "npc", "count": count, "days_left": travel_days})
	return {"ok": true, "reason": "", "defender_units": int(w.get("defender_units", 0))}


## Advances one Battle Segment day for a war: travel counts down, and when the
## segment elapses, arrivals whose travel is done join the fight.
static func _tick_segment(w: Dictionary) -> void:
	for p in _pending(w):
		(p as Dictionary)["days_left"] = int((p as Dictionary).get("days_left", 0)) - 1
	w["segment_days_elapsed"] = int(w.get("segment_days_elapsed", 0)) + 1
	if int(w["segment_days_elapsed"]) < int(w.get("segment_length", 1)):
		return
	w["segment_days_elapsed"] = 0
	w["segments_elapsed"] = int(w.get("segments_elapsed", 0)) + 1
	var still: Array = []
	for p in _pending(w):
		var entry: Dictionary = p
		if int(entry.get("days_left", 0)) > 0:
			still.append(entry)
			continue
		var n := int(entry.get("count", 0))
		if str(entry.get("kind", "")) == "grunt":
			w["committed_grunts"] = int(w.get("committed_grunts", 0)) + n
			w["attacker_units"] = int(w.get("attacker_units", 0)) + n
			w["pending_grunts"] = int(w.get("pending_grunts", 0)) - n
		else:
			w["defender_units"] = int(w.get("defender_units", 0)) + n
	w["pending"] = still


static func _pending(w: Dictionary) -> Array:
	if not (w.get("pending") is Array):
		w["pending"] = []
	return w["pending"]


## Resolves one combat round (C5-G). Force Counts carry over. Both sides lose
## ceil(opposing count * loss_rate), capped at their own count, from the counts
## at the start of the round.
##
## Ownership: victory (defender 0, attacker > 0) gives the territory to the
## attacker. Defeat (attacker 0), including a tie at 0 and 0, leaves it with
## the defender. Only verified victory changes ownership.
##
## config: {"loss_rate": float in (0, 1]} (configuration, not hardcoded here).
static func resolve_round(war_id: String, config: Dictionary) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	var rate := float(config.get("loss_rate", 0.0))
	if rate <= 0.0 or rate > 1.0:
		return {"ok": false, "reason": "invalid_loss_rate"}
	var a_pre := int(w.get("attacker_units", 0))
	var d_pre := int(w.get("defender_units", 0))
	if a_pre <= 0:
		return {"ok": false, "reason": "no_attackers"}
	if d_pre <= 0:
		return {"ok": false, "reason": "no_defenders"}

	var d_loss := mini(d_pre, _ceil_loss(a_pre, rate))
	var a_loss := mini(a_pre, _ceil_loss(d_pre, rate))
	var a := a_pre - a_loss
	var d := d_pre - d_loss
	w["attacker_units"] = a
	w["defender_units"] = d
	_apply_attacker_losses(w, a_pre, a)
	w["rounds"] = int(w.get("rounds", 0)) + 1

	var tid := str(w.get("territory_id", ""))
	var outcome := "ongoing"
	if d <= 0 and a > 0:
		outcome = "victory"
	elif d <= 0 and a <= 0:
		outcome = "mutual"
	elif a <= 0:
		outcome = "defeat"

	if outcome == "victory":
		CampaignTerritory.set_controlled(tid, str(w.get("attacker_faction", "")))
		_finish(w, STATE_RESOLVED_WON, a)
	elif outcome == "mutual":
		# Both sides wiped out in the same round: the defender is beaten too, so the
		# territory is left empty (UNCONTROLLED) rather than handed to either side.
		CampaignTerritory.set_uncontrolled(tid)
		_finish(w, STATE_RESOLVED_MUTUAL, 0)
	elif outcome == "defeat":
		CampaignTerritory.set_controlled(tid, str(w.get("defender_faction", "")))
		_finish(w, STATE_RESOLVED_LOST, a)

	return {
		"ok": true, "reason": "", "outcome": outcome,
		"round": int(w["rounds"]),
		"attacker_units": a, "defender_units": d,
		"attacker_losses": a_loss, "defender_losses": d_loss,
	}


static func _finish(w: Dictionary, state: String, survivors: int) -> void:
	# Grunts still travelling return to the pool in full (C5-10).
	var travelling := int(w.get("pending_grunts", 0))
	if travelling > 0:
		CampaignPlayerManpowerPool.return_committed(travelling)
	w["pending"] = []
	w["pending_grunts"] = 0
	var committed := int(w.get("committed_grunts", 0))
	if committed > 0:
		CampaignPlayerManpowerPool.resolve(committed, mini(survivors, committed))
	w["committed_grunts"] = 0
	w["squads"] = {}
	w["state"] = state


static func _ceil_loss(count: int, rate: float) -> int:
	return maxi(1, ceili(float(count) * rate - 0.000000001))


## Deploys the player's customized Mecha into an active war (C5-H). The Mecha
## counts as one attacker unit. It can be deployed once per war. After it is
## lost or withdrawn it cannot re-enter the same battle.
static func deploy_mecha(war_id: String) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if str(w.get("mecha_status", "none")) != "none":
		return {"ok": false, "reason": "mecha_already_used"}
	w["mecha_status"] = "deployed"
	w["attacker_units"] = int(w.get("attacker_units", 0)) + 1
	return {"ok": true, "reason": "", "attacker_units": int(w["attacker_units"])}


## Applies an authoritative tactical result (C5-H). result:
##   {"winner": "player" | "enemy", "reason": "victory" | "destroyed" | "withdrew"}
## config: {"withdraw_heat": int >= 0} (configuration).
##
## Tactical victory overrides Grunt odds: the defenders are removed and the
## territory transfers to the attacker. Any other outcome loses the Mecha as one
## unit. The war then continues as a Grunt-led fight. Withdrawal adds Strategic
## Heat at the territory's first member node. The Mecha never re-enters.
static func apply_tactical_result(war_id: String, result: Dictionary, config: Dictionary) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if str(w.get("mecha_status", "none")) != "deployed":
		return {"ok": false, "reason": "no_mecha_engagement"}
	var heat_amount := int(config.get("withdraw_heat", 0))
	if heat_amount < 0:
		return {"ok": false, "reason": "invalid_heat"}
	var winner := str(result.get("winner", ""))
	var reason := str(result.get("reason", ""))
	var tid := str(w.get("territory_id", ""))
	var valid_pairs := [["player", "victory"], ["enemy", "destroyed"], ["enemy", "withdrew"]]
	if not valid_pairs.has([winner, reason]):
		return {"ok": false, "reason": "invalid_result"}

	if winner == "player":
		w["mecha_status"] = "won"
		w["defender_units"] = 0
		CampaignTerritory.set_controlled(tid, str(w.get("attacker_faction", "")))
		_finish(w, STATE_RESOLVED_WON, int(w.get("attacker_units", 0)))
		return {"ok": true, "reason": "", "outcome": "victory", "heat_applied": 0}

	w["mecha_status"] = "lost"
	w["attacker_units"] = maxi(int(w.get("attacker_units", 0)) - 1, 0)
	var heat_applied := 0
	if reason == "withdrew" and heat_amount > 0:
		heat_applied = _apply_withdraw_heat(tid, heat_amount)
	var outcome := "ongoing"
	if int(w.get("attacker_units", 0)) <= 0:
		CampaignTerritory.set_controlled(tid, str(w.get("defender_faction", "")))
		_finish(w, STATE_RESOLVED_LOST, 0)
		outcome = "defeat"
	return {"ok": true, "reason": "", "outcome": outcome, "heat_applied": heat_applied}


static func _apply_withdraw_heat(territory_id: String, amount: int) -> int:
	var members: Array = CampaignTerritory.get_members(territory_id).duplicate()
	if members.is_empty():
		return 0
	members.sort()
	var node_id := str(members[0])
	var r := CampaignStrategicHeat.add_node_heat(node_id, amount)
	return amount if bool(r.get("ok", false)) else 0


## Fully delegated Turf War (plan §4.4 Mode 3, C5-11). The player hands the
## engagement to the authoritative auto-battle formula instead of fighting it.
## Uses only Grunts that have arrived. A deployed Mecha blocks auto-resolution.
## config: {"ratio": float in (0, 1], "max_rounds": int >= 1} (configuration).
##
## Outcomes: attacker win = victory (territory transfers), defender win = defeat,
## mutual destruction = empty territory, stalemate = war stays active with the
## surviving counts carried into the next resolution.
static func auto_resolve(war_id: String, config: Dictionary) -> Dictionary:
	if not _wars.has(war_id):
		return {"ok": false, "reason": "unknown_war"}
	var w: Dictionary = _wars[war_id]
	if str(w.get("state", "")) != STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if str(w.get("mecha_status", "none")) == "deployed":
		return {"ok": false, "reason": "mecha_engaged"}
	var attackers := int(w.get("attacker_units", 0))
	var defenders := int(w.get("defender_units", 0))
	if attackers <= 0:
		return {"ok": false, "reason": "no_attackers"}
	if defenders <= 0:
		return {"ok": false, "reason": "no_defenders"}
	var ratio := float(config.get("ratio", 0.0))
	if ratio <= 0.0 or ratio > 1.0:
		return {"ok": false, "reason": "invalid_ratio"}
	var max_rounds := int(config.get("max_rounds", 0))
	if max_rounds < 1:
		return {"ok": false, "reason": "invalid_max_rounds"}

	var sim := CampaignAutoBattle.simulate(defenders, attackers, ratio, max_rounds)
	var winner := str(sim.get("winner", "stalemate"))
	var att_left := int(sim.get("attacker_remaining", 0))
	var def_left := int(sim.get("defender_remaining", 0))
	var tid := str(w.get("territory_id", ""))
	w["attacker_units"] = att_left
	w["defender_units"] = def_left
	_apply_attacker_losses(w, attackers, att_left)
	w["rounds"] = int(w.get("rounds", 0)) + int(sim.get("rounds", 0))

	var outcome := "stalemate"
	match winner:
		"attacker":
			outcome = "victory"
			CampaignTerritory.set_controlled(tid, str(w.get("attacker_faction", "")))
			_finish(w, STATE_RESOLVED_WON, att_left)
		"defender":
			outcome = "defeat"
			CampaignTerritory.set_controlled(tid, str(w.get("defender_faction", "")))
			_finish(w, STATE_RESOLVED_LOST, 0)
		"mutual_destruction":
			outcome = "mutual"
			CampaignTerritory.set_uncontrolled(tid)
			_finish(w, STATE_RESOLVED_MUTUAL, 0)
	return {
		"ok": true, "reason": "", "outcome": outcome, "winner": winner,
		"rounds": int(sim.get("rounds", 0)),
		"attacker_remaining": att_left, "defender_remaining": def_left,
		"attacker_loss": int(sim.get("attacker_loss", 0)),
		"defender_loss": int(sim.get("defender_loss", 0)),
	}
