class_name MechStats
extends RefCounted

const FrameSetSystem = preload("res://scripts/systems/frame_set_system.gd")

## ---------------------------------------------------------------------------
## STATS (ADR 0006 stats direction, owner 2026-12-07). The one authority for the stats modules change.
##
## A stat starts from a base and takes percentage bonuses from modules. The total bonus on one stat is capped
## (balance: stat_bonus_cap_pct), so tuning stops somewhere.
##   - The fielded mech: the base is its chassis (LoadoutSystem.get_chassis_stats), the bonuses are the modules
##     fitted in its frames.
##   - A campaign squad: the base is its model (CampaignResearch.MODELS speed and max_load). The model's factory
##     module is its default fit for its squads. A template squad uses Standard and the modules of its design.
## Owns no state. A module counts wherever it is fitted: a factory module is only a default fit.
## ---------------------------------------------------------------------------


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## The bonus share (0.15 = +15%) on one stat, from module views plus any extra share (the cap applies).
static func bonus_share(stat: String, modules: Array, extra: float = 0.0) -> float:
	var key := stat + "_pct"
	var total := extra
	for m in modules:
		total += float((m as Dictionary).get("stats", {}).get(key, 0.0))
	return clampf(total, 0.0, maxf(_balance().stat_bonus_cap_pct, 0.0))


## The base of the fielded mech from its body's model: the body's model stat over Standard's (1.0 for a Standard or
## unknown body). A RAPTOR body is faster than a Standard one; the modules add on top.
static func body_model_factor(stat: String) -> float:
	var body: Variant = GlobalData.weapons.equipped_frames.get("body", {})
	var m := ""
	if body is Dictionary:
		m = CampaignResearch.model_for_frame_type(str((body as Dictionary).get("type", "")))
	if m == "":
		return 1.0
	var base_v := float(CampaignResearch.MODELS["standard"].get(stat, 0.0))
	if base_v <= 0.0:
		return 1.0
	return float(CampaignResearch.MODELS[m].get(stat, base_v)) / base_v


## Multiplier on a stat of the fielded mech (1.0 with no bonus).
static func fielded_multiplier(stat: String) -> float:
	var set_share := FrameSetSystem.movement_speed_share() if stat == "speed" else 0.0
	return 1.0 + bonus_share(stat, FrameModuleSystem.installed_entries(), set_share)


## The modules a squad carries. A template squad carries the modules of its design. A model squad carries its
## model's factory module (its default fit).
static func squad_modules(model_id: String, template_id: String) -> Array:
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
		return mods
	var info: Dictionary = CampaignResearch.MODELS.get(model_id, CampaignResearch.MODELS["standard"])
	var factory := str(info.get("factory_module", ""))
	var defaults: Array = []
	if factory != "":
		var v := FrameModuleSystem.view(factory)
		if not v.is_empty():
			defaults.append(v)
	return defaults


## A squad's value of a stat ("speed" or "max_load"): the base of its model (Standard for a template squad),
## times 1 plus the bonus of its loadout.
static func squad_stat(stat: String, model_id: String, template_id: String) -> float:
	# A template squad is built on its body's model line (a Thanatos template is THANATOS, not Standard).
	var base_model := CampaignTemplates.line_model(template_id) if template_id != "" else model_id
	var info: Dictionary = CampaignResearch.MODELS.get(base_model, CampaignResearch.MODELS["standard"])
	var base := float(info.get(stat, 100.0))
	return base * (1.0 + bonus_share(stat, squad_modules(model_id, template_id)))


## Route hops per turn for a speed: one hop, plus one for every speed_per_extra_hop points.
static func hops_for_speed(speed: float) -> int:
	var per := maxi(_balance().speed_per_extra_hop, 1)
	return 1 + int(floor(speed / float(per)))


static func squad_hops(model_id: String, template_id: String) -> int:
	return hops_for_speed(squad_stat("speed", model_id, template_id))
