class_name CampaignDataCorePoints
extends RefCounted

## ---------------------------------------------------------------------------
## DATA CORE POINTS (ADR 0006: data cores come from points on blocks).
##
## A point sits on a block. When a player's squad or convoy enters the block, the
## point is rolled for once (balance: data_core_point_chance). A point that comes
## up pays its data cores (data_cores_per_point) and is used up. A point on a block
## held by another faction is guarded: the block must be taken first (a Turf War
## win), and then the roll applies.
##
## Single owner of the points. Never spends credits or advances turns. The roll uses
## one RNG owned here so tests can seed it.
## ---------------------------------------------------------------------------

## Points per scenario: block id -> number of points on that block (PROVISIONAL).
const PLACEMENTS := {
	"block_frontier": {"blk_04": 1, "blk_07": 1, "blk_12": 2, "blk_18": 1, "blk_22": 1},
}

static var _points: Array = []
static var _rng := RandomNumberGenerator.new()
static var _rng_seeded := false


static func _balance() -> CampaignC5Balance:
	return CampaignC5Balance.load_default()


## Sets up the points of a new run. Unknown scenarios have no points.
static func reset_for_scenario(scenario_id: String) -> void:
	_points.clear()
	var placed: Dictionary = PLACEMENTS.get(scenario_id, {})
	for block_id in placed:
		for i in range(int(placed[block_id])):
			_points.append({
				"id": "dc_%s_%d" % [str(block_id), i + 1],
				"block_id": str(block_id),
				"state": "open",
				"cores": maxi(_balance().data_cores_per_point, 0),
			})
	_rng_seeded = false


## Seeds the roll (tests). Without it the RNG is randomised once per run.
static func set_rng_seed(seed_value: int) -> void:
	_rng.seed = seed_value
	_rng_seeded = true


static func get_points() -> Array:
	return _points.duplicate(true)


## Open points on a block.
static func open_points_at(block_id: String) -> Array:
	var out: Array = []
	for p in _points:
		var d: Dictionary = p
		if str(d.get("block_id", "")) == block_id and str(d.get("state", "")) == "open":
			out.append(d.duplicate(true))
	return out


## True when another faction holds the block (its points are guarded until it is taken).
static func is_guarded(block_id: String) -> bool:
	var player := FactionSystem.get_player_faction()
	for tid in CampaignTerritory.get_territories_for_node(block_id):
		var territory_id := str((tid as Dictionary).get("id", "")) if tid is Dictionary else str(tid)
		var controller := CampaignTerritory.get_controller(territory_id)
		if controller != "" and controller != player:
			return true
	return false


## A player's squad or convoy has entered `block_id`. Rolls each open, unguarded point
## once. Returns {"collected": [{point_id, block_id, cores}], "rolled": n, "guarded": n}.
static func on_arrival(block_id: String) -> Dictionary:
	if not _rng_seeded:
		_rng.randomize()
		_rng_seeded = true
	var collected: Array = []
	var rolled := 0
	var guarded := 0
	if is_guarded(block_id):
		guarded = open_points_at(block_id).size()
		return {"collected": collected, "rolled": 0, "guarded": guarded}
	var chance := clampf(_balance().data_core_point_chance, 0.0, 1.0)
	for p in _points:
		var d: Dictionary = p
		if str(d.get("block_id", "")) != block_id or str(d.get("state", "")) != "open":
			continue
		rolled += 1
		if _rng.randf() < chance:
			var cores := int(d.get("cores", 0))
			d["state"] = "taken"
			GlobalData.currency.gain_data_cores(cores)
			collected.append({"point_id": str(d.get("id", "")), "block_id": block_id, "cores": cores})
	return {"collected": collected, "rolled": rolled, "guarded": 0}


static func serialize() -> Dictionary:
	return {"points": get_points()}


static func deserialize(data: Variant) -> void:
	clear()
	if not (data is Dictionary):
		return
	var rows: Variant = (data as Dictionary).get("points", [])
	if not (rows is Array):
		return
	for r in rows:
		if not (r is Dictionary):
			continue
		var d: Dictionary = r
		var state := str(d.get("state", "open"))
		if state != "open" and state != "taken":
			continue
		_points.append({
			"id": str(d.get("id", "")),
			"block_id": str(d.get("block_id", "")),
			"state": state,
			"cores": maxi(int(d.get("cores", 0)), 0),
		})


static func clear() -> void:
	_points.clear()
	_rng_seeded = false
