class_name CampaignSquadPhase
extends RefCounted

## ---------------------------------------------------------------------------
## SQUAD PHASE — ADR 0004 step 1 (readiness, relief, walking into wars).
##
## Runs once per END TURN, after the pilot's phase. Squads do what the AI
## decides; the player steers with locks and thresholds.
##
## Per player squad (in id order):
##   - Readiness = HP 50% + ammo 30% + energy 20%, each 0..100. A new squad
##     starts at 100.
##   - Locked squads are never moved, refilled or sent to a war by the AI.
##   - Below its relief threshold (default 40%), an unlocked squad walks one
##     route hop per turn toward the nearest base the player holds. On arrival
##     it refills: each part gains REFILL_PER_TURN points, paid in SUPPLY
##     (SUPPLY_PER_10_POINTS per 10 points). Without SUPPLY it refills less.
##   - Standing in a block with the player's unfinished Turf War, and at or
##     above its threshold, the squad joins the attackers. Its Grunts go into
##     the war and the squad leaves the map (limitation: they are not returned
##     if the war ends).
##
## Owns only the readiness, lock and threshold rows. Positions go through
## CampaignPlayerForce, war counts through CampaignTurfWarManager, SUPPLY
## through CampaignSupply, bases through CampaignBase.
## ---------------------------------------------------------------------------

const CampaignPlayerForce = preload("res://scripts/systems/campaign_player_force.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignSupply = preload("res://scripts/systems/campaign_supply.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const AIPilotTraits = preload("res://scripts/mecha/ai/ai_pilot_traits.gd")
const CampaignPilotCombat = preload("res://scripts/systems/campaign_pilot_combat.gd")
const PilotSystem = preload("res://scripts/systems/pilot_system.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const MechStats = preload("res://scripts/systems/mech_stats.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const DEFAULT_RELIEF_THRESHOLD := 40
## Each pilot's mech HP follows the squad's model (CampaignResearch.mech_hp). The mech
## takes damage first; the pilot's own HP drops only when the mech is destroyed.
## The pilot's HP is the game's own pilot maximum (PilotSystem).
const PILOT_HP := int(PilotSystem.PILOT_MAX_HP_DEFAULT)
## Wear each part takes every END TURN a squad is fighting in a war.
const SIEGE_WEAR_PER_TURN := 10
## Wear each part takes every END TURN while a squad has no supply line (ADR 0004).
const CUT_OFF_WEAR_PER_TURN := 5
const REFILL_PER_TURN := 30
const SUPPLY_PER_10_POINTS := 1
const READINESS_HP_WEIGHT := 50
const READINESS_AMMO_WEIGHT := 30
const READINESS_ENERGY_WEIGHT := 20

## force_id -> {"hp", "ammo", "energy", "threshold", "locked", "leader": trait name}
## The leader's trait sets the break point (AIPilotTraits flee_hp_threshold).
static var _rows: Dictionary = {}


static func reset() -> void:
	_rows.clear()


static func _row(force_id: String) -> Dictionary:
	if not _rows.has(force_id):
		_rows[force_id] = {"hp": 100, "ammo": 100, "energy": 100,
			"threshold": DEFAULT_RELIEF_THRESHOLD, "locked": false, "leader": "", "leader_pilot": {},
			"crew": [], "model": "", "template": ""}
	return _rows[force_id]


## Readiness 0..100 from the three parts.
static func readiness(force_id: String) -> int:
	var r := _row(force_id)
	var total := int(r["hp"]) * READINESS_HP_WEIGHT + int(r["ammo"]) * READINESS_AMMO_WEIGHT \
		+ int(r["energy"]) * READINESS_ENERGY_WEIGHT
	return total / 100


static func get_parts(force_id: String) -> Dictionary:
	var r := _row(force_id)
	return {"hp": int(r["hp"]), "ammo": int(r["ammo"]), "energy": int(r["energy"]),
		"readiness": readiness(force_id), "threshold": int(r["threshold"]), "locked": bool(r["locked"]),
		"leader": str(r.get("leader", ""))}


## Sets the three parts (clamped to 0..100). For battle write-back and tests.
static func set_parts(force_id: String, hp: int, ammo: int, energy: int) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id):
		return false
	var r := _row(force_id)
	r["hp"] = clampi(hp, 0, 100)
	r["ammo"] = clampi(ammo, 0, 100)
	r["energy"] = clampi(energy, 0, 100)
	return true


static func set_threshold(force_id: String, percent: int) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id) or percent < 0 or percent > 100:
		return false
	_row(force_id)["threshold"] = percent
	return true


## The squad's pilots, each with HP and a mech. `pilots` are pool records.
static func set_crew(force_id: String, pilots: Array) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id):
		return false
	var crew: Array = []
	var records := {}
	for p in pilots:
		var pid := str((p as Dictionary).get("id", ""))
		crew.append({"id": pid, "hp": PILOT_HP, "mech_hp": mech_hp_of(force_id)})
		records[pid] = (p as Dictionary).duplicate(true)
	_row(force_id)["crew"] = crew
	_row(force_id)["records"] = records
	_sync_hp(force_id)
	return true


## Puts a pilot record into a squad's crew (ADR 0005). The pilot keeps his record, so he can
## leave the squad and return to the pool. The crew size is the squad's unit count.
static func _join_crew(force_id: String, pilot: Dictionary) -> void:
	var pid := str(pilot.get("id", ""))
	var crew: Array = _row(force_id).get("crew", [])
	crew.append({"id": pid, "hp": PILOT_HP, "mech_hp": mech_hp_of(force_id)})
	_row(force_id)["crew"] = crew
	var records: Dictionary = _row(force_id).get("records", {})
	records[pid] = pilot.duplicate(true)
	_row(force_id)["records"] = records
	_sync_units(force_id)
	_sync_hp(force_id)


## Keeps the detachment's unit count and strength equal to the crew (formation strength rule).
static func _sync_units(force_id: String) -> void:
	var units := (_row(force_id).get("crew", []) as Array).size()
	CampaignPlayerForce.set_unit_count(force_id, units, units * maxi(CampaignC5Balance.load_default().grunt_strength, 1))


## The leader pilot's record ("" id when none).
static func leader_id_of(force_id: String) -> String:
	return str((_row(force_id).get("leader_pilot", {}) as Dictionary).get("id", ""))


## Adds a pilot from the pool to a squad at a held base (ADR 0005: the player chooses who is in a squad).
static func add_pilot(force_id: String, pilot_id: String) -> Dictionary:
	var guard := _manage_guard(force_id)
	if not guard.is_empty():
		return guard
	if (_row(force_id).get("crew", []) as Array).size() >= maxi(CampaignC5Balance.load_default().squad_max_grunts, 1):
		return {"ok": false, "reason": "squad_full"}
	var pilot := CampaignPilotPool.take(pilot_id)
	if pilot.is_empty():
		return {"ok": false, "reason": "unknown_pilot", "pilot_id": pilot_id}
	_join_crew(force_id, pilot)
	return {"ok": true, "reason": "", "force_id": force_id, "pilot_id": pilot_id}


## Takes a pilot out of a squad at a held base; he returns to the pool with his record. The
## squad keeps at least one pilot. Leaving as leader hands the lead to the first pilot left.
static func remove_pilot(force_id: String, pilot_id: String) -> Dictionary:
	var guard := _manage_guard(force_id)
	if not guard.is_empty():
		return guard
	var crew_list: Array = _row(force_id).get("crew", [])
	var at := -1
	for i in range(crew_list.size()):
		if str((crew_list[i] as Dictionary).get("id", "")) == pilot_id:
			at = i
	if at == -1:
		return {"ok": false, "reason": "not_in_crew", "pilot_id": pilot_id}
	if crew_list.size() <= 1:
		return {"ok": false, "reason": "last_pilot"}
	crew_list.remove_at(at)
	_row(force_id)["crew"] = crew_list
	var records: Dictionary = _row(force_id).get("records", {})
	if records.has(pilot_id):
		CampaignPilotPool.give_back(records[pilot_id])
		records.erase(pilot_id)
	_row(force_id)["records"] = records
	_promote_leader(force_id)
	_sync_units(force_id)
	_sync_hp(force_id)
	return {"ok": true, "reason": "", "force_id": force_id, "pilot_id": pilot_id}


## Makes a squad pilot the leader: the squad takes his trait, so his break point (ADR 0004).
static func set_leader(force_id: String, pilot_id: String) -> Dictionary:
	var guard := _manage_guard(force_id)
	if not guard.is_empty():
		return guard
	var records: Dictionary = _row(force_id).get("records", {})
	if not records.has(pilot_id):
		return {"ok": false, "reason": "not_in_crew", "pilot_id": pilot_id}
	_make_leader(force_id, records[pilot_id])
	return {"ok": true, "reason": "", "force_id": force_id, "pilot_id": pilot_id}


## The squad's pilots, in crew order, with their records (for the squad panel).
static func pilots_of(force_id: String) -> Array:
	var out: Array = []
	var records: Dictionary = _row(force_id).get("records", {})
	for c in _row(force_id).get("crew", []):
		var pid := str((c as Dictionary).get("id", ""))
		var rec: Dictionary = records.get(pid, {})
		out.append({"id": pid, "name": str(rec.get("name", pid)), "trait": str(rec.get("trait", "")), "hp": int((c as Dictionary).get("hp", 0)), "leader": pid == leader_id_of(force_id)})
	return out


## Shared rules for changing a squad's people: a held base, no war, and the squad exists.
static func _manage_guard(force_id: String) -> Dictionary:
	if not CampaignPlayerForce.has_detachment(force_id):
		return {"ok": false, "reason": "unknown_squad"}
	if not _at_held_base(force_id):
		return {"ok": false, "reason": "not_at_base"}
	if CampaignTurfWarManager.squad_war(force_id) != "":
		return {"ok": false, "reason": "in_war"}
	ensure_crew(force_id)
	return {}


## Every unit of a squad is a pilot (ADR 0005). A squad that has units but no crew yet (the
## starting garrison) gets pilots for them, the first of whom leads. Does nothing otherwise.
static func ensure_crew(force_id: String) -> void:
	if not (_row(force_id).get("crew", []) as Array).is_empty():
		return
	var units := int(CampaignPlayerForce.get_detachment(force_id).get("unit_count", 0))
	if units <= 0:
		return
	var frame := CampaignPilotPool.frame_for_faction(FactionSystem.get_player_faction())
	var made := PilotGenerator.generate_hire_pool(units)
	for p in made:
		(p as Dictionary)["mech_frame"] = frame
	var people: Array = []
	for p in made:
		people.append(p)
	set_crew(force_id, people)
	_make_leader(force_id, people[0])


## Gives every squad its pilots (run start, after the garrison is placed).
static func ensure_all_crews() -> void:
	for d in CampaignPlayerForce.get_detachments():
		ensure_crew(str((d as Dictionary).get("id", "")))


static func _make_leader(force_id: String, pilot: Dictionary) -> void:
	set_leader_pilot(force_id, pilot)
	set_leader_trait(force_id, str(pilot.get("trait", "")))


## When the leader leaves or dies, the first pilot left leads (the break point follows him).
static func _promote_leader(force_id: String) -> void:
	var crew_list: Array = _row(force_id).get("crew", [])
	if crew_list.is_empty():
		return
	var lead := leader_id_of(force_id)
	for c in crew_list:
		if str((c as Dictionary).get("id", "")) == lead:
			return
	var records: Dictionary = _row(force_id).get("records", {})
	var first := str((crew_list[0] as Dictionary).get("id", ""))
	if records.has(first):
		_make_leader(force_id, records[first])


static func crew(force_id: String) -> Array:
	return (_row(force_id).get("crew", []) as Array).duplicate(true)


## Damage to one pilot: the mech takes it first; the overflow goes to the pilot.
## A pilot at 0 HP dies: he leaves the crew and the squad loses one Grunt-sized
## unit. Returns {ok, mech_hp, pilot_hp, dead}.
static func damage_pilot(force_id: String, pilot_id: String, amount: int) -> Dictionary:
	var crew_list: Array = _row(force_id).get("crew", [])
	for i in range(crew_list.size()):
		var c: Dictionary = crew_list[i]
		if str(c.get("id", "")) != pilot_id:
			continue
		var left := maxi(amount, 0)
		var mech := int(c.get("mech_hp", 0))
		var absorbed := mini(mech, left)
		mech -= absorbed
		left -= absorbed
		c["mech_hp"] = mech
		if left > 0:
			c["hp"] = maxi(0, int(c.get("hp", 0)) - left)
		var dead := int(c.get("hp", 0)) <= 0
		if dead:
			crew_list.remove_at(i)
			var records: Dictionary = _row(force_id).get("records", {})
			records.erase(pilot_id)
			_row(force_id)["records"] = records
			_remove_one_unit(force_id)
		_row(force_id)["crew"] = crew_list
		if dead:
			_promote_leader(force_id)
		_sync_hp(force_id)
		return {"ok": true, "mech_hp": mech, "pilot_hp": int(c.get("hp", 0)), "dead": dead}
	return {"ok": false, "reason": "not_in_crew", "pilot_id": pilot_id}


## Squad HP is the average HP of its living pilots (ADR 0005). Without a crew it is left as it is.
static func _sync_hp(force_id: String) -> void:
	var crew_list: Array = _row(force_id).get("crew", [])
	if crew_list.is_empty():
		return
	var total := 0
	for c in crew_list:
		total += int((c as Dictionary).get("hp", 0))
	_row(force_id)["hp"] = total / crew_list.size()


static func _remove_one_unit(force_id: String) -> void:
	var d := CampaignPlayerForce.get_detachment(force_id)
	var units := int(d.get("unit_count", 0))
	if units <= 0:
		return
	var per := int(d.get("strength", 0)) / units
	CampaignPlayerForce.apply_casualties(force_id, per)


## One War Phase round for a war the player is fighting (ADR 0005 step 4).
## Every pilot in the war's squads fires at the defenders, and they fire back, for
## round_volleys volleys. Losses are written back: mechs first, pilots at 0 HP die
## and leave their squad. The war's counts then settle (CampaignTurfWarManager.settle_counts).
static func resolve_war_round(war_id: String) -> Dictionary:
	var war := CampaignTurfWarManager.get_war(war_id)
	if war.is_empty() or str(war.get("state", "")) != CampaignTurfWarManager.STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	var bal := CampaignC5Balance.load_default()
	var ledger := CampaignTurfWarManager.squads_in_war(war_id)
	var fids: Array = ledger.keys()
	fids.sort()
	var attackers: Array = []
	var owner := {}
	for fid in fids:
		var crew_list := crew(fid)
		if crew_list.is_empty():
			# A squad formed before crews existed: one pilot per unit, full HP.
			for i in range(int(ledger[fid])):
				var cid := "%s#%d" % [fid, i]
				attackers.append({"id": cid, "mech": mech_hp_of(fid), "hp": PILOT_HP})
				owner[cid] = fid
		else:
			for c in crew_list:
				var cd: Dictionary = c
				attackers.append({"id": str(cd.get("id", "")), "mech": int(cd.get("mech_hp", 0)), "hp": int(cd.get("hp", 0))})
				owner[str(cd.get("id", ""))] = fid
	var pre_attackers := int(war.get("attacker_units", 0))
	var pre_ledger := 0
	for fid in fids:
		pre_ledger += int(ledger[fid])
	var defenders: Array = []
	for _i in range(int(war.get("defender_units", 0))):
		defenders.append(maxi(bal.defender_hp, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(war_id) + int(war.get("rounds", 0))
	var res := CampaignPilotCombat.run_round(attackers, defenders, maxi(bal.round_volleys, 1), maxi(bal.pilot_shot_damage, 1), rng)
	var survivors := {}
	for a in res["attackers"]:
		survivors[str((a as Dictionary).get("id", ""))] = a
	# Write back: each squad's crew keeps the survivors' HP and mech HP.
	for fid in fids:
		var crew_list := crew(fid)
		if crew_list.is_empty():
			for i in range(int(ledger[fid])):
				var cid := "%s#%d" % [fid, i]
				if not survivors.has(cid):
					_remove_one_unit(fid)
			continue
		var kept: Array = []
		for c in crew_list:
			var cd: Dictionary = c
			var cid := str(cd.get("id", ""))
			if survivors.has(cid):
				var sv: Dictionary = survivors[cid]
				cd["hp"] = int(sv.get("hp", 0))
				cd["mech_hp"] = int(sv.get("mech", 0))
				kept.append(cd)
			else:
				_remove_one_unit(fid)
		_row(fid)["crew"] = kept
		_sync_hp(fid)
	var living := survivors.size()
	var new_attackers := pre_attackers - pre_ledger + living
	var outcome := CampaignTurfWarManager.settle_counts(war_id, new_attackers, res["defenders"].size())
	return {"ok": true, "reason": "", "outcome": str(outcome.get("outcome", "ongoing")),
		"attacker_deaths": (res["attacker_deaths"] as Array).size(), "defender_deaths": int(res["defender_deaths"]),
		"attackers_left": living, "defenders_left": (res["defenders"] as Array).size()}


## AUTO-RESOLVE for a war (ADR 0005 step 5). A war with squads fights with the pilots' own
## rules: up to max_rounds War Phase rounds, stopped early when a side is gone. A war with only
## counts (no squad in it) keeps the count formula of CampaignTurfWarManager.auto_resolve.
static func auto_resolve_war(war_id: String, config: Dictionary) -> Dictionary:
	var war := CampaignTurfWarManager.get_war(war_id)
	if war.is_empty() or str(war.get("state", "")) != CampaignTurfWarManager.STATE_ACTIVE:
		return {"ok": false, "reason": "war_not_active"}
	if str(war.get("mecha_status", "none")) == "deployed":
		return {"ok": false, "reason": "mecha_engaged"}
	if CampaignTurfWarManager.squads_in_war(war_id).is_empty():
		return CampaignTurfWarManager.auto_resolve(war_id, config)
	var max_rounds := int(config.get("max_rounds", 0))
	if max_rounds < 1:
		return {"ok": false, "reason": "invalid_max_rounds"}
	var attackers_before := int(war.get("attacker_units", 0))
	var defenders_before := int(war.get("defender_units", 0))
	var rounds := 0
	var outcome := "ongoing"
	while rounds < max_rounds and outcome == "ongoing":
		var r := resolve_war_round(war_id)
		if not bool(r.get("ok", false)):
			return {"ok": false, "reason": str(r.get("reason", "round_refused"))}
		outcome = str(r.get("outcome", "ongoing"))
		rounds += 1
	var after := CampaignTurfWarManager.get_war(war_id)
	var winner: String = {"victory": "attacker", "defeat": "defender", "mutual": "mutual_destruction"}.get(outcome, "stalemate")
	var final_outcome := outcome if outcome != "ongoing" else "stalemate"
	return {
		"ok": true, "reason": "", "outcome": final_outcome, "winner": winner, "rounds": rounds,
		"attacker_remaining": int(after.get("attacker_units", 0)), "defender_remaining": int(after.get("defender_units", 0)),
		"attacker_loss": attackers_before - int(after.get("attacker_units", 0)),
		"defender_loss": defenders_before - int(after.get("defender_units", 0)),
	}


## The model a squad uses: its chosen one, or the research default when none chosen (ADR 0006).
static func model_of(force_id: String) -> String:
	var chosen := str(_row(force_id).get("model", ""))
	return chosen if chosen != "" else CampaignResearch.default_model()


## The HP of each mech in the squad: its template's HP when it uses a template that still
## exists, otherwise its model's HP. The last choice applies (ADR 0006).
static func mech_hp_of(force_id: String) -> int:
	var tid := str(_row(force_id).get("template", ""))
	if tid != "":
		var t := CampaignTemplates.get_template(tid)
		if not t.is_empty():
			return int(t.get("hp", 0))
	return CampaignResearch.mech_hp(model_of(force_id))


## The template a squad uses, or "" when it uses a model.
static func template_of(force_id: String) -> String:
	return str(_row(force_id).get("template", ""))


## True when the squad stands on a held base of the player.
static func _at_held_base(force_id: String) -> bool:
	var d := CampaignPlayerForce.get_detachment(force_id)
	var node := str(d.get("node_id", ""))
	var player := FactionSystem.get_player_faction()
	for b in CampaignBase.get_bases():
		var bd: Dictionary = b
		if str(bd.get("node_id", "")) == node and str(bd.get("controller", "")) == player \
				and int(bd.get("state", CampaignBase.BaseState.DESTROYED)) != CampaignBase.BaseState.DESTROYED:
			return true
	return false


## Changes a squad's model. Only at a held base where the squad stands, only to an
## unlocked model, and paid per pilot changed. Clears any template (the last choice applies).
static func set_model(force_id: String, model_id: String) -> Dictionary:
	if not CampaignPlayerForce.has_detachment(force_id):
		return {"ok": false, "reason": "unknown_squad"}
	if not _at_held_base(force_id):
		return {"ok": false, "reason": "not_at_base"}
	if not CampaignResearch.MODELS.has(model_id):
		return {"ok": false, "reason": "unknown_model"}
	if not CampaignResearch.is_unlocked(model_id):
		return {"ok": false, "reason": "model_locked"}
	if template_of(force_id) == "" and model_of(force_id) == model_id:
		return {"ok": true, "reason": "unchanged", "cost": 0}
	var pilots := int(CampaignPlayerForce.get_detachment(force_id).get("unit_count", 0))
	var per_pilot := maxi(CampaignC5Balance.load_default().model_switch_cost_per_pilot, 0)
	var cost := int(ceil(float(pilots * per_pilot) * CampaignResearch.switch_multiplier(model_id)))
	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	_row(force_id)["model"] = model_id
	_row(force_id)["template"] = ""
	_refit(force_id)
	return {"ok": true, "reason": "model_changed", "cost": cost, "model_id": model_id}


## Every source a squad can be changed to, for the picker: unlocked models, then saved templates.
## Each entry: {kind: "model"|"template", id, label, selected}. Templates show the line they are built on.
static func source_options(force_id: String) -> Array:
	var out: Array = []
	var tid := template_of(force_id)
	var cost := int(CampaignC5Balance.load_default().model_switch_cost_per_pilot)
	for m in CampaignResearch.get_unlocked():
		var info: Dictionary = CampaignResearch.MODELS[str(m)]
		out.append({"kind": "model", "id": str(m), "label": "MODEL: %s  (%d cr per pilot)" % [str(info["name"]), cost],
			"selected": tid == "" and model_of(force_id) == str(m)})
	for t in CampaignTemplates.list():
		var td: Dictionary = t
		var tplid := str(td.get("id", ""))
		var line := str(CampaignResearch.MODELS.get(CampaignTemplates.line_model(tplid), {}).get("name", "Standard"))
		out.append({"kind": "template", "id": tplid, "label": "TEMPLATE: %s  (%s line)" % [str(td.get("name", tplid)), line],
			"selected": tid == tplid})
	return out


## Changes a squad to the picked source (a model or a template). Same rules as set_model and set_template.
static func set_source(force_id: String, kind: String, id: String) -> Dictionary:
	if kind == "template":
		return set_template(force_id, id)
	return set_model(force_id, id)


## Changes a squad to a saved template. Same rules as set_model; the template's HP is used.
static func set_template(force_id: String, template_id: String) -> Dictionary:
	if not CampaignPlayerForce.has_detachment(force_id):
		return {"ok": false, "reason": "unknown_squad"}
	if not _at_held_base(force_id):
		return {"ok": false, "reason": "not_at_base"}
	if CampaignTemplates.get_template(template_id).is_empty():
		return {"ok": false, "reason": "unknown_template"}
	if template_of(force_id) == template_id:
		return {"ok": true, "reason": "unchanged", "cost": 0}
	var pilots := int(CampaignPlayerForce.get_detachment(force_id).get("unit_count", 0))
	var cost := pilots * maxi(CampaignC5Balance.load_default().model_switch_cost_per_pilot, 0)
	if cost > 0 and not GlobalData.currency.try_spend_credits(cost):
		return {"ok": false, "reason": "insufficient_credits", "cost": cost}
	_row(force_id)["template"] = template_id
	_row(force_id)["model"] = ""
	_refit(force_id)
	return {"ok": true, "reason": "template_changed", "cost": cost, "template_id": template_id}


## New mechs: every pilot in the squad gets a full mech of the squad's current source.
static func _refit(force_id: String) -> void:
	var hp := mech_hp_of(force_id)
	for c in _row(force_id).get("crew", []):
		(c as Dictionary)["mech_hp"] = hp


## Stores the leader pilot record on a squad (CampaignPilotPool.assign_leader).
static func set_leader_pilot(force_id: String, pilot: Dictionary) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id):
		return false
	_row(force_id)["leader_pilot"] = pilot.duplicate(true)
	return true


## Squads that have a leader pilot.
static func leader_ids() -> Array:
	var out: Array = []
	for fid in _rows:
		if (_rows[fid] as Dictionary).get("leader_pilot") is Dictionary:
			out.append(fid)
	return out


## Sets the squad leader's personality trait (e.g. "aggressive", "cautious").
static func set_leader_trait(force_id: String, trait_name: String) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id):
		return false
	_row(force_id)["leader"] = trait_name.strip_edges()
	return true


## Break point in percent of readiness: the leader's flee threshold.
static func break_point(force_id: String) -> int:
	var profile := AIPilotTraits.get_personality_profile(str(_row(force_id).get("leader", "")))
	return int(round(float(profile.get("flee_hp_threshold", 0.25)) * 100.0))


static func set_locked(force_id: String, locked: bool) -> bool:
	if not CampaignPlayerForce.has_detachment(force_id):
		return false
	_row(force_id)["locked"] = locked
	return true


## Runs the squad phase for one END TURN. Returns a receipt with what happened.
static func run(turn: int) -> Dictionary:
	var receipt := {"turn": turn, "moved": [], "refilled": [], "joined": [], "supply_short": [], "fighting": [], "cut_off": [], "withdrew": [], "fell_back": [], "broken": [], "ambushed": []}
	var player := FactionSystem.get_player_faction()
	var held := _held_nodes(player)
	for d in CampaignPlayerForce.get_detachments():
		var fid := str((d as Dictionary).get("id", ""))
		if int((d as Dictionary).get("state", -1)) != CampaignPlayerForce.ForceState.ACTIVE:
			continue
		var r := _row(fid)
		if readiness(fid) < break_point(fid) and not bool(r["locked"]):
			# Broken: leave any war and fall back toward a base, at once.
			receipt["broken"].append(fid)
			var wid := CampaignTurfWarManager.squad_war(fid)
			if wid != "":
				CampaignTurfWarManager.withdraw_squad(wid, fid)
				receipt["withdrew"].append(fid)
			var from_node := str((d as Dictionary).get("node_id", ""))
			var base_node := _nearest_held_base_node(from_node, player)
			if base_node == "":
				continue
			if base_node != from_node:
				var walked := _walk(fid, from_node, base_node)
				var stop := str(walked.get("stop", from_node))
				if stop != from_node:
					receipt["fell_back"].append({"force_id": fid, "to": stop})
				for n in walked.get("ambushed", []):
					receipt["ambushed"].append({"force_id": fid, "at": n})
				continue
			# Already at a base: fall through to the refill below.
		if CampaignTurfWarManager.squad_war(fid) != "":
			# Fighting: the squad stays where it is and takes wear each turn.
			for part in ["hp", "ammo", "energy"]:
				r[part] = maxi(0, int(r[part]) - SIEGE_WEAR_PER_TURN)
			receipt["fighting"].append(fid)
			continue
		var node := str((d as Dictionary).get("node_id", ""))
		if not _has_supply_line(node, held, player):
			# Cut off: no supply line, so it loses readiness every turn and cannot refill.
			for part in ["hp", "ammo", "energy"]:
				r[part] = maxi(0, int(r[part]) - CUT_OFF_WEAR_PER_TURN)
			receipt["cut_off"].append(fid)
		if bool(r["locked"]):
			continue
		if readiness(fid) < int(r["threshold"]):
			var base_node := _nearest_held_base_node(node, player)
			if base_node == "":
				continue
			if node != base_node:
				var walked := _walk(fid, node, base_node)
				var stop := str(walked.get("stop", node))
				if stop != node:
					receipt["moved"].append({"force_id": fid, "to": stop})
				for n in walked.get("ambushed", []):
					receipt["ambushed"].append({"force_id": fid, "at": n})
			else:
				_refill(fid, receipt)
				continue
		if readiness(fid) >= int(r["threshold"]):
			_join_war_if_any(fid, node, player, receipt)
	return receipt


## Route hops a squad walks per turn (ADR 0006): a template squad walks as Standard; a model
## squad walks as its model's line allows.
static func hops_of(fid: String) -> int:
	if template_of(fid) != "":
		return 1
	return MechStats.squad_hops(model_of(fid), template_of(fid))


## Walks a squad along the shortest route toward `to_node`, up to hops_of(fid) hops, and
## returns the node it stops on (the start node when it cannot move).
static func _walk(fid: String, from_node: String, to_node: String) -> Dictionary:
	var here := from_node
	var ambushed: Array = []
	var player := FactionSystem.get_player_faction()
	for _i in range(hops_of(fid)):
		if here == to_node:
			break
		var step := _next_hop(here, to_node)
		if step == "" or not CampaignPlayerForce.set_node(fid, step):
			break
		here = step
		CampaignDataCorePoints.on_arrival(here)
		if _is_garrisoned_enemy(here, player) and _ambush_roll():
			_ambush(fid)
			ambushed.append(here)
	return {"stop": here, "ambushed": ambushed}


## Supply multiplier for this squad's repairs: a BASTION squad repairs at a higher cost (ADR 0006).
static func repair_multiplier_of(fid: String) -> float:
	if template_of(fid) != "":
		return 1.0
	return CampaignResearch.repair_multiplier(model_of(fid))


static func _refill(fid: String, receipt: Dictionary) -> void:
	var r := _row(fid)
	var missing := 0
	for part in ["hp", "ammo", "energy"]:
		missing += 100 - int(r[part])
	if missing <= 0:
		return
	# Load (ADR 0006 stats): a squad carries its supplies by its load. Standard (100) takes the full refill;
	# a light RAPTOR (70) carries less per turn, a heavy BASTION (140) carries more.
	var load_cap := int(round(float(REFILL_PER_TURN * 3) * MechStats.squad_stat("max_load", model_of(fid), template_of(fid)) / 100.0))
	var want := mini(load_cap, missing)
	var supply := CampaignSupply.get_amount(CampaignSupply.KEY_SUPPLY)
	var per_ten := ceili(float(SUPPLY_PER_10_POINTS) * repair_multiplier_of(fid))
	var affordable_points := (supply * 10) / maxi(per_ten, 1)
	var points := mini(want, affordable_points)
	if points < want:
		receipt["supply_short"].append(fid)
	if points <= 0:
		return
	var cost := ((points + 9) / 10) * per_ten
	CampaignSupply.set_amount(CampaignSupply.KEY_SUPPLY, supply - cost)
	var share := points / 3
	var left := points
	for part in ["hp", "ammo", "energy"]:
		var give := mini(left, share)
		r[part] = mini(100, int(r[part]) + give)
		left -= give
	# Any rounding remainder goes to the parts still short.
	for part in ["hp", "ammo", "energy"]:
		if left <= 0:
			break
		var more := mini(left, 100 - int(r[part]))
		r[part] = int(r[part]) + more
		left -= more
	receipt["refilled"].append({"force_id": fid, "points": points, "supply": cost})


static func _join_war_if_any(fid: String, node: String, player: String, receipt: Dictionary) -> void:
	for t in CampaignTerritory.get_territories_for_node(node):
		var tid := str((t as Dictionary).get("id", ""))
		for w in CampaignTurfWarManager.get_war_for_territory(tid):
			var wd: Dictionary = w
			if str(wd.get("attacker_faction", "")) != player:
				continue
			var units := int(CampaignPlayerForce.get_detachment(fid).get("unit_count", 0))
			if units <= 0:
				return
			var wid := str(wd.get("id", ""))
			if not bool(CampaignTurfWarManager.join_squad(wid, fid, units).get("ok", false)):
				return
			receipt["joined"].append({"force_id": fid, "war_id": wid, "units": units})
			return


## Nodes whose territory the player controls.
static func _held_nodes(player: String) -> Dictionary:
	var out := {}
	for n in CampaignNodeRegistry.get_nodes():
		var nid := str((n as Dictionary).get("id", ""))
		for t in CampaignTerritory.get_territories_for_node(nid):
			if str((t as Dictionary).get("controller", "")) == player:
				out[nid] = true
				break
	return out


## A squad is supplied when its block is held and a route of held blocks leads
## to a block with one of the player's bases (ADR 0004 supply line).
static func _has_supply_line(node: String, held: Dictionary, player: String) -> bool:
	if node == "" or not held.has(node):
		return false
	var base_nodes := {}
	for b in CampaignBase.get_bases():
		var bd: Dictionary = b
		if str(bd.get("controller", "")) == player 				and int(bd.get("state", CampaignBase.BaseState.DESTROYED)) != CampaignBase.BaseState.DESTROYED:
			base_nodes[str(bd.get("node_id", ""))] = true
	var seen := {node: true}
	var queue: Array = [node]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if base_nodes.has(cur):
			return true
		for nb in CampaignNodeRegistry.get_connected_node_ids(cur):
			var n := str(nb)
			if seen.has(n) or not held.has(n):
				continue
			seen[n] = true
			queue.append(n)
	return false


## Nearest node (by route hops) that holds one of the player's bases. "" if none.
static func _nearest_held_base_node(from_node: String, player: String) -> String:
	var targets := {}
	for b in CampaignBase.get_bases():
		var bd: Dictionary = b
		if str(bd.get("controller", "")) == player \
				and int(bd.get("state", CampaignBase.BaseState.DESTROYED)) != CampaignBase.BaseState.DESTROYED:
			targets[str(bd.get("node_id", ""))] = true
	if targets.has(from_node):
		return from_node
	var prev := {from_node: ""}
	var queue: Array = [from_node]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nb in CampaignNodeRegistry.get_connected_node_ids(cur):
			var n := str(nb)
			if prev.has(n):
				continue
			prev[n] = cur
			if targets.has(n):
				return n
			queue.append(n)
	return ""


## The AI's cost of entering a node for a squad (ADR 0004 safe routes): own block 1, unowned
## block 2, enemy block with no garrison 3, enemy block with a garrison 6.
static func route_cost(node_id: String, player: String) -> int:
	var controller := ""
	for t in CampaignTerritory.get_territories_for_node(node_id):
		controller = CampaignTerritory.get_controller(str((t as Dictionary).get("id", "")) if t is Dictionary else str(t))
	if controller == player:
		return 1
	if controller == "":
		return 2
	if CampaignForce.get_active_forces_at_node(node_id).is_empty():
		return 3
	return 6


static func _is_garrisoned_enemy(node_id: String, player: String) -> bool:
	return route_cost(node_id, player) == 6


## First hop on the cheapest route from `from_node` to `to_node` (safe routes first, then fewest
## blocks). Empty when there is no route.
static func _next_hop(from_node: String, to_node: String) -> String:
	var player := FactionSystem.get_player_faction()
	var best := {from_node: 0}
	var prev := {from_node: ""}
	var open: Array = [from_node]
	while not open.is_empty():
		var cur := ""
		var cur_cost := 0
		for o in open:
			if cur == "" or int(best[o]) < cur_cost:
				cur = str(o)
				cur_cost = int(best[o])
		open.erase(cur)
		if cur == to_node:
			break
		for nb in CampaignNodeRegistry.get_connected_node_ids(cur):
			var n := str(nb)
			var cost := cur_cost + route_cost(n, player)
			if not best.has(n) or cost < int(best[n]):
				best[n] = cost
				prev[n] = cur
				if not open.has(n):
					open.append(n)
	if not prev.has(to_node):
		return ""
	var step := to_node
	while str(prev[step]) != from_node:
		step = str(prev[step])
	return step


static var _ambush_rng := RandomNumberGenerator.new()
static var _ambush_seeded := false


## Seeds the ambush roll (tests). Without it the RNG is randomised once per run.
static func set_ambush_seed(seed_value: int) -> void:
	_ambush_rng.seed = seed_value
	_ambush_seeded = true


static func _ambush_roll() -> bool:
	if not _ambush_seeded:
		_ambush_rng.randomize()
		_ambush_seeded = true
	return _ambush_rng.randf() < clampf(CampaignC5Balance.load_default().ambush_chance, 0.0, 1.0)


## An ambush wears every part of the squad (ADR 0004: a simple chance roll until events exist).
static func _ambush(force_id: String) -> void:
	var wear := maxi(CampaignC5Balance.load_default().ambush_wear, 0)
	for part in ["hp", "ammo", "energy"]:
		_row(force_id)[part] = maxi(0, int(_row(force_id)[part]) - wear)


static func serialize() -> Dictionary:
	return {"rows": _rows.duplicate(true)}


static func deserialize(data: Variant) -> void:
	reset()
	if not (data is Dictionary) or not ((data as Dictionary).get("rows") is Dictionary):
		return
	for fid in (data as Dictionary)["rows"]:
		var row: Variant = (data as Dictionary)["rows"][fid]
		if row is Dictionary:
			_rows[str(fid)] = {
				"hp": clampi(int((row as Dictionary).get("hp", 100)), 0, 100),
				"ammo": clampi(int((row as Dictionary).get("ammo", 100)), 0, 100),
				"energy": clampi(int((row as Dictionary).get("energy", 100)), 0, 100),
				"threshold": clampi(int((row as Dictionary).get("threshold", DEFAULT_RELIEF_THRESHOLD)), 0, 100),
				"locked": bool((row as Dictionary).get("locked", false)),
				"leader": str((row as Dictionary).get("leader", "")),
				"leader_pilot": (row as Dictionary).get("leader_pilot", {}) if (row as Dictionary).get("leader_pilot") is Dictionary else {},
				"crew": (row as Dictionary).get("crew", []) if (row as Dictionary).get("crew") is Array else [],
				"model": str((row as Dictionary).get("model", "")),
				"template": str((row as Dictionary).get("template", "")),
				"records": (row as Dictionary).get("records", {}) if (row as Dictionary).get("records") is Dictionary else {},
			}
