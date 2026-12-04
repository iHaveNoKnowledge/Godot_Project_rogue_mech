class_name CampaignMapColors
extends RefCounted

## ---------------------------------------------------------------------------
## STRATEGIC MAP COLOURS — one colour per faction slot (user decision
## 2026-12-02).
##
## On the strategic map only, factions are coloured by slot, not by their own
## paint: the player is always slot 1 (blue), and the other factions follow in
## FactionSystem.REGISTERED_FACTION_IDS order (red, green, yellow). With the
## default player faction that gives Federation blue, Zeon red, Outland green,
## Scavenger yellow.
##
## Battle scenes keep each faction's own paint (FactionSystem.get_faction_paint).
## Nothing here changes mech colours. Pure view helper: owns no state.
## ---------------------------------------------------------------------------

const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const SLOT_COLORS: Array[Color] = [
	Color(0.22, 0.48, 0.92, 1.0), # 1: the player — blue
	Color(0.86, 0.20, 0.22, 1.0), # 2: red
	Color(0.20, 0.72, 0.36, 1.0), # 3: green
	Color(0.95, 0.80, 0.20, 1.0), # 4: yellow
]
const COLOR_UNKNOWN := Color(0.55, 0.58, 0.62, 1.0)


## Slot index of a faction: 0 for the player faction, then the other registered
## factions in registry order. -1 for "" or an unknown faction.
static func slot_for(faction_id: String) -> int:
	if faction_id == "" or not FactionSystem.has_faction(faction_id):
		return -1
	var player := FactionSystem.get_player_faction()
	if faction_id == player:
		return 0
	var slot := 1
	for fid in FactionSystem.REGISTERED_FACTION_IDS:
		if fid == player:
			continue
		if fid == faction_id:
			return slot
		slot += 1
	return -1


## Map colour of a faction. Factions past the last slot reuse the last colour.
static func color_for(faction_id: String) -> Color:
	var slot := slot_for(faction_id)
	if slot < 0:
		return COLOR_UNKNOWN
	return SLOT_COLORS[mini(slot, SLOT_COLORS.size() - 1)]
