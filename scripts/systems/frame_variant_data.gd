class_name FrameVariantData
extends RefCounted

## ---------------------------------------------------------------------------
## FRAME VARIANT DATA — data-driven physical frame configurations.
##
## The audit (VALKREN MODULAR FRAME <-> ANIMATION REUSE) proved locomotion and
## action animation are pivot-driven and rotation-based: drivers write pivot
## rotations plus rest-relative Y offsets, never bone lengths or rest
## positions. Variant differences are therefore DATA, not new animations.
##
## Conventions (follow GlobalData catalogs / MechaScaleSystem style):
## - Plain Dictionaries; units are mecha-LOCAL meters, the same space as the
##   mecha_base.tscn pivot transforms (root scale applies on top equally).
## - `rest` keys are pivot node paths; values are local rest positions.
## - `standard` reproduces production Standard behavior exactly.
## - This data holds NO keyframes, NO clips, NO per-frame animation copies.
## ---------------------------------------------------------------------------

const STANDARD_ID := "standard"
const HEAVY_ID := "heavy"
const EXTENDED_ID := "extended"
## Valkyrion: apex type inside the Valkren family (family "valkren", type "valkyrion").
## Its rest pose is NOT designed yet, so it reuses STANDARD_REST and is marked
## rest_status "placeholder". Replace its sockets when the numbers exist.
const VALKYRION_ID := "valkyrion"

## ---------------------------------------------------------------------------
## SOCKETS (Gunpla-style, see MechSocketLayout). These are the source of the
## rest tables below: the leg unit sets the height, the body sockets place
## arms and head, limb joints are internal to each limb part.
##   BODY_SOCKETS_*:     body-local (origin = Body pivot)
##   LEG_UNIT_SOCKETS_*: mecha-local (origin = ground under the leg unit)
## ---------------------------------------------------------------------------

## Standard body. Heavy keeps it but with a wider shoulder span.
const BODY_SOCKETS_STANDARD := {
	"Socket_Shoulder_L": Vector3(-1.1424, 0.42, 0),
	"Socket_Shoulder_R": Vector3(1.1424, 0.42, 0),
	"Socket_Neck": Vector3(0, 0.536, -0.16),
	"Socket_Waist": Vector3(0, -0.84, 0),
}

const BODY_SOCKETS_HEAVY := {
	"Socket_Shoulder_L": Vector3(-1.30, 0.42, 0),
	"Socket_Shoulder_R": Vector3(1.30, 0.42, 0),
	"Socket_Neck": Vector3(0, 0.536, -0.16),
	"Socket_Waist": Vector3(0, -0.84, 0),
}

const LEG_UNIT_SOCKETS_STANDARD := {
	"Socket_Waist": Vector3(0, 3.001, 0),
	"Socket_Hip_L": Vector3(-0.6384, 3.001, 0),
	"Socket_Hip_R": Vector3(0.6384, 3.001, 0),
}

## Heavy legs: taller hips and a wider stance. The pelvis block sits between the hips (on its flanks
## at 3.30). A waist column rises from the pelvis to the waist socket (4.04), where the body turns;
## the body's lowest geometry sits about 0.43 under its waist, so the waist is high enough to keep the
## torso clear of the hip joints (heavy_leg_unit.glb).
const LEG_UNIT_SOCKETS_HEAVY := {
	"Socket_Waist": Vector3(0, 4.04, 0),
	"Socket_Hip_L": Vector3(-0.72, 3.30, 0),
	"Socket_Hip_R": Vector3(0.72, 3.30, 0),
}

## Extended legs: Standard stance width, hips raised for +20% segments.
const LEG_UNIT_SOCKETS_EXTENDED := {
	"Socket_Waist": Vector3(0, 3.527, 0),
	"Socket_Hip_L": Vector3(-0.6384, 3.527, 0),
	"Socket_Hip_R": Vector3(0.6384, 3.527, 0),
}

## Joints inside the limb parts (elbow, knee, ankle).
const LIMB_JOINTS_STANDARD := {
	"ArmLeft/ForearmLeft": Vector3(0, -0.6384, 0),
	"ArmRight/ForearmRight": Vector3(0, -0.6384, 0),
	"LegLeft/ShinLeft": Vector3(0, -1.34, 0),
	"LegRight/ShinRight": Vector3(0, -1.34, 0),
	"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.291, 0),
	"LegRight/ShinRight/FootRight": Vector3(0, -1.291, 0),
}

## Heavy: +~14% limbs; feet still plant at the Standard ankle height
## (local ankle 0.37: 3.30 - 1.51 - 1.42 == 3.001 - 1.34 - 1.291).
const LIMB_JOINTS_HEAVY := {
	"ArmLeft/ForearmLeft": Vector3(0, -0.72, 0),
	"ArmRight/ForearmRight": Vector3(0, -0.72, 0),
	"LegLeft/ShinLeft": Vector3(0, -1.51, 0),
	"LegRight/ShinRight": Vector3(0, -1.51, 0),
	"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.42, 0),
	"LegRight/ShinRight/FootRight": Vector3(0, -1.42, 0),
}

## Extended: +20% limb segments (3.527 - 1.608 - 1.5492 == 0.3698).
const LIMB_JOINTS_EXTENDED := {
	"ArmLeft/ForearmLeft": Vector3(0, -0.7661, 0),
	"ArmRight/ForearmRight": Vector3(0, -0.7661, 0),
	"LegLeft/ShinLeft": Vector3(0, -1.608, 0),
	"LegRight/ShinRight": Vector3(0, -1.608, 0),
	"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.5492, 0),
	"LegRight/ShinRight/FootRight": Vector3(0, -1.5492, 0),
}

## Skinned full-body model per catalog frame type (frame_catalog entries' "type" field). A mech whose
## every section uses a frame type listed here is drawn with that one skinned model instead of the
## per-slot pivot meshes (see MechaAnimation._sync_attack_visuals). Frame types without an entry keep
## the pivot meshes until their own model is made.
const SKINNED_MODEL_BY_FRAME_TYPE := {
	"Standard Frame": "res://scenes/mecha/animations/innerframe_attack_clips.glb",
}


static func skinned_model_for_frame_type(frame_type: String) -> String:
	return String(SKINNED_MODEL_BY_FRAME_TYPE.get(frame_type, ""))


## ---------------------------------------------------------------------------
## REST TABLES — pivot node path -> local rest position. DERIVED from the
## sockets above by MechSocketLayout.compose_rest; never edit them directly.
## STANDARD_REST reproduces the mecha_base.tscn pivot transforms verbatim
## (pinned by hangar_posture_parity_verify and mech_socket_layout_verify).
## ---------------------------------------------------------------------------
static var STANDARD_REST: Dictionary = _frozen(MechSocketLayout.compose_rest(
	BODY_SOCKETS_STANDARD, LEG_UNIT_SOCKETS_STANDARD, LIMB_JOINTS_STANDARD))

static var HEAVY_REST: Dictionary = _frozen(MechSocketLayout.compose_rest(
	BODY_SOCKETS_HEAVY, LEG_UNIT_SOCKETS_HEAVY, LIMB_JOINTS_HEAVY))

## Extended: same body (and joint widths) as Standard, longer legs and arms.
static var EXTENDED_REST: Dictionary = _frozen(MechSocketLayout.compose_rest(
	BODY_SOCKETS_STANDARD, LEG_UNIT_SOCKETS_EXTENDED, LIMB_JOINTS_EXTENDED))

static var VALKYRION_REST: Dictionary = STANDARD_REST


static func _frozen(d: Dictionary) -> Dictionary:
	d.make_read_only()
	return d


## Frame models that carry their own socket empties (Socket_*, ADR 0006 phase 2). A frame type listed here
## reads its sockets from that model; a model missing a required socket falls back to the table.
const BODY_MODEL_BY_FRAME_TYPE := {"Heavy Frame": "res://assets/models/frames/heavy_body_frame.glb"}
## Leg unit model per leg frame type: its pelvis, hip and waist sockets come from the model.
const LEG_UNIT_MODEL_BY_FRAME_TYPE := {
	"Heavy Frame": "res://assets/models/frames/heavy_leg_unit.glb",
	"High-Mobility": "res://assets/models/frames/roller_leg_unit.glb",
}
static var _model_sockets: Dictionary = {}


## Socket positions read from a frame model (cached per path). Empty when the model cannot load or lacks a
## required socket, so the caller falls back to the table.
static func sockets_from_model(path: String, required: Array[String]) -> Dictionary:
	# Cache the raw sockets per file; the required list is checked on every call.
	if not _model_sockets.has(path):
		var raw := {}
		var packed := load(path) as PackedScene
		if packed != null:
			var root := packed.instantiate() as Node3D
			if root != null:
				raw = MechSocketLayout.sockets_from_scene(root)
				root.free()
		_model_sockets[path] = raw
	var out: Dictionary = _model_sockets[path]
	if out.is_empty() or not MechSocketLayout.missing(out, required).is_empty():
		return {}
	return out


## Hatch travel (metres, cockpit local) of a body frame model whose hatch must clear a tall opening. Models not
## listed keep the Standard travel (PartMeshManager.HATCH_OPEN_POS).
const HATCH_TRAVEL_BY_MODEL := {"res://assets/models/frames/heavy_body_frame.glb": Vector3(0.0, -0.536, -0.149)}


static func hatch_travel_for_model(path: String, standard: Vector3) -> Vector3:
	if HATCH_TRAVEL_BY_MODEL.has(path):
		return HATCH_TRAVEL_BY_MODEL[path] as Vector3
	return standard


## Frame type names that pick the Heavy socket tables. Any other type (Standard, Medium, Valkyrion,
## Pre-Cog, or a missing frame) uses the Standard tables until its own sockets are written.
const HEAVY_FRAME_TYPE := "Heavy Frame"


## ADR 0006 phase 2: the socket tables the worn frames call for. Body: Heavy body frame = Heavy body
## sockets. Legs: one leg-unit table for the whole mech; if either leg is Heavy both legs use the Heavy
## table, so the feet stay on the ground (a shorter leg under a taller hip would float). Arms: each
## arm's own Heavy limb table. Missing or non-Heavy frames give the Standard tables.
## The leg unit model for these leg frames (the first leg type that has one), or "" for pivot legs.
static func leg_unit_model_for(leg_types: Array) -> String:
	for t in leg_types:
		if LEG_UNIT_MODEL_BY_FRAME_TYPE.has(String(t)):
			return String(LEG_UNIT_MODEL_BY_FRAME_TYPE[String(t)])
	return ""


static func sockets_for_frames(body_type: String, leg_types: Array, arm_left_type: String, arm_right_type: String) -> Dictionary:
	var heavy_legs := false
	for t in leg_types:
		if String(t) == HEAVY_FRAME_TYPE:
			heavy_legs = true
	var limb: Dictionary = LIMB_JOINTS_STANDARD.duplicate()
	if heavy_legs:
		for key in ["LegLeft/ShinLeft", "LegRight/ShinRight", "LegLeft/ShinLeft/FootLeft", "LegRight/ShinRight/FootRight"]:
			limb[key] = LIMB_JOINTS_HEAVY[key]
	if arm_left_type == HEAVY_FRAME_TYPE:
		limb["ArmLeft/ForearmLeft"] = LIMB_JOINTS_HEAVY["ArmLeft/ForearmLeft"]
	if arm_right_type == HEAVY_FRAME_TYPE:
		limb["ArmRight/ForearmRight"] = LIMB_JOINTS_HEAVY["ArmRight/ForearmRight"]
	var body_sockets: Dictionary = BODY_SOCKETS_HEAVY if body_type == HEAVY_FRAME_TYPE else BODY_SOCKETS_STANDARD
	if BODY_MODEL_BY_FRAME_TYPE.has(body_type):
		var from_body := sockets_from_model(String(BODY_MODEL_BY_FRAME_TYPE[body_type]), MechSocketLayout.BODY_REQUIRED)
		if not from_body.is_empty():
			body_sockets = from_body
	var leg_sockets: Dictionary = LEG_UNIT_SOCKETS_HEAVY if heavy_legs else LEG_UNIT_SOCKETS_STANDARD
	var leg_model := leg_unit_model_for(leg_types)
	if leg_model != "":
		var from_legs := sockets_from_model(leg_model, MechSocketLayout.LEG_UNIT_REQUIRED)
		if not from_legs.is_empty():
			leg_sockets = from_legs
	return {"body": body_sockets, "legs": leg_sockets, "limb": limb}


## Socket sets per variant: {"body": BODY_SOCKETS_*, "legs": LEG_UNIT_SOCKETS_*}.
static func sockets_for(vid: String) -> Dictionary:
	match String(vid):
		HEAVY_ID:
			return {"body": BODY_SOCKETS_HEAVY, "legs": LEG_UNIT_SOCKETS_HEAVY}
		EXTENDED_ID:
			return {"body": BODY_SOCKETS_STANDARD, "legs": LEG_UNIT_SOCKETS_EXTENDED}
		_:
			return {"body": BODY_SOCKETS_STANDARD, "legs": LEG_UNIT_SOCKETS_STANDARD}

static func _variant(vid: String, display: String, rest: Dictionary, mounts: Dictionary, locomotion: Dictionary, footik: Dictionary, body: Dictionary) -> Dictionary:
	return {
		"id": vid,
		"display_name": display,
		"rest": rest,
		"mounts": mounts,
		"locomotion": locomotion,
		"footik": footik,
		"body": body,
	}


static func get_variant(vid: String) -> Dictionary:
	var v := _variant_base(vid)
	v["sockets"] = sockets_for(String(v["id"]))
	return v


static func _variant_base(vid: String) -> Dictionary:
	match String(vid):
		HEAVY_ID:
			return _variant(HEAVY_ID, "Heavy Frame",
				HEAVY_REST,
				{"hand": Vector3(0, -0.80, 0), "shoulder": Vector3(0, 0.30, 0)},
				{"natural_speed": 7.0, "bob_scale": 1.15, "lift_scale": 1.2},
				{"spacing": 0.45, "ray_height": 2.6, "ray_length": 3.6},
				{"capsule_h": 5.65, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})
		EXTENDED_ID:
			return _variant(EXTENDED_ID, "Extended Frame",
				EXTENDED_REST,
				{"hand": Vector3(0, -0.864, 0), "shoulder": Vector3(0, 0.25, 0)},
				{"natural_speed": 9.5, "bob_scale": 1.1, "lift_scale": 1.1},
				{"spacing": 0.40, "ray_height": 2.7, "ray_length": 3.6},
				{"capsule_h": 6.10, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})
		VALKYRION_ID:
			var vk := _variant(VALKYRION_ID, "Valkyrion Frame",
				VALKYRION_REST,
				{"hand": Vector3(0, -0.72, 0), "shoulder": Vector3(0, 0.25, 0)},
				{"natural_speed": 8.5, "bob_scale": 1.0, "lift_scale": 1.0},
				{"spacing": 0.38, "ray_height": 2.4, "ray_length": 3.3},
				{"capsule_h": 5.06, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})
			vk["family"] = "valkren"
			vk["type"] = "valkyrion"
			vk["rest_status"] = "placeholder"
			vk["repair_supply_multiplier"] = 2.0
			return vk
		_:
			return _variant(STANDARD_ID, "Standard Frame",
				STANDARD_REST,
				{"hand": Vector3(0, -0.72, 0), "shoulder": Vector3(0, 0.25, 0)},
				{"natural_speed": 8.5, "bob_scale": 1.0, "lift_scale": 1.0},
				{"spacing": 0.38, "ray_height": 2.4, "ray_length": 3.3},
				{"capsule_h": 5.06, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})


## SUPPLY multiplier for professional repair. Standard and unknown ids are 1.0.
static func repair_supply_multiplier(vid: String) -> float:
	return float(get_variant(vid).get("repair_supply_multiplier", 1.0))


static func variant_ids() -> Array[String]:
	return [STANDARD_ID, HEAVY_ID, EXTENDED_ID, VALKYRION_ID]
