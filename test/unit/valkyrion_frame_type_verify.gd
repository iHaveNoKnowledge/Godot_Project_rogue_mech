extends Node
## VALKYRION FRAME TYPE VERIFY — Valkyrion is an apex type inside the Valkren
## family. The skeleton exists; its rest pose is a placeholder until designed.
##  1. get_variant("valkyrion") carries id, family "valkren", type "valkyrion".
##  2. Its rest is the placeholder (STANDARD_REST) and is marked as such.
##  3. variant_ids lists valkyrion once.
##  4. Standard and unknown ids are unchanged (no family/type tags leak in).

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("VALKYRION OK: " + name)
	else:
		_fails += 1
		printerr("VALKYRION FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame

	var vk := FrameVariantData.get_variant("valkyrion")
	_check(String(vk["id"]) == "valkyrion", "id is valkyrion")
	_check(String(vk.get("family", "")) == "valkren", "family is valkren")
	_check(String(vk.get("type", "")) == "valkyrion", "type is valkyrion")
	_check(String(vk.get("rest_status", "")) == "placeholder", "rest is marked placeholder")
	_check((vk["rest"] as Dictionary) == FrameVariantData.STANDARD_REST,
		"placeholder rest equals STANDARD_REST until designed")

	var ids := FrameVariantData.variant_ids()
	_check(ids.has("valkyrion"), "variant_ids lists valkyrion")
	var count := 0
	for i in ids:
		if i == "valkyrion":
			count += 1
	_check(count == 1, "valkyrion listed exactly once")

	var std := FrameVariantData.get_variant("standard")
	_check(String(std["id"]) == "standard" and not std.has("type") and not std.has("family"),
		"standard carries no family/type tags")
	var unknown := FrameVariantData.get_variant("does_not_exist")
	_check(String(unknown["id"]) == "standard", "unknown id still falls back to standard")

	# Repair SUPPLY: Valkyrion doubles the standard cost; standard is unchanged.
	_check(is_equal_approx(FrameVariantData.repair_supply_multiplier("valkyrion"), 2.0),
		"valkyrion repair SUPPLY multiplier is 2.0")
	_check(is_equal_approx(FrameVariantData.repair_supply_multiplier("standard"), 1.0),
		"standard repair SUPPLY multiplier is 1.0")
	var std_cost := RepairSystem.get_professional_repair_supply_cost("leg")
	var std_explicit := RepairSystem.get_professional_repair_supply_cost("leg", "standard")
	var vk_cost := RepairSystem.get_professional_repair_supply_cost("leg", "valkyrion")
	_check(std_cost == std_explicit, "default frame type equals standard cost")
	_check(vk_cost == maxi(1, int(ceil(float(std_cost) * 2.0))),
		"valkyrion leg rebuild costs x2 standard (%d vs %d)" % [vk_cost, std_cost])

	# Chassis catalog: the valkyrion model is the apex of the list on every stat.
	var cat = load("res://resources/data/mech_catalogs.tres")
	var chassis: Dictionary = cat.chassis_catalog
	_check(chassis.has("valkyrion"), "chassis catalog lists valkyrion")
	var vk_c: Dictionary = chassis.get("valkyrion", {})
	var top_speed := true
	var top_power := true
	var top_weight := true
	for key in chassis:
		if key == "valkyrion":
			continue
		var c: Dictionary = chassis[key]
		if float(c.get("speed", 0.0)) >= float(vk_c.get("speed", 0.0)):
			top_speed = false
		if float(c.get("power", 0.0)) >= float(vk_c.get("power", 0.0)):
			top_power = false
		if float(c.get("max_weight", 0.0)) >= float(vk_c.get("max_weight", 0.0)):
			top_weight = false
	_check(top_speed, "valkyrion has the highest speed in the chassis catalog")
	_check(top_power, "valkyrion has the highest power in the chassis catalog")
	_check(top_weight, "valkyrion has the highest max_weight in the chassis catalog")

	print("VALKYRION SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
