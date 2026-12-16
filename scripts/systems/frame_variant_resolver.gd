class_name FrameVariantResolver
extends RefCounted

## ---------------------------------------------------------------------------
## FRAME VARIANT RESOLVER — single authoritative source for variant-dependent
## values (audit §8 mirror migration). Drivers keep working on logical pivots;
## this layer resolves WHAT those pivots (and their dependents) measure.
##
## LIFECYCLE (critical): apply_variant() MUST run BEFORE the instance enters
## the tree, so MechaAnimation/FootIK _ready() capture variant rest into their
## _original_* / _orig_* values. Applying after _ready makes drivers fight the
## variant back toward Standard (proven by audit probe).
## ---------------------------------------------------------------------------

const META_KEY := "frame_variant"
const BASE_BOB_AMOUNT := 0.22

## HANGAR_POSE key -> pivot node path (stance derivation below).
const HANGAR_PIVOT_PATHS := {
	"body_pos": "Body",
	"head_pos": "Head",
	"leg_left_pos": "LegLeft",
	"leg_right_pos": "LegRight",
	"shin_pos": "LegLeft/ShinLeft",
	"arm_left_pos": "ArmLeft",
	"arm_right_pos": "ArmRight",
	"forearm_pos": "ArmLeft/ForearmLeft",
}


static func variant_id_of(mecha: Node) -> String:
	if mecha != null and mecha.has_meta(META_KEY):
		return String(mecha.get_meta(META_KEY))
	return FrameVariantData.STANDARD_ID


static func get_variant_for(mecha: Node) -> Dictionary:
	return FrameVariantData.get_variant(variant_id_of(mecha))


## Full application for variant builds. Pre-tree only. Standard is a no-op
## against production behavior (values reproduce the tscn/export defaults).
static func apply_variant(mecha: Node3D, vid: String) -> void:
	var v := FrameVariantData.get_variant(vid)
	mecha.set_meta(META_KEY, String(v["id"]))
	apply_rest(mecha, v)
	apply_footik(mecha, v)
	apply_locomotion_tuning(mecha, v)
	apply_collision(mecha, v)


static func apply_rest(mecha: Node3D, v: Dictionary) -> void:
	var rest: Dictionary = v.get("rest", {})
	for path in rest:
		var n := mecha.get_node_or_null(String(path)) as Node3D
		if n != null:
			n.position = rest[path]
	# Socket markers (Body/Socket_*, LegUnit/Socket_*) follow the same data,
	# so the scene always shows the sockets its rest was derived from.
	var sockets: Dictionary = v.get("sockets", {})
	if not sockets.is_empty():
		MechSocketLayout.apply_markers(mecha, sockets.get("body", {}), sockets.get("legs", {}))


## Meta key: how far the composed body rest lifts the mech above the Standard body height (metres).
const LIFT_KEY := "rest_lift"
const BASE_CAPSULE_KEY := "capsule_base_height"
const STANDARD_BODY_Y := 3.841


## The mech stands `lift` metres above the Standard height (ADR 0006: the legs set the height). The
## collision capsule keeps its feet on the ground and grows by the lift; the camera reads LIFT_KEY.
static func apply_height_lift(mecha: Node3D, lift: float) -> void:
	mecha.set_meta(LIFT_KEY, lift)
	var col := mecha.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null or not (col.shape is CapsuleShape3D):
		return
	if not mecha.has_meta(BASE_CAPSULE_KEY):
		mecha.set_meta(BASE_CAPSULE_KEY, (col.shape as CapsuleShape3D).height)
	var base := float(mecha.get_meta(BASE_CAPSULE_KEY))
	var capsule := (col.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	capsule.height = base + lift
	col.shape = capsule
	col.position.y = capsule.height * 0.5


static func apply_footik(mecha: Node3D, v: Dictionary) -> void:
	var fk = mecha.get_node_or_null("FootIKSystem")
	if fk == null:
		return
	var f: Dictionary = v.get("footik", {})
	if f.has("spacing"):
		fk.set("foot_spacing_x", float(f["spacing"]))
	if f.has("ray_height"):
		fk.set("ray_height", float(f["ray_height"]))
	if f.has("ray_length"):
		fk.set("ray_length", float(f["ray_length"]))


static func apply_locomotion_tuning(mecha: Node3D, v: Dictionary) -> void:
	var anim = mecha.get_node_or_null("MechaAnimation")
	if anim == null:
		return
	var loco: Dictionary = v.get("locomotion", {})
	if loco.has("bob_scale"):
		anim.set("bob_amount", BASE_BOB_AMOUNT * float(loco["bob_scale"]))


static func apply_collision(mecha: Node3D, v: Dictionary) -> void:
	var col := mecha.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null or not (col.shape is CapsuleShape3D):
		return
	var b: Dictionary = v.get("body", {})
	# The tscn sub-resource is shared across instances: duplicate before edit.
	col.shape = (col.shape as CapsuleShape3D).duplicate()
	if b.has("capsule_h"):
		(col.shape as CapsuleShape3D).height = float(b["capsule_h"])
		col.position.y = float(b["capsule_h"]) * 0.5
	if b.has("capsule_r"):
		(col.shape as CapsuleShape3D).radius = float(b["capsule_r"])


# --- variant-aware consumers (standard fallbacks reproduce constants) --------

static func hand_mount_local_for(mecha: Node) -> Vector3:
	return get_variant_for(mecha).get("mounts", {}).get("hand", WeaponVisualFactory.HAND_FOREARM_POS)


static func shoulder_mount_local_for(mecha: Node) -> Vector3:
	return get_variant_for(mecha).get("mounts", {}).get("shoulder", WeaponVisualFactory.SHOULDER_ARM_POS)


## Arm size (ArmorPart.limb_scale, ADR 0008) as a meta on the mech, so weapon mounts built at any time
## sit in the fist of the arm as it is drawn.
const ARM_SCALE_KEY := "arm_scale_"
const MOUNT_SCALE_KEY := "limb_scale_applied"


static func arm_scale_for(mecha: Node, side: String) -> float:
	if mecha == null:
		return 1.0
	return float(mecha.get_meta(ARM_SCALE_KEY + side, 1.0))


## Records the arm's size and re-seats the mounts already on that arm.
static func set_arm_scale(mecha: Node3D, side: String, k: float) -> void:
	if k == arm_scale_for(mecha, side):
		return
	mecha.set_meta(ARM_SCALE_KEY + side, k)
	var cap := side.capitalize()
	for path in ["Arm" + cap, "Arm%s/Forearm%s" % [cap, cap]]:
		var joint := mecha.get_node_or_null(path)
		if joint == null:
			continue
		for child in joint.get_children():
			if child is Node3D and child.has_meta(MOUNT_SCALE_KEY):
				var mount := child as Node3D
				var ratio := k / float(mount.get_meta(MOUNT_SCALE_KEY))
				if mount.has_meta("_skin_authored"):
					# Riding the skinned model: its pivot seat is the stored one (AttackRigDisplay.release_mounts).
					var seat: Transform3D = mount.get_meta("_skin_authored")
					mount.set_meta("_skin_authored", Transform3D(seat.basis * ratio, seat.origin * ratio))
				else:
					mount.position *= ratio
					mount.scale *= ratio
				mount.set_meta(MOUNT_SCALE_KEY, k)


## Seats a freshly placed arm mount (authored for arm size 1) on this mech's arm. The weapon grows with
## the hand, so grips keep their fit.
static func seat_arm_mount(mecha: Node3D, side: String, mount: Node3D) -> void:
	var k := arm_scale_for(mecha, side)
	mount.position *= k
	mount.scale = Vector3.ONE * k
	mount.set_meta(MOUNT_SCALE_KEY, k)


static func natural_speed_for(mecha: Node) -> float:
	return float(get_variant_for(mecha).get("locomotion", {}).get("natural_speed", MechaClipRetarget.NATURAL_SPEED))


static func lift_scale_for(mecha: Node) -> float:
	return float(get_variant_for(mecha).get("locomotion", {}).get("lift_scale", 1.0))


static func head_collar_for(mecha: Node) -> Vector3:
	return get_variant_for(mecha).get("body", {}).get("head_collar", MechaRig.HEAD_COLLAR_LOCAL)


## Hangar stance derived per variant: Standard stance deltas (HANGAR_POSE
## minus Standard rest) re-applied onto the variant rest, so the Armored
## Core stance keeps its character on any frame. Standard output reproduces
## MechaScaleSystem.HANGAR_POSE exactly.
static func hangar_pose_for(vid: String) -> Dictionary:
	var v := FrameVariantData.get_variant(vid)
	var rest: Dictionary = v.get("rest", {})
	var out := {}
	for key in HANGAR_PIVOT_PATHS:
		var path: String = HANGAR_PIVOT_PATHS[key]
		var stance_delta: Vector3 = (MechaScaleSystem.HANGAR_POSE.get(key, Vector3.ZERO) as Vector3) - (FrameVariantData.STANDARD_REST.get(path, Vector3.ZERO) as Vector3)
		out[key] = (rest.get(path, Vector3.ZERO) as Vector3) + stance_delta
	return out


## Muzzle-fallback geometry (weapon_manager INF paths: no visual mounted).
## The Standard design points are preserved exactly:
## - shoulder fallback == arm rest + shoulder mount local
##   ((-1.1424, 4.261, 0) + (0, 0.25, 0) == SHOULDER_LEFT_POS).
## - hand fallback keeps the Standard ratios to the rest table
##   (x = 0.5690 * |armX| -> 0.65; y = 0.46651 * legY -> 1.4; z = -1.1).
## Values are mecha-local (pre-root-scale), matching the fallback usage
## (mecha.global_position + global_basis * offset).
const HAND_FB_XRATIO := 0.65 / 1.1424
const HAND_FB_YRATIO := 1.4 / 3.001
const HAND_FB_Z := -1.1


static func hand_fallback_for(mecha: Node, side: String) -> Vector3:
	var rest: Dictionary = get_variant_for(mecha).get("rest", {})
	var armx := absf((rest.get("ArmLeft", Vector3.ZERO) as Vector3).x)
	var legy := absf((rest.get("LegLeft", Vector3.ZERO) as Vector3).y)
	var s := -1.0 if side == "left" else 1.0
	return Vector3(s * HAND_FB_XRATIO * armx, HAND_FB_YRATIO * legy, HAND_FB_Z)


static func shoulder_fallback_for(mecha: Node, side: String) -> Vector3:
	var v := get_variant_for(mecha)
	var rest: Dictionary = v.get("rest", {})
	var mounts: Dictionary = v.get("mounts", {})
	var key := "ArmLeft" if side == "left" else "ArmRight"
	return (rest.get(key, Vector3.ZERO) as Vector3) + (mounts.get("shoulder", Vector3.ZERO) as Vector3)


## Melee effective reach (arm + weapon extension at thrust peak).
## MELEE_BASE_REACH (1.6) already abstracts the Standard arm (shoulder to
## grip: |forearm.y| + |hand mount.y| = 0.6384 + 0.72 = MELEE_STD_ARM);
## only the ARM delta varies per frame (blades/weapons are shared), scaled
## by live root scale. Standard delta is exactly 0. NOT a blind multiplier:
## reach grows only by measured extra arm length, and the lunge shrinks by
## the same amount so range_distance == lunge + reach is preserved.
const MELEE_BASE_REACH := 1.6
const MELEE_STD_ARM := 1.3584


static func melee_hit_reach_for(mecha: Node) -> float:
	var v := get_variant_for(mecha)
	var rest: Dictionary = v.get("rest", {})
	var mounts: Dictionary = v.get("mounts", {})
	var arm := absf((rest.get("ArmLeft/ForearmLeft", Vector3.ZERO) as Vector3).y) \
		+ absf((mounts.get("hand", Vector3.ZERO) as Vector3).y)
	var s := 1.0
	if mecha is Node3D:
		s = maxf((mecha as Node3D).scale.y, 0.001)
	return MELEE_BASE_REACH + (arm - MELEE_STD_ARM) * s


## Dummy (enemy/ally) variant integration: single shared path, no duplicated
## tables. Standard is a no-op (dummy Standard tables stay verbatim).
## Non-standard applies variant rest + collision (+ FootIK when present).
## Call inside the dummy build, before animation rest capture.
static func apply_dummy_variant(dummy: Node3D, vid: String) -> bool:
	if String(vid) == FrameVariantData.STANDARD_ID:
		return false
	dummy.set_meta(META_KEY, String(FrameVariantData.get_variant(vid)["id"]))
	var v := FrameVariantData.get_variant(vid)
	apply_rest(dummy, v)
	apply_collision(dummy, v)
	apply_footik(dummy, v)
	return true
