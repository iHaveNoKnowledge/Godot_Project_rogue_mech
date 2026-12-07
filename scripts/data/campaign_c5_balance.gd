class_name CampaignC5Balance
extends Resource

## ---------------------------------------------------------------------------
## CAMPAIGN C5 BALANCE DATA — tuning values kept out of code.
##
## Every value here is a PLACEHOLDER (unbalanced) until tuned. Edit the .tres
## file under resources/data/campaign/ to change them; no code change needed.
## Callers read these and pass them to the owners as configuration.
## ---------------------------------------------------------------------------

const DEFAULT_PATH := "res://resources/data/campaign/c5_balance.tres"

## Credits to hire one Grunt into the manpower pool.
@export var hire_cost_per_grunt: int = 15
## Share of the opposing count removed each round (0 < rate <= 1).
@export var grunt_loss_rate: float = 0.5
## Strategic Heat added at the territory's node when the player withdraws the Mecha.
@export var withdraw_heat: int = 3
## Campaign days in one Battle Segment. Arrivals are checked at each boundary.
@export var segment_days: int = 2
## Campaign days a committed Grunt spends travelling before it can fight.
@export var grunt_travel_days: int = 1
## Campaign days an NPC reinforcement spends travelling before it can fight.
@export var npc_reinforcement_travel_days: int = 1
## Defenders placed when the player starts a Turf War (until NPC forces supply it).
@export var default_defender_units: int = 6
## Auto-battle attrition share per round (CampaignAutoBattle ratio).
@export var auto_battle_ratio: float = 0.2
## Auto-battle round cap before the engagement is left as a stalemate.
@export var auto_battle_max_rounds: int = 5
## Grunt capacity per held base: total Grunts (pool + squads) may not exceed this
## times the number of bases the player holds (ADR 0004).
@export var grunt_cap_per_base: int = 20
## Largest squad that can be formed from the pool in one order (ADR 0004).
@export var squad_max_grunts: int = 10
## Force strength of one Grunt in a squad (ADR 0004, PROVISIONAL).
@export var grunt_strength: int = 10
## Mass-production frame each faction fields (Valkren family, FrameVariantData id).
## Picked at random 2026-12-04 from standard / heavy / extended (Valkyrion is the apex
## type and not mass production). Every pilot a faction hires gets that frame.
@export var mass_frame_by_faction: Dictionary = {"federation": "heavy", "zeon": "heavy"}
## Volleys fought in one War Phase round (pilot rounds, ADR 0005 step 4, PROVISIONAL).
@export var round_volleys: int = 3
## Damage of one pilot shot (ADR 0005 step 4, PROVISIONAL).
@export var pilot_shot_damage: int = 40
## HP of one defender (its mech and pilot together, PROVISIONAL).
@export var defender_hp: int = 200
## Credits per pilot when a squad changes model at a base (ADR 0006, PROVISIONAL).
@export var model_switch_cost_per_pilot: int = 20
## Credits per factory armour piece, charged when a template is saved (ADR 0006, PROVISIONAL).
@export var factory_armour_cost_per_piece: int = 15
## Arms dealer (ADR 0006, PROVISIONAL): chance a dealer appears per campaign day while none is out,
## how many days it stays, its price per part in credits, the research days of a bought part, and
## how many parts can be installed at once per day (the rest are researched).
@export var dealer_appear_chance: float = 0.3
@export var dealer_stay_turns: int = 3
@export var dealer_price: int = 180
@export var dealer_research_turns: int = 2
@export var dealer_install_per_turn: int = 1
## AI routes (ADR 0004): a squad that the AI moves prefers its own blocks, then unowned ones, then enemy
## blocks with no garrison; a garrisoned enemy block is the last resort. Stepping into a garrisoned
## enemy block may spring an ambush (PROVISIONAL): chance per step, and the wear each part takes.
@export var ambush_chance: float = 0.3
@export var ambush_wear: int = 20
## Credits per module taken out of a frame at a base (ADR 0006: removing costs credits per module, PROVISIONAL).
@export var module_removal_cost: int = 40
## Stats (ADR 0006, PROVISIONAL): a module's stat bonus adds to the base, and the total bonus on one stat is
## capped at this share of the base (so tuning stops somewhere). A squad moves one more route hop for every
## this many points of model speed (the model base is 100 for Standard).
@export var stat_bonus_cap_pct: float = 0.5
@export var speed_per_extra_hop: int = 150
## Chance that a data core point comes up when a squad or convoy enters its block (ADR 0006, PROVISIONAL).
@export var data_core_point_chance: float = 0.5
## Data cores one point pays (ADR 0006, PROVISIONAL).
@export var data_cores_per_point: int = 1
## Route hops per turn for a squad of RAPTOR models; BASTION and Standard move 1 (ADR 0006, PROVISIONAL).
@export var raptor_hops_per_turn: int = 2
## Model switch cost multiplier for a BASTION target (ADR 0006: BASTION costs more to switch to, PROVISIONAL).
@export var bastion_switch_multiplier: float = 2.0
## Repair (refill) cost multiplier for a squad of BASTION models (ADR 0006, PROVISIONAL).
@export var bastion_repair_multiplier: float = 1.5
## Credits to hire one pilot (pilot pool, 2026-12-04).
@export var pilot_hire_cost: int = 60
## Pilots the player may hold per held base (pilot pool, 2026-12-04).
@export var pilot_cap_per_base: int = 20
## The pilot's action points per campaign turn (ADR 0004).
@export var pilot_points_per_turn: int = 4
## Action points each pilot order costs (ADR 0004). Orders not listed are free.
## "move" is one block; "attack" is ENGAGE; "send_mecha" sends the pilot into a
## Turf War battle.
@export var pilot_action_costs: Dictionary = {
	"move": 1, "investigate": 1, "claim": 1, "start_turf_war": 1,
	"attack": 1, "capture": 1, "defend": 1, "resupply": 1, "trade": 1,
	"send_mecha": 1, "buy_part": 1,
}


## Loads the default balance resource, or a fresh defaults object if missing.
static func load_default() -> CampaignC5Balance:
	if ResourceLoader.exists(DEFAULT_PATH):
		var res = load(DEFAULT_PATH)
		if res is CampaignC5Balance:
			return res
	return CampaignC5Balance.new()


## Returns true when every value is in a playable range.
func is_valid() -> bool:
	return hire_cost_per_grunt >= 0 and grunt_loss_rate > 0.0 and grunt_loss_rate <= 1.0 \
		and withdraw_heat >= 0 and segment_days >= 1 and grunt_travel_days >= 0 \
		and npc_reinforcement_travel_days >= 0 \
		and auto_battle_ratio > 0.0 and auto_battle_ratio <= 1.0 \
		and auto_battle_max_rounds >= 1 		and pilot_points_per_turn >= 1 and _costs_valid()


func _costs_valid() -> bool:
	for k in pilot_action_costs:
		if not (pilot_action_costs[k] is int) or int(pilot_action_costs[k]) < 0:
			return false
	return true


## Config dictionary for CampaignTurfWarManager.resolve_round.
func round_config() -> Dictionary:
	return {"loss_rate": grunt_loss_rate}


## Config dictionary for CampaignTurfWarManager.auto_resolve.
func auto_config() -> Dictionary:
	return {"ratio": auto_battle_ratio, "max_rounds": auto_battle_max_rounds}


## Config dictionary for CampaignTurfWarManager.apply_tactical_result.
func tactical_config() -> Dictionary:
	return {"withdraw_heat": withdraw_heat}
