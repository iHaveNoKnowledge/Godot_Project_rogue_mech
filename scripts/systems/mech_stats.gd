class_name MechStats
extends RefCounted

## ---------------------------------------------------------------------------
## STATS (ADR 0006 stats direction, owner 2026-12-07). The one authority for the stats modules change.
##
## A stat starts from a base and takes percentage bonuses from modules. The total bonus on one stat is capped
## (balance: stat_bonus_cap_pct), so tuning stops somewhere.
##   - The fielded mech: the base is its chassis (LoadoutSystem.get_chassis_stats), the bonuses are the modules
##     fitted in its frames.
##   - A campaign squad: the base is its model (CampaignResearch.MODELS speed and max_load). The model's signature
##     module is always on for its squads. A template squad uses Standard and the modules of its design.
## A module with a "line" counts only for squads of that line. Owns no state.
## ---------------------------------------------------------------------------


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## The bonus share (0.15 = +15%) on one stat, from module views. `line` is the squad's model line ("" for the
## fielded mech and for template squads): a module with a line counts only for that line.
static func bonus_share(stat: String, modules: Array, line: String = "") -> float:
	var key := stat + "_pct"
	var total := 0.0
	for m in modules:
		var d: Dictionary = m
		var mline := str(d.get("line", ""))
		if mline != "" and mline != line:
			continue
		total += float((d.get("stats", {}) as Dictionary).get(key, 0.0))
	return clampf(total, 0.0, maxf(_balance().stat_bonus_cap_pct, 0.0))


## Multiplier on a stat of the fielded mech (1.0 with no bonus).
static func fielded_multiplier(stat: String) -> float:
	return 1.0 + bonus_share(stat, FrameModuleSystem.installed_entries(), "")


## The modules a squad carries, and its line. A template squad carries the modules of its design and no line.
## A model squad carries its model's signature module, and its model's line.
static func squad_loadout(model_id: String, template_id: String) -> Dictionary:
	if template_id != "":
		var mods: Array = []
		var snap: Dictionary = (CampaignTemplates.get_template(template_id).get("snapshot", {}) as Dictionary)
		var fm: Variant = snap.get("frame_modules", {})
		if fm is Dictionary:
			for slot in fm:
				var ids: Variant = (fm as Dictionary)[slot]
				if not (ids is Array):
					continue
				for id in ids:
					var view := FrameModuleSystem.view(str(id))
					if not view.is_empty():
						mods.append(view)
		return {"modules": mods, "line": ""}
	var info: Dictionary = CampaignResearch.MODELS.get(model_id, CampaignResearch.MODELS["standard"])
	var sig := str(info.get("signature", ""))
	var sig_mods: Array = []
	if sig != "":
		var v := FrameModuleSystem.view(sig)
		if not v.is_empty():
			sig_mods.append(v)
	return {"modules": sig_mods, "line": str(info.get("line", ""))}


## A squad's value of a stat ("speed" or "max_load"): the base of its model (Standard for a template squad),
## times 1 plus the bonus of its loadout.
static func squad_stat(stat: String, model_id: String, template_id: String) -> float:
	var base_model := "standard" if template_id != "" else model_id
	var info: Dictionary = CampaignResearch.MODELS.get(base_model, CampaignResearch.MODELS["standard"])
	var base := float(info.get(stat, 100.0))
	var loadout := squad_loadout(model_id, template_id)
	return base * (1.0 + bonus_share(stat, loadout["modules"], str(loadout["line"])))


## Route hops per turn for a speed: one hop, plus one for every speed_per_extra_hop points.
static func hops_for_speed(speed: float) -> int:
	var per := maxi(_balance().speed_per_extra_hop, 1)
	return 1 + int(floor(speed / float(per)))


static func squad_hops(model_id: String, template_id: String) -> int:
	return hops_for_speed(squad_stat("speed", model_id, template_id))
