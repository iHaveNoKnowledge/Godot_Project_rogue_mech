extends Node
## FORMAL: blueprint gate, bounded exhaustive check (see test/formal/README in the verify skill).
## Property (the harm: a player gets a genuine module they never earned): at every reachable state, every genuine
## module in the module inventory has its blueprint owned. Paths that add a module: research_blueprint is not one;
## fabricate_genuine and the loot path (CampaignResearch.loot_module_id) are.
## Method: every sequence of up to DEPTH operations is replayed from a clean state on the real functions, and the
## property is checked after each operation. Scope: 2 genuine modules, 1 model, save/load round trip; DEPTH bounds length.
## Exit code 1 and a printed counterexample if the property fails.

const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const FrameModuleSystem = preload("res://scripts/systems/frame_module_system.gd")

const DEPTH := 4
const OPS := ["blueprint_stride", "fabricate_stride", "loot_stride", "blueprint_drive", "fabricate_drive", "loot_drive", "research_raptor", "save_load"]

var _sequences := 0
var _violations := 0
var _first_counterexample: Array = []


func _ready() -> void:
	await get_tree().process_frame
	_explore([])
	print("FORMAL blueprint_gate: sequences=%d depth=%d violations=%d" % [_sequences, DEPTH, _violations])
	if _violations > 0:
		printerr("FORMAL blueprint_gate: PROPERTY FAILS. shortest counterexample: %s" % str(_first_counterexample))
	get_tree().quit(1 if _violations > 0 else 0)


func _explore(prefix: Array) -> void:
	var bad := _replay(prefix)
	if bad:
		_violations += 1
		# The search is depth-first, so keep the shortest counterexample seen, not the first.
		if _first_counterexample.is_empty() or prefix.size() < _first_counterexample.size():
			_first_counterexample = prefix.duplicate()
		return
	_sequences += 1
	if prefix.size() >= DEPTH:
		return
	for op in OPS:
		var next := prefix.duplicate()
		next.append(op)
		_explore(next)


## Replays a sequence from a clean state. Returns true as soon as the property fails after some step.
func _replay(seq: Array) -> bool:
	CampaignResearch.reset()
	GlobalData.weapons.module_inventory = []
	GlobalData.currency.credits = 1000
	GlobalData.currency.data_cores = 10
	for op in seq:
		_apply(str(op))
		if not _gate_holds():
			return true
	return false


func _apply(op: String) -> void:
	match op:
		"blueprint_stride":
			CampaignResearch.research_blueprint("stride_servo_l")
		"fabricate_stride":
			CampaignResearch.fabricate_genuine("stride_servo_l")
		"loot_stride":
			_loot("stride_servo_l")
		"blueprint_drive":
			CampaignResearch.research_blueprint("raptor_stride_drive")
		"fabricate_drive":
			CampaignResearch.fabricate_genuine("raptor_stride_drive")
		"loot_drive":
			_loot("raptor_stride_drive")
		"research_raptor":
			CampaignResearch.research("raptor_1")
		"save_load":
			var saved := CampaignResearch.serialize()
			CampaignResearch.reset()
			CampaignResearch.deserialize(saved)


## The loot path as loot_system.gd runs it: the drop becomes what loot_module_id returns, and that goes to the inventory.
func _loot(module_id: String) -> void:
	var given := CampaignResearch.loot_module_id(module_id)
	if given != "":
		GlobalData.weapons.module_inventory.append(given)


func _gate_holds() -> bool:
	for m in GlobalData.weapons.module_inventory:
		var mid := str(m)
		if CampaignResearch.is_genuine(mid) and not CampaignResearch.has_blueprint(mid):
			return false
	return GlobalData.currency.credits >= 0 and GlobalData.currency.data_cores >= 0
