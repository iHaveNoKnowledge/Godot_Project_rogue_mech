extends Node
## MECH FACTORY LOADOUT VERIFY.
##
## Proves the consolidated grunt loadout is one implementation:
## 1. MechFactory builds a full loadout (4 slots, frame + armour) per archetype.
## 2. Heavies wear the heaviest plates, rushers the lightest.
## 3. The enemy node's fallback loadout equals the factory output.
## 4. PilotGenerator delegates to the factory and returns the same loadout.
## 5. Stored loadouts heal saved Colors and fill missing slots.
## 6. Commander paint overrides the palette, and blueprint-only frames are excluded.
## 7. The enemy body scale comes from the blueprint (heavy 1.10, support 1.03, others 1.0).

const MechFactory = preload("res://scripts/mecha/mech_factory.gd")
const MechBlueprint = preload("res://scripts/mecha/mech_blueprint.gd")
const PilotGenerator = preload("res://scripts/systems/pilot_generator.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MECH_LOADOUT OK: " + name)
	else:
		_fails += 1
		printerr("MECH_LOADOUT FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_factory_builds_full_loadouts()
	_test_tiers()
	await _test_enemy_matches_factory()
	_test_pilot_generator_delegates()
	_test_stored_loadout_heal()
	_test_paint_and_blueprint_filter()
	await _test_body_scale()

	print("MECH_FACTORY_LOADOUT_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("MECH_FACTORY_LOADOUT_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_MECH_FACTORY_LOADOUT_TESTS_PASSED")
		get_tree().quit(0)


func _full(loadout: Dictionary) -> bool:
	if loadout.size() != GlobalData.MECHA_SLOTS.size():
		return false
	for slot in GlobalData.MECHA_SLOTS:
		var e: Dictionary = loadout.get(slot, {})
		if (e.get("frame", {}) as Dictionary).is_empty() or (e.get("armor", {}) as Dictionary).is_empty():
			return false
	return true


func _test_factory_builds_full_loadouts() -> void:
	var all_full := true
	for arch in range(6):
		if not _full(MechFactory.generate_mech_loadout(arch, {}, "", "")):
			all_full = false
	_check(all_full, "every archetype gets a full loadout (4 slots, frame and armour)")


func _test_tiers() -> void:
	var heavy := MechFactory.generate_mech_loadout(2, {}, "", "")
	var rusher := MechFactory.generate_mech_loadout(0, {}, "", "")
	var heavier_everywhere := true
	for slot in GlobalData.MECHA_SLOTS:
		var hh := float((heavy[slot]["armor"] as Dictionary).get("hp", 0.0))
		var rh := float((rusher[slot]["armor"] as Dictionary).get("hp", 0.0))
		if hh < rh:
			heavier_everywhere = false
	_check(heavier_everywhere, "heavy armour HP is at least the rusher armour HP in every slot")
	var picked := MechFactory.pick_armor_by_tier([{"hp": 5.0}, {"hp": 9.0}, {"hp": 2.0}], true)
	_check(float(picked["hp"]) == 9.0, "pick_armor_by_tier(heaviest) picks the highest HP")
	picked = MechFactory.pick_armor_by_tier([{"hp": 5.0}, {"hp": 9.0}, {"hp": 2.0}], false)
	_check(float(picked["hp"]) == 2.0, "pick_armor_by_tier(lightest) picks the lowest HP")


func _test_enemy_matches_factory() -> void:
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	var d: Node3D = scene.instantiate()
	d.set("archetype", 1)
	add_child(d)
	await get_tree().process_frame
	var from_enemy: Dictionary = d.call("_enemy_loadout")
	var from_factory := MechFactory.generate_mech_loadout(1, {}, "", "")
	var same := from_enemy.size() == from_factory.size()
	for slot in GlobalData.MECHA_SLOTS:
		var a: Dictionary = from_enemy.get(slot, {})
		var b: Dictionary = from_factory.get(slot, {})
		if str((a.get("frame", {}) as Dictionary).get("type", "")) != str((b.get("frame", {}) as Dictionary).get("type", "")):
			same = false
		if str((a.get("armor", {}) as Dictionary).get("id", "")) != str((b.get("armor", {}) as Dictionary).get("id", "")):
			same = false
	_check(same, "enemy fallback loadout equals the factory loadout (archetype 1)")
	d.queue_free()
	await get_tree().process_frame


func _test_pilot_generator_delegates() -> void:
	var via_pilot := PilotGenerator.generate_mech_loadout(2, {}, "", "")
	var via_factory := MechFactory.generate_mech_loadout(2, {}, "", "")
	var same := via_pilot.size() == via_factory.size()
	for slot in GlobalData.MECHA_SLOTS:
		if str((via_pilot.get(slot, {}).get("armor", {}) as Dictionary).get("id", "")) != str((via_factory.get(slot, {}).get("armor", {}) as Dictionary).get("id", "")):
			same = false
	_check(same, "PilotGenerator.generate_mech_loadout delegates to the factory")


func _test_stored_loadout_heal() -> void:
	var stored := {"body": {"frame": {"type": "X", "color": {"r": 1.0, "g": 0.0, "b": 0.0, "a": 1.0}}, "armor": {}}}
	var healed := MechFactory.heal_stored_loadout(stored)
	_check(healed["body"]["frame"]["color"] is Color, "a saved {r,g,b,a} colour is restored to Color")
	_check(healed.size() == GlobalData.MECHA_SLOTS.size(), "missing slots are filled so every slot exists")


func _test_paint_and_blueprint_filter() -> void:
	var paint := {"base": Color(0.1, 0.2, 0.3), "accent": Color(0.9, 0.8, 0.1), "trim": Color(0.4, 0.4, 0.4)}
	var pal := MechFactory.archetype_palette(0, paint, "commander")
	_check(pal["arm_left"] == paint["accent"], "a commander's arms take the accent colour")
	pal = MechFactory.archetype_palette(0, paint, "member")
	_check(pal["arm_left"] == paint["base"], "a member's arms keep the base colour")
	_check(MechFactory.is_blueprint_frame({"type": "Valkyrion Mk2"}), "Valkyrion frames are blueprint-only")
	_check(not MechFactory.is_blueprint_frame({"type": "Standard"}), "standard frames are wearable by grunts")


func _test_body_scale() -> void:
	_check(is_equal_approx(MechBlueprint.enemy_body_scale(2), 1.10), "heavy body scale is 1.10")
	_check(is_equal_approx(MechBlueprint.enemy_body_scale(3), 1.03), "support body scale is 1.03")
	_check(is_equal_approx(MechBlueprint.enemy_body_scale(0), 1.0), "rusher body scale is 1.0")
	var scene: PackedScene = load("res://scenes/mecha/enemy_dummy.tscn")
	var d: Node3D = scene.instantiate()
	d.set("archetype", 2)
	add_child(d)
	await get_tree().process_frame
	_check(is_equal_approx(d.scale.x, 1.10), "a heavy enemy node is scaled by the blueprint")
	d.queue_free()
	await get_tree().process_frame
