extends Node3D
## ONE VALKREN CLASS VERIFY — a mech is the same object whoever drives it.
##  1. Player, ally, enemy (every archetype and scene), reserve and war mechs are all dressed from a Valkren.
##  2. One size: the same root scale, and the same drawn height for the same frames.
##  3. One joint tree: every side has the sockets its arms hang from.
##  4. One grip: the same weapon on the same arm is held the same way by every side, with both fists on it.
##  5. An enemy's drawn weapons, armor and HP come from its Valkren; the enemy hangar has a model per archetype.

const STOCK := "res://resources/mech/stock/weapon_%s.tres"
const ENEMY_SCENES := {"enemy_dummy": 0, "enemy_dummy_full": 0, "enemy_ranged": 1, "enemy_heavy": 2, "enemy_support": 3,
	"enemy_shield_melee": 4, "enemy_shield_ranged": 5, "enemy_boss": 2}

var _checks := 0
var _fails := 0
var _x := 0.0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("ONE_CLASS OK: " + msg)
	else:
		_fails += 1
		printerr("ONE_CLASS FAIL: " + msg)


func _ready() -> void:
	await get_tree().process_frame
	GlobalData.reset_run_data()
	_test_models()
	_test_hit_damage()
	await _test_every_side()
	await _test_same_body_same_size()
	await _test_same_grip()
	print("VALKREN_ONE_CLASS_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	print("ALL_VALKREN_ONE_CLASS_TESTS_PASSED" if _fails == 0 else "VALKREN_ONE_CLASS_TESTS_FAILED")
	get_tree().quit(0 if _fails == 0 else 1)


## A mech of any side built from `v` (null: the side's own way of getting one), standing still.
func _field(side: String, v: Valkren = null) -> Node3D:
	var mech: Node3D
	_x += 12.0
	match side:
		"player":
			mech = ValkrenSpawner.spawn(v if v != null else Hangars.test().copy_valkren((Hangars.test().list()[0] as Valkren).id), "player", self, Vector3(_x, 0, 0))
		"ally":
			mech = (load("res://scenes/mecha/ally_dummy.tscn") as PackedScene).instantiate()
			add_child(mech)
			mech.apply_mech_loadout({"id": "m", "chassis_id": "standard", "parts": {}, "damage": {}, "scrap_patches": {},
				"frames": {"body": {"id": "frame_body_01"}, "arm_left": {"id": "frame_arm_left_01"}, "arm_right": {"id": "frame_arm_right_01"}, "leg": {"id": "frame_leg_left_01"}},
				"weapon_loadout": {"left": "", "right": STOCK % "beam_rifle", "carry": []}})
			if v != null:
				ValkrenSpawner.dress(mech, v)
		"war":
			mech = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
			add_child(mech)
			if v != null:
				ValkrenSpawner.dress(mech, v)
			else:
				WarFactionVisual.apply_faction_archetype(mech, "enemy")
		_:
			mech = (load("res://scenes/mecha/%s.tscn" % side) as PackedScene).instantiate()
			mech.archetype = ENEMY_SCENES[side]
			mech.valkren = v
			add_child(mech)
	mech.position = Vector3(_x, 0, 0)
	# Frozen before its first frame, so every side is measured in the same rest pose.
	mech.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	return mech


func _height(mech: Node3D) -> float:
	var lo := INF
	var hi := -INF
	for n in mech.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or "Weapon" in String(mech.get_path_to(mi)):
			continue
		var box := mi.global_transform * mi.get_aabb()
		lo = minf(lo, box.position.y)
		hi = maxf(hi, box.end.y)
	return hi - lo


func _test_models() -> void:
	for a in 6:
		var v := Hangars.enemy_copy(a)
		_check(v != null and v.is_complete() and not v.weapons.is_empty(), "the enemy hangar has a complete, armed model for archetype %d" % a)
		if v == null:
			continue
		var today := MechFactory.generate_mech_loadout(a)
		var same := true
		for slot: String in GlobalData.MECHA_SLOTS:
			same = same and str((v.frames[slot] as FrameItem).definition().get("id")) == str(today[slot]["frame"].get("id"))
		_check(same, "archetype %d's model wears the frames the generator gives it" % a)


## A hit is the held weapon's damage times the mech's damage_scale, for every side; the scales give today's difficulty.
func _test_hit_damage() -> void:
	var grunt := {0: 9.0, 1: 12.0, 2: 50.0, 3: 0.0, 4: 10.0, 5: 16.0}
	for a: int in grunt:
		var v := Hangars.enemy_copy(a)
		_check(is_equal_approx(v.hit_damage("right"), v.held("right").damage * v.damage_scale) and absf(v.hit_damage("right") - grunt[a]) < 0.001,
				"archetype %d hits for its weapon x %.2f = %.0f" % [a, v.damage_scale, v.hit_damage("right")])
		_check(absf(float(MechBlueprint.enemy_stats(a)["attack_damage"]) - grunt[a]) < 0.001, "archetype %d's stat table reads the same number" % a)
	var own := Valkren.mass_produce("enemy_heavy")
	own.damage_scale = 1.0
	_check(is_equal_approx(own.hit_damage("right"), own.held("right").damage) and Valkren.new().damage_scale == 1.0, "a mech with no scale of its own hits for the weapon's full damage")
	_check(own.copy().damage_scale == 1.0 and Hangars.enemy_copy(2).copy().damage_scale < 1.0, "a copy keeps the scale")
	# Another gun in the same enemy's hand changes its hit.
	var ranged := Hangars.enemy_copy(1)
	ranged.unequip_weapon("right")
	ranged.equip_weapon("right", WeaponItem.from_path("res://resources/mech/stock/weapon_machine_gun.tres"))
	var stub := EnemyStub.new()
	stub.valkren = ranged
	MechFactory.apply_enemy_base_stats(stub, 1)
	_check(is_equal_approx(stub.attack_damage, ranged.held("right").damage * 0.8), "an enemy given another gun hits for that gun")
	for a in 6:
		_check(not str(MechFactory.generate_mech_loadout(a)["body"]["armor"].get("id", "")).begins_with("head"), "archetype %d wears a torso plate on its torso" % a)


class EnemyStub:
	var valkren: Valkren
	var move_speed := 0.0
	var roller_speed := 0.0
	var attack_range := 0.0
	var attack_damage := 0.0
	var attack_cooldown := 0.0


func _test_every_side() -> void:
	var bad_scale := []
	for side: String in ["player", "ally", "war"] + ENEMY_SCENES.keys():
		var mech := await _field(side)
		var v := ValkrenSpawner.valkren_of(mech)
		_check(v != null, "%s is a Valkren" % side)
		if not mech.scale.is_equal_approx(Vector3.ONE * MechaScaleSystem.ROOT_SCALE):
			bad_scale.append(side)
		_check(MechSocketLayout.is_valid_body(MechSocketLayout.body_sockets_of(mech)), "%s has the shoulder, neck and waist sockets" % side)
		var hands := MechHands.of(mech)
		var drawn := hands != null
		for hand: String in MechHands.HANDS:
			if v != null and v.held(hand) != null:
				drawn = drawn and hands.mount_of(hand) != null and hands.mount_of(hand).get_child_count() > 0
		_check(drawn, "%s's weapons hang in its hands" % side)
		if ENEMY_SCENES.has(side):
			var hs: Node = mech.get_node("HealthSystem")
			var hp_ok := true
			for slot: String in v.armor:
				if hs.parts.has(slot) and not hs.parts[slot].is_empty():
					hp_ok = hp_ok and is_equal_approx(hs.parts[slot]["max_armor"], float((v.armor[slot] as ArmorItem).definition().get("hp", 0.0)))
			_check(hp_ok, "%s's armor HP is its Valkren's" % side)
		mech.queue_free()
	_check(bad_scale.is_empty(), "every side has the one root scale %s" % [bad_scale])


func _test_same_body_same_size() -> void:
	var heights := {}
	for side: String in ["player", "ally", "war", "enemy_heavy", "enemy_support", "enemy_boss"]:
		var mech := await _field(side, Valkren.mass_produce("standard_mk1"))
		heights[side] = snappedf(_height(mech), 0.01)
		mech.queue_free()
	var values: Array = heights.values()
	_check(values.max() - values.min() < 0.02, "the same Valkren is the same height on every side %s" % [heights])


func _test_same_grip() -> void:
	for case: Array in [["01", true], ["04", false]]:
		for side: String in ["player", "ally", "war", "enemy_ranged"]:
			var v := Valkren.mass_produce("standard_mk1")
			for hand: String in ["left", "right"]:
				v.remove_frame("arm_" + hand)
				v.install_frame("arm_" + hand, FrameItem.from_catalog("frame_arm_%s_%s" % [hand, case[0]]))
			v.equip_weapon("right", WeaponItem.from_path(STOCK % "railgun"))
			var mech := await _field(side, v)
			var anim := mech.get_node("MechaAnimation")
			anim.set_kneeling(false)
			for i in 120:
				anim._physics_process(1.0 / 60.0)
			var both: bool = anim._two_hand.weight >= 1.0
			_check(both == case[1], "%s, arm %s (power %.0f): railgun in %s" % [side, case[0], v.arm_power("right"), "both hands" if case[1] else "one hand"])
			if both:
				# The shoulders turn with the body: the arm must still start at its socket.
				var gap: float = (mech.get_node("ArmLeft") as Node3D).global_position.distance_to((mech.get_node("Body/Socket_Shoulder_L") as Node3D).global_position)
				_check(gap < 0.01, "%s's support arm stays on its shoulder (%.3f)" % [side, gap])
			mech.queue_free()
