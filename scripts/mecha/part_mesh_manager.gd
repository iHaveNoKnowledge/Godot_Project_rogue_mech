extends Node3D

const MASTER_PBR_SHADER: Shader = preload("res://shaders/mecha_master_pbr.gdshader")
# Centralized scale — use MechaScaleSystem.WORLD_SCALE (newest). Kept here for legacy callers that reference part_mesh_manager.WORLD_SCALE
const WORLD_SCALE: float = MechaScaleSystem.WORLD_SCALE
const INV_WORLD_SCALE: float = MechaScaleSystem.INV_WORLD_SCALE
const ArmorFrameFit = preload("res://scripts/mecha/armor_frame_fit.gd")

var slot_meshes: Dictionary = {}
# Visual section -> catalog frame type of its equipped frame ("" = no frame). Set on every rebuild.
var slot_frame_types: Dictionary = {}
## section -> ArmorPart of the armour the section was last built with (absent when it wears none).
var _worn_armor: Dictionary = {}
# Visual section -> true while the section is hidden (no frame, or its frame was destroyed).
var slot_hidden: Dictionary = {}
# When true, slots without an inner frame render a faint translucent skeleton
# instead of hiding — used by the hangar's from-zero REGISTER assembly so the
# player can see where each missing frame goes. Driven by the garage preview.
var ghost_mode: bool = false
# Cached ghost material: ghost frames rebuild constantly during an assembly.
var _ghost_mat: StandardMaterial3D = null

# Shared base materials (class-wide cache). Every mech build — player, allies
# AND every enemy spawn — used to news up ~30 ShaderMaterials per mech
# (2 armor + 3 frame per slot x 6 slots), stalling combat entry and every
# reinforcement wave. The base materials are never mutated after creation
# (damage cracks use separate material_overlay slots, the realistic-fix pass
# skips ShaderMaterials), so sharing them across all meshes/mechs is safe and
# also cuts draw-state changes. Armor paint varies by color -> keyed by html.
static var _shared_armor_mats: Dictionary = {}
static var _shared_dark_trim_mat: ShaderMaterial = null
static var _shared_frame_mat: Material = null
static var _shared_chrome_mat: Material = null
static var _shared_plain_trim_mat: Material = null
static var _shared_eye_mat: Material = null
static var _shared_holo_mat: StandardMaterial3D = null
static var _shared_pilot_mat: StandardMaterial3D = null
static var _shared_visor_mat: StandardMaterial3D = null

## Cockpit Tub & Sliding Carriage state
const COCKPIT_BLENDER_GLB := "res://assets/models/mech_cockpit_tub.glb"
## Hybrid Blender/procedural switch. true = use Blender .glb/.tscn when the
## ArmorPart assigns mesh_scene/inner_frame_scene, otherwise fall back to the
## procedural builders. false = force procedural for every slot (debug/art check).
## Off for now: the Blender armor GLBs (blue set) were generated as full-body meshes and then
## cut by AI, so plates float and the chest armor covers the inner frame. Procedural frames and
## armor render cleanly until the armor meshes are re-authored. A re-authored part opts back in
## on its own with ArmorPart.use_authored_mesh.
@export var use_blender_models: bool = false
var is_cockpit_open: bool = false
var is_cockpit_pilot_seated: bool = false
var _cockpit_tween: Tween = null


func set_ghost_mode(enabled: bool) -> void:
	ghost_mode = enabled


func _ready() -> void:
	var mecha = get_parent()
	if mecha:
		var health = mecha.get_node_or_null("HealthSystem")
		if health:
			if health.has_signal("part_destroyed"):
				health.part_destroyed.connect(_on_part_destroyed)
			if health.has_signal("armor_broken"):
				health.armor_broken.connect(_on_armor_broken)
	_hide_all_legacy_models()


func _on_armor_broken(slot_name: String) -> void:
	_show_inner_frame(slot_name)


# Hides legacy glTF model (Zenisrev) and default primitive meshes in mecha_base.tscn
func _hide_all_legacy_models() -> void:
	var mecha = get_parent()
	if not mecha:
		return
	var zenisrev = mecha.get_node_or_null("Zenisrev")
	if zenisrev:
		zenisrev.visible = false

	for slot in GlobalData.VISUAL_SECTIONS:
		var p_node = _get_slot_parent_node(slot)
		if p_node:
			_hide_legacy_slot_meshes(p_node)
		var l_node = _get_slot_lower_parent_node(slot)
		if l_node:
			_hide_legacy_slot_meshes(l_node)


## Visual sections whose frame type has a skinned model (FrameVariantData), in VISUAL_SECTIONS order.
## The skinned model draws only these sections; every other section keeps its pivot frame and armour.
func skinned_sections() -> Array:
	var out: Array = []
	for section in GlobalData.VISUAL_SECTIONS:
		var m := FrameVariantData.skinned_model_for_frame_type(String(slot_frame_types.get(section, "")))
		if m != "":
			out.append(section)
	return out


## Skinned model shared by the skinned sections, or "" when no section is skinned or two skinned
## sections name different models (one rig cannot draw two models; those sections stay on pivots).
func skinned_frame_model() -> String:
	var model := ""
	for section in skinned_sections():
		var m := FrameVariantData.skinned_model_for_frame_type(String(slot_frame_types.get(section, "")))
		if model == "":
			model = m
		elif m != model:
			return ""
	return model


## True while `section` draws nothing (no frame equipped, or its frame was destroyed).
func is_section_hidden(section: String) -> bool:
	return bool(slot_hidden.get(section, false))


## True when the frame's legs are drawn by a leg unit model that exists on disk. Only then do its leg
## pivots skip the procedural frame; without the model the procedural legs are the fallback.
func _leg_unit_model_drawn(frame_data: Variant) -> bool:
	if frame_type_of(frame_data) != "Standard Frame":
		return false
	var path := FrameVariantData.leg_unit_model_for([frame_type_of(frame_data)])
	return path != "" and ResourceLoader.exists(path)


static func frame_type_of(frame_data: Variant) -> String:
	if frame_data is Dictionary:
		return String((frame_data as Dictionary).get("type", ""))
	return ""


# Hides BOTH frame and armor for a slot when NO inner frame is equipped on that slot.
func hide_slot_completely(slot_name: String) -> void:
	slot_hidden[slot_name] = true
	var entry = slot_meshes.get(slot_name)
	if entry == null:
		return
	if entry["armor"]: entry["armor"].visible = false
	if entry.get("armor_lower") and entry["armor_lower"]: entry["armor_lower"].visible = false
	if entry.get("armor_foot") and entry["armor_foot"]: entry["armor_foot"].visible = false
	if entry.get("pelvis") and entry["pelvis"]: entry["pelvis"].visible = false
	if entry["frame"]: entry["frame"].visible = false
	if entry.get("frame_lower") and entry["frame_lower"]: entry["frame_lower"].visible = false
	if entry.get("frame_foot") and entry["frame_foot"]: entry["frame_foot"].visible = false
	var mecha := get_parent() as Node3D
	if mecha != null and slot_name.begins_with("leg_"):
		_sync_leg_unit_visibility(mecha)


## The cockpit opens at the rear (frame shapes spec 4.7). The hatch (SlidingCarriage) slides straight back (+Z),
## then the CockpitSeat slides straight back out through the opening carrying the pilot; the front stays closed.
## HATCH_OPEN_POS is the hatch travel, the single source of truth for the frame carriage AND the armor carriage:
## both track identically so hatch armor inherits the exact motion of the hatch (no per-armor offsets).
## SEAT_OPEN_POS is the seat travel. Both are the Standard travel in Body/FrameMesh container units; a body model
## can set its own (HATCH_TRAVEL_BY_MODEL and SEAT_TRAVEL_BY_MODEL in FrameVariantData).
const HATCH_OPEN_POS := Vector3(0.0, 0.0, 0.44)
const SEAT_OPEN_POS := Vector3(0.0, 0.0, 1.05)
const HATCH_SLIDE_TIME := 0.75
const SEAT_SLIDE_TIME := 0.6
## Travel of the body frame in use. Set when the body is built.
var _hatch_open_pos: Vector3 = HATCH_OPEN_POS
var _seat_open_pos: Vector3 = SEAT_OPEN_POS
## How far open the hatch and the seat are (0 closed, 1 open).
var _hatch_open_t := 0.0
var _seat_open_t := 0.0


## Finds the hatch motion owner under a body container. Recursive: custom
## armor/frame scenes may nest their carriage deeper than a direct child.
func _find_hatch_carriage(container: Node) -> Node3D:
	if container == null:
		return null
	return container.find_child("SlidingCarriage", true, false) as Node3D


## Opens or closes the cockpit at the rear (frame shapes spec 4.7). Opening slides the hatch (frame and armour
## carriages together) straight back, then the seat with the pilot on it straight back out through the opening;
## closing runs in reverse: the seat comes back in, then the hatch closes.
func set_cockpit_open(open: bool, animate: bool = true) -> void:
	is_cockpit_open = open
	var hatches := _hatch_carriages()
	var seat := _cockpit_seat()
	if hatches.is_empty() and seat == null:
		return

	if AudioManager and AudioManager.has_method("play_hatch_open"):
		var sfx_node: Node3D = hatches[0] if not hatches.is_empty() else seat
		var sfx_pos := Vector3.ZERO
		if is_instance_valid(sfx_node) and sfx_node.is_inside_tree():
			sfx_pos = sfx_node.global_position
		if open:
			AudioManager.play_hatch_open(sfx_pos)
		else:
			AudioManager.play_hatch_close(sfx_pos)

	if _cockpit_tween and _cockpit_tween.is_valid():
		_cockpit_tween.kill()

	var target := 1.0 if open else 0.0
	if not animate or not is_inside_tree():
		_pose_hatch(target)
		_pose_seat(target)
		return

	_cockpit_tween = create_tween()
	var ease := Tween.EASE_OUT if open else Tween.EASE_IN_OUT
	if open:
		_cockpit_tween.tween_method(_pose_hatch, _hatch_open_t, target, HATCH_SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(ease)
		_cockpit_tween.tween_method(_pose_seat, _seat_open_t, target, SEAT_SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(ease)
	else:
		_cockpit_tween.tween_method(_pose_seat, _seat_open_t, target, SEAT_SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(ease)
		_cockpit_tween.tween_method(_pose_hatch, _hatch_open_t, target, HATCH_SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(ease)


## The hatch motion owners of the body: the frame carriage and the armour carriage.
func _hatch_carriages() -> Array[Node3D]:
	var carriages: Array[Node3D] = []
	var body_entry = slot_meshes.get("body")
	if body_entry:
		for key in ["frame", "armor"]:
			if body_entry.get(key) and is_instance_valid(body_entry[key]):
				var c := _find_hatch_carriage(body_entry[key])
				if c != null:
					carriages.append(c)
	return carriages


## The seat the pilot rides (Body/FrameMesh/CockpitSeat), or null.
func _cockpit_seat() -> Node3D:
	var body_entry = slot_meshes.get("body")
	if body_entry and body_entry.get("frame") and is_instance_valid(body_entry["frame"]):
		return (body_entry["frame"] as Node).find_child("CockpitSeat", true, false) as Node3D
	return null


## Closed place of a sliding cockpit part: where its model put it (generated parts sit at zero).
func _closed_place(n: Node3D) -> Vector3:
	return n.get_meta("closed_position", Vector3.ZERO)


## Poses the hatch `t` of the way open (0 closed, 1 open).
func _pose_hatch(t: float) -> void:
	_hatch_open_t = t
	for c in _hatch_carriages():
		c.position = _closed_place(c) + _hatch_open_pos * t
	_update_hatch_pistons()


## Poses the seat `t` of the way out (0 in, 1 out behind the body).
func _pose_seat(t: float) -> void:
	_seat_open_t = t
	var seat := _cockpit_seat()
	if seat != null:
		seat.position = _closed_place(seat) + _seat_open_pos * t


## Where the pilot steps off and boards (world space): the seat's open position, behind the mech. Null when the
## body has no seat in the tree.
func cockpit_exit_position() -> Variant:
	var seat := _cockpit_seat()
	if seat == null or not seat.is_inside_tree():
		return null
	return (seat.get_parent() as Node3D).global_transform * (_closed_place(seat) + _seat_open_pos)


## Dynamically tracks and rotates the hatch hydraulic cylinders on the tub and piston rods on the carriage
## so that as the hatch opens and drops, the pistons realistically tilt and extend between their clevis pivots.
## Telescoping: the rod stretches/retracts so its tip always stays engaged inside
## the cylinder (Blender: closed 0.40m, open 0.89m, cyl 0.42m — fixed rod floats).
## All math runs in the pivot's LOCAL units: pivots sit under scaled containers
## (global scale ~1.93), so a global-meter length applied raw in local space
## overshoots ~2x and stabs through the cockpit.
const HATCH_CYL_LEN := 0.42
const HATCH_ROD_ENGAGE := 0.08
func _update_hatch_pistons() -> void:
	var body_entry = slot_meshes.get("body")
	if not body_entry or not body_entry.get("frame") or not is_instance_valid(body_entry["frame"]):
		return
	var frame_mesh: Node3D = body_entry["frame"]
	var tub = frame_mesh.get_node_or_null("CockpitTub")
	if not tub:
		return

	# The rods' clevis pivots sit on the hatch, or on the closed FrontCowl of a front-opening model.
	for side in ["L", "R"]:
		var piv_tub = tub.find_child("HatchPivotTub_" + side, true, false) as Node3D
		var piv_car = frame_mesh.find_child("HatchPivotCarriage_" + side, true, false) as Node3D
		if piv_tub and piv_car and piv_tub.is_inside_tree() and piv_car.is_inside_tree():
			var g_tub: Vector3 = piv_tub.global_position
			var g_car: Vector3 = piv_car.global_position
			if g_tub.distance_squared_to(g_car) > 0.001:
				piv_tub.look_at(g_car, Vector3.UP)
				piv_car.look_at(g_tub, Vector3.UP)
				piv_car.rotate_object_local(Vector3.UP, PI)
				_fit_hatch_rod(piv_car, g_tub, g_car, side)


## Stretches the carriage piston rod so its tip stays engaged inside the tub
## cylinder: need = dist - cyl + engage (clamped, all in pivot-local units).
## Locks: cylinder untouched on the cockpit tub, rod base pinned at the hatch
## clevis pivot, tip always inside the cylinder span (never slips out, never
## punches through the back). Scales only the rod's long axis.
func _fit_hatch_rod(piv_car: Node3D, g_tub: Vector3, g_car: Vector3, side: String) -> void:
	var rod := piv_car.find_child("HatchPistonRod_" + side, true, false) as MeshInstance3D
	if rod == null:
		return
	var ps: Vector3 = piv_car.global_transform.basis.get_scale()
	var unit: float = (ps.x + ps.y + ps.z) / 3.0
	if unit <= 0.0:
		return
	var dist_local: float = g_tub.distance_to(g_car) / unit
	var need: float = clampf(dist_local - HATCH_CYL_LEN + HATCH_ROD_ENGAGE, 0.15, 1.2)
	if not rod.has_meta("base_len"):
		var aabb_size: Vector3 = rod.get_aabb().size
		var axis := 2
		var bl: float = aabb_size.z
		if aabb_size.x >= aabb_size.y and aabb_size.x >= aabb_size.z:
			axis = 0
			bl = aabb_size.x
		elif aabb_size.y >= aabb_size.x and aabb_size.y >= aabb_size.z:
			axis = 1
			bl = aabb_size.y
		if bl <= 0.0:
			return
		rod.set_meta("base_len", bl)
		rod.set_meta("axis", axis)
	var base_len: float = float(rod.get_meta("base_len"))
	if base_len <= 0.0:
		return
	var axis_i: int = int(rod.get_meta("axis"))
	var f: float = clampf(need / base_len, 0.2, 4.0)
	var s := Vector3.ONE
	if axis_i == 0:
		s.x = f
	elif axis_i == 1:
		s.y = f
	else:
		s.z = f
	rod.scale = s
	rod.visible = true
	var local_dir: Vector3 = piv_car.to_local(g_tub)
	if local_dir.length_squared() > 0.000001:
		rod.position = local_dir.normalized() * (need * 0.5)


## Sets whether the pilot mannequin on the cockpit seat is visible.
func set_cockpit_pilot_seated(seated: bool) -> void:
	is_cockpit_pilot_seated = seated
	var seat := _cockpit_seat()
	var pilot: Node = seat.find_child("CockpitPilot", true, false) if seat != null else null
	if pilot is Node3D:
		pilot.visible = seated


## Synchronizes newly rebuilt slot meshes with current cockpit open/seated state.
func _sync_cockpit_state() -> void:
	if _cockpit_tween and _cockpit_tween.is_valid():
		_cockpit_tween.kill()
	var target := 1.0 if is_cockpit_open else 0.0
	_pose_hatch(target)
	_pose_seat(target)
	set_cockpit_pilot_seated(is_cockpit_pilot_seated)


## Metres per container unit for a section (MechaScaleSystem): the limbs have their own unit.
static func container_unit(section: String) -> float:
	return MechaScaleSystem.LIMB_WORLD_SCALE if section.begins_with("arm_") or section.begins_with("leg_") else WORLD_SCALE


func initialize_slot(slot_name: String, part: ArmorPart, apply_player_damage: bool = true, frame_data: Variant = null) -> void:
	var parent_node = _get_slot_parent_node(slot_name)
	if parent_node == null:
		return
	slot_hidden[slot_name] = false
	var own_mecha := get_parent() as Node3D
	if own_mecha != null and slot_name.begins_with("leg_"):
		_sync_leg_unit_visibility(own_mecha)

	var lower_parent_node = _get_slot_lower_parent_node(slot_name)
	var foot_parent_node = _get_slot_foot_parent_node(slot_name)

	# Hide legacy placeholder primitives in mecha_base.tscn
	_hide_legacy_slot_meshes(parent_node)
	if lower_parent_node:
		_hide_legacy_slot_meshes(lower_parent_node)
	if foot_parent_node:
		_hide_legacy_slot_meshes(foot_parent_node)

	var unit := container_unit(slot_name)
	# 1. Setup Frame & Armor containers for Upper Joint (Shoulder / Hip)
	# Scale 1.0 world: containers scaled to WORLD_SCALE so procedural meshes (authored at 1.6) render at true 4.73m
	var frame_mesh = parent_node.get_node_or_null("FrameMesh")
	if frame_mesh == null:
		frame_mesh = Node3D.new()
		frame_mesh.name = "FrameMesh"
		frame_mesh.scale = Vector3.ONE * unit
		parent_node.add_child(frame_mesh)
	else:
		frame_mesh.scale = Vector3.ONE * unit

	var armor_mesh = parent_node.get_node_or_null("ArmorMesh")
	if armor_mesh == null:
		armor_mesh = Node3D.new()
		armor_mesh.name = "ArmorMesh"
		armor_mesh.scale = Vector3.ONE * unit
		parent_node.add_child(armor_mesh)
	else:
		armor_mesh.scale = Vector3.ONE * unit

	# 2. Setup Frame & Armor containers for Lower Joint (Elbow / Knee)
	var frame_mesh_lower: Node3D = null
	var armor_mesh_lower: Node3D = null
	if lower_parent_node:
		frame_mesh_lower = lower_parent_node.get_node_or_null("FrameMesh")
		if frame_mesh_lower == null:
			frame_mesh_lower = Node3D.new()
			frame_mesh_lower.name = "FrameMesh"
			frame_mesh_lower.scale = Vector3.ONE * unit
			lower_parent_node.add_child(frame_mesh_lower)
		else:
			frame_mesh_lower.scale = Vector3.ONE * unit

		armor_mesh_lower = lower_parent_node.get_node_or_null("ArmorMesh")
		if armor_mesh_lower == null:
			armor_mesh_lower = Node3D.new()
			armor_mesh_lower.name = "ArmorMesh"
			armor_mesh_lower.scale = Vector3.ONE * unit
			lower_parent_node.add_child(armor_mesh_lower)
		else:
			armor_mesh_lower.scale = Vector3.ONE * unit

	# 2b. Setup Frame & Armor containers for the Ankle/Foot Joint.
	# The foot is a separate movable part from the lower leg so FootIK can
	# pivot it at the ankle independently of the shin.
	var frame_mesh_foot: Node3D = null
	var armor_mesh_foot: Node3D = null
	if foot_parent_node:
		frame_mesh_foot = foot_parent_node.get_node_or_null("FrameMesh")
		if frame_mesh_foot == null:
			frame_mesh_foot = Node3D.new()
			frame_mesh_foot.name = "FrameMesh"
			frame_mesh_foot.scale = Vector3.ONE * unit
			foot_parent_node.add_child(frame_mesh_foot)
		else:
			frame_mesh_foot.scale = Vector3.ONE * unit

		armor_mesh_foot = foot_parent_node.get_node_or_null("ArmorMesh")
		if armor_mesh_foot == null:
			armor_mesh_foot = Node3D.new()
			armor_mesh_foot.name = "ArmorMesh"
			armor_mesh_foot.scale = Vector3.ONE * unit
			foot_parent_node.add_child(armor_mesh_foot)
		else:
			armor_mesh_foot.scale = Vector3.ONE * unit

	slot_meshes[slot_name] = {
		"armor": armor_mesh,
		"frame": frame_mesh,
		"armor_lower": armor_mesh_lower,
		"frame_lower": frame_mesh_lower,
		"armor_foot": armor_mesh_foot,
		"frame_foot": frame_mesh_foot
	}

	# 3. Build Inner Frame (Upper + Lower + Foot articulated segments)
	# Hybrid Blender/procedural: try Blender model first, fall back to
	# procedural when no model is assigned, the scene is missing/corrupt,
	# or the instance contains no renderable meshes.
	_clear_children(frame_mesh)
	if frame_mesh_lower: _clear_children(frame_mesh_lower)
	if frame_mesh_foot: _clear_children(frame_mesh_foot)

	var frame_ok := false
	# A frame model (catalog model_path) defines the arm's inner frame: upper arm on the shoulder, forearm
	# on the elbow. Geometry stays in container units (no counter-scale), like the body frame model.
	var arm_model := _frame_model_path(frame_data)
	if slot_name == "head" and FrameVariantData.has_body_model(frame_type_of(frame_data)):
		# The head is part of the body (ADR 0001). A body frame model has its camera built in, so the head
		# draws no frame; the Head pivot stays as the camera and aim anchor.
		frame_ok = true
	elif (slot_name == "arm_left" or slot_name == "arm_right") and arm_model != "" and frame_mesh_lower != null:
		frame_ok = _attach_frame_model(frame_mesh, frame_mesh_lower, arm_model, slot_name, null,
			FrameVariantData.thickness_for_frame_type(frame_type_of(frame_data)))
	elif slot_name.begins_with("leg_") and arm_model != "" and frame_mesh_lower != null and frame_mesh_foot != null:
		frame_ok = _attach_frame_model(frame_mesh, frame_mesh_lower, arm_model, slot_name, frame_mesh_foot)
	if not frame_ok and use_blender_models and part and (part.inner_frame_scene != null or part.inner_frame_scene_lower != null):
		frame_ok = _attach_custom_mesh_scene(frame_mesh, frame_mesh_lower, part.inner_frame_scene, part.inner_frame_scene_lower, frame_mesh_foot)
	if not frame_ok and slot_name.begins_with("leg_") and _leg_unit_model_drawn(frame_data):
		# The Standard legs are the leg unit model (LegUnit, with the pelvis): its pivots draw nothing,
		# so no procedural leg frame is built under them (ADR 0008).
		_clear_children(frame_mesh)
		if frame_mesh_lower: _clear_children(frame_mesh_lower)
		if frame_mesh_foot: _clear_children(frame_mesh_foot)
	elif not frame_ok:
		# Ensure a failed Blender attach leaves no half-built nodes behind.
		_clear_children(frame_mesh)
		if frame_mesh_lower: _clear_children(frame_mesh_lower)
		if frame_mesh_foot: _clear_children(frame_mesh_foot)
		_build_procedural_inner_frame(slot_name, frame_mesh, frame_mesh_lower, frame_data, frame_mesh_foot)
	if slot_name.to_lower() == "body":
		_seat_cockpit(frame_mesh)
	# Authored dark steel (metallic 0.92 / roughness 0.22) has nothing to reflect and renders
	# as flat black slabs (chest armour, cockpit walls). Matte it across the whole inner frame.
	_matte_dark_metal_surfaces(frame_mesh, null)
	if frame_mesh_lower: _matte_dark_metal_surfaces(frame_mesh_lower, null)
	if frame_mesh_foot: _matte_dark_metal_surfaces(frame_mesh_foot, null)
	frame_mesh.visible = true
	if frame_mesh_lower: frame_mesh_lower.visible = true
	if frame_mesh_foot: frame_mesh_foot.visible = true

	# 4. Build Outer Armor Plate (Upper + Lower + Foot articulated armor sleeves)
	_clear_children(armor_mesh)
	if armor_mesh_lower: _clear_children(armor_mesh_lower)
	if armor_mesh_foot: _clear_children(armor_mesh_foot)

	if part != null:
		var armor_ok := false
		if (use_blender_models or part.use_authored_mesh) and (part.mesh_scene != null or part.mesh_scene_lower != null):
			armor_ok = _attach_custom_mesh_scene(armor_mesh, armor_mesh_lower, part.mesh_scene, part.mesh_scene_lower, armor_mesh_foot, 1.0 / unit if part.use_authored_mesh else INV_WORLD_SCALE)
			if armor_ok:
				# Opt-in: armour that ships a FitCavity marker is sized to the frame it
				# covers. Runs before hatch binding, which reads the fitted transforms.
				_fit_armor_to_frame(armor_mesh, frame_mesh)
				_fit_armor_to_frame(armor_mesh_lower, frame_mesh_lower)
				_fit_armor_to_frame(armor_mesh_foot, frame_mesh_foot)
				if part.use_authored_mesh and slot_name.begins_with("arm_"):
					_float_pauldron(armor_mesh)
		if not armor_ok:
			_clear_children(armor_mesh)
			if armor_mesh_lower: _clear_children(armor_mesh_lower)
			if armor_mesh_foot: _clear_children(armor_mesh_foot)
			_build_procedural_outer_armor(slot_name, armor_mesh, armor_mesh_lower, part, armor_mesh_foot)
		if slot_name == "body" and FrameVariantData.has_body_model(frame_type_of(frame_data)):
			_enclose_body_model(armor_mesh, frame_mesh)
		if slot_name.begins_with("leg_"):
			_dress_pelvis(slot_name, part, armor_mesh)
		# Arms without a shoulder piece in their armour (e.g. the default blue arm) get a
		# pauldron here; armour that already ships one (tankmech) is left alone.
		if slot_name == "arm_left" or slot_name == "arm_right":
			_ensure_arm_pauldron(slot_name, armor_mesh)

		# Player-only: reflect the current combat damage cache in the visuals.
		# Enemies (refresh_from_loadout) skip this — their damage lives in their
		# own health system and is driven by the part_destroyed signal instead.
		var armor_dmg: float = 0.0
		var frame_dmg: float = 0.0
		if apply_player_damage:
			armor_dmg = GlobalData.weapons.part_damage.get(slot_name, 0.0)
			frame_dmg = GlobalData.weapons.part_damage.get(slot_name + "_frame", 0.0)
		if frame_dmg >= 1.0:
			hide_slot_completely(slot_name)
		elif armor_dmg >= 1.0:
			_show_inner_frame(slot_name)
		else:
			armor_mesh.visible = true
			if armor_mesh_lower: armor_mesh_lower.visible = true
			if armor_mesh_foot: armor_mesh_foot.visible = true
			if slot_meshes[slot_name].get("pelvis"): slot_meshes[slot_name]["pelvis"].visible = true
	else:
		armor_mesh.visible = false
		if armor_mesh_lower: armor_mesh_lower.visible = false
		if armor_mesh_foot: armor_mesh_foot.visible = false
		if slot_name.begins_with("leg_"):
			_dress_pelvis(slot_name, null, null)

	# Register with ArmorDamageVisuals if health system exists on mecha.
	# Runs for EVERY slot (armored or bare frame): armor plates bind to the
	# armor crack material, the inner skeleton to its own frame material —
	# so the frame stays pristine until its armor plate breaks.
	var mecha = get_parent()
	if mecha:
		var hs = mecha.get_node_or_null("HealthSystem")
		if hs and hs.get("damage_visuals"):
			var dmg_vis = hs.damage_visuals
			if dmg_vis != null and dmg_vis.has_method("register_slot_container"):
				dmg_vis.register_slot_container(slot_name, armor_mesh, "armor")
				if armor_mesh_lower:
					dmg_vis.register_slot_container(slot_name, armor_mesh_lower, "armor")
				if armor_mesh_foot:
					dmg_vis.register_slot_container(slot_name, armor_mesh_foot, "armor")
				if slot_meshes[slot_name].get("pelvis"):
					dmg_vis.register_slot_container(slot_name, slot_meshes[slot_name]["pelvis"], "armor")
				if frame_mesh:
					dmg_vis.register_slot_container(slot_name, frame_mesh, "frame")
				if frame_mesh_lower:
					dmg_vis.register_slot_container(slot_name, frame_mesh_lower, "frame")
				if frame_mesh_foot:
					dmg_vis.register_slot_container(slot_name, frame_mesh_foot, "frame")
				# Cross-battle persistence: ensure material already holds the saved damage/hit
				# (HealthSystem set damage before meshes existed — see ArmorDamageVisuals fix,
				# but also explicitly sync here so PartMeshManager is the source of truth).
				if apply_player_damage and dmg_vis.has_method("update_slot_layer_damage"):
					var a_dmg := float(GlobalData.weapons.part_damage.get(slot_name, 0.0))
					var f_dmg := float(GlobalData.weapons.part_damage.get(slot_name + "_frame", 0.0))
					dmg_vis.update_slot_layer_damage(slot_name, "armor", clampf(a_dmg, 0.0, 1.0))
					dmg_vis.update_slot_layer_damage(slot_name, "frame", clampf(f_dmg, 0.0, 1.0))
					# Restore last impact origin so the crack pattern still radiates from the hit
					if GlobalData.weapons.part_hit_meta.has(slot_name) and dmg_vis.has_method("_apply_persist_to_mat"):
						var meta = GlobalData.weapons.part_hit_meta[slot_name]
						if meta is Dictionary:
							var m_layer := str(meta.get("layer", "armor"))
							var m_pos = meta.get("pos", Vector3.ZERO)
							var m_rad := float(meta.get("radius", 0.65))
							if m_pos is Vector3:
								dmg_vis.update_slot_hit(slot_name, m_layer, m_pos as Vector3, m_rad)

	if slot_name.to_lower() == "body":
		# Body armour over the (rear) hatch rides it; the rest, the front included, stays put.
		if part != null:
			_bind_body_hatch_armor(
				slot_meshes["body"]["frame"] as Node3D,
				slot_meshes["body"]["armor"] as Node3D,
				part.use_authored_mesh)
		_sync_cockpit_state()


## Grows the body armour so it encloses the body frame model in width (X) and depth (Z): the armour pieces level
## with the model are mapped, as one group, from their own bounds onto bounds that hold the model's bounds plus
## ArmorFrameFit.CLEARANCE on the front, back and both sides. Armour that already reaches past the model on an axis
## keeps that axis; pieces above or below the model (pelvis armour, skirts) are not moved. Bounds are taken with
## both hatches closed and the seat in (a SlidingCarriage's children are measured in its parent's space), so the
## armour hatch still follows the frame hatch. Works for any body model, from the model's own bounds.
func _enclose_body_model(armor: Node3D, frame: Node3D) -> void:
	var frame_box := AABB()
	var have_frame := false
	for c in frame.get_children():
		if c is Node3D and (c as Node3D).visible:
			var n := c as Node3D
			var closed := Transform3D(n.basis, _closed_place(n)) if String(n.name) in ["SlidingCarriage", "CockpitSeat"] else n.transform
			var b := _closed_box(n, closed, true)
			if b.size != Vector3.ZERO:
				frame_box = b if not have_frame else frame_box.merge(b)
				have_frame = true
	if not have_frame:
		return
	# Armour pieces: the container's children, and the children of its hatch carriage.
	var pieces: Array = []
	var boxes: Array = []
	for c in armor.get_children():
		if not (c is Node3D) or not (c as Node3D).visible:
			continue
		var holder := c as Node3D
		var items: Array = holder.get_children() if String(holder.name) == "SlidingCarriage" else [holder]
		for it in items:
			if not (it is Node3D):
				continue
			var b := _closed_box(it as Node3D, (it as Node3D).transform)
			if b.size == Vector3.ZERO or b.end.y < frame_box.position.y or b.position.y > frame_box.end.y:
				continue
			pieces.append(it)
			boxes.append(b)
	if pieces.is_empty():
		return
	var armor_box: AABB = boxes[0]
	for b in boxes:
		armor_box = armor_box.merge(b)
	var gap := ArmorFrameFit.CLEARANCE / WORLD_SCALE
	var stretch := Vector3.ONE
	var offset := Vector3.ZERO
	for axis in [0, 2]:
		var size: float = armor_box.size[axis]
		if size <= 0.0001:
			continue
		var lo := minf(armor_box.position[axis], frame_box.position[axis] - gap)
		var hi := maxf(armor_box.end[axis], frame_box.end[axis] + gap)
		stretch[axis] = (hi - lo) / size
		offset[axis] = lo - stretch[axis] * armor_box.position[axis]
	var fit := Transform3D(Basis.from_scale(stretch), offset)
	for p in pieces:
		(p as Node3D).transform = fit * (p as Node3D).transform


## Bounds of the visible meshes under `node`, with `xf` as the node's transform in the measuring space. With
## `skip_mounts` the shoulder hardware that runs out to the arms is left out: a body model's SHOULDER_BRIDGE meshes
## and the slid-out shoulder axles (ShoulderSpan.AXLE_NODE). Body armour wraps the cockpit, not the joints.
func _closed_box(node: Node3D, xf: Transform3D, skip_mounts: bool = false) -> AABB:
	var box := AABB()
	var any := false
	var stack: Array = [[node, xf]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node3D = item[0]
		var t: Transform3D = item[1]
		if skip_mounts and (String(n.name).begins_with(SHOULDER_BRIDGE_NODE) or String(n.name) == ShoulderSpan.AXLE_NODE):
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var b := ArmorFrameFit.xform_aabb((n as MeshInstance3D).get_aabb(), t)
			box = b if not any else box.merge(b)
			any = true
		for ch in n.get_children():
			if ch is Node3D and (ch as Node3D).visible:
				stack.append([ch, t * (ch as Node3D).transform])
	return box


## HATCH ARMOR OWNERSHIP (Body slot, every body armour).
##
## Motion invariant: the frame carriage and the armor carriage are always posed
## identically (the body's hatch travel), so anything parented under the armor
## carriage inherits hatch motion automatically — gameplay code never translates
## armor per hatch state.
##
## Armor ships with no hatch metadata (Blender armor as flat geometry_N meshes,
## procedural armor with its front plates under FrontCowl), so at equip time each
## armor mesh is classified spatially against the FRAME
## hatch zone (the frame carriage's own bounds — never armor names): meshes
## whose AABB center lies inside the zone are hatch-covering and ride the armor
## carriage; the rest stay body-fixed. A hatch that carries more than its door (the rails it slides on) names the
## door HATCH_DOOR_NODE, and only the door's bounds make the zone: the armour over the door rides it, the armour
## over the rails' reach does not. Reparenting preserves global transform,
## so the closed pose is unchanged. Replacement rebuilds the slot from scratch,
## so no drift can accumulate across swaps.
const HATCH_ZONE_MARGIN := 0.10
const HATCH_DOOR_NODE := "hatch_door"
## A body model's shoulder hardware that runs out to the arms (the Standard body's hinged bridges,
## tools/frames/standard_fixups.py): joint hardware, not the cockpit the body armour wraps.
const SHOULDER_BRIDGE_NODE := "shoulder_bridge"
## Rear door mesh name in re-authored body armor (ArmorPart.use_authored_mesh).
const ARMOR_DOOR_NODE := "HatchRear"


## Hangs the pod of re-authored arm armour on a FloatingPauldron at the shoulder joint.
func _float_pauldron(armor_mesh: Node3D) -> void:
	var pod := armor_mesh.find_child("pauldron_shell", true, false) as Node3D
	var mecha := get_parent() as Node3D
	if pod == null or mecha == null:
		return
	var pivot := FloatingPauldron.new()
	pivot.name = "PauldronPivot"
	armor_mesh.add_child(pivot)
	pod.reparent(pivot, false)
	# The GLB root carries the container counter-scale; the pivot does not.
	pod.scale = Vector3.ONE * MechaScaleSystem.INV_LIMB_WORLD_SCALE
	pivot.setup(mecha)


## World-space AABB of one mesh: 8 local corners through the global transform.
## (MeshInstance3D has no get_transformed_aabb() in Godot 4.6; same pattern as
## MechaHealthBase._mesh_global_aabb.)
func _mesh_world_aabb(mesh: MeshInstance3D) -> AABB:
	var local := mesh.get_aabb()
	if local.size == Vector3.ZERO:
		return AABB()
	var t := mesh.get_global_transform()
	var p := local.position
	var e := local.size
	var corners := PackedVector3Array([
		t * p,
		t * (p + Vector3(e.x, 0, 0)),
		t * (p + Vector3(0, e.y, 0)),
		t * (p + Vector3(0, 0, e.z)),
		t * (p + Vector3(e.x, e.y, 0)),
		t * (p + Vector3(e.x, 0, e.z)),
		t * (p + Vector3(0, e.y, e.z)),
		t * (p + e),
	])
	var box := AABB(corners[0], Vector3.ZERO)
	for c in corners:
		box = box.expand(c)
	return box


## Applies a transform to an AABB (corner-wise, so rotation is exact).
## Built manually from MeshInstance3D.get_aabb() corners.
func _aabb_xform(aabb: AABB, t: Transform3D) -> AABB:
	var out := AABB()
	for i in range(8):
		var corner := Vector3(
			aabb.position.x + (aabb.size.x if (i & 1) else 0.0),
			aabb.position.y + (aabb.size.y if (i & 2) else 0.0),
			aabb.position.z + (aabb.size.z if (i & 4) else 0.0))
		var p: Vector3 = t * corner
		out = AABB(p, Vector3.ZERO) if i == 0 else out.expand(p)
	return out


## Union of all mesh AABBs under a node, in global space.
func _subtree_world_aabb(n: Node) -> AABB:
	var box := AABB()
	var any := false
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var g := _aabb_xform(mi.get_aabb(), mi.global_transform)
			box = g if not any else box.merge(g)
			any = true
		for c in cur.get_children():
			stack.append(c)
	return box


## Mesh bounds of the carriage (or of its door, `part`, when given) in CARRIAGE-LOCAL space. Rigid (pose-invariant):
## sliding the carriage never changes these, so the hatch zone derived from
## them is identical whether the hatch is open or closed at equip time.
func _carriage_local_aabb(carriage: Node3D, part: Node = null) -> AABB:
	var box := AABB()
	var any := false
	var inv: Transform3D = carriage.global_transform.affine_inverse()
	var stack: Array = [carriage if part == null else part]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var g := _aabb_xform(mi.get_aabb(), mi.global_transform)
			var l := _aabb_xform(g, inv)
			box = l if not any else box.merge(l)
			any = true
		for c in cur.get_children():
			stack.append(c)
	return box


## Transforms a global-space AABB into a target node's local space.
func _aabb_to_local(aabb: AABB, target: Node3D) -> AABB:
	return _aabb_xform(aabb, target.global_transform.affine_inverse())


## ARMOUR-TO-FRAME FIT (opt-in, see ArmorFrameFit).
##
## Sizes one armour segment container to the frame segment it covers. Only armour that
## ships a FitCavity marker is changed; the fit scales about the container origin (the
## joint pivot) so joints stay aligned. Returns true when a fit was applied.
func _fit_armor_to_frame(armor_container: Node3D, frame_container: Node3D) -> bool:
	if armor_container == null or frame_container == null:
		return false
	if armor_container.find_child(ArmorFrameFit.FIT_CAVITY_NODE, true, false) == null:
		return false
	return ArmorFrameFit.fit_container(armor_container,
		ArmorFrameFit.subtree_local_aabb(frame_container, armor_container))


## Guarantees the armor-side hatch motion owner exists and sorts the equipped
## Blender armor meshes under it by spatial ownership. Safe to call on every
## body rebuild: the slot is cleared first, so classification is deterministic.
## Re-authored armor (`by_name`) names its door ARMOR_DOOR_NODE, so only that mesh moves: its big torso
## plates overlap the hatch zone and would otherwise be taken by position.
func _bind_body_hatch_armor(frame_mesh: Node3D, armor_mesh: Node3D, by_name: bool = false) -> void:
	if frame_mesh == null or armor_mesh == null:
		return
	if not frame_mesh.is_inside_tree() or not armor_mesh.is_inside_tree():
		return
	var frame_carriage := _find_hatch_carriage(frame_mesh)
	if frame_carriage == null:
		return  # No hatch mechanism on this frame; armor stays body-fixed.
	var armor_carriage := _find_hatch_carriage(armor_mesh)
	if armor_carriage == null:
		armor_carriage = Node3D.new()
		armor_carriage.name = "SlidingCarriage"
		armor_mesh.add_child(armor_carriage)
	if by_name:
		var armor_door := armor_mesh.find_child(ARMOR_DOOR_NODE, true, false) as Node3D
		if armor_door != null:
			armor_door.reparent(armor_carriage, false)
			# The GLB root carries the container counter-scale; the carriage does not.
			armor_door.scale = Vector3.ONE * INV_WORLD_SCALE
		return
	# Hatch zone = frame carriage's own mesh bounds, placed at the carriage
	# REST pose (closed) and expressed in armor-local space. Carriage-local
	# bounds are rigid, so this zone is identical whether the hatch is open
	# or closed at equip time — classification never depends on hatch state.
	var rest_global: Transform3D = frame_carriage.get_parent().global_transform
	var door := frame_carriage.find_child(HATCH_DOOR_NODE, true, false)
	var zone_world := _aabb_xform(_carriage_local_aabb(frame_carriage, door), rest_global)
	if zone_world.size.length_squared() <= 0.0:
		return  # A generated hatch has no meshes: it claims no armour.
	var zone: AABB = _aabb_to_local(zone_world, armor_mesh).grow(HATCH_ZONE_MARGIN)
	for child in armor_mesh.get_children():
		if child == armor_carriage:
			continue  # Asset-authored hatch contents stay exactly as authored.
		_classify_hatch_unit(child, armor_carriage, zone, armor_mesh)


## Moves hatch-zone meshes under the armor carriage (global preserved).
## Recurses through asset wrapper nodes; only MeshInstance3D leaves move, so
## asset structure otherwise survives. Rigid meshes straddling the zone border
## stay fixed — a single mesh cannot be split, and dragging a half-fixed shell
## along would be worse than leaving it.
func _classify_hatch_unit(n: Node, armor_carriage: Node3D, zone: AABB, armor_space: Node3D) -> void:
	if n is MeshInstance3D:
		var m := n as MeshInstance3D
		if m.mesh == null:
			return
		var local_box := _aabb_to_local(_mesh_world_aabb(m), armor_space)
		if zone.has_point(local_box.get_center()):
			m.reparent(armor_carriage, true)
		return
	for child in n.get_children().duplicate():
		_classify_hatch_unit(child, armor_carriage, zone, armor_space)


func _normalize_mesh_orientation(node: Node3D) -> void:
	if node == null:
		return
	if node.has_meta("orientation_y_deg"):
		node.rotation_degrees.y += float(node.get_meta("orientation_y_deg"))
	elif node.has_meta("invert_forward") and bool(node.get_meta("invert_forward")):
		node.rotation_degrees.y += 180.0


# Attaches a Blender-authored scene (or pair) into the slot containers.
# Returns true only when at least one renderable mesh landed in a container.
# Any failure (null scene, broken instance, no meshes) returns false so the
# caller can fall back to the procedural builders — the mech never renders
# an empty slot just because a .glb/.tscn is missing.
func _attach_custom_mesh_scene(upper_container: Node3D, lower_container: Node3D, upper_scene: PackedScene, lower_scene: PackedScene, foot_container: Node3D = null, to_unit: float = INV_WORLD_SCALE) -> bool:
	if upper_container == null:
		return false
	if upper_scene == null and lower_scene == null:
		return false

	# Explicit lower scene specified - counter-scale so authoring at true meters (scale 1.0) renders correct in WORLD_SCALE container
	if lower_scene != null and lower_container != null:
		var attached_any := false
		if upper_scene != null:
			var up_inst := _try_safe_instantiate(upper_scene)
			if up_inst != null:
				up_inst.scale *= to_unit
				_normalize_mesh_orientation(up_inst)
				upper_container.add_child(up_inst)
				_apply_realistic_fix_recursive(up_inst)
				attached_any = true
		var low_inst := _try_safe_instantiate(lower_scene)
		if low_inst != null:
			low_inst.scale *= to_unit
			_normalize_mesh_orientation(low_inst)
			lower_container.add_child(low_inst)
			_apply_realistic_fix_recursive(low_inst)
			attached_any = true
		if not attached_any:
			return false
		return _container_has_meshes(upper_container) or (lower_container != null and _container_has_meshes(lower_container)) or (foot_container != null and _container_has_meshes(foot_container))

	# Single scene provided -> auto-split if lower nodes exist
	if upper_scene != null:
		var instance := _try_safe_instantiate(upper_scene)
		if instance == null:
			return false
		instance.scale *= to_unit
		_normalize_mesh_orientation(instance)
		if lower_container != null:
			var lower_nodes: Array[Node] = []
			var foot_nodes: Array[Node] = []
			for child in instance.get_children():
				var cname := child.name.to_lower()
				# Foot/ankle/toe nodes belong on the dedicated ankle pivot so
				# the foot stays independently transformable from the shin.
				if foot_container != null and (cname.contains("foot") or cname.contains("ankle") or cname.contains("toe")):
					foot_nodes.append(child)
				elif cname.contains("lower") or cname.contains("forearm") or cname.contains("shin") or cname.contains("knee") or cname.contains("calf"):
					lower_nodes.append(child)

			if not lower_nodes.is_empty():
				for lnode in lower_nodes:
					instance.remove_child(lnode)
					# lnode already part of instance's scaled hierarchy; when moved to WORLD_SCALE container, keep counter-scale
					# Instance root was INV, so lnode world is already correct via container; no extra scale needed as it inherits from new container
					# But if lnode itself has no extra scale, its world via lower_container (1.68) * INV (0.595) =1.0, same as instance root. Since we already scaled instance root, child inherits that INV, moving it without adjusting keeps INV.
					# To keep consistent, ensure lnode scale remains as is (inherits INV from instance root via its own transform, but after reparent, it loses that). So we re-apply INV.
					if lnode is Node3D:
						var ln3d := lnode as Node3D
						# Compensate: instance root INV no longer affects it, so apply INV directly
						ln3d.scale *= to_unit
						_normalize_mesh_orientation(ln3d)
					lower_container.add_child(lnode)
					_apply_realistic_fix_recursive(lnode)
			if not foot_nodes.is_empty():
				for fnode in foot_nodes:
					instance.remove_child(fnode)
					if fnode is Node3D:
						var fn3d := fnode as Node3D
						fn3d.scale *= to_unit
						_normalize_mesh_orientation(fn3d)
					foot_container.add_child(fnode)
					_apply_realistic_fix_recursive(fnode)

		upper_container.add_child(instance)
		_apply_realistic_fix_recursive(instance)
		if _container_has_meshes(upper_container):
			return true
		if lower_container != null and _container_has_meshes(lower_container):
			return true
		if foot_container != null and _container_has_meshes(foot_container):
			return true
		# Instance added but contains no meshes (e.g. empty wrapper) — let the
		# caller clean up and fall back to procedural.
		return false
	return false


# Safe PackedScene instantiate: returns the Node3D root or null. A broken
# .tscn/.glb (missing ext_resource, script error) must never crash slot build.
func _try_safe_instantiate(scene: PackedScene) -> Node3D:
	if scene == null:
		return null
	if not scene.can_instantiate():
		push_warning("[PartMeshManager] Blender scene cannot instantiate, falling back to procedural.")
		return null
	var inst := scene.instantiate()
	if inst == null or not (inst is Node3D):
		if is_instance_valid(inst) and not (inst is Node3D):
			inst.queue_free()
		push_warning("[PartMeshManager] Blender scene root is not Node3D, falling back to procedural.")
		return null
	return inst as Node3D


# True when the container (or any descendant) holds a MeshInstance3D with a mesh.
## The model path of a frame: its own entry, or the catalog entry of its id. "" when it has none.
func _frame_model_path(frame_data: Variant) -> String:
	if frame_data is Dictionary:
		var direct := String((frame_data as Dictionary).get("model_path", ""))
		if direct != "":
			return direct
		if (frame_data as Dictionary).has("id"):
			return String(ArmorSystem.get_frame_catalog_entry(String((frame_data as Dictionary).get("id", ""))).get("model_path", ""))
	elif frame_data is String and String(frame_data) != "":
		return String(ArmorSystem.get_frame_catalog_entry(String(frame_data)).get("model_path", ""))
	return ""


## Splits a frame model into the upper container (shoulder) and the lower container (elbow): children
## named forearm or hand go to the lower one. Positions are kept, so each part is authored where its
## joint is. An arm model ends at a wrist cuff (FRAME_MODEL_WRIST_Y); the Standard manipulator hand,
## scaled to the frame, is built below it. A leg model holds both sides in one file: a leg section keeps
## only the children whose name ends _l / _r (its side); shin names go to the lower container, foot or toe
## names to `foot`, the rest to the upper one. An arm's hand is the Standard hand times `hand_scale` (the
## frame's thickness, FrameVariantData.thickness_for_frame_type). Returns true when the upper container holds meshes.
func _attach_frame_model(upper: Node3D, lower: Node3D, path: String, slot_name: String = "", foot: Node3D = null, hand_scale: float = 1.0) -> bool:
	if upper == null or lower == null or not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false
	var is_leg := slot_name == "leg_left" or slot_name == "leg_right"
	var side_suffix := "_l" if slot_name == "leg_left" else "_r"
	for child in inst.get_children().duplicate():
		var cname := String(child.name).to_lower()
		var target: Node3D
		if is_leg:
			if not cname.ends_with(side_suffix):
				continue
			if cname.contains("shin"):
				target = lower
			elif (cname.contains("foot") or cname.contains("toe")) and foot != null:
				target = foot
			else:
				target = upper
		else:
			target = lower if (cname.contains("forearm") or cname.contains("hand")) else upper
		inst.remove_child(child)
		child.owner = null
		target.add_child(child)
	inst.free()
	if slot_name == "arm_left" or slot_name == "arm_right":
		var hand := Node3D.new()
		hand.name = "ManipulatorHand"
		hand.scale = Vector3.ONE * hand_scale
		# The Standard palm top sits at HAND_PALM_TOP_Y; scaled, it meets the model's wrist cuff.
		hand.position.y = FRAME_MODEL_WRIST_Y - HAND_PALM_TOP_Y * hand_scale
		lower.add_child(hand)
		_build_manipulator_hand(hand, slot_name, _get_dark_frame_material(), _get_chrome_material())
	return _container_has_meshes(upper)


# Frame-model arms (container units): the wrist cuff's lower face. HAND_PALM_TOP_Y is the top of the
# Standard palm (-0.66 + 0.11).
const FRAME_MODEL_WRIST_Y := -0.465
const HAND_PALM_TOP_Y := -0.55


## The Standard frame's articulated manipulator hand (palm, knuckle bar, back armour, four
## three-segment fingers and an opposing thumb), built under `parent` in forearm-container units.
## The Standard procedural arm builds it straight into its forearm container; a frame model's arm
## (Heavy) puts it under a scaled ManipulatorHand node at its wrist.
func _build_manipulator_hand(parent: Node3D, slot_name: String, frame_mat: Material, chrome_mat: Material) -> void:
	# --- Modular articulated manipulator hand (VISUAL ONLY, no new joints) ---
	# Forearm remains the physical/runtime authority. Hand pieces ride
	# the Forearm container rigidly (they follow forearm rotation exactly,
	# like every other frame mesh): no new pivots, no animation changes,
	# no mount/combat changes. The hand mount (HAND_FOREARM_POS y=-0.72)
	# lands mid-palm by construction.
	var hand_side := -1.0 if slot_name.to_lower() == "arm_left" else 1.0
	var hand_trim := _get_plain_trim_material()

	# 1. Armored Palm Base
	var palm = MeshInstance3D.new()
	palm.name = "HandPalm"
	var palm_box = BoxMesh.new()
	palm_box.size = Vector3(0.19, 0.22, 0.13)
	palm.mesh = palm_box
	palm.position = Vector3(0, -0.66, -0.01)
	palm.material_override = frame_mat
	parent.add_child(palm)

	# 2. Palm Knuckle Bar (Mounting plate across metacarpal base)
	var knuckle_bar = MeshInstance3D.new()
	knuckle_bar.name = "CH_KnuckleBar"
	var kb_box = BoxMesh.new()
	kb_box.size = Vector3(0.195, 0.035, 0.05)
	knuckle_bar.mesh = kb_box
	knuckle_bar.position = Vector3(0, -0.745, -0.045)
	knuckle_bar.material_override = hand_trim
	parent.add_child(knuckle_bar)

	# 3. Palm Back Armor Guard (Dorsal protector plate)
	var back_armor = MeshInstance3D.new()
	back_armor.name = "CH_HandBackArmor"
	var ba_box = BoxMesh.new()
	ba_box.size = Vector3(0.17, 0.14, 0.02)
	back_armor.mesh = ba_box
	back_armor.position = Vector3(0, -0.64, 0.065)
	back_armor.material_override = frame_mat
	parent.add_child(back_armor)

	# 4. Articulated 4-Finger Manipulator Array
	# Each finger features 3 distinct articulated segments with cylindrical mechanical hinges.
	for fi in range(4):
		var finger_x := -0.066 + float(fi) * 0.044
		# Base Proximal Phalanx segment
		var finger = MeshInstance3D.new()
		finger.name = "HandFinger%d" % (fi + 1)
		var f_base_box = BoxMesh.new()
		f_base_box.size = Vector3(0.034, 0.070, 0.048)
		finger.mesh = f_base_box
		finger.position = Vector3(finger_x, -0.76, -0.035)
		finger.rotation_degrees = Vector3(-25.0, 0.0, 0.0)
		finger.material_override = hand_trim

		# Proximal Hinge Joint (Cylindrical mechanical pivot)
		var jnt1 = MeshInstance3D.new()
		jnt1.name = "Joint1"
		var jnt1_cyl = CylinderMesh.new()
		jnt1_cyl.top_radius = 0.016
		jnt1_cyl.bottom_radius = 0.016
		jnt1_cyl.height = 0.036
		jnt1.mesh = jnt1_cyl
		jnt1.rotation_degrees = Vector3(0, 0, 90.0)
		jnt1.position = Vector3(0, -0.038, 0.005)
		jnt1.material_override = chrome_mat
		finger.add_child(jnt1)

		# Intermediate Phalanx Segment
		var mid_seg = MeshInstance3D.new()
		mid_seg.name = "Middle"
		var mid_box = BoxMesh.new()
		mid_box.size = Vector3(0.030, 0.060, 0.042)
		mid_seg.mesh = mid_box
		mid_seg.position = Vector3(0, -0.075, 0.012)
		mid_seg.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
		mid_seg.material_override = hand_trim
		finger.add_child(mid_seg)

		# Distal Hinge Joint (Second mechanical pivot)
		var jnt2 = MeshInstance3D.new()
		jnt2.name = "Joint2"
		var jnt2_cyl = CylinderMesh.new()
		jnt2_cyl.top_radius = 0.013
		jnt2_cyl.bottom_radius = 0.013
		jnt2_cyl.height = 0.032
		jnt2.mesh = jnt2_cyl
		jnt2.rotation_degrees = Vector3(0, 0, 90.0)
		jnt2.position = Vector3(0, -0.110, 0.020)
		jnt2.material_override = chrome_mat
		finger.add_child(jnt2)

		# Distal Tip / Gripper Claw (Inward curved grasp)
		var tip_seg = MeshInstance3D.new()
		tip_seg.name = "Tip"
		var tip_box = BoxMesh.new()
		tip_box.size = Vector3(0.026, 0.055, 0.038)
		tip_seg.mesh = tip_box
		tip_seg.position = Vector3(0, -0.140, 0.030)
		tip_seg.rotation_degrees = Vector3(-45.0, 0.0, 0.0)
		tip_seg.material_override = hand_trim
		finger.add_child(tip_seg)

		# Dorsal Knuckle Armor Shell
		var f_armor = MeshInstance3D.new()
		f_armor.name = "ArmorPlate"
		var fa_box = BoxMesh.new()
		fa_box.size = Vector3(0.036, 0.045, 0.012)
		f_armor.mesh = fa_box
		f_armor.position = Vector3(0, -0.015, -0.025)
		f_armor.material_override = frame_mat
		finger.add_child(f_armor)

		parent.add_child(finger)

	# 5. Articulated Opposing Thumb
	var thumb = MeshInstance3D.new()
	thumb.name = "HandThumb"
	var t_base_box = BoxMesh.new()
	t_base_box.size = Vector3(0.044, 0.065, 0.052)
	thumb.mesh = t_base_box
	thumb.position = Vector3(hand_side * 0.105, -0.68, -0.025)
	thumb.rotation_degrees = Vector3(-20.0, 0.0, -hand_side * 30.0)
	thumb.material_override = hand_trim

	# Thumb Metacarpal Hinge Joint
	var t_jnt = MeshInstance3D.new()
	t_jnt.name = "Joint1"
	var t_jnt_cyl = CylinderMesh.new()
	t_jnt_cyl.top_radius = 0.018
	t_jnt_cyl.bottom_radius = 0.018
	t_jnt_cyl.height = 0.046
	t_jnt.mesh = t_jnt_cyl
	t_jnt.rotation_degrees = Vector3(0, 0, 90.0)
	t_jnt.position = Vector3(0, -0.038, 0.005)
	t_jnt.material_override = chrome_mat
	thumb.add_child(t_jnt)

	# Thumb Distal Opposing Pad / Tip
	var t_tip = MeshInstance3D.new()
	t_tip.name = "Tip"
	var t_tip_box = BoxMesh.new()
	t_tip_box.size = Vector3(0.038, 0.065, 0.044)
	t_tip.mesh = t_tip_box
	t_tip.position = Vector3(0, -0.075, 0.018)
	t_tip.rotation_degrees = Vector3(-30.0, 0.0, hand_side * 20.0)
	t_tip.material_override = hand_trim
	thumb.add_child(t_tip)

	# Thumb Lateral Armor Plate
	var t_armor = MeshInstance3D.new()
	t_armor.name = "ArmorPlate"
	var ta_box = BoxMesh.new()
	ta_box.size = Vector3(0.046, 0.050, 0.014)
	t_armor.mesh = ta_box
	t_armor.position = Vector3(hand_side * 0.012, -0.020, -0.024)
	t_armor.material_override = frame_mat
	thumb.add_child(t_armor)

	parent.add_child(thumb)

func _container_has_meshes(container: Node) -> bool:
	if container == null:
		return false
	for child in container.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			return true
		if _container_has_meshes(child):
			return true
	return false


func _hide_legacy_slot_meshes(parent_node: Node3D) -> void:
	if not parent_node: return
	for child in parent_node.get_children():
		if child.name != "FrameMesh" and child.name != "ArmorMesh" \
			and child.name != "ForearmLeft" and child.name != "ForearmRight" \
			and child.name != "ShinLeft" and child.name != "ShinRight" \
			and child.name != "FootLeft" and child.name != "FootRight" \
			and not child.name.begins_with("WeaponVisual_") \
			and not child.name.begins_with("WeaponMesh_") \
			and not child.name.begins_with("ShoulderMesh_") \
			and not child.name.begins_with("Attachment_") \
			and not child is Light3D:
			child.visible = false
			for grand in child.get_children():
				if (grand is VisualInstance3D or grand is Node3D) and not grand is Light3D:
					grand.visible = false


# Converts a GlobalData equipped part (Dictionary instance, ArmorPart resource or
# null) into the ArmorPart used for rendering that slot.
func build_part_for_slot(equipped: Variant) -> ArmorPart:
	if equipped is ArmorPart:
		return equipped
	var part_obj := ArmorPart.new()
	if equipped is Dictionary:
		# Seed the visual fields from the authored ArmorPart resource behind this
		# catalog/instance entry (path), so each part id can carry its own
		# mesh_scene + inner_frame_scene. Catalog/instance overrides win after.
		var authored := _load_authored_part(equipped)
		if authored != null:
			part_obj.mesh_scene = authored.mesh_scene
			part_obj.mesh_scene_lower = authored.mesh_scene_lower
			part_obj.use_authored_mesh = authored.use_authored_mesh
			part_obj.shoulder_push = authored.shoulder_push
			part_obj.inner_frame_scene = authored.inner_frame_scene
			part_obj.inner_frame_scene_lower = authored.inner_frame_scene_lower
			part_obj.slot_id = authored.slot_id
			part_obj.part_color = authored.part_color
			part_obj.max_hp = authored.max_hp
			part_obj.part_name = authored.part_name
		part_obj.part_name = equipped.get("name", equipped.get("part_name", part_obj.part_name))
		part_obj.max_hp = GlobalData.weapons.part_stat(equipped, "max_hp", part_obj.max_hp)
		if equipped.has("color"):
			part_obj.part_color = equipped.get("color")
		if equipped.has("mesh_scene_lower") and equipped["mesh_scene_lower"] != null:
			var sc = equipped["mesh_scene_lower"]
			part_obj.mesh_scene_lower = sc if sc is PackedScene else (load(str(sc)) if ResourceLoader.exists(str(sc)) else null)
		if equipped.has("inner_frame_scene_lower") and equipped["inner_frame_scene_lower"] != null:
			var sc = equipped["inner_frame_scene_lower"]
			part_obj.inner_frame_scene_lower = sc if sc is PackedScene else (load(str(sc)) if ResourceLoader.exists(str(sc)) else null)
	return part_obj


# Loads the ArmorPart resource behind a catalog/instance entry. Resolves the
# entry's explicit "path" first; if absent (or not an ArmorPart), falls back to
# the convention path res://resources/mech/parts/{slot}/{id}.tres so future
# part ids render their own model just by dropping a .tres into that folder.
# Returns null when nothing authored exists — callers then use the procedural
# builders.
func _load_authored_part(equipped: Dictionary) -> ArmorPart:
	var res := _try_load_part(str(equipped.get("path", "")))
	if res == null:
		res = _try_load_part(_convention_part_path(equipped))
	return res


func _try_load_part(res_path: String) -> ArmorPart:
	if res_path == "" or not ResourceLoader.exists(res_path):
		return null
	var res = load(res_path)
	return res as ArmorPart


func _convention_part_path(equipped: Dictionary) -> String:
	var part_id := str(equipped.get("id", equipped.get("db_id", "")))
	if part_id == "":
		return ""
	var slot := str(equipped.get("slot", ""))
	if slot == "":
		slot = ArmorSystem.get_armor_catalog_slot(part_id)
	if slot == "":
		return ""
	return "res://resources/mech/parts/%s/%s.tres" % [slot, part_id]


# Rebuilds the visuals of every armor slot from the current GlobalData loadout.
# Hides slots without an inner frame, renders bare frames without armor, and
# renders the equipped armor otherwise. Shared by the hangar and the mecha.
func refresh_slots() -> void:
	_hide_all_legacy_models()
	# A destroyed BODY means the engine core is gone — there is no mech left to
	# stand. The whole machine disappears from the hangar (empty slot) instead of
	# showing a torso-less ghost standing on its legs. In ghost mode (emergency
	# repair) every slot renders a faint skeleton so the driver can still see
	# where each destroyed part goes and place scrap armor on it.
	if float(GlobalData.weapons.part_damage.get("body_frame", 0.0)) >= 1.0:
		for slot in GlobalData.VISUAL_SECTIONS:
			if ghost_mode:
				_render_ghost_skeleton(slot)
			else:
				hide_slot_completely(slot)
		return
	for slot in GlobalData.VISUAL_SECTIONS:
		# A destroyed limb (inner frame gone) is gone for good: the slot renders
		# nothing rather than a floating ghost frame, matching combat where the
		# broken part is removed from the mech. In ghost mode (emergency repair /
		# from-zero assembly) the skeleton stays visible so the player can see
		# where the missing frame goes and place a scrap patch on it.
		var data_slot := GlobalData.data_slot_for_section(slot)
		if float(GlobalData.weapons.part_damage.get(data_slot + "_frame", 0.0)) >= 1.0:
			if ghost_mode:
				_render_ghost_skeleton(slot)
			else:
				hide_slot_completely(slot)
			continue
		_rebuild_slot(slot, GlobalData.weapons.equipped_frames.get(data_slot), GlobalData.weapons.equipped_parts.get(data_slot), true)
	_apply_composed_rest()
	_queue_collision_fit()


# Builds every armor slot from explicit per-slot frame + armor dictionaries —
# same rendering path as the player mech, but fed from an arbitrary loadout so
# enemies can be assembled from the armor catalog. `loadout` maps slot name to
# a {"frame": {...}, "armor": {...}} pair (either may be null/empty).
func refresh_from_loadout(loadout: Dictionary) -> void:
	_hide_all_legacy_models()
	for slot in GlobalData.VISUAL_SECTIONS:
		var entry: Dictionary = loadout.get(GlobalData.data_slot_for_section(slot), {})
		_rebuild_slot(slot, entry.get("frame"), entry.get("armor"), false)
	_apply_composed_rest()
	_queue_collision_fit()


## ADR 0006 phase 2: the mech's rest pose follows the sockets of the frames it wears. Body height comes
## from the leg unit's waist socket, arms and head from the body's sockets, legs from the hip sockets
## (MechSocketLayout.compose_rest). Standard frames compose exactly the Standard rest. When the rest
## changes, the animation, foot IK and clip retarget forget the rest they captured and take the new one.
func _apply_composed_rest() -> void:
	var mecha := get_parent() as Node3D
	if mecha == null:
		return
	var sockets := FrameVariantData.sockets_for_frames(
		String(slot_frame_types.get("body", "")),
		[String(slot_frame_types.get("leg_left", "")), String(slot_frame_types.get("leg_right", ""))],
		String(slot_frame_types.get("arm_left", "")),
		String(slot_frame_types.get("arm_right", "")))
	# The shoulders stand at the body frame's default span, pushed out past it only for armour that needs the room.
	var shoulder: Vector3 = sockets["body"][MechSocketLayout.SHOULDER_L]
	var body_type := String(slot_frame_types.get("body", ""))
	var span := ShoulderSpan.default_span(body_type, shoulder)
	var push := _worn_shoulder_push(shoulder, span)
	var offset := span - absf(shoulder.x) + push
	mecha.set_meta(ShoulderSpan.PUSH_KEY, push)
	mecha.set_meta(ShoulderSpan.OFFSET_KEY, offset)
	sockets["body"] = ShoulderSpan.pushed(sockets["body"], offset)
	if slot_meshes.has("body"):
		# The body's own shoulder mount reaches its default span: the axles bridge only the push past it.
		ShoulderSpan.draw_axles(slot_meshes["body"]["frame"], body_type, Vector3(signf(shoulder.x) * span, shoulder.y, shoulder.z), push,
			_get_chrome_material(), _get_shared_dark_trim_mat())
	var rest := MechSocketLayout.compose_rest(sockets["body"], sockets["legs"], sockets["limb"])
	if rest.is_empty():
		return
	var before := _rest_snapshot(mecha, rest)
	if _no_legs_standing():
		# No legs: the body drops until its lowest visible part meets the floor. The gap is measured on the standing rest.
		FrameVariantResolver.apply_rest(mecha, {"rest": rest})
		var drop := _body_floor_gap(mecha)
		mecha.set_meta(LEGLESS_DROP_KEY, drop)
		rest = MechSocketLayout.compose_rest(sockets["body"], _with_waist_lowered(sockets["legs"], drop), sockets["limb"])
	elif mecha.has_meta(LEGLESS_DROP_KEY):
		mecha.remove_meta(LEGLESS_DROP_KEY)
	FrameVariantResolver.apply_rest(mecha, {"rest": rest, "sockets": {"body": sockets["body"], "legs": sockets["legs"]}})
	var body := mecha.get_node_or_null("Body") as Node3D
	if body != null:
		FrameVariantResolver.apply_height_lift(mecha, body.position.y - FrameVariantResolver.STANDARD_BODY_Y)
	# The leg unit model (pelvis and hip plates) is drawn under the LegUnit node while the legs are Heavy.
	var unit_path := FrameVariantData.leg_unit_model_for([slot_frame_types.get("leg_left", ""), slot_frame_types.get("leg_right", "")])
	_mount_leg_unit(mecha, unit_path)
	if _rest_snapshot(mecha, rest) == before:
		return
	var anim = mecha.get_node_or_null("MechaAnimation")
	if anim != null and anim.has_method("recapture_rest"):
		anim.recapture_rest()
	var fk = mecha.get_node_or_null("FootIKSystem")
	if fk != null and fk.has_method("recapture_rest"):
		fk.recapture_rest()


## The hangar draws one armour on its own (initialize_slot) before it is equipped: the shoulders follow it too.
func fit_shoulders_to_preview(slot: String, part: ArmorPart) -> void:
	if not slot in ["body", "arm_left", "arm_right"]:
		return
	_worn_armor[slot] = part
	_apply_composed_rest()


## How far the armour now worn pushes the shoulders out past the frame's default `span` (ShoulderSpan).
func _worn_shoulder_push(shoulder: Vector3, span := 0.0) -> float:
	var armor := {}
	var authored: Array = []
	for slot in ["body", "arm_left", "arm_right"]:
		armor[slot] = null
		if _worn_armor.has(slot) and slot_meshes.has(slot):
			armor[slot] = slot_meshes[slot]["armor"]
			authored.append((_worn_armor[slot] as ArmorPart).shoulder_push)
	return ShoulderSpan.push_for(armor["body"], [armor["arm_left"], armor["arm_right"]], shoulder, authored, span)


## The LegUnit node (the pelvis and its sockets). Enemy and ally scenes without one get it here.
func _leg_unit_node(mecha: Node3D) -> Node3D:
	var unit := mecha.get_node_or_null("LegUnit") as Node3D
	if unit == null:
		unit = Node3D.new()
		unit.name = "LegUnit"
		mecha.add_child(unit)
	return unit


const PELVIS_ARMOR_NODE := "PelvisArmor"
## Pelvis mesh in re-authored leg armour, in metres from the midpoint between the hips. Both legs carry it
## (they share one model); the left one is drawn.
const PELVIS_MESH_NODE := "PelvisShell"


## Dresses the pelvis with the leg armour: it turns and drops with the hips, not with the torso.
func _dress_pelvis(slot_name: String, part: ArmorPart, armor_mesh: Node3D) -> void:
	var shell: Node3D = null
	if armor_mesh != null:
		shell = armor_mesh.find_child(PELVIS_MESH_NODE, true, false) as Node3D
	if slot_name != "leg_left":
		if shell != null:
			shell.get_parent().remove_child(shell)
			shell.queue_free()
		return
	var mecha := get_parent() as Node3D
	if mecha == null:
		return
	var unit := _leg_unit_node(mecha)
	var holder := unit.get_node_or_null(PELVIS_ARMOR_NODE) as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = PELVIS_ARMOR_NODE
		holder.position = Vector3(0.0, (FrameVariantData.LEG_UNIT_SOCKETS_STANDARD[MechSocketLayout.HIP_L] as Vector3).y, 0.0)
		unit.add_child(holder)
	_clear_children(holder)
	slot_meshes["leg_left"]["pelvis"] = holder
	if part == null:
		return
	if shell != null:
		shell.get_parent().remove_child(shell)
		shell.transform = Transform3D.IDENTITY
		holder.add_child(shell)
		return
	# Procedural stand-in: a pelvis block, a crotch plate and two hip plates.
	var plate_mat := _get_shared_armor_mat(part.part_color if part.part_color.a > 0.1 else Color(0.28, 0.32, 0.38))
	var trim_mat := _get_shared_dark_trim_mat()
	for piece in [
		["pelvis_block", Vector3(0.94, 0.46, 0.94), Vector3(0.0, 0.08, 0.0), trim_mat],
		["pelvis_crotch", Vector3(0.44, 0.72, 0.20), Vector3(0.0, -0.10, -0.52), plate_mat],
		["pelvis_tail", Vector3(0.44, 0.60, 0.18), Vector3(0.0, -0.06, 0.52), plate_mat],
		["pelvis_hip_l", Vector3(0.52, 0.52, 0.14), Vector3(-0.56, 0.10, -0.56), plate_mat],
		["pelvis_hip_r", Vector3(0.52, 0.52, 0.14), Vector3(0.56, 0.10, -0.56), plate_mat],
	]:
		var mi := MeshInstance3D.new()
		mi.name = piece[0]
		var box := BoxMesh.new()
		box.size = piece[1]
		mi.mesh = box
		mi.position = piece[2]
		mi.material_override = piece[3]
		holder.add_child(mi)


## Draws the leg unit model under LegUnit, or removes it when `path` is empty. Idempotent per path.
func _mount_leg_unit(mecha: Node3D, path: String) -> void:
	var unit := _leg_unit_node(mecha)
	var current := unit.get_node_or_null("LegUnitModel")
	if path == "" or not ResourceLoader.exists(path):
		_release_leg_unit(mecha, current)
		return
	if current != null and String(current.get_meta("model_path", "")) == path:
		_sync_leg_unit_visibility(mecha)
		return
	_release_leg_unit(mecha, current)
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	inst.name = "LegUnitModel"
	inst.set_meta("model_path", path)
	unit.add_child(inst)
	_fill_frame_material(inst)
	_rig_leg_pieces(mecha, inst)
	_sync_leg_unit_visibility(mecha)


## The leg unit's thigh, shin and foot pieces move under the leg pivots, so the walk animation moves the drawn legs.
## The pelvis stays under LegUnit. Keys are the piece name prefixes in the model file.
const LEG_PIECE_PIVOTS := {
	"leg_thigh_L": "LegLeft",
	"leg_shin_L": "LegLeft/ShinLeft",
	"leg_foot_L": "LegLeft/ShinLeft/FootLeft",
	"leg_thigh_R": "LegRight",
	"leg_shin_R": "LegRight/ShinRight",
	"leg_foot_R": "LegRight/ShinRight/FootRight",
}


func _rig_leg_pieces(mecha: Node3D, inst: Node3D) -> void:
	for piece in inst.get_children():
		var pivot_path := _leg_piece_pivot_path(String(piece.name))
		var pivot := mecha.get_node_or_null(pivot_path) as Node3D if pivot_path != "" else null
		if pivot != null and piece is Node3D:
			(piece as Node3D).reparent(pivot, true)


static func _leg_piece_pivot_path(piece_name: String) -> String:
	for key in LEG_PIECE_PIVOTS:
		if piece_name.begins_with(key):
			return LEG_PIECE_PIVOTS[key]
	return ""


## Frees the current leg unit model, including the leg pieces that were moved under the pivots.
func _release_leg_unit(mecha: Node3D, current: Node) -> void:
	for key in LEG_PIECE_PIVOTS:
		var pivot := mecha.get_node_or_null(LEG_PIECE_PIVOTS[key]) as Node3D
		if pivot == null:
			continue
		for piece in pivot.get_children():
			if String(piece.name).begins_with(key):
				pivot.remove_child(piece)
				piece.free()
	if current != null:
		_leg_unit_node(mecha).remove_child(current)
		current.free()


## A leg unit model holds both sides in one file. Its `_L` pieces belong to leg_left and its `_R` pieces to
## leg_right, so a hidden leg slot hides its side of the model too (the procedural legs are hidden by
## hide_slot_completely, which does not reach the model).
## Meta key: how far a legless mech's body dropped to meet the floor (metres, mech-local).
const LEGLESS_DROP_KEY := "legless_drop"


## True when neither leg stands: both leg frames are gone or hidden.
func _no_legs_standing() -> bool:
	return bool(slot_hidden.get("leg_left", false)) and bool(slot_hidden.get("leg_right", false))


## Height of the lowest visible body part above the mech origin, the floor (mech-local metres).
func _body_floor_gap(mecha: Node3D) -> float:
	var body := mecha.get_node_or_null("Body") as Node3D
	if body == null:
		return 0.0
	var inv := mecha.global_transform.affine_inverse()
	var lo := INF
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		lo = minf(lo, (inv * (m.global_transform * m.get_aabb())).position.y)
	return 0.0 if lo == INF else lo


## The leg sockets with the waist moved down by `drop`: the body hangs lower, the hips stay where they are.
static func _with_waist_lowered(legs: Dictionary, drop: float) -> Dictionary:
	var out := legs.duplicate()
	out[MechSocketLayout.WAIST] = (legs[MechSocketLayout.WAIST] as Vector3) - Vector3(0.0, drop, 0.0)
	return out


func _sync_leg_unit_visibility(mecha: Node3D) -> void:
	var inst := _leg_unit_node(mecha).get_node_or_null("LegUnitModel")
	if inst == null:
		return
	# The pelvis sits between the legs: it hides with either leg, as the procedural pelvis does.
	var pelvis := inst.get_node_or_null("leg_pelvis") as Node3D
	if pelvis != null:
		pelvis.visible = not (bool(slot_hidden.get("leg_left", false)) or bool(slot_hidden.get("leg_right", false)))
	for key in LEG_PIECE_PIVOTS:
		var slot := "leg_left" if String(key).ends_with("_L") else "leg_right"
		var pivot := mecha.get_node_or_null(LEG_PIECE_PIVOTS[key]) as Node3D
		if pivot == null:
			continue
		for piece in pivot.get_children():
			if piece is Node3D and String(piece.name).begins_with(key):
				(piece as Node3D).visible = not bool(slot_hidden.get(slot, false))


## Gives every mesh of a frame model the frame's dark gunmetal (the exported default material is not the
## frame's look). Only used for frame models that are drawn as frames, never for armour.
func _fill_frame_material(root: Node) -> void:
	var dark := _get_dark_frame_material()
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh != null:
			mi.material_override = dark


## Current local positions of every pivot the rest table names, in table order (for change detection).
static func _rest_snapshot(mecha: Node3D, rest: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for path in rest:
		var n := mecha.get_node_or_null(String(path)) as Node3D
		out.append(n.position if n != null else Vector3.ZERO)
	return out


# Re-fits the owner's capsule to the assembled meshes. Waits one frame: the rebuild
# queue_frees the old slot meshes, and measuring before they are gone mixes old and new.
func _queue_collision_fit() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		MechCollisionFit.apply(get_parent() as Node3D)


# Core per-slot rebuild shared by refresh_slots() and refresh_from_loadout().
func _rebuild_slot(slot: String, frame_data: Variant, equipped: Variant, apply_player_scrap: bool) -> void:
	# `slot` is a visual section (see GlobalData.VISUAL_SECTIONS); scrap patches are
	# stored per data slot, so look them up through that.
	var data_slot := GlobalData.data_slot_for_section(slot)
	var has_frame = frame_data != null and not (frame_data is Dictionary and frame_data.is_empty())
	slot_frame_types[slot] = frame_type_of(frame_data) if has_frame else ""
	_worn_armor.erase(slot)

	var is_armor_equipped = (
		equipped != null and
		not (equipped is Dictionary and equipped.is_empty()) and
		not (equipped is Dictionary and not equipped.get("equipped", false))
	)

	if not has_frame:
		if ghost_mode:
			# GHOST ASSEMBLY PREVIEW: render a translucent skeleton so the player
			# can see where the missing inner frame goes (REGISTER blank slate /
			# emergency repair of a destroyed frame).
			# Note: initialize_slot clears children with queue_free(), so the old
			# ghost meshes overlap the rebuilt frame for exactly one frame — a
			# pre-existing pattern, invisible in practice; don't "fix" it.
			_render_ghost_skeleton(slot)
		else:
			# NO INNER FRAME EQUIPPED: Hide slot completely
			hide_slot_completely(slot)
	elif apply_player_scrap and GlobalData.weapons.scrap_patches.has(data_slot):
		# EMERGENCY SCRAP PATCH: the slot was rebuilt from scrap, so show the
		# bare inner frame (or scrap stand-in) plus the crude patch primitives
		# the driver placed on it.
		initialize_slot(slot, null, apply_player_scrap, frame_data)
		_show_inner_frame(slot)
		_render_scrap_patch(slot)
	elif not is_armor_equipped or slot == "head":
		# INNER FRAME EQUIPPED, NO ARMOR: Render bare skeletal inner frame only.
		# The head section never takes the body's armor mesh (that would draw the whole
		# torso armor on the head). The head is part of the body (ADR 0001), so its armor
		# comes from the body part only.
		initialize_slot(slot, null, apply_player_scrap, frame_data)
		_show_inner_frame(slot)
	else:
		# INNER FRAME + OUTER ARMOR EQUIPPED: Render armor over inner frame
		_worn_armor[slot] = build_part_for_slot(equipped)
		initialize_slot(slot, _worn_armor[slot], apply_player_scrap, frame_data)


# Rebuilds (or removes) the ScrapPatch primitive visuals for a patched slot.
# Primitive data is stored JSON-safe (arrays) in GlobalData.weapons.scrap_patches. Each
# primitive renders under the skeleton node it is attached to (see the per-
# primitive "attach" field and GlobalData.SCRAP_ATTACH_OPTIONS) so the crude
# armor follows the limb it was placed on.
func refresh_scrap_patches() -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	# Hide every existing patch container first, so stale primitives never linger
	# when a patch is removed or its attach target changes.
	for slot in GlobalData.MECHA_SLOTS:
		for path in GlobalData.scrap_attach_node_paths(slot):
			var parent = mecha.get_node_or_null(path)
			if parent == null:
				continue
			var container = parent.get_node_or_null("ScrapPatch")
			if container:
				_free_patch_children(container)
				container.visible = false
		if GlobalData.weapons.scrap_patches.has(slot):
			_render_scrap_patch(slot)


func _render_scrap_patch(slot: String) -> void:
	var patch: Dictionary = GlobalData.weapons.scrap_patches.get(slot, {})
	if patch.is_empty():
		return
	var primitives: Array = patch.get("primitives", [])
	if not (primitives is Array):
		return

	var containers_used: Dictionary = {}
	for primitive in primitives:
		if not (primitive is Dictionary):
			continue
		var parent = _get_scrap_patch_parent(slot, str(primitive.get("attach", "")))
		if parent == null:
			continue
		var container: Node3D = parent.get_node_or_null("ScrapPatch")
		if container == null:
			container = Node3D.new()
			container.name = "ScrapPatch"
			container.scale = Vector3.ONE * (WORLD_SCALE if parent.name in ["Body", "Head"] else MechaScaleSystem.LIMB_WORLD_SCALE)
			parent.add_child(container)
		if not containers_used.has(container):
			_free_patch_children(container)
			containers_used[container] = true
		container.visible = true

		var shape: String = str(primitive.get("shape", "box"))
		var pos: Vector3 = GlobalData.scrap_primitive_pos(primitive)
		var rot: Vector3 = GlobalData.scrap_primitive_rot(primitive)
		var scale: Vector3 = GlobalData.scrap_primitive_scale(primitive)
		var color: Color = GlobalData.scrap_primitive_color(primitive)

		var mi := MeshInstance3D.new()
		mi.position = pos
		mi.rotation = rot
		mi.scale = scale
		var is_cloth := shape.to_lower() in ["wrap", "bandage", "cloth", "ribbon", "scarf"]
		mi.mesh = _build_scrap_primitive_mesh(shape)

		if is_cloth:
			var cloth_mat := ShaderMaterial.new()
			cloth_mat.shader = preload("res://shaders/cloth_wrap.gdshader")
			cloth_mat.set_shader_parameter("cloth_color", color)
			mi.material_override = cloth_mat
		else:
			var scrap_mat := ShaderMaterial.new()
			scrap_mat.shader = preload("res://shaders/scrap_metal.gdshader")
			scrap_mat.set_shader_parameter("plate_color", color)
			scrap_mat.set_shader_parameter("rust_intensity", 0.45)
			scrap_mat.set_shader_parameter("metalness", 0.22)
			scrap_mat.set_shader_parameter("roughness_base", 0.68)
			mi.material_override = scrap_mat

		container.add_child(mi)


func _get_scrap_patch_parent(slot: String, attach_path: String) -> Node3D:
	var mecha = get_parent()
	if mecha == null:
		return null
	if attach_path != "":
		var node = mecha.get_node_or_null(attach_path)
		if node != null:
			return node
	return _get_slot_parent_node(slot)


func _free_patch_children(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		child.free()


func _build_scrap_primitive_mesh(shape: String) -> Mesh:
	match shape.to_lower():
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			return s
		"wedge":
			var w := PrismMesh.new()
			w.size = Vector3.ONE
			return w
		"cylinder":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			return c
		"wrap", "bandage", "cloth", "ribbon":
			var t := TorusMesh.new()
			t.inner_radius = 0.38
			t.outer_radius = 0.52
			t.rings = 16
			t.ring_segments = 12
			return t
		_:
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			return b


func _get_slot_parent_node(slot_name: String) -> Node3D:
	var mecha = get_parent()
	if not mecha:
		return null
	# Visual sections (head, leg_left, leg_right) resolve to their own node.
	var node_name: String = GlobalData.SECTION_TO_NODE.get(slot_name.to_lower(), GlobalData.SLOT_TO_NODE.get(slot_name.to_lower(), ""))
	if node_name == "":
		return null
	return mecha.get_node_or_null(node_name)


const _LOWER_NODE_NAMES: Dictionary = {
	"arm_left": "ArmLeft/ForearmLeft",
	"arm_right": "ArmRight/ForearmRight",
	"leg_left": "LegLeft/ShinLeft",
	"leg_right": "LegRight/ShinRight",
}

# Dedicated ankle/foot pivots (THIGH > KNEE > SHIN > ANKLE > FOOT). The foot is
# a separate movable part from the lower leg: FootLeft/FootRight hang off the
# Shin nodes at ankle height so FootIK can rotate them independently.
const _FOOT_NODE_NAMES: Dictionary = {
	"leg_left": "LegLeft/ShinLeft/FootLeft",
	"leg_right": "LegRight/ShinRight/FootRight",
}


func _get_slot_lower_parent_node(slot_name: String) -> Node3D:
	var mecha = get_parent()
	if not mecha:
		return null
	var path: String = _LOWER_NODE_NAMES.get(slot_name.to_lower(), "")
	if path == "":
		return null
	return mecha.get_node_or_null(path)


# Returns the ankle/foot pivot node for leg slots (null for all other slots).
# Auto-creates the Foot node under the Shin when the base scene predates it
# (older instances / enemy dummies built before the ankle joint existed).
func _get_slot_foot_parent_node(slot_name: String) -> Node3D:
	var mecha = get_parent()
	if not mecha:
		return null
	var path: String = _FOOT_NODE_NAMES.get(slot_name.to_lower(), "")
	if path == "":
		return null
	var foot: Node3D = mecha.get_node_or_null(path) as Node3D
	if foot == null:
		var shin := _get_slot_lower_parent_node(slot_name)
		if shin == null:
			return null
		foot = Node3D.new()
		foot.name = "FootLeft" if slot_name.to_lower() == "leg_left" else "FootRight"
		# Ankle height in Shin-local space (the layout's 1.6135): the old ankle actuator sat at
		# container-local -0.53 inside the WORLD_SCALE (1.68) container, so the
		# pivot sits at -0.53 * WORLD_SCALE to keep world placement identical.
		foot.position = Vector3(0, -0.7685 * MechaScaleSystem.LIMB_WORLD_SCALE, 0)
		shin.add_child(foot)
	return foot


func _clear_children(node: Node) -> void:
	if not node: return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _on_part_destroyed(slot_name: String) -> void:
	# Play cloth tear SFX if this slot had frame bindings
	if GlobalData.weapons.frame_bindings.has(slot_name) and GlobalData.weapons.frame_bindings[slot_name]:
		var entry = slot_meshes.get(slot_name)
		if entry != null and entry["frame"] != null and AudioManager:
			AudioManager.play_cloth_tear(entry["frame"].global_position)
	hide_slot_completely(slot_name)
	_spawn_break_vfx(slot_name)


# Rebuilds a slot's inner frame skeleton with the translucent ghost material.
# Shared by the from-zero REGISTER assembly (blank slate) and the emergency
# repair editor (a destroyed frame) so the player can see where the missing
# frame goes and place scrap armor on it.
func _render_ghost_skeleton(slot_name: String) -> void:
	initialize_slot(slot_name, null, false)
	_show_inner_frame(slot_name)
	_apply_ghost_material(slot_name)


func _show_inner_frame(slot_name: String) -> void:
	var entry = slot_meshes.get(slot_name)
	if entry == null:
		return
	if entry["armor"]: entry["armor"].visible = false
	if entry.get("armor_lower") and entry["armor_lower"]: entry["armor_lower"].visible = false
	if entry.get("armor_foot") and entry["armor_foot"]: entry["armor_foot"].visible = false
	if entry.get("pelvis") and entry["pelvis"]: entry["pelvis"].visible = false
	if entry["frame"]: entry["frame"].visible = true
	if entry.get("frame_lower") and entry["frame_lower"]: entry["frame_lower"].visible = true
	if entry.get("frame_foot") and entry["frame_foot"]: entry["frame_foot"].visible = true


# True when `slot_name` is rendering the translucent ghost frame — i.e. ghost
# mode is armed AND the slot currently has no real frame and its skeleton is
# visible with a transparent override. Used by the hangar verify tests.
func is_ghost_frame_visible(slot_name: String) -> bool:
	if not ghost_mode:
		return false
	var entry = slot_meshes.get(slot_name)
	if entry == null or entry["frame"] == null or not entry["frame"].visible:
		return false
	return _has_translucent_override(entry["frame"])


func _has_translucent_override(node: Node) -> bool:
	for child in node.get_children():
		if child is GeometryInstance3D:
			var mat = child.material_override
			if mat is BaseMaterial3D and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				return true
		if _has_translucent_override(child):
			return true
	return false


# Translucent cyan hologram material for the from-zero assembly preview.
# Cached (not rebuilt per slot) since ghosts redraw on every preview refresh.
func _get_ghost_frame_material() -> StandardMaterial3D:
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.albedo_color = Color(0.35, 0.8, 1.0, 0.18)
		_ghost_mat.metallic = 0.2
		_ghost_mat.roughness = 0.4
		_ghost_mat.emission_enabled = true
		_ghost_mat.emission = Color(0.2, 0.6, 1.0)
		_ghost_mat.emission_energy_multiplier = 0.6
	return _ghost_mat


# Overrides every mesh under the slot's frame containers with the ghost
# material so the whole skeleton renders as a faint hologram.
func _apply_ghost_material(slot_name: String) -> void:
	var entry = slot_meshes.get(slot_name)
	if entry == null:
		return
	var ghost_mat := _get_ghost_frame_material()
	for container in [entry["frame"], entry.get("frame_lower"), entry.get("frame_foot")]:
		if container != null:
			_apply_material_recursive(container, ghost_mat)


func _apply_material_recursive(node: Node, mat: Material) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			child.material_override = mat
		_apply_material_recursive(child, mat)


# ---------------------------------------------------------------------------
# IMPORTED GLB REALISTIC FIX - makes shiny imported models look painted/matte
# Any MeshInstance3D from .glb that still uses default StandardMaterial3D with
# low roughness / high metallic gets clamped to realistic painted values.
# If the model already uses mecha_master_pbr shader, it is left untouched.
# ---------------------------------------------------------------------------
func _apply_realistic_fix_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		# Check material_override first, then mesh surface materials
		if mi.material_override != null:
			_fix_material_if_needed(mi.material_override)
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var surf_mat = mi.mesh.surface_get_material(i)
				if surf_mat != null:
					_fix_material_if_needed(surf_mat)
				# Also check per-instance surface override
				var override = mi.get_surface_override_material(i)
				if override != null:
					_fix_material_if_needed(override)
		# Also scan child GeometryInstance3D that may hold own overrides
	for child in node.get_children():
		_apply_realistic_fix_recursive(child)


func _fix_material_if_needed(mat: Material) -> void:
	# Skip already realistic shader materials (master PBR / scrap / cloth)
	if mat is ShaderMaterial:
		return
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		# Heuristic: if material is overly shiny (metallic > 0.4 or roughness < 0.45)
		# clamp it to painted armor look. Don't touch emissive / transparent mats.
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return
		var needs_fix := false
		if sm.metallic > 0.45:
			sm.metallic = 0.08
			needs_fix = true
		elif sm.metallic > 0.25:
			sm.metallic = 0.12
			needs_fix = true
		if sm.roughness < 0.45:
			sm.roughness = 0.68
			needs_fix = true
		elif sm.roughness < 0.58:
			sm.roughness = 0.65
			needs_fix = true
		# Also ensure specular isn't too high (paint F0)
		if sm.metallic < 0.2 and needs_fix:
			sm.metallic_specular = 0.35
		# Poly Haven realistic PBR metal textures for imported .glb mechs (PBR maps).
		# Only when the model brings no texture of its own, triplanar-mapped so it
		# works regardless of the model's UVs. Skips emissive mats (sensors/glow).
		if sm.albedo_texture == null and not sm.emission_enabled:
			var pbr_diff := "res://resources/textures/mech/pbr/metal_plate_diff.png"
			var pbr_nor := "res://resources/textures/mech/pbr/metal_plate_nor_gl.png"
			var pbr_rough := "res://resources/textures/mech/pbr/metal_plate_rough.png"
			var pbr_ao := "res://resources/textures/mech/pbr/metal_plate_ao.png"
			if ResourceLoader.exists(pbr_diff):
				sm.albedo_texture = load(pbr_diff)
				sm.normal_enabled = true
				sm.normal_texture = load(pbr_nor)
				sm.roughness_texture = load(pbr_rough)
				sm.ao_enabled = true
				sm.ao_texture = load(pbr_ao)
				sm.uv1_triplanar = true
				sm.uv1_scale = Vector3(1.2, 1.2, 1.2)


func _spawn_break_vfx(slot_name: String) -> void:
	var entry = slot_meshes.get(slot_name)
	if entry == null or entry["frame"] == null:
		return
	var origin_pos = entry["frame"].global_position
	
	for i in range(5):
		var debris = RigidBody3D.new()
		
		var col = CollisionShape3D.new()
		var shape = BoxShape3D.new()
		shape.size = Vector3(randf_range(0.15, 0.35), randf_range(0.15, 0.35), randf_range(0.1, 0.2))
		col.shape = shape
		debris.add_child(col)
		
		var mesh_inst = MeshInstance3D.new()
		var box = BoxMesh.new()
		box.size = shape.size
		mesh_inst.mesh = box
		
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.40, 0.60)
		mat.metallic = 0.15
		mat.roughness = 0.72
		mesh_inst.material_override = mat
		debris.add_child(mesh_inst)
		
		get_tree().current_scene.add_child(debris)
		# Position must be set while already inside the tree (global_position on a
		# node not yet added to the scene returns a null transform).
		debris.position = origin_pos + Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 0.6), randf_range(-0.3, 0.3))
		
		var impulse = Vector3(randf_range(-4, 4), randf_range(3, 7), randf_range(-4, 4))
		debris.apply_central_impulse(impulse)
		
		var tween = debris.create_tween()
		tween.tween_property(mesh_inst, "scale", Vector3.ZERO, 0.5).set_delay(2.5)
		var debris_id_cb := debris.get_instance_id()
		tween.tween_callback(func():
			var d = instance_from_id(debris_id_cb)
			if is_instance_valid(d):
				d.queue_free()
		)
		# Safety hard-free if tween was killed early (scene change)
		var debris_id_fallback := debris.get_instance_id()
		get_tree().create_timer(4.0).timeout.connect(func():
			var d2 = instance_from_id(debris_id_fallback)
			if is_instance_valid(d2):
				d2.queue_free()
		, CONNECT_ONE_SHOT)
		
	var vfx_scene = load("res://scenes/mecha/effects/vfx_armor_break.tscn")
	if vfx_scene and entry["armor"] and entry["armor"].is_inside_tree():
		var vfx = vfx_scene.instantiate()
		entry["armor"].get_parent().add_child(vfx)
		vfx.global_position = entry["armor"].global_position


# Helper materials for inner frame & armor - REALISTIC PBR VALUES
# Painted surfaces are dielectric (metallic ~0), brushed metal is ~0.7-0.85, chrome is refined but not mirror
# All shared class-wide (see _shared_* cache): identical params, never mutated.
func _get_dark_frame_material() -> Material:
	if _shared_frame_mat == null or not is_instance_valid(_shared_frame_mat):
		# Plain PBR material: the procedural arm/leg frames built on the master shader did not draw
		# in the training room (the mesh is in the tree, but the shader material renders nothing).
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.14, 0.16, 0.20)
		mat.metallic = 0.35
		mat.roughness = 0.62
		_shared_frame_mat = mat
	return _shared_frame_mat

func _get_chrome_material() -> Material:
	if _shared_chrome_mat == null or not is_instance_valid(_shared_chrome_mat):
		# Plain PBR, same reason as the dark frame material (master shader meshes did not draw).
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.72, 0.74, 0.78)
		mat.metallic = 0.88
		mat.roughness = 0.32
		_shared_chrome_mat = mat
	return _shared_chrome_mat

## The dark trim colour as plain PBR. The master shader (_get_shared_dark_trim_mat) writes POSITION only while its
## PS2 snap is on, so with the snap off its meshes draw nothing: the hand's finger segments were invisible and the
## chrome finger joints floated below the palm.
func _get_plain_trim_material() -> Material:
	if _shared_plain_trim_mat == null or not is_instance_valid(_shared_plain_trim_mat):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.12, 0.14, 0.18)
		mat.metallic = 0.12
		mat.roughness = 0.72
		_shared_plain_trim_mat = mat
	return _shared_plain_trim_mat

func _get_eye_sensor_material() -> Material:
	if _shared_eye_mat == null or not is_instance_valid(_shared_eye_mat):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.12, 0.20)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.15, 0.25)
		mat.emission_energy_multiplier = 5.0
		_shared_eye_mat = mat
	return _shared_eye_mat

# Shared outer-armor materials. armor_mat varies only by paint color, so it is
# cached per color-html; dark trim is a constant single shared instance.
func _get_shared_armor_mat(col: Color) -> ShaderMaterial:
	var key := col.to_html()
	if _shared_armor_mats.has(key):
		var cached: ShaderMaterial = _shared_armor_mats[key]
		if is_instance_valid(cached):
			return cached
	# Realistic painted armor: metallic ~0.08 (paint over primer), roughness ~0.65-0.72 matte
	var armor_mat = ShaderMaterial.new()
	armor_mat.shader = MASTER_PBR_SHADER
	armor_mat.render_priority = 1
	armor_mat.set_shader_parameter("primary_color", col)
	armor_mat.set_shader_parameter("trim_color", Color(0.12, 0.14, 0.18))
	armor_mat.set_shader_parameter("metallic", 0.08)
	armor_mat.set_shader_parameter("roughness", 0.68)
	armor_mat.set_shader_parameter("panel_grid_scale", 0.0)
	armor_mat.set_shader_parameter("panel_line_depth", 0.55)  # shader default, set explicitly
	armor_mat.set_shader_parameter("edge_wear", 0.10)
	armor_mat.set_shader_parameter("rim_strength", 0.06)
	_apply_polyhaven_pbr(armor_mat, 1.2, 0.8)
	_apply_comfy_armor_detail(armor_mat)
	_shared_armor_mats[key] = armor_mat
	return armor_mat

func _get_shared_dark_trim_mat() -> ShaderMaterial:
	if _shared_dark_trim_mat == null or not is_instance_valid(_shared_dark_trim_mat):
		var dark_trim_mat = ShaderMaterial.new()
		dark_trim_mat.shader = MASTER_PBR_SHADER
		dark_trim_mat.render_priority = 1
		dark_trim_mat.set_shader_parameter("primary_color", Color(0.12, 0.14, 0.18))
		dark_trim_mat.set_shader_parameter("trim_color", Color(0.08, 0.09, 0.11))
		dark_trim_mat.set_shader_parameter("metallic", 0.12)
		dark_trim_mat.set_shader_parameter("roughness", 0.72)
		dark_trim_mat.set_shader_parameter("panel_grid_scale", 0.0)
		dark_trim_mat.set_shader_parameter("edge_wear", 0.12)
		dark_trim_mat.set_shader_parameter("rim_strength", 0.05)
		_apply_polyhaven_pbr(dark_trim_mat, 1.5, 0.9)
		_apply_comfy_armor_detail(dark_trim_mat)
		_shared_dark_trim_mat = dark_trim_mat
	return _shared_dark_trim_mat

# Poly Haven realistic PBR metal textures
const PBR_METAL_DIFFUSE := "res://resources/textures/mech/pbr/metal_plate_diff.png"
const PBR_METAL_NORMAL := "res://resources/textures/mech/pbr/metal_plate_nor_gl.png"
const PBR_METAL_ROUGH := "res://resources/textures/mech/pbr/metal_plate_rough.png"
const PBR_METAL_AO := "res://resources/textures/mech/pbr/metal_plate_ao.png"

func _apply_polyhaven_pbr(mat: ShaderMaterial, uv_scale: float = 1.2, normal_str: float = 0.8) -> void:
	if not ResourceLoader.exists(PBR_METAL_DIFFUSE):
		return
	mat.set_shader_parameter("use_pbr_maps", true)
	mat.set_shader_parameter("use_triplanar", true)
	mat.set_shader_parameter("pbr_uv_scale", uv_scale)
	mat.set_shader_parameter("pbr_albedo", load(PBR_METAL_DIFFUSE))
	mat.set_shader_parameter("pbr_normal", load(PBR_METAL_NORMAL))
	mat.set_shader_parameter("pbr_roughness", load(PBR_METAL_ROUGH))
	mat.set_shader_parameter("pbr_ao", load(PBR_METAL_AO))
	mat.set_shader_parameter("normal_strength", normal_str)


# ComfyUI armor detail overlay (Z-Image-Turbo, neutral mid-gray multiply).
# Bound when the texture exists; otherwise the shader default (off) keeps the
# old look. Shared by every procedural armor/trim material so the whole body
# gets the same worn-metal grain.
const COMFY_ARMOR_DETAIL_TEX := "res://resources/textures/mech/comfy_armor_detail.png"

func _apply_comfy_armor_detail(mat: ShaderMaterial, strength: float = 0.35) -> void:
	if not ResourceLoader.exists(COMFY_ARMOR_DETAIL_TEX):
		return
	mat.set_shader_parameter("has_detail_tex", true)
	mat.set_shader_parameter("detail_tex", load(COMFY_ARMOR_DETAIL_TEX))
	mat.set_shader_parameter("detail_strength", strength)


func _get_shared_holo_mat() -> StandardMaterial3D:
	if _shared_holo_mat == null:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.12, 0.85, 1.0, 0.55)
		mat.emission_enabled = true
		mat.emission = Color(0.15, 0.90, 1.0)
		mat.emission_energy_multiplier = 2.5
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_holo_mat = mat
	return _shared_holo_mat


func _get_shared_pilot_mat() -> StandardMaterial3D:
	if _shared_pilot_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.22, 0.28)
		mat.metallic = 0.1
		mat.roughness = 0.75
		_shared_pilot_mat = mat
	return _shared_pilot_mat


func _get_shared_visor_mat() -> StandardMaterial3D:
	if _shared_visor_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.75, 0.15)
		mat.metallic = 0.85
		mat.roughness = 0.2
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.75, 0.15)
		mat.emission_energy_multiplier = 1.2
		_shared_visor_mat = mat
	return _shared_visor_mat


func _create_cockpit_pilot_mannequin() -> Node3D:
	var pilot_mannequin = Node3D.new()
	pilot_mannequin.name = "CockpitPilot"
	# VALKREN STANDARD FRAME FIT (audit 2026-10-03): the mannequin is authored
	# in human meters (torso 0.42, head r 0.09, limbs ~0.3) but hangs under the
	# WORLD_SCALE (1.68) FrameMesh container, so it used to render x1.932 and a
	# SEATED pilot stood 2.09 m tall - taller than the 1.8 m on-foot pilot. The
	# counter-scale restores true-meter rendering (net root 1.15, the same
	# convention Blender "true meter" armor uses), giving a ~1.25 m seated
	# pilot that fits the tub instead of bursting through it.
	pilot_mannequin.scale = Vector3.ONE * INV_WORLD_SCALE
	var pilot_mat = _get_shared_pilot_mat()
	var visor_mat = _get_shared_visor_mat()

	# Reclined Torso (24° natural mecha combat seating toward +Z)
	var pilot_torso = MeshInstance3D.new()
	var pt_box = BoxMesh.new()
	pt_box.size = Vector3(0.28, 0.42, 0.18)
	pilot_torso.mesh = pt_box
	pilot_torso.rotation_degrees.x = 24.0
	pilot_torso.position = Vector3(0, -0.06, 0.16)
	pilot_torso.material_override = pilot_mat
	pilot_mannequin.add_child(pilot_torso)

	# Head resting on 24° reclined headrest (Z=0.28, Y=0.32)
	var pilot_head = MeshInstance3D.new()
	var ph_sph = SphereMesh.new()
	ph_sph.radius = 0.09
	ph_sph.height = 0.18
	pilot_head.mesh = ph_sph
	pilot_head.rotation_degrees.x = 24.0
	pilot_head.position = Vector3(0, 0.32, 0.28)
	pilot_head.material_override = pilot_mat
	pilot_mannequin.add_child(pilot_head)

	var pilot_visor = MeshInstance3D.new()
	var pv_box = BoxMesh.new()
	pv_box.size = Vector3(0.13, 0.04, 0.06)
	pilot_visor.mesh = pv_box
	pilot_visor.rotation_degrees.x = 24.0
	pilot_visor.position = Vector3(0, 0.32, 0.20)
	pilot_visor.material_override = visor_mat
	pilot_mannequin.add_child(pilot_visor)

	# Arms reaching down-forward to HOTAS sticks, legs dropping into sunken footwell
	for arm_sign in [-1.0, 1.0]:
		var pilot_arm = MeshInstance3D.new()
		var pa_box = BoxMesh.new()
		pa_box.size = Vector3(0.06, 0.06, 0.26)
		pilot_arm.mesh = pa_box
		pilot_arm.position = Vector3(arm_sign * 0.20, -0.08, -0.04)
		pilot_arm.rotation_degrees.x = 18.0
		pilot_arm.material_override = pilot_mat
		pilot_mannequin.add_child(pilot_arm)

		var pilot_leg = MeshInstance3D.new()
		var pl_box = BoxMesh.new()
		pl_box.size = Vector3(0.08, 0.07, 0.38)
		pilot_leg.mesh = pl_box
		pilot_leg.position = Vector3(arm_sign * 0.12, -0.32, -0.24)
		pilot_leg.rotation_degrees.x = -68.0
		pilot_leg.material_override = pilot_mat
		pilot_mannequin.add_child(pilot_leg)
	return pilot_mannequin


# ==============================================================================
# SKELETAL INNER FRAME GENERATOR (UPPER + LOWER JOINT SPLIT)
# ==============================================================================
## Draws a body model's cockpit parts into the Body frame container: WaistCore, SlidingCarriage (the rear hatch),
## CockpitSeat (the seat the pilot rides) and CockpitTub (with the HUD material). A model without its own
## CockpitTub node is the whole cockpit shell. The cockpit opens at the rear (frame shapes spec 4.7): a
## SlidingCarriage in front of the body origin is the chest plate of the old front-opening cockpit, so it stays
## closed as FrontCowl and the body gets a generated rear hatch (_seat_cockpit). Returns false when the model
## cannot load.
func _attach_body_model(upper_container: Node3D, path: String) -> bool:
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var b_inst = scene.instantiate()

	# Extract WaistCore (Mailes Kenbu style hemispherical ball joint + hydraulic dampers)
	var b_waist = b_inst.find_child("WaistCore", true, false)
	if b_waist:
		b_waist.get_parent().remove_child(b_waist)
		b_waist.owner = null
		b_waist.name = "WaistCore"
		upper_container.add_child(b_waist)

	# Extract SlidingCarriage: the rear hatch, or the closed FrontCowl of a front-opening model.
	var b_carriage = b_inst.find_child("SlidingCarriage", true, false)
	if b_carriage:
		b_carriage.get_parent().remove_child(b_carriage)
		b_carriage.owner = null
		var front: bool = _closed_box(b_carriage, (b_carriage as Node3D).transform).get_center().z < 0.0
		b_carriage.name = "FrontCowl" if front else "SlidingCarriage"
		b_carriage.set_meta("closed_position", (b_carriage as Node3D).position)
		upper_container.add_child(b_carriage)

	# Extract CockpitSeat (the pilot rides it) before the tub, which may hold it.
	var b_seat = b_inst.find_child("CockpitSeat", true, false)
	if b_seat:
		b_seat.get_parent().remove_child(b_seat)
		b_seat.owner = null
		b_seat.name = "CockpitSeat"
		b_seat.set_meta("closed_position", (b_seat as Node3D).position)
		upper_container.add_child(b_seat)

	# Extract CockpitTub (Stationary tub structure)
	var b_tub = b_inst.find_child("CockpitTub", true, false)
	if b_tub:
		b_tub.get_parent().remove_child(b_tub)
		b_tub.owner = null
		b_tub.name = "CockpitTub"
		upper_container.add_child(b_tub)
		b_inst.queue_free()
	else:
		# A frame model without its own cockpit parts is the whole cockpit shell.
		b_inst.name = "CockpitTub"
		_fill_frame_material(b_inst)
		upper_container.add_child(b_inst)
		b_tub = b_inst

	# Set holographic display shader material on HUD if present
	var holo = b_tub.find_child("HoloHUD_Display", true, false)
	if holo == null:
		holo = b_tub.find_child("CenterHUD", true, false)
		if holo:
			holo.name = "HoloHUD_Display"
	if holo and holo is MeshInstance3D:
		holo.material_override = _get_shared_holo_mat()
	return true


## Gives a body frame its rear hatch and its seat (frame shapes spec 4.7), the same for every body: a body model's
## own SlidingCarriage and CockpitSeat when it carries them, otherwise generated holders at the body origin (closed
## at zero). The pilot mannequin rides the seat, at the seat's origin.
func _seat_cockpit(container: Node3D) -> void:
	if container.get_node_or_null("SlidingCarriage") == null:
		var hatch := Node3D.new()
		hatch.name = "SlidingCarriage"
		container.add_child(hatch)
	var seat := container.get_node_or_null("CockpitSeat") as Node3D
	if seat == null:
		seat = Node3D.new()
		seat.name = "CockpitSeat"
		container.add_child(seat)
	var pilot_mannequin := _create_cockpit_pilot_mannequin()
	pilot_mannequin.visible = is_cockpit_pilot_seated
	seat.add_child(pilot_mannequin)


func _build_procedural_inner_frame(slot_name: String, upper_container: Node3D, lower_container: Node3D = null, frame_data: Variant = null, foot_container: Node3D = null) -> void:
	var frame_mat = _get_dark_frame_material()
	var chrome_mat = _get_chrome_material()
	var eye_mat = _get_eye_sensor_material()

	match slot_name.to_lower():
		"head":
			# Compact Low-Profile Sensor Turret Core (ป้อมปืน/เซนเซอร์เหลี่ยมมุมตัด เตี้ยลู่ลม)
			var skull = MeshInstance3D.new()
			var s_box = BoxMesh.new()
			s_box.size = Vector3(0.20, 0.12, 0.22)
			skull.mesh = s_box
			skull.position = Vector3(0, 0.04, -0.02)
			skull.material_override = frame_mat
			upper_container.add_child(skull)

			# Tactical Sensor Visor / Dual Optical Aperture
			var eye = MeshInstance3D.new()
			var e_box = BoxMesh.new()
			e_box.size = Vector3(0.14, 0.04, 0.04)
			eye.mesh = e_box
			eye.position = Vector3(0, 0.04, -0.13)
			eye.material_override = eye_mat
			upper_container.add_child(eye)

			# Short Chamfered Neck Collar Hub (คอกระบอกสั้นลง เหลี่ยมมุมตัด มีรายละเอียดโครงใน)
			var neck = MeshInstance3D.new()
			var n_box = BoxMesh.new()
			n_box.size = Vector3(0.14, 0.08, 0.14)
			neck.mesh = n_box
			neck.position = Vector3(0, -0.05, 0)
			neck.material_override = chrome_mat
			upper_container.add_child(neck)

			# Neck side mechanical pivot flanges
			for flange_x in [-0.08, 0.08]:
				var flange = MeshInstance3D.new()
				var fl_cyl = CylinderMesh.new()
				fl_cyl.top_radius = 0.025
				fl_cyl.bottom_radius = 0.025
				fl_cyl.height = 0.03
				flange.mesh = fl_cyl
				flange.rotation_degrees.z = 90
				flange.position = Vector3(flange_x, -0.05, 0)
				flange.material_override = frame_mat
				upper_container.add_child(flange)

		"body":
			# Resolve custom 3D inner frame model if specified for this body frame series
			var target_frame = frame_data
			if target_frame == null and GlobalData != null and GlobalData.weapons != null:
				target_frame = GlobalData.weapons.equipped_frames.get("body")
			# If still null/unspecified and in standalone testing, fallback to default standard frame (frame_body_01)
			if target_frame == null and GlobalData != null and GlobalData.frame_catalog.has("body") and not GlobalData.frame_catalog["body"].is_empty():
				target_frame = GlobalData.frame_catalog["body"][0]
			var frame_model_path := _frame_model_path(target_frame)
			_hatch_open_pos = FrameVariantData.hatch_travel_for_model(frame_model_path, HATCH_OPEN_POS)
			_seat_open_pos = FrameVariantData.seat_travel_for_model(frame_model_path, SEAT_OPEN_POS)
			# A body frame model (FrameVariantData.BODY_MODEL_BY_FRAME_TYPE) is the whole body frame: no
			# procedural chassis is built around it (frame shapes design 4.6).
			if FrameVariantData.has_body_model(frame_type_of(target_frame)) and _attach_body_model(upper_container, frame_model_path):
				return
			# --- 1. SEGMENTED TWIN-RAIL SPINE (primary load-bearing members) ---
			# Two articulated rails run behind the cockpit tub (never inside the
			# pilot clearance volume) with pivot pins and gaps between segments.
			for rail_sign in [-1.0, 1.0]:
				var seg_y := [0.42, 0.14, -0.18]
				var seg_idx := 1
				for sy in seg_y:
					var ch_seg = MeshInstance3D.new()
					ch_seg.name = "CH_SpineRail%s%d" % ["L" if rail_sign < 0.0 else "R", seg_idx]
					var seg_box = BoxMesh.new()
					seg_box.size = Vector3(0.10, 0.24, 0.14)
					ch_seg.mesh = seg_box
					ch_seg.position = Vector3(rail_sign * 0.17, sy, 0.33)
					ch_seg.material_override = frame_mat
					upper_container.add_child(ch_seg)
					seg_idx += 1
			# Transverse pivot pin bridging the rails at the mid articulation gap.
			var ch_pin = MeshInstance3D.new()
			ch_pin.name = "CH_SpinePin"
			var pin_cyl = CylinderMesh.new()
			pin_cyl.top_radius = 0.045
			pin_cyl.bottom_radius = 0.045
			pin_cyl.height = 0.40
			ch_pin.mesh = pin_cyl
			ch_pin.rotation_degrees.z = 90
			ch_pin.position = Vector3(0, 0.0, 0.33)
			ch_pin.material_override = chrome_mat
			upper_container.add_child(ch_pin)

			# --- 2. COCKPIT TUB & SLIDING CARRIAGE (Blender 3D Asset or Procedural Fallback) ---
			var has_waist_core := false
			if _attach_body_model(upper_container, frame_model_path):
				has_waist_core = upper_container.get_node_or_null("WaistCore") != null
			else:
				# --- Procedural Fallback ---
				var cockpit_tub = Node3D.new()
				cockpit_tub.name = "CockpitTub"
				upper_container.add_child(cockpit_tub)

				# Cockpit floor
				var tub_floor = MeshInstance3D.new()
				var tf_box = BoxMesh.new()
				tf_box.size = Vector3(0.48, 0.04, 0.44)
				tub_floor.mesh = tf_box
				tub_floor.position = Vector3(0, -0.08, -0.05)
				tub_floor.material_override = frame_mat
				cockpit_tub.add_child(tub_floor)

				# Cockpit left wall
				var tub_left = MeshInstance3D.new()
				var tl_box = BoxMesh.new()
				tl_box.size = Vector3(0.04, 0.32, 0.44)
				tub_left.mesh = tl_box
				tub_left.position = Vector3(-0.24, 0.08, -0.05)
				tub_left.material_override = frame_mat
				cockpit_tub.add_child(tub_left)

				# Cockpit right wall
				var tub_right = MeshInstance3D.new()
				var tr_box = BoxMesh.new()
				tr_box.size = Vector3(0.04, 0.32, 0.44)
				tub_right.mesh = tr_box
				tub_right.position = Vector3(0.24, 0.08, -0.05)
				tub_right.material_override = frame_mat
				cockpit_tub.add_child(tub_right)

				# Cockpit rear bulkhead / armored seat mount
				var tub_bulkhead = MeshInstance3D.new()
				var tb_box = BoxMesh.new()
				tb_box.size = Vector3(0.48, 0.42, 0.06)
				tub_bulkhead.mesh = tb_box
				tub_bulkhead.position = Vector3(0, 0.13, 0.16)
				tub_bulkhead.material_override = frame_mat
				cockpit_tub.add_child(tub_bulkhead)

				# Left & Right Hydraulic Guide Slide Rails (on top rim of tub walls)
				for rail_sign in [-1.0, 1.0]:
					var rail = MeshInstance3D.new()
					var r_cyl = CylinderMesh.new()
					r_cyl.top_radius = 0.018
					r_cyl.bottom_radius = 0.018
					r_cyl.height = 0.46
					rail.mesh = r_cyl
					rail.rotation_degrees.x = 90.0
					rail.position = Vector3(rail_sign * 0.24, 0.24, -0.05)
					rail.material_override = chrome_mat
					cockpit_tub.add_child(rail)

				# Ergonomic Bucket Seat
				var dark_trim = _get_shared_dark_trim_mat()

				var seat_base = MeshInstance3D.new()
				var sb_box = BoxMesh.new()
				sb_box.size = Vector3(0.26, 0.08, 0.24)
				seat_base.mesh = sb_box
				seat_base.position = Vector3(0, -0.02, 0.04)
				seat_base.material_override = dark_trim
				cockpit_tub.add_child(seat_base)

				var seat_back = MeshInstance3D.new()
				var sbk_box = BoxMesh.new()
				sbk_box.size = Vector3(0.26, 0.32, 0.06)
				seat_back.mesh = sbk_box
				seat_back.rotation_degrees.x = -8.0
				seat_back.position = Vector3(0, 0.18, 0.13)
				seat_back.material_override = dark_trim
				cockpit_tub.add_child(seat_back)

				var headrest = MeshInstance3D.new()
				var hr_box = BoxMesh.new()
				hr_box.size = Vector3(0.18, 0.12, 0.08)
				headrest.mesh = hr_box
				headrest.position = Vector3(0, 0.38, 0.11)
				headrest.material_override = dark_trim
				cockpit_tub.add_child(headrest)

				# Dual Flight Joysticks
				for stick_sign in [-1.0, 1.0]:
					var stick_base = MeshInstance3D.new()
					var stkb_box = BoxMesh.new()
					stkb_box.size = Vector3(0.06, 0.04, 0.06)
					stick_base.mesh = stkb_box
					stick_base.position = Vector3(stick_sign * 0.16, -0.04, -0.08)
					stick_base.material_override = frame_mat
					cockpit_tub.add_child(stick_base)

					var stick = MeshInstance3D.new()
					var st_cyl = CylinderMesh.new()
					st_cyl.top_radius = 0.012
					st_cyl.bottom_radius = 0.012
					st_cyl.height = 0.10
					stick.mesh = st_cyl
					stick.rotation_degrees.x = -15.0
					stick.position = Vector3(stick_sign * 0.16, 0.03, -0.08)
					stick.material_override = chrome_mat
					cockpit_tub.add_child(stick)

				# Forward Dashboard Console & Glowing Holo-HUD Screen
				var console_deck = MeshInstance3D.new()
				var cd_box = BoxMesh.new()
				cd_box.size = Vector3(0.36, 0.05, 0.12)
				console_deck.mesh = cd_box
				console_deck.rotation_degrees.x = -25.0
				console_deck.position = Vector3(0, 0.08, -0.22)
				console_deck.material_override = dark_trim
				cockpit_tub.add_child(console_deck)

				var holo_screen = MeshInstance3D.new()
				holo_screen.name = "HoloHUD_Display"
				var hs_box = BoxMesh.new()
				hs_box.size = Vector3(0.28, 0.14, 0.01)
				holo_screen.mesh = hs_box
				holo_screen.rotation_degrees.x = -15.0
				holo_screen.position = Vector3(0, 0.19, -0.20)
				holo_screen.material_override = _get_shared_holo_mat()
				cockpit_tub.add_child(holo_screen)

				# --- 3. FRONT COWL (stays closed: the cockpit opens at the rear, spec 4.7) ---
				var carriage = Node3D.new()
				carriage.name = "FrontCowl"
				upper_container.add_child(carriage)

				# Front Rib Arc
				var rib = MeshInstance3D.new()
				var r_box = BoxMesh.new()
				r_box.size = Vector3(0.54, 0.08, 0.16)
				rib.mesh = r_box
				rib.position = Vector3(0, 0.12, -0.24)
				rib.material_override = frame_mat
				carriage.add_child(rib)

				# Front Chin Frame
				var chin = MeshInstance3D.new()
				var ch_box = BoxMesh.new()
				ch_box.size = Vector3(0.36, 0.10, 0.14)
				chin.mesh = ch_box
				chin.position = Vector3(0, -0.16, -0.22)
				chin.material_override = frame_mat
				carriage.add_child(chin)

				# Hydraulic Slide Runners (telescoping along tub guide rails)
				for side_sign in [-1.0, 1.0]:
					var runner = MeshInstance3D.new()
					var rn_cyl = CylinderMesh.new()
					rn_cyl.top_radius = 0.025
					rn_cyl.bottom_radius = 0.025
					rn_cyl.height = 0.38
					runner.mesh = rn_cyl
					runner.rotation_degrees.x = 90.0
					runner.position = Vector3(side_sign * 0.25, 0.24, -0.08)
					runner.material_override = chrome_mat
					carriage.add_child(runner)

					var clasp = MeshInstance3D.new()
					var cl_box = BoxMesh.new()
					cl_box.size = Vector3(0.04, 0.12, 0.08)
					clasp.mesh = cl_box
					clasp.position = Vector3(side_sign * 0.28, 0.12, -0.18)
					clasp.material_override = chrome_mat
					carriage.add_child(clasp)

			# Shoulder Clavicle Axles & Sockets connecting body to arm shoulder pivots (X = ±0.782, Y = 0.288)
			for side_sign in [-1.0, 1.0]:
				# Horizontal Clavicle Axle Beam from spine out to shoulder
				var clavicle = MeshInstance3D.new()
				var cl_cyl = CylinderMesh.new()
				cl_cyl.top_radius = 0.08
				cl_cyl.bottom_radius = 0.08
				cl_cyl.height = 0.48
				clavicle.mesh = cl_cyl
				clavicle.rotation_degrees.z = 90
				clavicle.position = Vector3(side_sign * 0.54, 0.288, 0)
				clavicle.material_override = chrome_mat
				upper_container.add_child(clavicle)

				# Outer Shoulder Socket Cup that cups the arm shoulder ball
				var socket = MeshInstance3D.new()
				var s_cyl = CylinderMesh.new()
				s_cyl.top_radius = 0.16
				s_cyl.bottom_radius = 0.16
				s_cyl.height = 0.14
				socket.mesh = s_cyl
				socket.rotation_degrees.z = 90
				socket.position = Vector3(side_sign * 0.76, 0.288, 0)
				socket.material_override = frame_mat
				upper_container.add_child(socket)

				# Inner Shoulder Hub
				var inner_hub = MeshInstance3D.new()
				var h_box = BoxMesh.new()
				h_box.size = Vector3(0.24, 0.26, 0.26)
				inner_hub.mesh = h_box
				inner_hub.position = Vector3(side_sign * 0.38, 0.288, 0)
				inner_hub.material_override = frame_mat
				upper_container.add_child(inner_hub)

			# --- 2. LAYERED STRUCTURAL CHASSIS (engineered members, not decor) ---
			# All members below are built OUTSIDE the pilot clearance volume
			# (see COCKPIT_CLEARANCE in the chassis verify test): the frame
			# wraps AROUND the cockpit, never through it. Coordinate space is
			# the Body FrameMesh container (WORLD_SCALE applied by the parent).
			var ch_trim := _get_shared_dark_trim_mat()

			# 2a. Rear roll-bar beam + mid/low cross beams tying the spine rails.
			var ch_roll = MeshInstance3D.new()
			ch_roll.name = "CH_RollBar"
			var ch_roll_box = BoxMesh.new()
			ch_roll_box.size = Vector3(0.53, 0.07, 0.08)
			ch_roll.mesh = ch_roll_box
			ch_roll.position = Vector3(0, 0.54, 0.33)
			ch_roll.material_override = frame_mat
			upper_container.add_child(ch_roll)

			for ch_beam_y in [0.10, -0.14]:
				var ch_beam = MeshInstance3D.new()
				ch_beam.name = "CH_RearBeam%.2f" % ch_beam_y
				var ch_beam_box = BoxMesh.new()
				ch_beam_box.size = Vector3(0.39, 0.07, 0.08)
				ch_beam.mesh = ch_beam_box
				ch_beam.position = Vector3(0, ch_beam_y, 0.33)
				ch_beam.material_override = frame_mat
				upper_container.add_child(ch_beam)

			# 2b. Segmented structural ribs: vertical posts outboard of the tub
			# walls, three stations per side (front / mid / rear).
			for ch_side in [-1.0, 1.0]:
				var ch_tag := "L" if ch_side < 0.0 else "R"
				var ch_station := 1
				for ch_rib_z in [-0.18, -0.02, 0.12]:
					var ch_rib = MeshInstance3D.new()
					ch_rib.name = "CH_Rib%s%d" % [ch_tag, ch_station]
					var ch_rib_box = BoxMesh.new()
					ch_rib_box.size = Vector3(0.05, 0.38, 0.12)
					ch_rib.mesh = ch_rib_box
					ch_rib.position = Vector3(ch_side * 0.32, 0.10, ch_rib_z)
					ch_rib.material_override = frame_mat
					upper_container.add_child(ch_rib)
					ch_station += 1

				# 2c. Front chest posts + top beam (frame the hatch opening).
				var ch_post = MeshInstance3D.new()
				ch_post.name = "CH_ChestPost" + ch_tag
				var ch_post_box = BoxMesh.new()
				ch_post_box.size = Vector3(0.05, 0.36, 0.08)
				ch_post.mesh = ch_post_box
				ch_post.position = Vector3(ch_side * 0.24, 0.12, -0.30)
				ch_post.material_override = frame_mat
				upper_container.add_child(ch_post)

				# 2d. Front diagonal brace (chest post foot to hatch beam).
				var ch_fbrace = MeshInstance3D.new()
				ch_fbrace.name = "CH_BraceFront" + ch_tag
				var ch_fbrace_box = BoxMesh.new()
				ch_fbrace_box.size = Vector3(0.05, 0.32, 0.06)
				ch_fbrace.mesh = ch_fbrace_box
				ch_fbrace.rotation_degrees.z = ch_side * -25.0
				ch_fbrace.position = Vector3(ch_side * 0.20, 0.10, -0.30)
				ch_fbrace.material_override = frame_mat
				upper_container.add_child(ch_fbrace)

				# 2e. Layered side plates with a service gap between them.
				var ch_plate_up = MeshInstance3D.new()
				ch_plate_up.name = "CH_SidePlateUpper" + ch_tag
				var ch_plate_up_box = BoxMesh.new()
				ch_plate_up_box.size = Vector3(0.05, 0.14, 0.30)
				ch_plate_up.mesh = ch_plate_up_box
				ch_plate_up.position = Vector3(ch_side * 0.28, 0.23, -0.02)
				ch_plate_up.material_override = frame_mat
				upper_container.add_child(ch_plate_up)

				var ch_plate_low = MeshInstance3D.new()
				ch_plate_low.name = "CH_SidePlateLower" + ch_tag
				var ch_plate_low_box = BoxMesh.new()
				ch_plate_low_box.size = Vector3(0.05, 0.12, 0.34)
				ch_plate_low.mesh = ch_plate_low_box
				ch_plate_low.position = Vector3(ch_side * 0.28, -0.26, 0.0)
				ch_plate_low.material_override = ch_trim
				upper_container.add_child(ch_plate_low)

				# 2f. Trapezius load beam: spine top out to the shoulder socket.
				var ch_trap = MeshInstance3D.new()
				ch_trap.name = "CH_Trapezius" + ch_tag
				var ch_trap_box = BoxMesh.new()
				ch_trap_box.size = Vector3(0.50, 0.09, 0.12)
				ch_trap.mesh = ch_trap_box
				ch_trap.position = Vector3(ch_side * 0.45, 0.40, 0.10)
				ch_trap.material_override = frame_mat
				upper_container.add_child(ch_trap)

				# 2g. Shoulder actuator bracket (outboard mounting plate).
				var ch_shb = MeshInstance3D.new()
				ch_shb.name = "CH_ShoulderBracket" + ch_tag
				var ch_shb_box = BoxMesh.new()
				ch_shb_box.size = Vector3(0.04, 0.20, 0.20)
				ch_shb.mesh = ch_shb_box
				ch_shb.position = Vector3(ch_side * 0.52, 0.288, 0.0)
				ch_shb.material_override = ch_trim
				upper_container.add_child(ch_shb)

				# 2j. Cable conduit + service channel on the rib line.
				var ch_conduit = MeshInstance3D.new()
				ch_conduit.name = "CH_Conduit" + ch_tag
				var ch_conduit_cyl = CylinderMesh.new()
				ch_conduit_cyl.top_radius = 0.02
				ch_conduit_cyl.bottom_radius = 0.02
				ch_conduit_cyl.height = 0.40
				ch_conduit.mesh = ch_conduit_cyl
				ch_conduit.position = Vector3(ch_side * 0.345, 0.10, -0.10)
				ch_conduit.material_override = chrome_mat
				upper_container.add_child(ch_conduit)

				var ch_service = MeshInstance3D.new()
				ch_service.name = "CH_Service" + ch_tag
				var ch_service_box = BoxMesh.new()
				ch_service_box.size = Vector3(0.03, 0.24, 0.10)
				ch_service.mesh = ch_service_box
				ch_service.position = Vector3(ch_side * 0.36, 0.10, -0.02)
				ch_service.material_override = ch_trim
				upper_container.add_child(ch_service)

				# 2k. Front armor hardpoint + mount bolt (outer-layer interface).
				var ch_hard = MeshInstance3D.new()
				ch_hard.name = "CH_HardpointF" + ch_tag
				var ch_hard_box = BoxMesh.new()
				ch_hard_box.size = Vector3(0.07, 0.10, 0.04)
				ch_hard.mesh = ch_hard_box
				ch_hard.position = Vector3(ch_side * 0.24, 0.20, -0.35)
				ch_hard.material_override = frame_mat
				upper_container.add_child(ch_hard)

				var ch_hbolt = MeshInstance3D.new()
				ch_hbolt.name = "CH_HardBoltF" + ch_tag
				var ch_hbolt_cyl = CylinderMesh.new()
				ch_hbolt_cyl.top_radius = 0.025
				ch_hbolt_cyl.bottom_radius = 0.025
				ch_hbolt_cyl.height = 0.06
				ch_hbolt.mesh = ch_hbolt_cyl
				ch_hbolt.rotation_degrees.x = 90
				ch_hbolt.position = Vector3(ch_side * 0.24, 0.20, -0.38)
				ch_hbolt.material_override = chrome_mat
				upper_container.add_child(ch_hbolt)

				# 2l. Waist side beam (hip ring member).
				var ch_wside = MeshInstance3D.new()
				ch_wside.name = "CH_WaistSide" + ch_tag
				var ch_wside_box = BoxMesh.new()
				ch_wside_box.size = Vector3(0.06, 0.10, 0.44)
				ch_wside.mesh = ch_wside_box
				ch_wside.position = Vector3(ch_side * 0.27, -0.36, 0.02)
				ch_wside.material_override = frame_mat
				upper_container.add_child(ch_wside)

			# 2m. Front chest beam + rear horizontal cable conduit + waist front.
			var ch_chest_beam = MeshInstance3D.new()
			ch_chest_beam.name = "CH_ChestBeamFront"
			var ch_chest_beam_box = BoxMesh.new()
			ch_chest_beam_box.size = Vector3(0.53, 0.06, 0.08)
			ch_chest_beam.mesh = ch_chest_beam_box
			ch_chest_beam.position = Vector3(0, 0.30, -0.30)
			ch_chest_beam.material_override = frame_mat
			upper_container.add_child(ch_chest_beam)

			var ch_conduit_rear = MeshInstance3D.new()
			ch_conduit_rear.name = "CH_ConduitRear"
			var ch_conduit_rear_cyl = CylinderMesh.new()
			ch_conduit_rear_cyl.top_radius = 0.025
			ch_conduit_rear_cyl.bottom_radius = 0.025
			ch_conduit_rear_cyl.height = 0.40
			ch_conduit_rear.mesh = ch_conduit_rear_cyl
			ch_conduit_rear.rotation_degrees.z = 90
			ch_conduit_rear.position = Vector3(0, 0.10, 0.36)
			ch_conduit_rear.material_override = chrome_mat
			upper_container.add_child(ch_conduit_rear)

			var ch_waist_front = MeshInstance3D.new()
			ch_waist_front.name = "CH_WaistFront"
			var ch_waist_front_box = BoxMesh.new()
			ch_waist_front_box.size = Vector3(0.60, 0.10, 0.06)
			ch_waist_front.mesh = ch_waist_front_box
			ch_waist_front.position = Vector3(0, -0.36, 0.26)
			ch_waist_front.material_override = frame_mat
			upper_container.add_child(ch_waist_front)

			if not has_waist_core:
				var waist = MeshInstance3D.new()
				var w_cyl = CylinderMesh.new()
				w_cyl.top_radius = 0.22
				w_cyl.bottom_radius = 0.22
				w_cyl.height = 0.12
				waist.mesh = w_cyl
				waist.position = Vector3(0, -0.38, 0)
				waist.material_override = frame_mat
				upper_container.add_child(waist)

				for piston_x in [-0.14, 0.14]:
					var piston = MeshInstance3D.new()
					var p_cyl = CylinderMesh.new()
					p_cyl.top_radius = 0.03
					p_cyl.bottom_radius = 0.03
					p_cyl.height = 0.32
					piston.mesh = p_cyl
					piston.position = Vector3(piston_x, -0.24, 0)
					piston.material_override = chrome_mat
					upper_container.add_child(piston)

			# The pelvis is not part of the torso: the leg unit draws it (_mount_leg_unit, ADR 0008).

		"arm_left", "arm_right":
			# --- UPPER ARM SEGMENT (Attaches to Shoulder Pivot ArmLeft/ArmRight) ---
			# Wanzer rebalance: width/depth scaled UP to match the fixed torso
			# and the carried weapons. Lengths (Y) are unchanged.
			var shoulder_joint = MeshInstance3D.new()
			var s_sphere = SphereMesh.new()
			s_sphere.radius = 0.23
			s_sphere.height = 0.46
			shoulder_joint.mesh = s_sphere
			shoulder_joint.material_override = frame_mat
			upper_container.add_child(shoulder_joint)

			var shoulder_bolt = MeshInstance3D.new()
			var b_cyl = CylinderMesh.new()
			b_cyl.top_radius = 0.22
			b_cyl.bottom_radius = 0.22
			b_cyl.height = 0.14
			shoulder_bolt.mesh = b_cyl
			shoulder_bolt.rotation_degrees.z = 90
			shoulder_bolt.material_override = chrome_mat
			upper_container.add_child(shoulder_bolt)

			var upper_arm = MeshInstance3D.new()
			var u_box = BoxMesh.new()
			u_box.size = Vector3(0.30, 0.40, 0.30)
			upper_arm.mesh = u_box
			upper_arm.position = Vector3(0, -0.19, 0)
			upper_arm.material_override = frame_mat
			upper_container.add_child(upper_arm)

			# Shoulder actuator cylinder behind the upper arm + bracket cap.
			var ch_uact = MeshInstance3D.new()
			ch_uact.name = "CH_UpperActuator"
			var ch_uact_cyl = CylinderMesh.new()
			ch_uact_cyl.top_radius = 0.04
			ch_uact_cyl.bottom_radius = 0.04
			ch_uact_cyl.height = 0.22
			ch_uact.mesh = ch_uact_cyl
			ch_uact.position = Vector3(0, -0.19, 0.17)
			ch_uact.material_override = chrome_mat
			upper_container.add_child(ch_uact)

			var ch_shcap = MeshInstance3D.new()
			ch_shcap.name = "CH_ShoulderCap"
			var ch_shcap_box = BoxMesh.new()
			ch_shcap_box.size = Vector3(0.20, 0.06, 0.20)
			ch_shcap.mesh = ch_shcap_box
			ch_shcap.position = Vector3(0, 0.24, 0)
			ch_shcap.material_override = _get_shared_dark_trim_mat()
			upper_container.add_child(ch_shcap)

			# --- LOWER ARM SEGMENT (Attaches to Elbow Pivot ForearmLeft/ForearmRight) ---
			if lower_container:
				var elbow_disc = MeshInstance3D.new()
				var e_cyl = CylinderMesh.new()
				e_cyl.top_radius = 0.16
				e_cyl.bottom_radius = 0.16
				e_cyl.height = 0.18
				elbow_disc.mesh = e_cyl
				elbow_disc.rotation_degrees.z = 90
				elbow_disc.position = Vector3(0, 0, 0)
				elbow_disc.material_override = chrome_mat
				lower_container.add_child(elbow_disc)

				var forearm_frame = MeshInstance3D.new()
				var f_box = BoxMesh.new()
				f_box.size = Vector3(0.32, 0.45, 0.32)
				forearm_frame.mesh = f_box
				forearm_frame.position = Vector3(0, -0.225, 0)
				forearm_frame.material_override = frame_mat
				lower_container.add_child(forearm_frame)

				var hand_block = MeshInstance3D.new()
				var h_box = BoxMesh.new()
				h_box.size = Vector3(0.20, 0.18, 0.22)
				hand_block.mesh = h_box
				hand_block.position = Vector3(0, -0.47, 0)
				hand_block.material_override = chrome_mat
				lower_container.add_child(hand_block)

				_build_manipulator_hand(lower_container, slot_name, frame_mat, chrome_mat)

				# Forearm cable conduit + wrist collar ring.
				var ch_econduit = MeshInstance3D.new()
				ch_econduit.name = "CH_ElbowConduit"
				var ch_econduit_cyl = CylinderMesh.new()
				ch_econduit_cyl.top_radius = 0.025
				ch_econduit_cyl.bottom_radius = 0.025
				ch_econduit_cyl.height = 0.34
				ch_econduit.mesh = ch_econduit_cyl
				ch_econduit.position = Vector3(0, -0.22, 0.19)
				ch_econduit.material_override = _get_shared_dark_trim_mat()
				lower_container.add_child(ch_econduit)

				var ch_wcollar = MeshInstance3D.new()
				ch_wcollar.name = "CH_WristCollar"
				var ch_wcollar_cyl = CylinderMesh.new()
				ch_wcollar_cyl.top_radius = 0.17
				ch_wcollar_cyl.bottom_radius = 0.17
				ch_wcollar_cyl.height = 0.06
				ch_wcollar.mesh = ch_wcollar_cyl
				ch_wcollar.position = Vector3(0, -0.44, 0)
				ch_wcollar.material_override = chrome_mat
				lower_container.add_child(ch_wcollar)

		"leg_left", "leg_right":
			# --- UPPER LEG SEGMENT (Attaches to Hip Pivot LegLeft/LegRight) ---
			# Wanzer rebalance: width/depth scaled UP for load-bearing mass.
			# Lengths (Y) are unchanged so stride and ground contact are kept.
			var hip_joint = MeshInstance3D.new()
			var h_sphere = SphereMesh.new()
			h_sphere.radius = 0.24
			h_sphere.height = 0.48
			hip_joint.mesh = h_sphere
			hip_joint.material_override = frame_mat
			upper_container.add_child(hip_joint)

			var thigh_frame = MeshInstance3D.new()
			var t_box = BoxMesh.new()
			t_box.size = Vector3(0.36, 0.64, 0.38)
			thigh_frame.mesh = t_box
			thigh_frame.position = Vector3(0, -0.399, 0)
			thigh_frame.material_override = frame_mat
			upper_container.add_child(thigh_frame)

			# Hip bracket plate + thigh cable conduit.
			var ch_hipbracket = MeshInstance3D.new()
			ch_hipbracket.name = "CH_HipBracket"
			var ch_hipbracket_box = BoxMesh.new()
			ch_hipbracket_box.size = Vector3(0.24, 0.08, 0.10)
			ch_hipbracket.mesh = ch_hipbracket_box
			ch_hipbracket.position = Vector3(0, -0.06, 0.16)
			ch_hipbracket.material_override = _get_shared_dark_trim_mat()
			upper_container.add_child(ch_hipbracket)

			var ch_tconduit = MeshInstance3D.new()
			ch_tconduit.name = "CH_ThighConduit"
			var ch_tconduit_cyl = CylinderMesh.new()
			ch_tconduit_cyl.top_radius = 0.03
			ch_tconduit_cyl.bottom_radius = 0.03
			ch_tconduit_cyl.height = 0.52
			ch_tconduit.mesh = ch_tconduit_cyl
			ch_tconduit.position = Vector3(0, -0.399, 0.20)
			ch_tconduit.material_override = chrome_mat
			upper_container.add_child(ch_tconduit)

			# Twin hydraulic struts on thigh back
			for strut_x in [-0.09, 0.09]:
				var t_strut = MeshInstance3D.new()
				var ts_cyl = CylinderMesh.new()
				ts_cyl.top_radius = 0.028
				ts_cyl.bottom_radius = 0.028
				ts_cyl.height = 0.52
				t_strut.mesh = ts_cyl
				t_strut.position = Vector3(strut_x, -0.399, 0.15)
				t_strut.material_override = chrome_mat
				upper_container.add_child(t_strut)

			# --- LOWER LEG SEGMENT (Attaches to Knee Pivot ShinLeft/ShinRight) ---
			if lower_container:
				# Heavy rotary actuator knee disc
				var knee_disc = MeshInstance3D.new()
				var k_cyl = CylinderMesh.new()
				k_cyl.top_radius = 0.19
				k_cyl.bottom_radius = 0.19
				k_cyl.height = 0.20
				knee_disc.mesh = k_cyl
				knee_disc.rotation_degrees.z = 90
				knee_disc.position = Vector3(0, 0, 0)
				knee_disc.material_override = chrome_mat
				lower_container.add_child(knee_disc)

				# Knee pivot bolt caps on both faces of the actuator disc.
				for ch_knee_sign in [-1.0, 1.0]:
					var ch_kneebolt = MeshInstance3D.new()
					ch_kneebolt.name = "CH_KneeBolt%s" % ["L" if ch_knee_sign < 0.0 else "R"]
					var ch_kneebolt_cyl = CylinderMesh.new()
					ch_kneebolt_cyl.top_radius = 0.06
					ch_kneebolt_cyl.bottom_radius = 0.06
					ch_kneebolt_cyl.height = 0.04
					ch_kneebolt.mesh = ch_kneebolt_cyl
					ch_kneebolt.rotation_degrees.z = 90
					ch_kneebolt.position = Vector3(ch_knee_sign * 0.11, 0, 0)
					ch_kneebolt.material_override = chrome_mat
					lower_container.add_child(ch_kneebolt)

				var shin_frame = MeshInstance3D.new()
				var s_box = BoxMesh.new()
				s_box.size = Vector3(0.36, 0.64, 0.36)
				shin_frame.mesh = s_box
				shin_frame.position = Vector3(0, -0.399, 0)
				shin_frame.material_override = frame_mat
				lower_container.add_child(shin_frame)

				# Dual shock-absorber dampers behind shin
				for damper_x in [-0.09, 0.09]:
					var damper = MeshInstance3D.new()
					var d_cyl = CylinderMesh.new()
					d_cyl.top_radius = 0.028
					d_cyl.bottom_radius = 0.028
					d_cyl.height = 0.58
					damper.mesh = d_cyl
					damper.position = Vector3(damper_x, -0.399, 0.15)
					damper.material_override = chrome_mat
					lower_container.add_child(damper)

			# --- ANKLE + FOOT (separate movable part on the Foot pivot) ---
			# Foot meshes live in foot_container (child of the Foot node at
			# ankle height) so the foot pivots independently of the shin.
			# Positions below are Foot-local (ankle = origin).
			var foot_parent := foot_container if foot_container != null else lower_container
			var foot_y_off := -0.77 if foot_container != null else 0.0
			if foot_parent:
				var ankle = MeshInstance3D.new()
				ankle.name = "AnkleJoint"
				var a_cyl = CylinderMesh.new()
				a_cyl.top_radius = 0.15
				a_cyl.bottom_radius = 0.15
				a_cyl.height = 0.14
				ankle.mesh = a_cyl
				ankle.rotation_degrees.z = 90
				ankle.position = Vector3(0, 0, 0) if foot_container != null else Vector3(0, -0.77, 0)
				ankle.material_override = chrome_mat
				foot_parent.add_child(ankle)

				# Ankle side pivot flanges (visible mechanical connection)
				for flange_x in [-0.16, 0.16]:
					var flange = MeshInstance3D.new()
					flange.name = "AnkleFlange"
					var fl_cyl = CylinderMesh.new()
					fl_cyl.top_radius = 0.05
					fl_cyl.bottom_radius = 0.05
					fl_cyl.height = 0.05
					flange.mesh = fl_cyl
					flange.rotation_degrees.z = 90
					flange.position = Vector3(flange_x, 0, 0) if foot_container != null else Vector3(flange_x, -0.77, 0)
					flange.material_override = frame_mat
					foot_parent.add_child(flange)

				# Walking Tank Broad Skid Foot with Outriggers & Roller Housing
				var foot_block = MeshInstance3D.new()
				foot_block.name = "FootBlock"
				var ft_box = BoxMesh.new()
				ft_box.size = Vector3(0.36, 0.08, 0.50)
				foot_block.mesh = ft_box
				foot_block.position = Vector3(0, -0.82 - foot_y_off, -0.04)
				foot_block.material_override = frame_mat
				foot_parent.add_child(foot_block)

				# Left & Right ski runners / outrigger stabilizer rails
				for skid_x in [-0.19, 0.19]:
					var skid_rail = MeshInstance3D.new()
					skid_rail.name = "FootSkid"
					var sr_box = BoxMesh.new()
					sr_box.size = Vector3(0.05, 0.10, 0.54)
					skid_rail.mesh = sr_box
					skid_rail.position = Vector3(skid_x, -0.81 - foot_y_off, -0.04)
					skid_rail.material_override = chrome_mat
					foot_parent.add_child(skid_rail)

				# Front roller skate wheel pod
				var roller_pod = MeshInstance3D.new()
				roller_pod.name = "FootRoller"
				var rp_cyl = CylinderMesh.new()
				rp_cyl.top_radius = 0.055
				rp_cyl.bottom_radius = 0.055
				rp_cyl.height = 0.30
				roller_pod.mesh = rp_cyl
				roller_pod.rotation_degrees.z = 90
				roller_pod.position = Vector3(0, -0.83 - foot_y_off, -0.24)
				roller_pod.material_override = chrome_mat
				foot_parent.add_child(roller_pod)

				# Rear heel skid block
				var heel = MeshInstance3D.new()
				heel.name = "FootHeel"
				var h_box = BoxMesh.new()
				h_box.size = Vector3(0.28, 0.07, 0.16)
				heel.mesh = h_box
				heel.position = Vector3(0, -0.82 - foot_y_off, 0.20)
				heel.rotation_degrees.x = 10
				heel.material_override = frame_mat
				foot_parent.add_child(heel)

				# Front toe clamp claws
				for claw_x in [-0.11, 0.11]:
					var claw = MeshInstance3D.new()
					claw.name = "FootClaw"
					var c_box = BoxMesh.new()
					c_box.size = Vector3(0.06, 0.06, 0.18)
					claw.mesh = c_box
					claw.position = Vector3(claw_x, -0.83 - foot_y_off, -0.27)
					claw.rotation_degrees.x = -15
					claw.material_override = frame_mat
					foot_parent.add_child(claw)

		_:
			var box = BoxMesh.new()
			box.size = Vector3(0.2, 0.8, 0.2)
			var base_mesh = MeshInstance3D.new()
			base_mesh.mesh = box
			base_mesh.material_override = frame_mat
			upper_container.add_child(base_mesh)


# ==============================================================================
# MODULAR OUTER ARMOR GENERATOR (UPPER + LOWER JOINT SPLIT)
# ==============================================================================
func _build_procedural_outer_armor(slot_name: String, upper_container: Node3D, lower_container: Node3D = null, part: ArmorPart = null, foot_container: Node3D = null) -> void:
	var col = Color(0.28, 0.32, 0.38) # Sleek Titanium Gunmetal
	if part and "part_color" in part and part.part_color != Color.TRANSPARENT and part.part_color.a > 0.1:
		col = part.part_color

	# Shared cached materials (same look, no per-slot/per-mech rebuild cost).
	var armor_mat := _get_shared_armor_mat(col)
	var dark_trim_mat := _get_shared_dark_trim_mat()

	match slot_name.to_lower():
		"head":
			# Compact Turret Sensor Cowl (เกราะส่วนหัวลู่ลมขนาดกะทัดรัด)
			var helmet = MeshInstance3D.new()
			var h_box = BoxMesh.new()
			h_box.size = Vector3(0.24, 0.14, 0.24)
			helmet.mesh = h_box
			helmet.position = Vector3(0, 0.05, -0.02)
			helmet.material_override = armor_mat
			upper_container.add_child(helmet)

			for side_x in [-0.13, 0.13]:
				var cheek = MeshInstance3D.new()
				var c_box = BoxMesh.new()
				c_box.size = Vector3(0.04, 0.10, 0.18)
				cheek.mesh = c_box
				cheek.position = Vector3(side_x, 0.03, -0.04)
				cheek.material_override = dark_trim_mat
				upper_container.add_child(cheek)

			var brow = MeshInstance3D.new()
			var b_prism = PrismMesh.new()
			b_prism.size = Vector3(0.18, 0.10, 0.16)
			brow.mesh = b_prism
			brow.rotation_degrees.x = -25
			brow.position = Vector3(0, 0.10, -0.06)
			brow.material_override = armor_mat
			upper_container.add_child(brow)

			var collar = MeshInstance3D.new()
			var cl_cyl = CylinderMesh.new()
			cl_cyl.top_radius = 0.12
			cl_cyl.bottom_radius = 0.14
			cl_cyl.height = 0.06
			collar.mesh = cl_cyl
			collar.position = Vector3(0, -0.05, 0)
			collar.material_override = dark_trim_mat
			upper_container.add_child(collar)

		"body":
			# Classic outer chest armour on the FrontCowl. The cockpit opens at the
			# rear (spec 4.7), so the front armour stays closed.
			var armor_carriage = Node3D.new()
			armor_carriage.name = "FrontCowl"
			upper_container.add_child(armor_carriage)

			# Classic Angled Chest Armor Plate (รูป 2-3)
			var chest = MeshInstance3D.new()
			var c_prism = PrismMesh.new()
			c_prism.size = Vector3(0.95, 0.65, 0.48)
			chest.mesh = c_prism
			chest.rotation_degrees.x = 90
			chest.position = Vector3(0, 0.12, -0.14)
			chest.material_override = armor_mat
			armor_carriage.add_child(chest)

			# Dual Classic Front Intake Vents
			for side_x in [-0.42, 0.42]:
				var vent = MeshInstance3D.new()
				var v_box = BoxMesh.new()
				v_box.size = Vector3(0.14, 0.35, 0.25)
				vent.mesh = v_box
				vent.position = Vector3(side_x, 0.15, -0.08)
				vent.material_override = dark_trim_mat
				armor_carriage.add_child(vent)

			# Front Hatch Center Slot Trim
			var center_trim = MeshInstance3D.new()
			var ct_box = BoxMesh.new()
			ct_box.size = Vector3(0.44, 0.08, 0.05)
			center_trim.mesh = ct_box
			center_trim.position = Vector3(0, 0.02, -0.36)
			center_trim.material_override = dark_trim_mat
			armor_carriage.add_child(center_trim)

			# Classic Abdominal Armor Flap
			var ab_plate = MeshInstance3D.new()
			var ab_box = BoxMesh.new()
			ab_box.size = Vector3(0.58, 0.35, 0.26)
			ab_plate.mesh = ab_box
			ab_plate.position = Vector3(0, -0.28, -0.10)
			ab_plate.material_override = armor_mat
			armor_carriage.add_child(ab_plate)

			# Armored Neck Cowl / Collar Ring sealing the gap between cockpit roof and lowered head socket
			var neck_cowl = MeshInstance3D.new()
			var nc_cyl = CylinderMesh.new()
			nc_cyl.top_radius = 0.18
			nc_cyl.bottom_radius = 0.24
			nc_cyl.height = 0.14
			neck_cowl.mesh = nc_cyl
			neck_cowl.position = Vector3(0, 0.28, -0.04)
			neck_cowl.material_override = dark_trim_mat
			upper_container.add_child(neck_cowl)

			# Shoulder cowls bridging torso to shoulder pivots. VALKREN STANDARD
			# FRAME FIT (audit 2026-10-03): the shoulder pivots sit at world
			# x = +-1.31376 m. Cowls must stay INBOARD of the pivots so the
			# shoulder joints read as outside the torso (previously +-0.58
			# with 0.34 width reached world +-1.45 m, swallowing the pivots
			# and burying the pauldron inner half). Now outer edge =
			# (0.47+0.13)*1.932 = 1.16 m < 1.31 m pivot.
			for side_x in [-0.47, 0.47]:
				var shoulder_cowl = MeshInstance3D.new()
				var sc_box = BoxMesh.new()
				sc_box.size = Vector3(0.26, 0.26, 0.36)
				shoulder_cowl.mesh = sc_box
				shoulder_cowl.position = Vector3(side_x, 0.22, -0.02)
				shoulder_cowl.material_override = dark_trim_mat
				upper_container.add_child(shoulder_cowl)

			# The pelvis and its skirts are leg armour (_dress_pelvis).

		"arm_left", "arm_right":
			var is_left = slot_name.to_lower() == "arm_left"
			var dir_sign = -1.0 if is_left else 1.0

			# --- UPPER ARM ARMOR (Shoulder Pauldron attached to ArmLeft/ArmRight) ---
			# Wanzer rebalance: thickened in width/depth (Y unchanged) so the
			# arm carries enough mass for its weapon.
			# VALKREN STANDARD FRAME FIT (audit 2026-10-03): pauldron rides
			# slightly outboard (was dir*0.08, inner edge buried 0.55 m inside
			# the torso shell; now dir*0.16, overlap ~0.19 m) so the shoulder
			# joint is visually outside the body. Y untouched: the
			# pauldron-shoulder vertical contract (|dy| < 0.35) is preserved.
			var pauldron = MeshInstance3D.new()
			var p_box = BoxMesh.new()
			p_box.size = Vector3(0.56, 0.36, 0.56)
			pauldron.mesh = p_box
			pauldron.position = Vector3(dir_sign * 0.16, 0.04, 0)
			pauldron.material_override = armor_mat
			upper_container.add_child(pauldron)

			var trim = MeshInstance3D.new()
			var t_box = BoxMesh.new()
			t_box.size = Vector3(0.60, 0.10, 0.60)
			trim.mesh = t_box
			trim.position = Vector3(dir_sign * 0.16, 0.17, 0)
			trim.material_override = dark_trim_mat
			upper_container.add_child(trim)

			# --- LOWER ARM ARMOR (Forearm Guard attached to ForearmLeft/ForearmRight) ---
			if lower_container:
				var forearm_guard = MeshInstance3D.new()
				var fg_box = BoxMesh.new()
				fg_box.size = Vector3(0.42, 0.46, 0.42)
				forearm_guard.mesh = fg_box
				forearm_guard.position = Vector3(0, -0.225, 0)
				forearm_guard.material_override = armor_mat
				lower_container.add_child(forearm_guard)

				var elbow_cap = MeshInstance3D.new()
				var ec_box = BoxMesh.new()
				ec_box.size = Vector3(0.30, 0.18, 0.14)
				elbow_cap.mesh = ec_box
				elbow_cap.position = Vector3(0, 0, 0.16)
				elbow_cap.material_override = dark_trim_mat
				lower_container.add_child(elbow_cap)

				var knuckle = MeshInstance3D.new()
				var k_box = BoxMesh.new()
				k_box.size = Vector3(0.22, 0.07, 0.22)
				knuckle.mesh = k_box
				knuckle.position = Vector3(0, -0.45, -0.02)
				knuckle.material_override = armor_mat
				lower_container.add_child(knuckle)

		"leg_left", "leg_right":
			# --- UPPER LEG ARMOR (Thigh Guard attached to LegLeft/LegRight) ---
			# Wanzer rebalance: thickened in width/depth (Y unchanged).
			var thigh_armor = MeshInstance3D.new()
			var ta_box = BoxMesh.new()
			ta_box.size = Vector3(0.48, 0.64, 0.48)
			thigh_armor.mesh = ta_box
			thigh_armor.position = Vector3(0, -0.399, 0)
			thigh_armor.material_override = armor_mat
			upper_container.add_child(thigh_armor)

			for side_x in [-0.25, 0.25]:
				var t_side = MeshInstance3D.new()
				var ts_box = BoxMesh.new()
				ts_box.size = Vector3(0.07, 0.55, 0.36)
				t_side.mesh = ts_box
				t_side.position = Vector3(side_x, -0.399, 0)
				t_side.material_override = dark_trim_mat
				upper_container.add_child(t_side)

			# --- LOWER LEG ARMOR (Knee Cap + Shin Guard attached to ShinLeft/ShinRight) ---
			if lower_container:
				var knee_cap = MeshInstance3D.new()
				var k_prism = PrismMesh.new()
				k_prism.size = Vector3(0.38, 0.28, 0.30)
				knee_cap.mesh = k_prism
				knee_cap.rotation_degrees.x = 90
				knee_cap.position = Vector3(0, 0, 0.17)
				knee_cap.material_override = armor_mat
				lower_container.add_child(knee_cap)

				var shin_armor = MeshInstance3D.new()
				var sa_box = BoxMesh.new()
				sa_box.size = Vector3(0.48, 0.70, 0.46)
				shin_armor.mesh = sa_box
				shin_armor.position = Vector3(0, -0.399, 0.04)
				shin_armor.material_override = armor_mat
				lower_container.add_child(shin_armor)

				for side_x in [-0.25, 0.25]:
					var calf_plate = MeshInstance3D.new()
					var cp_box = BoxMesh.new()
					cp_box.size = Vector3(0.07, 0.52, 0.32)
					calf_plate.mesh = cp_box
					calf_plate.position = Vector3(side_x, -0.399, 0.02)
					calf_plate.material_override = dark_trim_mat
					lower_container.add_child(calf_plate)

			# --- FOOT ARMOR (separate movable part on the Foot pivot) ---
			# Positions are Foot-local (ankle = origin); world placement is
			# unchanged from the old Shin-local layout.
			var foot_armor_parent := foot_container if foot_container != null else lower_container
			var foot_armor_off := -0.77 if foot_container != null else 0.0
			if foot_armor_parent:
				# Ankle cuff armor ringing the joint
				var ankle_cuff = MeshInstance3D.new()
				ankle_cuff.name = "AnkleCuff"
				var ac_cyl = CylinderMesh.new()
				ac_cyl.top_radius = 0.19
				ac_cyl.bottom_radius = 0.21
				ac_cyl.height = 0.10
				ankle_cuff.mesh = ac_cyl
				ankle_cuff.position = Vector3(0, -0.02, 0) if foot_container != null else Vector3(0, -0.77, 0)
				ankle_cuff.material_override = dark_trim_mat
				foot_armor_parent.add_child(ankle_cuff)

				# Wide Walking Tank Skid Foot Armor
				var foot_cap = MeshInstance3D.new()
				foot_cap.name = "FootCap"
				var fc_box = BoxMesh.new()
				fc_box.size = Vector3(0.40, 0.12, 0.52)
				foot_cap.mesh = fc_box
				foot_cap.position = Vector3(0, -0.80 - foot_armor_off, -0.04)
				foot_cap.material_override = armor_mat
				foot_armor_parent.add_child(foot_cap)

				for skid_x in [-0.21, 0.21]:
					var skid_guard = MeshInstance3D.new()
					skid_guard.name = "FootSkidGuard"
					var sg_box = BoxMesh.new()
					sg_box.size = Vector3(0.06, 0.09, 0.56)
					skid_guard.mesh = sg_box
					skid_guard.position = Vector3(skid_x, -0.56 - foot_armor_off, -0.04)
					skid_guard.material_override = dark_trim_mat
					foot_armor_parent.add_child(skid_guard)

				var toe_deflector = MeshInstance3D.new()
				toe_deflector.name = "FootToe"
				var td_box = BoxMesh.new()
				td_box.size = Vector3(0.34, 0.08, 0.16)
				toe_deflector.mesh = td_box
				toe_deflector.position = Vector3(0, -0.57 - foot_armor_off, -0.27)
				toe_deflector.rotation_degrees.x = -15
				toe_deflector.material_override = dark_trim_mat
				foot_armor_parent.add_child(toe_deflector)

		_:
			var box = BoxMesh.new()
			box.size = Vector3(0.6, 0.6, 0.6)
			var base_mesh = MeshInstance3D.new()
			base_mesh.mesh = box
			base_mesh.material_override = armor_mat
			upper_container.add_child(base_mesh)


# ---------------------------------------------------------------------------
# INNER FRAME BINDING (GDD §6.2)
# Composite cloth wraps around exposed inner frame to reinforce cracks.
# Visual: thick bandages tightly wrapped along the frame skeleton.
# ---------------------------------------------------------------------------

## Cloth wrap colors for frame bindings.
const BINDING_COLOR_LIGHT := Color(0.72, 0.70, 0.65, 0.92)   # Off-white composite cloth
const BINDING_COLOR_DARK := Color(0.45, 0.42, 0.38, 0.88)    # Dirty grey wrap
const BINDING_COLOR_ACCENT := Color(0.55, 0.60, 0.50, 0.85)  # Military green tint

## Default binding layout per slot: position, rotation, scale for each wrap ring.
## Each entry = one cloth torus around the frame at that offset.
var _binding_templates: Dictionary = {
	"head": [
		{"pos": Vector3(0, 0.15, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.28, 0.06, 0.28), "color": BINDING_COLOR_LIGHT},
	],
	"body": [
		{"pos": Vector3(0, 0.2, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.38, 0.08, 0.35), "color": BINDING_COLOR_LIGHT},
		{"pos": Vector3(0, -0.1, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.35, 0.06, 0.32), "color": BINDING_COLOR_DARK},
	],
	"arm_left": [
		{"pos": Vector3(0, 0.1, 0), "rot": Vector3(0, 0, 0.15), "scale": Vector3(0.18, 0.05, 0.18), "color": BINDING_COLOR_LIGHT},
		{"pos": Vector3(0, -0.15, 0), "rot": Vector3(0, 0, -0.1), "scale": Vector3(0.16, 0.04, 0.16), "color": BINDING_COLOR_ACCENT},
	],
	"arm_right": [
		{"pos": Vector3(0, 0.1, 0), "rot": Vector3(0, 0, -0.15), "scale": Vector3(0.18, 0.05, 0.18), "color": BINDING_COLOR_LIGHT},
		{"pos": Vector3(0, -0.15, 0), "rot": Vector3(0, 0, 0.1), "scale": Vector3(0.16, 0.04, 0.16), "color": BINDING_COLOR_ACCENT},
	],
	"leg_left": [
		{"pos": Vector3(0, 0.15, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.21, 0.05, 0.21), "color": BINDING_COLOR_DARK},
		{"pos": Vector3(0, -0.2, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.19, 0.04, 0.19), "color": BINDING_COLOR_LIGHT},
	],
	"leg_right": [
		{"pos": Vector3(0, 0.15, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.21, 0.05, 0.21), "color": BINDING_COLOR_DARK},
		{"pos": Vector3(0, -0.2, 0), "rot": Vector3(0, 0, 0), "scale": Vector3(0.19, 0.04, 0.19), "color": BINDING_COLOR_LIGHT},
	],
}


## Tracking for flutter animation on frame bindings.
var _binding_meshes: Dictionary = {}  # slot -> Array[MeshInstance3D]
var _binding_base_rotations: Dictionary = {}  # slot -> Array[Vector3]
var _binding_time: float = 0.0


## Spawns composite cloth bindings around the exposed inner frame for a slot.
## Called after emergency repair when the frame is damaged but not destroyed.
func spawn_frame_binding(slot: String) -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	var parent := _get_slot_parent_node(slot)
	if parent == null:
		return

	# Remove existing bindings for this slot first
	_remove_frame_binding(slot)

	var container := Node3D.new()
	container.name = "FrameBinding"
	parent.add_child(container)

	var templates: Array = _binding_templates.get(slot, [])
	for tmpl in templates:
		if not (tmpl is Dictionary):
			continue
		var mi := MeshInstance3D.new()
		mi.position = (tmpl.get("pos", Vector3.ZERO) as Vector3) * WORLD_SCALE
		mi.rotation = tmpl.get("rot", Vector3.ZERO)
		mi.scale = (tmpl.get("scale", Vector3.ONE) as Vector3) * WORLD_SCALE

		# Torus mesh for the cloth wrap ring - scaled to world
		var torus := TorusMesh.new()
		torus.inner_radius = 0.38 * WORLD_SCALE
		torus.outer_radius = 0.52 * WORLD_SCALE
		torus.rings = 16
		torus.ring_segments = 12
		mi.mesh = torus

		# Cloth wrap shader material
		var cloth_mat := ShaderMaterial.new()
		cloth_mat.shader = preload("res://shaders/cloth_wrap.gdshader")
		cloth_mat.set_shader_parameter("cloth_color", tmpl.get("color", BINDING_COLOR_LIGHT))
		mi.material_override = cloth_mat

		container.add_child(mi)
		# Track mesh for flutter animation
		if not _binding_meshes.has(slot):
			_binding_meshes[slot] = []
			_binding_base_rotations[slot] = []
		_binding_meshes[slot].append(mi)
		_binding_base_rotations[slot].append(tmpl.get("rot", Vector3.ZERO))

	# Record binding in GlobalData for persistence
	if not GlobalData.weapons.frame_bindings.has(slot):
		GlobalData.weapons.frame_bindings[slot] = true


## Removes the frame binding visual for a slot.
func _remove_frame_binding(slot: String) -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	var parent := _get_slot_parent_node(slot)
	if parent == null:
		return
	var container = parent.get_node_or_null("FrameBinding")
	if container:
		container.queue_free()
	_binding_meshes.erase(slot)
	_binding_base_rotations.erase(slot)
	GlobalData.weapons.frame_bindings.erase(slot)


## Rebuilds all frame binding visuals from saved data.
## Called on combat entry / board spawn to restore bindings from a previous run.
func refresh_frame_bindings() -> void:
	for slot in GlobalData.weapons.frame_bindings:
		if GlobalData.weapons.frame_bindings[slot]:
			spawn_frame_binding(slot)


## Removes all frame bindings (e.g. after professional repair).
func clear_all_frame_bindings() -> void:
	for slot in GlobalData.MECHA_SLOTS:
		_remove_frame_binding(slot)


## Removes a specific frame binding (e.g. after professional repair of one slot).
func remove_frame_binding(slot: String) -> void:
	_remove_frame_binding(slot)


## Updates frame binding flutter animation each frame.
## Bindings sway gently with movement and vibrate on impact.
## Called from mecha controller _physics_process.
func update_frame_bindings(delta: float, velocity: Vector3) -> void:
	if _binding_meshes.is_empty():
		return

	_binding_time += delta
	var speed := velocity.length()
	var flutter := clampf(speed / 12.0, 0.05, 0.8)  # Gentle even at rest

	for slot in _binding_meshes:
		var meshes: Array = _binding_meshes[slot]
		var bases: Array = _binding_base_rotations[slot]
		for i in meshes.size():
			var mi: MeshInstance3D = meshes[i]
			if not is_instance_valid(mi):
				continue
			var base_rot: Vector3 = bases[i]
			# Each ring gets a unique phase offset based on slot + index
			var phase := hash(slot) * 0.001 + float(i) * 1.2
			# Primary sway: slow Z oscillation (wrapping looseness)
			var sway_z := sin(_binding_time * 2.5 + phase) * 2.5 * flutter
			# Secondary breathe: subtle X rotation pulse
			var breathe_x := cos(_binding_time * 1.8 + phase * 0.7) * 1.5 * flutter
			# Micro-jitter: high-frequency vibrate when moving fast
			var jitter := sin(_binding_time * 18.0 + phase * 3.0) * 0.8 * clampf(speed / 20.0, 0.0, 1.0)
			mi.rotation_degrees = base_rot + Vector3(breathe_x + jitter, 0, sway_z)


# ---------------------------------------------------------------------------
# THERMAL CLOAK VISUAL (GDD §6.2)
# Physics-enabled cloth cape that flutters with movement.
# Attaches to the body section and flaps based on velocity.
# ---------------------------------------------------------------------------

var _cloak_visual: Node3D = null
var _cloak_meshes: Array[MeshInstance3D] = []
var _cloak_time: float = 0.0
var _cloak_was_active: bool = false

## Cloak cloth material — military green with slight transparency.
func _get_cloak_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cloth_wrap.gdshader")
	mat.set_shader_parameter("cloth_color", Color(0.32, 0.38, 0.28, 0.85))
	return mat


## Spawns the thermal cloak visual on the mecha's body.
func spawn_cloak_visual() -> void:
	if _cloak_visual != null and is_instance_valid(_cloak_visual):
		return
	var mecha = get_parent()
	if mecha == null:
		return
	var body_node = mecha.get_node_or_null("Body")
	if body_node == null:
		body_node = mecha

	_cloak_visual = Node3D.new()
	_cloak_visual.name = "ThermalCloak"
	_cloak_visual.scale = Vector3.ONE * WORLD_SCALE
	body_node.add_child(_cloak_visual)
	_cloak_visual.position = Vector3(0, 0.3, 0.15) * WORLD_SCALE  # Back of torso

	var mat := _get_cloak_material()
	_cloak_meshes.clear()

	# Main cape panel (large quad behind the back)
	var main_cape := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 1.0)
	main_cape.mesh = quad
	main_cape.material_override = mat
	main_cape.position = Vector3(0, -0.2, 0)
	main_cape.rotation_degrees.x = 15.0  # Slight backward lean
	_cloak_visual.add_child(main_cape)
	_cloak_meshes.append(main_cape)

	# Left shoulder drape
	var left_drape := MeshInstance3D.new()
	var lquad := QuadMesh.new()
	lquad.size = Vector2(0.35, 0.6)
	left_drape.mesh = lquad
	left_drape.material_override = mat
	left_drape.position = Vector3(-0.35, 0.1, 0.05)
	left_drape.rotation_degrees.x = 25.0
	left_drape.rotation_degrees.z = 10.0
	_cloak_visual.add_child(left_drape)
	_cloak_meshes.append(left_drape)

	# Right shoulder drape
	var right_drape := MeshInstance3D.new()
	var rquad := QuadMesh.new()
	rquad.size = Vector2(0.35, 0.6)
	right_drape.mesh = rquad
	right_drape.material_override = mat
	right_drape.position = Vector3(0.35, 0.1, 0.05)
	right_drape.rotation_degrees.x = 25.0
	right_drape.rotation_degrees.z = -10.0
	_cloak_visual.add_child(right_drape)
	_cloak_meshes.append(right_drape)

	# Lower trailing edge
	var trail := MeshInstance3D.new()
	var tquad := QuadMesh.new()
	tquad.size = Vector2(0.5, 0.4)
	trail.mesh = tquad
	trail.material_override = mat
	trail.position = Vector3(0, -0.6, 0.2)
	trail.rotation_degrees.x = 35.0
	_cloak_visual.add_child(trail)
	_cloak_meshes.append(trail)

	_cloak_visual.visible = false


## Removes the cloak visual.
func remove_cloak_visual() -> void:
	if _cloak_visual != null and is_instance_valid(_cloak_visual):
		_cloak_visual.queue_free()
		_cloak_visual = null
	_cloak_meshes.clear()


## Updates cloak visibility and flutter animation each frame.
## Called from the mecha controller's _process or _physics_process.
func update_cloak_visual(delta: float, velocity: Vector3) -> void:
	var should_show := false
	if GlobalData.thermal_cloak != null and GlobalData.thermal_cloak.is_cloak_active():
		should_show = true

	# Spawn/remove as needed
	if should_show and (_cloak_visual == null or not is_instance_valid(_cloak_visual)):
		spawn_cloak_visual()
	elif not should_show and _cloak_visual != null and is_instance_valid(_cloak_visual):
		remove_cloak_visual()
		return

	if _cloak_visual == null or not is_instance_valid(_cloak_visual):
		return

	_cloak_visual.visible = should_show
	if not should_show:
		return

	# Physics-based flutter animation
	_cloak_time += delta
	var speed := velocity.length()
	var flutter_intensity := clampf(speed / 15.0, 0.1, 1.0)  # More flutter at higher speed

	# Main cape: sway side to side + wave up/down
	if _cloak_meshes.size() > 0:
		var cape := _cloak_meshes[0]
		cape.rotation_degrees.z = sin(_cloak_time * 3.0) * 8.0 * flutter_intensity
		cape.rotation_degrees.x = 15.0 + cos(_cloak_time * 2.5) * 5.0 * flutter_intensity

	# Left drape: opposite phase
	if _cloak_meshes.size() > 1:
		var ld := _cloak_meshes[1]
		ld.rotation_degrees.z = 10.0 + sin(_cloak_time * 3.5 + 1.0) * 6.0 * flutter_intensity
		ld.rotation_degrees.x = 25.0 + cos(_cloak_time * 2.0) * 4.0 * flutter_intensity

	# Right drape: opposite phase
	if _cloak_meshes.size() > 2:
		var rd := _cloak_meshes[2]
		rd.rotation_degrees.z = -10.0 + sin(_cloak_time * 3.5 + 2.0) * 6.0 * flutter_intensity
		rd.rotation_degrees.x = 25.0 + cos(_cloak_time * 2.0 + 1.0) * 4.0 * flutter_intensity

	# Trail: strong wave at the bottom
	if _cloak_meshes.size() > 3:
		var tr := _cloak_meshes[3]
		tr.rotation_degrees.z = sin(_cloak_time * 4.0) * 12.0 * flutter_intensity
		tr.rotation_degrees.x = 35.0 + cos(_cloak_time * 3.0) * 8.0 * flutter_intensity
		tr.position.y = -0.6 + sin(_cloak_time * 2.0) * 0.05 * flutter_intensity


# Shoulder pauldron for arm armour that has none. Dimensions and placement match the
# tankmech arm (tools/build_tankmech_parts.py, build_arm), authored in mecha-local
# units; the INV_WORLD_SCALE holder makes them render at true size in the WORLD_SCALE container.
const PAULDRON_SIZE := Vector3(1.15, 1.20, 1.35)
const PAULDRON_SKIRT_SIZE := Vector3(0.72, 0.68, 0.86)

func _ensure_arm_pauldron(slot_name: String, armor_mesh: Node3D) -> void:
	if armor_mesh == null or armor_mesh.find_child("*pauldron*", true, false) != null:
		return
	var sign_x := -1.0 if slot_name == "arm_left" else 1.0
	var side := "L" if sign_x < 0.0 else "R"
	var pivot := FloatingPauldron.new()
	pivot.name = "PauldronPivot"
	armor_mesh.add_child(pivot)
	var holder := Node3D.new()
	holder.name = "Pauldron%s" % side
	holder.scale = Vector3.ONE * MechaScaleSystem.INV_LIMB_WORLD_SCALE
	pivot.add_child(holder)
	if get_parent() is Node3D:
		pivot.setup(get_parent() as Node3D)
	var mat := _get_shared_armor_mat(Color(0.28, 0.32, 0.38))
	var parts := [
		["pauldron_%s" % side, PAULDRON_SIZE, Vector3(sign_x * 0.50, 0.16, -0.05)],
		["pauldron_skirt_%s" % side, PAULDRON_SKIRT_SIZE, Vector3(sign_x * 0.78, -0.26, 0.0)],
	]
	for entry in parts:
		var mi := MeshInstance3D.new()
		mi.name = entry[0]
		var box := BoxMesh.new()
		box.size = entry[1]
		mi.mesh = box
		mi.position = entry[2]
		mi.material_override = mat
		holder.add_child(mi)


# Makes dark, highly metallic cockpit surfaces matte so they read without reflections.
# Works on per-surface duplicates so shared/authored materials are not mutated; skips the HUD.
func _matte_dark_metal_surfaces(root: Node, skip: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == skip or mi.mesh == null:
			continue
		var surfaces := mi.mesh.get_surface_count()
		for i in range(surfaces):
			var mat := mi.get_active_material(i)
			if not (mat is StandardMaterial3D):
				continue
			var sm := mat as StandardMaterial3D
			var c := sm.albedo_color
			if sm.metallic >= 0.5 and (c.r + c.g + c.b) / 3.0 < 0.5:
				var dup := sm.duplicate() as StandardMaterial3D
				dup.metallic = 0.3
				dup.roughness = 0.6
				mi.set_surface_override_material(i, dup)
