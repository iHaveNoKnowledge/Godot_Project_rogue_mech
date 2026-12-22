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

## The torso is sized by the cockpit, the limbs are sized to the torso (ADR 0008).
const BODY_SOCKETS_STANDARD := {
	"Socket_Shoulder_L": Vector3(-1.55, 0.42, 0),
	"Socket_Shoulder_R": Vector3(1.55, 0.42, 0),
	"Socket_Neck": Vector3(0, 0.536, -0.16),
	"Socket_Waist": Vector3(0, -0.84, 0),
}

## Every body shares the shoulder span (ADR 0008).
const BODY_SOCKETS_HEAVY := BODY_SOCKETS_STANDARD

const LEG_UNIT_SOCKETS_STANDARD := {
	"Socket_Waist": Vector3(0, 4.251, 0),
	"Socket_Hip_L": Vector3(-0.95, 3.751, 0),
	"Socket_Hip_R": Vector3(0.95, 3.751, 0),
}

## Standard Frame's own leg unit (ADR 0008, "Hips width"): its hips stand at x 1.167, to match the owner's model.
const LEG_UNIT_SOCKETS_STANDARD_FRAME := {
	"Socket_Waist": Vector3(0, 4.251, 0),
	"Socket_Hip_L": Vector3(-1.1665, 3.751, 0),
	"Socket_Hip_R": Vector3(1.1665, 3.751, 0),
}

## Every other leg unit shares the stance (ADR 0008); Heavy differs by thickness and shape.
const LEG_UNIT_SOCKETS_HEAVY := LEG_UNIT_SOCKETS_STANDARD

## Joints inside the limb parts (elbow, knee, ankle). Every frame shares them (ADR 0007, numbers of ADR 0008):
## frames differ in thickness and shape, never in limb length, so the same clips give the same pose on every frame.
const LIMB_JOINTS_STANDARD := {
	"ArmLeft/ForearmLeft": Vector3(0, -0.798, 0),
	"ArmRight/ForearmRight": Vector3(0, -0.798, 0),
	"LegLeft/ShinLeft": Vector3(0, -1.675, 0),
	"LegRight/ShinRight": Vector3(0, -1.675, 0),
	"LegLeft/ShinLeft/FootLeft": Vector3(0, -1.6135, 0),
	"LegRight/ShinRight/FootRight": Vector3(0, -1.6135, 0),
}

## Skinned full-body model per catalog frame type (frame_catalog entries' "type" field). A mech whose
## every section uses a frame type listed here is drawn with that one skinned model instead of the
## per-slot pivot meshes (see MechaAnimation._sync_attack_visuals). Frame types without an entry keep
## the pivot meshes until their own model is made. Empty since ADR 0008: the Standard model's limbs do not
## follow the joint layout. It stays the hidden pose source of the swings (AttackRigDisplay.show_clip).
static var skinned_model_by_frame_type: Dictionary = {}


static func skinned_model_for_frame_type(frame_type: String) -> String:
	return String(skinned_model_by_frame_type.get(frame_type, ""))


## Thickness ladder (frame shapes design 4.2): how much thicker than Standard a frame type's members are,
## in width and depth only (never in length), from its catalog weight. The model hand scales with it too.
const THICKNESS_BY_FRAME_TYPE := {
	"Pre-Cog Frame": 0.70,
	"Standard Frame": 1.0,
	"Valkyrion Frame": 1.0,
	"Medium Frame": 1.2,
	"High-Mobility": 1.2,
	"Heavy Frame": 1.45,
}


static func thickness_for_frame_type(frame_type: String) -> float:
	return float(THICKNESS_BY_FRAME_TYPE.get(frame_type, 1.0))


## ---------------------------------------------------------------------------
## REST TABLES — pivot node path -> local rest position. DERIVED from the
## sockets above by MechSocketLayout.compose_rest; never edit them directly.
## STANDARD_REST reproduces the mecha_base.tscn pivot transforms verbatim
## (pinned by hangar_posture_parity_verify and mech_socket_layout_verify).
## ---------------------------------------------------------------------------
static var STANDARD_REST: Dictionary = _frozen(MechSocketLayout.compose_rest(
	BODY_SOCKETS_STANDARD, LEG_UNIT_SOCKETS_STANDARD, LIMB_JOINTS_STANDARD))

static var HEAVY_REST: Dictionary = _frozen(MechSocketLayout.compose_rest(
	BODY_SOCKETS_HEAVY, LEG_UNIT_SOCKETS_HEAVY, LIMB_JOINTS_STANDARD))

static var VALKYRION_REST: Dictionary = STANDARD_REST


static func _frozen(d: Dictionary) -> Dictionary:
	d.make_read_only()
	return d


## Frame models that carry their own socket empties (Socket_*, ADR 0006 phase 2). A frame type listed here
## reads its sockets from that model; a model missing a required socket falls back to the table.
const BODY_MODEL_BY_FRAME_TYPE := {
	"Standard Frame": "res://assets/models/frames/standard_body_frame.glb",
	"Heavy Frame": "res://assets/models/frames/heavy_body_frame.glb",
	"Medium Frame": "res://assets/models/frames/medium_body_frame.glb",
}


## True when the body frame type is drawn by its own frame model (no procedural chassis, no head frame).
static func has_body_model(frame_type: String) -> bool:
	return BODY_MODEL_BY_FRAME_TYPE.has(frame_type)


## Pelvis of the leg frames that have no leg unit of their own yet.
const DEFAULT_LEG_UNIT_MODEL := "res://assets/models/frames/standard_leg_unit.glb"

## Leg unit model per leg frame type: its pelvis, hip and waist sockets come from the model. The roller
## (High-Mobility) leg unit is built with the Medium frame (tools/frames/recipes/medium.py): the shared pelvis
## (recipes/pelvis.py) on the ADR 0008 layout, hips x 0.95, its top (4.316 m) below every model body's lowest point
## (controller ruling 8).
const LEG_UNIT_MODEL_BY_FRAME_TYPE := {
	"Standard Frame": "res://assets/models/frames/standard_frame_leg_unit_table.glb",
	"Valkyrion Frame": DEFAULT_LEG_UNIT_MODEL,
	"Pre-Cog Frame": DEFAULT_LEG_UNIT_MODEL,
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


## The cockpit opens at the rear (frame shapes spec 4.7): the hatch (SlidingCarriage) slides straight back (+Z) on its
## rails, then the CockpitSeat slides straight back out through the opening with the pilot on it. Travel is in
## Body/FrameMesh container units, per body model; models not listed keep the Standard travel
## (PartMeshManager.HATCH_OPEN_POS and SEAT_OPEN_POS). The seat travels far enough that the pilot on it sits behind
## the body (the Standard cockpit ends at z 0.75), where the pilot steps off. The Heavy cage ends at z 0.522: its
## seat travels 0.79 so the pilot (front at z -0.205) ends 0.064 (0.107 m) behind it, and its hatch door travels
## 0.58, on rails over the cage's top beams, to stand 0.054 behind the open seat (tools/frames/recipes/heavy.py
## HATCH_TRAVEL and SEAT_TRAVEL; build_frame_models.check sweeps both slides). The Medium cage ends at z 0.510: its seat
## travels 0.78 (the pilot ends 0.065 behind it) and its door 0.58 (tools/frames/recipes/medium.py). The Standard body
## (the owner's hand-made cockpit, opened at the rear by tools/frames/standard_cockpit.py) ends at z 0.952: its seat
## (pilot front at z -0.035) travels 1.05, so the pilot ends 0.063 behind it, and its door, which covers the opening
## the seat passes through, travels 1.0 to stand 0.07 behind the open seat.
const HATCH_TRAVEL_BY_MODEL := {
	"res://assets/models/frames/standard_body_frame.glb": Vector3(0.0, 0.0, 1.0),
	"res://assets/models/frames/heavy_body_frame.glb": Vector3(0.0, 0.0, 0.58),
	"res://assets/models/frames/medium_body_frame.glb": Vector3(0.0, 0.0, 0.58),
}
const SEAT_TRAVEL_BY_MODEL := {
	"res://assets/models/frames/standard_body_frame.glb": Vector3(0.0, 0.0, 1.05),
	"res://assets/models/frames/heavy_body_frame.glb": Vector3(0.0, 0.0, 0.79),
	"res://assets/models/frames/medium_body_frame.glb": Vector3(0.0, 0.0, 0.78),
}


static func hatch_travel_for_model(path: String, standard: Vector3) -> Vector3:
	if HATCH_TRAVEL_BY_MODEL.has(path):
		return HATCH_TRAVEL_BY_MODEL[path] as Vector3
	return standard


static func seat_travel_for_model(path: String, standard: Vector3) -> Vector3:
	if SEAT_TRAVEL_BY_MODEL.has(path):
		return SEAT_TRAVEL_BY_MODEL[path] as Vector3
	return standard


## Frame type names that pick the Heavy socket tables. Any other type (Standard, Medium, Valkyrion,
## Pre-Cog, or a missing frame) uses the Standard tables until its own sockets are written.
const HEAVY_FRAME_TYPE := "Heavy Frame"
const STANDARD_FRAME_TYPE := "Standard Frame"


## The leg unit model for these leg frames (the first leg type that has one), or "" for pivot legs.
static func leg_unit_model_for(leg_types: Array) -> String:
	for t in leg_types:
		if LEG_UNIT_MODEL_BY_FRAME_TYPE.has(String(t)):
			return String(LEG_UNIT_MODEL_BY_FRAME_TYPE[String(t)])
	return ""


## ADR 0006 phase 2 on the shared joint layout (ADR 0007, numbers of ADR 0008): the socket tables the worn frames
## call for. Body: a body frame model's own sockets, else its type's table. Legs: one leg unit for the whole mech;
## if either leg is Heavy both legs use the Heavy leg unit. Every vertical value comes from the layout
## (conform_to_layout); a frame's horizontal spans (shoulder and hip x) may only be wider than the layout's. Limb
## joints are the same for every frame, so the arm types do not change them.
static func sockets_for_frames(body_type: String, leg_types: Array, _arm_left_type: String, _arm_right_type: String) -> Dictionary:
	var heavy_legs := false
	for t in leg_types:
		if String(t) == HEAVY_FRAME_TYPE:
			heavy_legs = true
	var body_sockets: Dictionary = BODY_SOCKETS_HEAVY if body_type == HEAVY_FRAME_TYPE else BODY_SOCKETS_STANDARD
	if BODY_MODEL_BY_FRAME_TYPE.has(body_type):
		var from_body := sockets_from_model(String(BODY_MODEL_BY_FRAME_TYPE[body_type]), MechSocketLayout.BODY_REQUIRED)
		if not from_body.is_empty():
			body_sockets = from_body
	var standard_legs := false
	for t in leg_types:
		if String(t) == STANDARD_FRAME_TYPE:
			standard_legs = true
	var leg_layout: Dictionary = LEG_UNIT_SOCKETS_HEAVY
	if not heavy_legs:
		leg_layout = LEG_UNIT_SOCKETS_STANDARD_FRAME if standard_legs else LEG_UNIT_SOCKETS_STANDARD
	var leg_sockets: Dictionary = leg_layout
	var leg_model := leg_unit_model_for(leg_types)
	if leg_model != "":
		var from_legs := sockets_from_model(leg_model, MechSocketLayout.LEG_UNIT_REQUIRED)
		if not from_legs.is_empty():
			leg_sockets = from_legs
	return {
		"body": conform_to_layout(body_sockets, BODY_SOCKETS_STANDARD),
		"legs": conform_to_layout(leg_sockets, leg_layout),
		"limb": LIMB_JOINTS_STANDARD,
	}


## The sockets on the shared joint layout (ADR 0007, 0008): each socket takes y and z from `layout`, and x too
## unless the frame itself is wider. `layout` is (BODY_SOCKETS_STANDARD or LEG_UNIT_SOCKETS_STANDARD). Sockets the layout does not
## name are kept as they are.
static func conform_to_layout(sockets: Dictionary, layout: Dictionary) -> Dictionary:
	var out := {}
	for k in sockets:
		var p: Vector3 = sockets[k]
		if layout.has(k):
			var l: Vector3 = layout[k]
			out[k] = Vector3(signf(l.x) * maxf(absf(p.x), absf(l.x)), l.y, l.z)
		else:
			out[k] = p
	return out


## Socket sets per variant: {"body": BODY_SOCKETS_*, "legs": LEG_UNIT_SOCKETS_*}.
static func sockets_for(vid: String) -> Dictionary:
	match String(vid):
		HEAVY_ID:
			return {"body": BODY_SOCKETS_HEAVY, "legs": LEG_UNIT_SOCKETS_HEAVY}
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
				{"hand": Vector3(0, -1.0, 0), "shoulder": Vector3(0, 0.375, 0)},
				{"natural_speed": 8.75, "bob_scale": 1.15, "lift_scale": 1.2},
				{"spacing": 0.5625, "ray_height": 3.25, "ray_length": 4.5},
				{"capsule_h": 6.90, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})
		VALKYRION_ID:
			var vk := _variant(VALKYRION_ID, "Valkyrion Frame",
				VALKYRION_REST,
				{"hand": Vector3(0, -0.90, 0), "shoulder": Vector3(0, 0.3125, 0)},
				{"natural_speed": 10.625, "bob_scale": 1.0, "lift_scale": 1.0},
				{"spacing": 0.475, "ray_height": 3.0, "ray_length": 4.125},
				{"capsule_h": 6.31, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})
			vk["family"] = "valkren"
			vk["type"] = "valkyrion"
			vk["rest_status"] = "placeholder"
			vk["repair_supply_multiplier"] = 2.0
			return vk
		_:
			return _variant(STANDARD_ID, "Standard Frame",
				STANDARD_REST,
				{"hand": Vector3(0, -0.90, 0), "shoulder": Vector3(0, 0.3125, 0)},
				{"natural_speed": 10.625, "bob_scale": 1.0, "lift_scale": 1.0},
				{"spacing": 0.475, "ray_height": 3.0, "ray_length": 4.125},
				{"capsule_h": 6.31, "capsule_r": 0.96, "head_collar": Vector3(0, 0.536, -0.16)})


## SUPPLY multiplier for professional repair. Standard and unknown ids are 1.0.
static func repair_supply_multiplier(vid: String) -> float:
	return float(get_variant(vid).get("repair_supply_multiplier", 1.0))


static func variant_ids() -> Array[String]:
	return [STANDARD_ID, HEAVY_ID, VALKYRION_ID]
