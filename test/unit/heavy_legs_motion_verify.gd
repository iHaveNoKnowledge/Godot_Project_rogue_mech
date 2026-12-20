extends Node
## HEAVY LEGS MOTION VERIFY — a mech on Heavy legs (the shared joint layout, ADR 0007) stands,
## walks, jumps and keeps its feet on the ground, on flat ground and on a 12 degree slope. The Standard
## mech runs the same routine as the reference. Every figure is measured in the running game.
##  1. Standing: the Heavy soles (the drawn feet) rest on the floor (within 3 cm): the pelvis is grounded.
##  2. Standing: the body rides at the Standard height (no rest lift on the shared layout).
##  3. Walking (flat): the legs swing, the mech is on the run clip, no foot sinks below its stance, and
##     once the first stride is measured the Heavy steps land on the floor like the Standard ones.
##  4. Jumping (flat): the mech leaves the ground, lands, and its feet come back to the stance height.
##  5. Slope (12 deg): walking up the slope the feet stay on the surface (no sink deeper than 6 cm)
##     and the mech stays on the floor for most of the walk; it also lands after a jump there.

const TILT_DEG := 12.0

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HEAVY_MOTION OK: " + name)
	else:
		_fails += 1
		printerr("HEAVY_MOTION FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	var std_flat := await _run("std", "frame_leg_left_01", 0.0)
	var heavy_flat := await _run("heavy", "frame_leg_left_04", 0.0)
	var heavy_slope := await _run("heavy_slope", "frame_leg_left_04", TILT_DEG)
	for r in [std_flat, heavy_flat, heavy_slope]:
		print("HEAVY_MOTION DETAIL %s: stand_feet=%.3f walk_feet_min=%.3f walk_feet_max=%.3f body_rest=%.3f leg_swing=%.1fdeg on_floor_walk=%.2f jump_peak=%.3f landed=%s land_feet=%.3f branch=%s" % [
			r["label"], r["stand_feet"], r["walk_feet_min"], r["walk_feet_max"], r["body_rest"], r["leg_swing_deg"],
			r["on_floor_frac"], r["jump_peak"], str(r["landed"]), r["land_feet"], r["branch"]])

	_check(absf(float(heavy_flat["stand_sole"])) < 0.03,
		"standing: the Heavy soles rest on the floor (%.3f m)" % float(heavy_flat["stand_sole"]))
	_check(absf(float(heavy_flat["body_rest"]) - float(std_flat["body_rest"])) < 0.005,
		"standing: the body rests at the Standard height (difference %.3f)" % (float(heavy_flat["body_rest"]) - float(std_flat["body_rest"])))
	_check(float(heavy_flat["leg_swing_deg"]) > 5.0 and float(std_flat["leg_swing_deg"]) > 5.0,
		"walking: both variants swing their legs (Heavy %.1f deg, Standard %.1f deg)" % [heavy_flat["leg_swing_deg"], std_flat["leg_swing_deg"]])
	_check(String(heavy_flat["branch"]).begins_with("clip_"), "walking: the Heavy mech is on the run clip (%s)" % heavy_flat["branch"])
	# The ankles dip with the step bob but never reach the floor; the drawn feet (a Heavy toe claw reaches
	# further below its ankle than a Standard toe) land on it, the Heavy ones exactly like the Standard ones.
	_check(float(heavy_flat["walk_feet_min"]) > 0.2, "walking flat: no foot reaches the floor (min %.3f m)" % heavy_flat["walk_feet_min"])
	_check(absf(float(heavy_flat["walk_sole_min"])) < 0.03 and absf(float(std_flat["walk_sole_min"])) < 0.03,
		"walking flat: the steps land on the floor like Standard's (Heavy %.3f, Standard %.3f)" % [heavy_flat["walk_sole_min"], std_flat["walk_sole_min"]])
	_check(float(heavy_flat["jump_peak"]) > 0.2, "jump flat: the mech leaves the ground (peak %.3f)" % heavy_flat["jump_peak"])
	_check(bool(heavy_flat["landed"]), "jump flat: the mech lands")
	_check(absf(float(heavy_flat["land_feet"]) - float(heavy_flat["stand_feet"])) < 0.05,
		"jump flat: feet return to the stance height after landing (%.3f)" % heavy_flat["land_feet"])
	_check(float(heavy_slope["walk_feet_min"]) >= -0.06, "slope: no foot sinks into the surface (min %.3f m)" % heavy_slope["walk_feet_min"])
	_check(float(heavy_slope["on_floor_frac"]) >= 0.9, "slope: the mech stays on the floor while walking (%.0f%%)" % (100.0 * float(heavy_slope["on_floor_frac"])))
	_check(bool(heavy_slope["landed"]), "slope: the mech lands after a jump")

	print("HEAVY_MOTION SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Builds a mech on a flat or tilted floor, measures stance, walk, jump; returns the figures.
func _run(label: String, leg_id: String, tilt_deg: float) -> Dictionary:
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var basis := Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
	ground.transform = Transform3D(basis, Vector3.ZERO)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)
	add_child(ground)
	var n := basis * Vector3.UP

	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	mecha.position = Vector3(0.0, 2.5, 0.0)
	add_child(mecha)
	await get_tree().process_frame
	_dress_legs(mecha, leg_id)
	var anim: Node = mecha.get_node("MechaAnimation")
	var lf := mecha.get_node("LegLeft/ShinLeft/FootLeft") as Node3D
	var rf := mecha.get_node("LegRight/ShinRight/FootRight") as Node3D
	var leg := mecha.get_node("LegLeft") as Node3D
	for i in 240:
		await get_tree().physics_frame
		if mecha.is_on_floor():
			break
	for i in 30:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame

	# Stance: lowest foot pivot, measured along the floor normal.
	var stand := INF
	for i in 40:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		stand = minf(stand, minf(lf.global_position.dot(n), rf.global_position.dot(n)))
	var stand_sole := _sole(lf, rf, n, anim)

	# Walk forward for 150 frames. The drawn feet are judged after the first stride (frame 90 on), once
	# each foot's first landing has been measured. The run clip starts wherever it was left (at random the
	# first time): start it just after the left foot's landing, so a landing seen only in part is in play.
	var retarget: Node = anim.get("clip_retarget")
	retarget.call("play_clip", MechaRig.CLIP_RUN)
	var player: AnimationPlayer = retarget.get("player")
	player.seek(player.current_animation_length * 0.33, true)
	var walk_min := INF
	var walk_sole_min := INF
	var walk_max := -INF
	var swing_min := INF
	var swing_max := -INF
	var on_floor := 0
	var branch := ""
	for i in 150:
		mecha.set_drive_commands(Vector3(0.0, 0.0, -1.0), Vector3.ZERO)
		await get_tree().physics_frame
		var d := minf(lf.global_position.dot(n), rf.global_position.dot(n))
		walk_min = minf(walk_min, d)
		walk_max = maxf(walk_max, d)
		if i >= 90:
			walk_sole_min = minf(walk_sole_min, _sole(lf, rf, n, anim))
		swing_min = minf(swing_min, leg.rotation.x)
		swing_max = maxf(swing_max, leg.rotation.x)
		if mecha.is_on_floor():
			on_floor += 1
		branch = String(anim.get("debug_branch"))

	# Jump from a standstill, then wait for the landing.
	for i in 30:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
	var base := mecha.global_position.dot(n)
	mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO, false, false, false, true)
	var peak := 0.0
	for i in 90:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		peak = maxf(peak, mecha.global_position.dot(n) - base)
	var landed := mecha.is_on_floor()
	var land := INF
	for i in 40:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		land = minf(land, minf(lf.global_position.dot(n), rf.global_position.dot(n)))

	var out := {
		"label": label,
		"stand_feet": stand,
		"stand_sole": stand_sole,
		"walk_feet_min": walk_min,
		"walk_sole_min": walk_sole_min,
		"walk_feet_max": walk_max,
		"body_rest": float(anim.get("_original_body_pos").y),
		"leg_swing_deg": rad_to_deg(swing_max - swing_min),
		"on_floor_frac": float(on_floor) / 150.0,
		"jump_peak": peak,
		"landed": landed,
		"land_feet": land,
		"branch": branch,
	}
	mecha.queue_free()
	ground.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return out


## The drawn feet: the lowest point of the meshes under the foot pivots, along the floor normal; on skinned
## legs, the model's lower legs as posed.
func _sole(lf: Node3D, rf: Node3D, n: Vector3, anim: Node) -> float:
	var low := INF
	for foot in [lf, rf]:
		for mi in (foot as Node3D).find_children("*", "MeshInstance3D", true, false):
			var mesh := mi as MeshInstance3D
			if not mesh.is_visible_in_tree() or mesh.mesh == null:
				continue
			var b := mesh.get_aabb()
			for k in 8:
				var c: Vector3 = b.position + b.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
				low = minf(low, (mesh.global_transform * c).dot(n))
	# A Standard leg unit model draws the feet under LegUnit, not under the pivots.
	var mecha := lf.get_parent().get_parent().get_parent() as Node
	var unit_model := mecha.get_node_or_null("LegUnit/LegUnitModel") if mecha != null else null
	if unit_model != null:
		for mi in unit_model.find_children("*", "MeshInstance3D", true, false):
			var um := mi as MeshInstance3D
			if not um.is_visible_in_tree() or um.mesh == null or not (String(um.name).begins_with("leg_foot") or String(um.get_parent().name).begins_with("leg_foot")):
				continue
			var ub := um.get_aabb()
			for k in 8:
				var uc: Vector3 = ub.position + ub.size * Vector3(k & 1, (k >> 1) & 1, (k >> 2) & 1)
				low = minf(low, (um.global_transform * uc).dot(n))
	if low == INF:
		for side in ["left", "right"]:
			var sk: Array = (anim.get("attack_display") as Node).call("skinned_leg_contact", side)
			if not sk.is_empty():
				low = minf(low, (sk[0] as Vector3).dot(n))
	return low


func _dress_legs(mecha: Node3D, leg_id: String) -> void:
	var pmm := mecha.get_node("PartMeshManager")
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var fid := "frame_%s_01" % slot
		if slot == "leg":
			fid = leg_id
		var entry = null
		for e in GlobalData.frame_catalog.get(slot, []):
			if e is Dictionary and String((e as Dictionary).get("id", "")) == fid:
				entry = (e as Dictionary).duplicate()
		loadout[slot] = {"frame": entry, "armor": null}
	pmm.call("refresh_from_loadout", loadout)
