extends Node
## FRAME SHAPES VERIFY — every frame model stands on the one shared joint layout (ADR 0007, numbers of ADR 0008)
## and differs only in shape and thickness (docs/superpowers/specs/2026-12-11-frame-shapes-design.md).
## MODELS lists the catalog models that have their own frame models; each new model adds a row.
##  a. For every catalog model (all five suffixes), the composed rest puts each joint at the layout height.
##  b. A mech wearing a row's frames draws its model in every section: the body only the model's parts (no
##     procedural chassis), each arm and leg its model pieces, the leg unit its pelvis. The head draws no frame
##     (the camera is built into the body).
##  c. Triangle budgets: body 4000, arm one side (hand excluded) 2000, leg one side 2500, leg unit 1500.
##     The Standard frame carries its machinery (tools/frames/standard_details.py): BUDGET_DETAILED.
##  d. Thickness: mid-upper-arm and mid-thigh width (x spread where the mesh crosses the plane at the segment's
##     mid-length) divided by the row's thickness factor lie within 15% of the median over all rows; widths rise
##     along the ladder (equal factors: within 10%). The plane, not a band around it: the Standard shoulder ball
##     reaches 48% down its upper arm, and a 0.05 band caught it.
##  e. The body model carries CockpitTub, SlidingCarriage and the four body sockets. A body that opens at the rear
##     (spec 4.7) carries a real hatch: SlidingCarriage holds the door mesh (hatch_door), and a CockpitSeat holds the
##     seat frame. A hatch without meshes fails (controller ruling 13: the hatch clearance and hatch-armour checks
##     must measure something).
##  f. Kneel: powered down, the lowest leg mesh point is within 0.12 m of the floor.
##  g. Mixed: each row's upper arm, hung on each model body (its own included), keeps its inner edge outside
##     the body's half-width at shoulder height (0.05 m tolerance; MIXED_KNOWN lists the one pair allowed more).
##     Arm models are in limb container units (LIMB_WORLD_SCALE), body models in body units (WORLD_SCALE).
##     ShoulderSpan.MOUNT_END names, for each body model's frame type, where its shoulder mount ends (0.005 m).
##  h. Cockpit fit (spec 4.3, 4.7), on the mech with a seated pilot (Body/FrameMesh space, container units): the
##     cockpit tub box's eight corners lie inside the cage's (CockpitTub's) bounds and outside its members (only
##     watertight parts have an inside: the Standard cockpit is walled by open sheets, _watertight); the hatch,
##     sampled along its travel, crosses nothing of the rest of the frame; closed, the seated pilot mannequin crosses
##     nothing (cage, hatch, seat); with the hatch open, the seat carrying the pilot, sampled along its travel,
##     crosses neither the rest of the frame nor the open hatch.
##  i. Thigh swing: standing, across a run loop, through a punch and kneeling, no body-model vertex lies inside a
##     thigh piece (ray parity against the posed thigh mesh, in mech space).
##  j. Armour fit: with a body armour on, the armour's outermost surface lies past the body model's outermost
##     surface on the front (-Z), back (+Z), left (-X) and right (+X), by at least ARMOUR_MARGIN (Body-local
##     metres, mesh vertices, both hatches closed). The shoulder hardware that runs out to the arms (slid-out axles,
##     the Standard body's shoulder_bridge) is not the cockpit the armour wraps.
##  k. Hands: each model arm's hand draws with plain PBR materials (the master shader draws nothing while its PS2 snap
##     is off), and every finger's root reaches into the palm. A model that carries its own hand (Standard: hand_L /
##     hand_R, tools/frames/standard_hand.py) is checked on it, its four fingers and thumb; the others on the
##     procedural ManipulatorHand.
##  l. Hatch armour: with a body armour on, armour rides the rear hatch (ArmorMesh/SlidingCarriage holds meshes),
##     none of it in front of the body origin; over three open/close cycles every rider moves exactly with the hatch
##     door, the rest of the armour stays put, and closing returns everything (Body-local metres, 0.001).

## [label, frame suffix (body and arms), leg suffix]
const MODELS := [
	["Standard", "01", "01"],
	["Heavy", "04", "04"],
	["Medium", "03", "03"],
]
const SUFFIXES := ["01", "02", "03", "04", "vagrant"]
## The shared joint layout (mecha-local metres): pivot heights, and limb joints below their parent.
const LAYOUT_Y := {
	"Body": 5.091,
	"ArmLeft": 5.511, "ArmRight": 5.511,
	"ArmLeft/ForearmLeft": -1.25, "ArmRight/ForearmRight": -1.25,
	"LegLeft": 3.751, "LegRight": 3.751,
	"LegLeft/ShinLeft": -1.675, "LegRight/ShinRight": -1.675,
	"LegLeft/ShinLeft/FootLeft": -1.6135, "LegRight/ShinRight/FootRight": -1.6135,
}
const BUDGET := {"body": 4000, "arm": 2000, "leg": 2500, "leg_unit": 1500}
const BUDGET_DETAILED := {"body": 6000, "arm": 5000, "leg": 5500, "leg_unit": 1500}
const ELBOW_DROP_C := 1.25 / MechaScaleSystem.LIMB_WORLD_SCALE
const KNEE_DROP_C := 1.675 / MechaScaleSystem.LIMB_WORLD_SCALE
const BAND_C := 0.0  # half-height of the mid-segment slice, container units: the plane alone (d)
const SHOULDER_BAND := 0.10  # half-height of the shoulder slice, metres
## The body model's parts in Body/FrameMesh: FrontCowl is the closed chest plate of a front-opening model, CockpitSeat
## carries the pilot (spec 4.7).
const BODY_PIECES := ["CockpitTub", "SlidingCarriage", "CockpitSeat", "FrontCowl", "WaistCore"]
const ARMOUR_MARGIN := 0.015  # metres, half of ArmorFrameFit.CLEARANCE
const ArmorFrameFitScript := preload("res://scripts/mecha/armor_frame_fit.gd")
const PartMeshManagerScript := preload("res://scripts/mecha/part_mesh_manager.gd")
## The cockpit tub box frame_models_verify seats (Body-local metres, min and max corners).
const TUB_BOX_M := [Vector3(-0.402, -0.56, -0.805), Vector3(0.402, 0.56, 0.75)]
const SLIDE_STEPS := 8
## Skewed rays for the inside test (axis rays graze the faces of axis-aligned beams).
const RAY_DIRS := [Vector3(1.0, 0.013, 0.007), Vector3(0.011, 1.0, 0.017), Vector3(0.009, 0.015, 1.0)]
const MechaActionAnimatorScript := preload("res://scripts/mecha/mecha_action_animator.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("FRAME_SHAPES OK: " + name)
	else:
		_fails += 1
		printerr("FRAME_SHAPES FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_layout_heights()
	var widths := {}
	for row in MODELS:
		_test_model_files(row)
		widths[row[0]] = _limb_widths(row)
	_test_thickness(widths)
	_test_mixed_shoulders()
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	add_child(ground)
	for row in MODELS:
		await _test_mech(row)
	print("FRAME_SHAPES SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _budget(label: String) -> Dictionary:
	return BUDGET_DETAILED if label == "Standard" else BUDGET


# --- catalog helpers -----------------------------------------------------------------------------------------

func _entry(slot: String, suffix: String) -> Dictionary:
	return GlobalData.get_frame_catalog_entry("frame_%s_%s" % [slot, suffix])


func _type(slot: String, suffix: String) -> String:
	return String(_entry(slot, suffix).get("type", ""))


func _paths(row: Array) -> Dictionary:
	var leg_type := _type("leg_left", String(row[2]))
	return {
		"body": String(_entry("body", String(row[1])).get("model_path", "")),
		"arm_left": String(_entry("arm_left", String(row[1])).get("model_path", "")),
		"arm_right": String(_entry("arm_right", String(row[1])).get("model_path", "")),
		"legs": String(_entry("leg_left", String(row[2])).get("model_path", "")),
		"leg_unit": FrameVariantData.leg_unit_model_for([leg_type, leg_type]),
	}


func _instance(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


## Transform from `node` to `root` (the instance root), following parents.
func _xform_to(root: Node, node: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Vertices (in the root's space) of the meshes whose names pass `keep`.
func _points(root: Node3D, keep: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not keep.call(String(mi.name)):
			continue
		var xf := _xform_to(root, mi)
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(xf * (v as Vector3))
	return out


## Triangles of the meshes in `node`'s subtree (the node included), 0 for null.
func _mesh_tris(node: Node) -> int:
	if node == null:
		return 0
	var n_tris := 0
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m in meshes:
		if (m as MeshInstance3D).mesh != null:
			n_tris += (m as MeshInstance3D).mesh.get_faces().size() / 3
	return n_tris


func _tris(root: Node3D, keep: Callable) -> int:
	var n_tris := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not keep.call(String(mi.name)):
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			n_tris += (idx as PackedInt32Array).size() / 3 if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n_tris


## Width (max x - min x) of the named mesh at height `y`: its vertices within `band` of `y`, plus where its
## triangle edges cross the plane at `y` (a lofted member may have no vertex ring near its mid-length).
func _spread_at(root: Node3D, mesh_name: String, y: float, band: float) -> float:
	var lo := INF
	var hi := -INF
	for n in root.find_children(mesh_name, "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _xform_to(root, mi)
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var tri := [xf * faces[i], xf * faces[i + 1], xf * faces[i + 2]]
			for k in 3:
				var a: Vector3 = tri[k]
				var b: Vector3 = tri[(k + 1) % 3]
				var xs := []
				if absf(a.y - y) <= band:
					xs.append(a.x)
				if (a.y - y) * (b.y - y) < 0.0:
					xs.append(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
				for x in xs:
					lo = minf(lo, float(x))
					hi = maxf(hi, float(x))
	return hi - lo if hi >= lo else 0.0


# --- a. layout ---------------------------------------------------------------------------------------------

func _test_layout_heights() -> void:
	for s in SUFFIXES:
		var sf := FrameVariantData.sockets_for_frames(_type("body", s), [_type("leg_left", s), _type("leg_right", s)],
			_type("arm_left", s), _type("arm_right", s))
		var rest := MechSocketLayout.compose_rest(sf["body"], sf["legs"], sf["limb"])
		var worst := 0.0
		var worst_key := ""
		for k in LAYOUT_Y:
			var d := absf((rest.get(k, Vector3(0, 99, 0)) as Vector3).y - float(LAYOUT_Y[k]))
			if d > worst:
				worst = d
				worst_key = k
		_check(worst < 0.001, "_%s (%s legs): every joint at the layout height (worst %s %.4f)" % [s, _type("leg_left", s), worst_key, worst])


# --- c, e. model files -------------------------------------------------------------------------------------

func _test_model_files(row: Array) -> void:
	var label := String(row[0])
	var paths := _paths(row)
	var body := _instance(String(paths["body"]))
	_check(body != null, "%s: body model loads (%s)" % [label, paths["body"]])
	if body != null:
		var names := {}
		for n in body.find_children("*", "", true, false):
			names[String(n.name)] = true
		var missing := []
		for want in ["CockpitTub", "SlidingCarriage"] + MechSocketLayout.BODY_REQUIRED:
			if not names.has(want):
				missing.append(want)
		_check(missing.is_empty(), "%s: body has CockpitTub, SlidingCarriage and the body sockets (missing %s)" % [label, str(missing)])
		var hatch := body.find_child("SlidingCarriage", true, false)
		var door := body.find_child(PartMeshManagerScript.HATCH_DOOR_NODE, true, false)
		_check(hatch != null and door != null and hatch.is_ancestor_of(door) and _mesh_tris(door) > 0,
			"%s: the hatch carries its door (SlidingCarriage/%s, %d triangles)" % [label, PartMeshManagerScript.HATCH_DOOR_NODE, _mesh_tris(door)])
		var seat := body.find_child("CockpitSeat", true, false)
		_check(seat != null and _mesh_tris(seat) > 0, "%s: the body carries a CockpitSeat with its seat frame (%d triangles)" % [label, _mesh_tris(seat)])
		var t := _tris(body, func(_n: String) -> bool: return true)
		_check(t <= int(_budget(label)["body"]), "%s: body %d triangles (budget %d)" % [label, t, _budget(label)["body"]])
		body.free()
	for side in ["arm_left", "arm_right"]:
		var arm := _instance(String(paths[side]))
		_check(arm != null, "%s: %s model loads" % [label, side])
		if arm != null:
			var t := _tris(arm, func(n: String) -> bool: return not n.to_lower().contains("hand"))
			_check(t > 0 and t <= int(_budget(label)["arm"]), "%s: %s %d triangles (budget %d)" % [label, side, t, _budget(label)["arm"]])
			arm.free()
	var legs := _instance(String(paths["legs"]))
	_check(legs != null, "%s: legs model loads (%s)" % [label, paths["legs"]])
	if legs != null:
		for suffix in ["_l", "_r"]:
			var t := _tris(legs, func(n: String) -> bool: return n.to_lower().ends_with(suffix))
			_check(t > 0 and t <= int(_budget(label)["leg"]), "%s: leg%s %d triangles (budget %d)" % [label, suffix, t, _budget(label)["leg"]])
		legs.free()
	var unit := _instance(String(paths["leg_unit"]))
	_check(unit != null, "%s: leg unit model loads (%s)" % [label, paths["leg_unit"]])
	if unit != null:
		var t := _tris(unit, func(_n: String) -> bool: return true)
		_check(t > 0 and t <= int(_budget(label)["leg_unit"]), "%s: leg unit %d triangles (budget %d)" % [label, t, _budget(label)["leg_unit"]])
		unit.free()


# --- d. thickness ------------------------------------------------------------------------------------------

## {"arm": mid-upper-arm width, "thigh": mid-thigh width, "k": thickness factor} in container units.
func _limb_widths(row: Array) -> Dictionary:
	var paths := _paths(row)
	var out := {"arm": 0.0, "thigh": 0.0, "k": FrameVariantData.thickness_for_frame_type(_type("body", String(row[1])))}
	var arm := _instance(String(paths["arm_left"]))
	if arm != null:
		out["arm"] = _spread_at(arm, "arm_upper_L", -ELBOW_DROP_C * 0.5, BAND_C)
		arm.free()
	var legs := _instance(String(paths["legs"]))
	if legs != null:
		out["thigh"] = _spread_at(legs, "leg_thigh_L", -KNEE_DROP_C * 0.5, BAND_C)
		legs.free()
	print("FRAME_SHAPES %s: thickness %.2f, mid upper arm %.4f, mid thigh %.4f (container units)" % [row[0], out["k"], out["arm"], out["thigh"]])
	return out


func _test_thickness(widths: Dictionary) -> void:
	for part in ["arm", "thigh"]:
		var ratios := []
		for label in widths:
			_check(float(widths[label][part]) > 0.0, "%s: mid %s width measured" % [label, part])
			ratios.append(float(widths[label][part]) / float(widths[label]["k"]))
		ratios.sort()
		var median: float = ratios[ratios.size() / 2] if ratios.size() % 2 == 1 else 0.5 * (ratios[ratios.size() / 2 - 1] + ratios[ratios.size() / 2])
		for label in widths:
			var r := float(widths[label][part]) / float(widths[label]["k"])
			_check(absf(r - median) <= 0.15 * median, "%s: mid %s width / thickness %.4f within 15%% of the median %.4f" % [label, part, r, median])
		for a in widths:
			for b in widths:
				var ka := float(widths[a]["k"])
				var kb := float(widths[b]["k"])
				var wa := float(widths[a][part])
				var wb := float(widths[b][part])
				if ka < kb:
					_check(wa < wb, "ladder: %s %s (%.4f, x%.2f) thinner than %s (%.4f, x%.2f)" % [a, part, wa, ka, b, wb, kb])
				elif ka == kb and a < b:
					_check(absf(wa - wb) <= 0.10 * maxf(wa, wb), "ladder: %s and %s %s within 10%% (%.4f, %.4f)" % [a, b, part, wa, wb])


# --- g. mixed shoulders ------------------------------------------------------------------------------------

## Known overlap, metres: each arm's shoulder drum is built to meet its own body's shoulder mount (Medium 1.126 m,
## Heavy 1.210 m on the shared 1.55 span), so a Medium arm on a bare Heavy body reaches 0.084 m into the Heavy
## shoulder bearing. Open item of the frame shapes integration (one shoulder mount end for every body, or a drum
## per body). Pinned so it cannot grow. Armour that pushes the shoulders out (ShoulderSpan) clears it.
const MIXED_KNOWN := {"Medium arm on the Heavy body": 0.09}


func _test_mixed_shoulders() -> void:
	var s := MechaScaleSystem.WORLD_SCALE  # body models
	var limb := MechaScaleSystem.LIMB_WORLD_SCALE  # arm models (ADR 0008)
	for body_row in MODELS:
		var body_path := String(_paths(body_row)["body"])
		var sockets := FrameVariantData.sockets_from_model(body_path, MechSocketLayout.BODY_REQUIRED)
		var body := _instance(body_path)
		if body == null or sockets.is_empty():
			_check(false, "%s: body model and its sockets load" % body_row[0])
			if body != null:
				body.free()
			continue
		var shoulder: Vector3 = sockets[MechSocketLayout.SHOULDER_R]
		var half := 0.0
		for p in _points(body, func(_n: String) -> bool: return true):
			if absf(p.y * s - shoulder.y) <= SHOULDER_BAND:
				half = maxf(half, absf(p.x * s))
		body.free()
		var body_type := _type("body", String(body_row[1]))
		var mount := float(ShoulderSpan.MOUNT_END.get(body_type, -1.0))
		_check(absf(mount - half) <= 0.005, "%s body: ShoulderSpan.MOUNT_END[\"%s\"] %.3f m is where its shoulder mount ends (%.3f m)"
			% [body_row[0], body_type, mount, half])
		for arm_row in MODELS:
			var paths := _paths(arm_row)
			# The arms hang at the body's default span (ShoulderSpan, ADR 0008), with no armour push.
			var span := ShoulderSpan.default_span(body_type, shoulder)
			for side in ["L", "R"]:
				var arm := _instance(String(paths["arm_left" if side == "L" else "arm_right"]))
				if arm == null:
					continue
				var inner := INF
				for p in _points(arm, func(n: String) -> bool: return n == "arm_upper_" + side):
					# Left arm: inboard is +x local; right arm: -x local.
					var x_mech := span + (-p.x if side == "L" else p.x) * limb
					inner = minf(inner, x_mech)
				arm.free()
				var pair := "%s arm on the %s body" % [arm_row[0], body_row[0]]
				var allowed := float(MIXED_KNOWN.get(pair, 0.05))
				_check(inner >= half - allowed, "%s upper arm %s on the %s body: inner edge %.3f m, body half-width at the shoulders %.3f m%s"
					% [arm_row[0], side, body_row[0], inner, half, " (known overlap, at most %.2f)" % allowed if MIXED_KNOWN.has(pair) else ""])


# --- b, f. a mech wearing the row ----------------------------------------------------------------------------

func _test_mech(row: Array) -> void:
	var label := String(row[0])
	var paths := _paths(row)
	var mecha: CharacterBody3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var id := "frame_leg_left_%s" % row[2] if slot == "leg" else "frame_%s_%s" % [slot, row[1]]
		var entry := GlobalData.get_frame_catalog_entry(id)
		loadout[slot] = {"frame": entry.duplicate() if not entry.is_empty() else null, "armor": null}
	mecha.get_node("PartMeshManager").call("refresh_from_loadout", loadout)
	var wm := mecha.get_node_or_null("WeaponManager")
	if wm != null:
		wm.set("left_hand", null)
		wm.set("right_hand", null)
	for i in 60:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame

	# Body: only the model's parts.
	var body_fm := mecha.get_node("Body/FrameMesh")
	var stray := []
	for n in body_fm.find_children("*", "MeshInstance3D", true, false):
		var top: Node = n
		while top.get_parent() != body_fm:
			top = top.get_parent()
		if not BODY_PIECES.has(String(top.name)):
			stray.append(String(n.name))
	var tub := body_fm.get_node_or_null("CockpitTub")
	_check(tub != null and _model_meshes(tub, String(paths["body"])) > 0, "%s: the body draws its model's cockpit shell" % label)
	_check(stray.is_empty(), "%s: the body draws no procedural chassis (%d stray meshes, e.g. %s)" % [label, stray.size(), str(stray.slice(0, 3))])
	# Head: the camera is part of the body, so no head frame is drawn.
	var head_meshes := 0
	for n in mecha.get_node("Head").find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).is_visible_in_tree() and String(n.get_parent().name) == "FrameMesh":
			head_meshes += 1
	_check(head_meshes == 0, "%s: the head draws no frame mesh (%d)" % [label, head_meshes])
	# Limbs: each container holds pieces of its model.
	var holders := {
		"ArmLeft/FrameMesh": paths["arm_left"], "ArmLeft/ForearmLeft/FrameMesh": paths["arm_left"],
		"ArmRight/FrameMesh": paths["arm_right"], "ArmRight/ForearmRight/FrameMesh": paths["arm_right"],
		"LegLeft/FrameMesh": paths["legs"], "LegLeft/ShinLeft/FrameMesh": paths["legs"], "LegLeft/ShinLeft/FootLeft/FrameMesh": paths["legs"],
		"LegRight/FrameMesh": paths["legs"], "LegRight/ShinRight/FrameMesh": paths["legs"], "LegRight/ShinRight/FootRight/FrameMesh": paths["legs"],
	}
	for h in holders:
		var holder := mecha.get_node_or_null(String(h))
		_check(holder != null and _model_meshes(holder, String(holders[h])) > 0, "%s: %s draws its model piece" % [label, h])
	var unit := mecha.get_node_or_null("LegUnit/LegUnitModel")
	_check(unit != null and unit.find_children("*", "MeshInstance3D", true, false).size() > 0, "%s: the leg unit model is mounted" % label)
	_check_hands(mecha, label)

	# i. Thigh swing against the body, with a pilot aboard (hatch closed): standing, a run loop, a punch.
	var pmm: Node = mecha.get_node("PartMeshManager")
	pmm.call("set_cockpit_open", false, false)
	var worst := {"count": 0, "where": "none"}
	_thigh_sample(mecha, "standing", worst)
	for i in 64:
		mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)
		await get_tree().physics_frame
		if i >= 16 and i % 3 == 0:
			_thigh_sample(mecha, "run frame %d" % i, worst)
	for i in 60:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
	MechaActionAnimatorScript.use_retargeted_attack = true
	mecha.get_node("MechaAnimation").get("action_animator").call("play_action", "Mech_Attack1_L", 1.0, 0.06, 0.14)
	for i in 36:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
		if i % 2 == 0:
			_thigh_sample(mecha, "punch frame %d" % i, worst)
	for i in 60:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame

	# h. The cockpit seats the tub and the pilot; the hatch and the seat slide out clear.
	_check_cockpit(mecha, label, String(paths["body"]))

	# j. Armour fit: the same frames with a body armour on.
	var armoured := loadout.duplicate(true)
	var body_armour := GlobalData.get_armor_catalog_entry("line_body").duplicate()
	body_armour["equipped"] = true
	armoured["body"]["armor"] = body_armour
	pmm.call("refresh_from_loadout", armoured)
	pmm.call("set_cockpit_open", false, false)
	for i in 10:
		mecha.set_drive_commands(Vector3.ZERO, Vector3.ZERO)
		await get_tree().physics_frame
	_check_armour_fit(mecha, label)
	_check_hatch_armour(mecha, label, String(paths["body"]))

	# f. Kneel when powered down (the hatch opens for boarding); i. the thighs clear the body there too.
	mecha.call("power_down")
	for i in 120:
		await get_tree().physics_frame
	_thigh_sample(mecha, "kneeling", worst)
	_check(int(worst["count"]) == 0, "%s: no body vertex inside a thigh standing, running, punching or kneeling (%d inside, worst at %s)"
		% [label, int(worst["count"]), worst["where"]])
	var low := INF
	for r in ["LegLeft", "LegRight"]:
		for m in mecha.get_node(String(r)).find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			for p in _points_world(mi):
				low = minf(low, p.y)
	_check(absf(low) <= 0.12, "%s: kneeling, the lowest leg point is %.3f m from the floor" % [label, low])
	mecha.queue_free()
	await get_tree().process_frame


## k. The model arms' hands: plain PBR materials, finger roots inside the palm (hand space).
func _check_hands(mecha: Node3D, label: String) -> void:
	for side in ["ArmLeft/ForearmLeft", "ArmRight/ForearmRight"]:
		var own := FrameHandPose.find_hand(mecha.get_node_or_null(side))
		if own != null:
			_check_model_hand(own, label, side)
			continue
		var hand := mecha.get_node_or_null(side + "/FrameMesh/ManipulatorHand") as Node3D
		_check(hand != null, "%s: %s carries the manipulator hand" % [label, side])
		if hand == null:
			continue
		var plain := true
		for m in hand.find_children("*", "MeshInstance3D", true, false):
			if not ((m as MeshInstance3D).material_override is BaseMaterial3D):
				plain = false
		_check(plain, "%s: %s hand draws with plain PBR materials" % [label, side])
		var palm := hand.get_node("HandPalm") as MeshInstance3D
		var pb := ArmorFrameFitScript.xform_aabb(palm.get_aabb(), palm.transform)
		var roots := 0
		for i in range(1, 5):
			var f := hand.get_node_or_null("HandFinger%d" % i) as MeshInstance3D
			if f == null:
				continue
			var fb := ArmorFrameFitScript.xform_aabb(f.get_aabb(), f.transform)
			if fb.end.y >= pb.position.y and fb.position.x >= pb.position.x - 0.001 and fb.end.x <= pb.end.x + 0.001:
				roots += 1
		_check(roots == 4, "%s: %s: all four finger roots reach into the palm (%d)" % [label, side, roots])


## k on a model's own hand (hand_L / hand_R): the palm is the hand node's mesh, each finger's root its first joint.
func _check_model_hand(hand: Node3D, label: String, side: String) -> void:
	var plain := true
	var meshes: Array = hand.find_children("*", "MeshInstance3D", true, false)
	meshes.append(hand)
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for k in mi.mesh.get_surface_count():
			plain = plain and mi.get_active_material(k) is BaseMaterial3D
	_check(plain, "%s: %s model hand draws with plain PBR materials" % [label, side])
	var palm := hand as MeshInstance3D
	var pb := palm.get_aabb() if palm != null and palm.mesh != null else AABB()
	var roots := 0
	for f in FrameHandPose.FINGERS:
		var j := FrameHandPose.joint(hand, f, 1) as MeshInstance3D
		if j == null or j.mesh == null:
			continue
		var fb := ArmorFrameFitScript.xform_aabb(j.get_aabb(), j.transform)
		if fb.end.y >= pb.position.y and fb.position.x >= pb.position.x - 0.001 and fb.end.x <= pb.end.x + 0.001:
			roots += 1
	_check(roots == 5, "%s: %s: all four finger roots and the thumb's reach into the model palm (%d)" % [label, side, roots])


## i. Counts body-model vertices inside either thigh piece (mech space) and keeps the worst sample.
func _thigh_sample(mecha: Node3D, where: String, worst: Dictionary) -> void:
	var inv := mecha.global_transform.affine_inverse()
	var body_pts := PackedVector3Array()
	var body_names := PackedStringArray()
	for n in mecha.get_node("Body/FrameMesh").find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var xf: Transform3D = inv * mi.global_transform
		for v in mi.mesh.get_faces():
			body_pts.append(xf * v)
			body_names.append(String(mi.name))
	var count := 0
	var hit_names := {}
	for side in ["LegLeft/FrameMesh", "LegRight/FrameMesh"]:
		for n in mecha.get_node(side).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var xf: Transform3D = inv * mi.global_transform
			var faces := mi.mesh.get_faces()
			var tris := PackedVector3Array()
			tris.resize(faces.size())
			var box := AABB(xf * faces[0], Vector3.ZERO)
			for i in faces.size():
				tris[i] = xf * faces[i]
				box = box.expand(tris[i])
			for j in body_pts.size():
				if box.has_point(body_pts[j]) and _inside_mesh(tris, body_pts[j]):
					count += 1
					hit_names[body_names[j] + " in " + String(mi.name)] = true
					if count == 1:
						var bl: Vector3 = (mecha.get_node("Body") as Node3D).global_transform.affine_inverse() * (mecha.global_transform * body_pts[j])
						print("FRAME_SHAPES first hit at %s (mech space), %s body-local container" % [str(body_pts[j]), str(bl / MechaScaleSystem.WORLD_SCALE)])
	if count > 0:
		print("FRAME_SHAPES thigh sample %s: %d body vertices inside (%s)" % [where, count, ", ".join(PackedStringArray(hit_names.keys()))])
	if count > int(worst["count"]):
		worst["count"] = count
		worst["where"] = where


## Inside a closed mesh: odd crossings along at least two of three axis rays.
func _inside_mesh(tris: PackedVector3Array, p: Vector3) -> bool:
	var odd := 0
	for d in [Vector3.UP, Vector3.RIGHT, Vector3.BACK]:
		var hits := 0
		var i := 0
		while i + 2 < tris.size():
			if _ray_tri(p, d, tris[i], tris[i + 1], tris[i + 2]):
				hits += 1
			i += 3
		if hits % 2 == 1:
			odd += 1
	return odd >= 2


func _ray_tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var e1 := b - a
	var e2 := c - a
	var h := d.cross(e2)
	var det := e1.dot(h)
	if absf(det) < 1e-9:
		return false
	var f := 1.0 / det
	var s := o - a
	var u := f * s.dot(h)
	if u < 0.0 or u > 1.0:
		return false
	var q := s.cross(e1)
	var v := f * d.dot(q)
	if v < 0.0 or u + v > 1.0:
		return false
	return f * e2.dot(q) > 1e-6


## j. Outermost armour vs outermost body-model point along front, back, left and right (Body-local metres).
func _check_armour_fit(mecha: Node3D, label: String) -> void:
	var body := mecha.get_node("Body") as Node3D
	var inv := body.global_transform.affine_inverse()
	var dirs := {"front": Vector3(0, 0, -1), "back": Vector3(0, 0, 1), "left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0)}
	var reach := {}
	for part in ["FrameMesh", "ArmorMesh"]:
		var r := {"front": -INF, "back": -INF, "left": -INF, "right": -INF}
		for n in body.get_node(part).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			# The shoulder axles (ShoulderSpan) and a body model's shoulder bridges run out past the armour to the arms;
			# they are joint hardware, not the cockpit the armour wraps.
			if not mi.is_visible_in_tree() or mi.mesh == null or String(mi.name).begins_with("axle_") \
					or String(mi.name).begins_with(PartMeshManagerScript.SHOULDER_BRIDGE_NODE):
				continue
			var xf: Transform3D = inv * mi.global_transform
			for v in mi.mesh.get_faces():
				var p: Vector3 = xf * v
				for k in dirs:
					r[k] = maxf(float(r[k]), p.dot(dirs[k]))
		reach[part] = r
	for k in dirs:
		var fr := float(reach["FrameMesh"][k])
		var ar := float(reach["ArmorMesh"][k])
		_check(ar >= fr + ARMOUR_MARGIN, "%s: body armour reaches past the body model on the %s (armour %.3f, model %.3f m)" % [label, k, ar, fr])


## h. Cockpit fit, in Body/FrameMesh space (container units), with the pilot seated and the cockpit closed.
func _check_cockpit(mecha: Node3D, label: String, body_path: String) -> void:
	var pmm: Node = mecha.get_node("PartMeshManager")
	pmm.call("set_cockpit_pilot_seated", true)
	pmm.call("set_cockpit_open", false, false)
	var fm := mecha.get_node("Body/FrameMesh") as Node3D
	var tub := fm.get_node_or_null("CockpitTub") as Node3D
	var hatch := fm.get_node_or_null("SlidingCarriage") as Node3D
	var seat := fm.get_node_or_null("CockpitSeat") as Node3D
	var pilot := fm.find_child("CockpitPilot", true, false) as Node3D
	_check(tub != null and hatch != null and seat != null and pilot != null and seat.is_ancestor_of(pilot),
		"%s: the cockpit has its cage, hatch, seat and the seated pilot" % label)
	if tub == null or hatch == null or seat == null or pilot == null:
		return
	var hatch_travel := FrameVariantData.hatch_travel_for_model(body_path, PartMeshManagerScript.HATCH_OPEN_POS)
	var seat_travel := FrameVariantData.seat_travel_for_model(body_path, PartMeshManagerScript.SEAT_OPEN_POS)
	var cage := _soup(fm, [tub], [])
	var rest := _soup(fm, [fm], [hatch, seat])
	var seat_frame := _soup(fm, [seat], [pilot])
	_check(_soup(fm, [hatch], []).size() > 0 and seat_frame.size() > 0, "%s: the hatch and the seat the cockpit opens have geometry" % label)
	if _soup(fm, [hatch], []).is_empty() or seat_frame.is_empty():
		return
	# h1. The tub box in the cage.
	var box := _soup_box(cage)
	var lo: Vector3 = TUB_BOX_M[0] / MechaScaleSystem.WORLD_SCALE
	var hi: Vector3 = TUB_BOX_M[1] / MechaScaleSystem.WORLD_SCALE
	var outside := []
	var buried := []
	for x in [lo.x, hi.x]:
		for y in [lo.y, hi.y]:
			for z in [lo.z, hi.z]:
				var c := Vector3(x, y, z)
				if not box.has_point(c):
					outside.append(c)
				elif _inside_skewed(_watertight(cage), c):
					buried.append(c)
	_check(outside.is_empty() and buried.is_empty(),
		"%s: the tub's eight corners lie in the cage (%d outside its bounds, %d inside a member)" % [label, outside.size(), buried.size()])
	# h2. The hatch slides clear of the rest of the frame.
	var worst_hatch := 0
	for i in SLIDE_STEPS + 1:
		pmm.call("_pose_hatch", float(i) / SLIDE_STEPS)
		var moved := _soup(fm, [hatch], [])
		worst_hatch = maxi(worst_hatch, _clash(moved, rest, PackedVector3Array([moved[0]])))
	_check(worst_hatch == 0, "%s: the hatch slides %s back clear of the frame (worst %d crossings)" % [label, str(hatch_travel), worst_hatch])
	# h3. The seated pilot, closed, and the seat with the pilot along its slide (hatch open).
	pmm.call("set_cockpit_open", false, false)
	var pilot_soup := _soup(fm, [pilot], [])
	var probes := _part_centres(fm, pilot)
	var closed_hits := _clash(pilot_soup, cage, probes) + _clash(pilot_soup, _soup(fm, [hatch], []), probes) \
		+ _clash(pilot_soup, _soup(fm, [seat], [pilot]), probes) + _clash(pilot_soup, rest, probes)
	_check(closed_hits == 0, "%s: closed, the seated pilot touches no frame member, the hatch or the seat (%d)" % [label, closed_hits])
	pmm.call("_pose_hatch", 1.0)
	var open_hatch := _soup(fm, [hatch], [])
	var worst_seat := 0
	for i in SLIDE_STEPS + 1:
		pmm.call("_pose_seat", float(i) / SLIDE_STEPS)
		var moving := _soup(fm, [seat], [])
		var centres := _part_centres(fm, pilot)
		centres.append(_soup(fm, [seat], [pilot])[0])
		worst_seat = maxi(worst_seat, _clash(moving, rest, centres) + _clash(moving, open_hatch, centres))
	_check(worst_seat == 0, "%s: the seat with the pilot slides %s back clear of the frame and the open hatch (worst %d)"
		% [label, str(seat_travel), worst_seat])
	pmm.call("set_cockpit_open", false, false)


## l. Armour over the rear hatch rides it, exactly with the door; the rest of the armour stays (Body-local metres).
func _check_hatch_armour(mecha: Node3D, label: String, body_path: String) -> void:
	var pmm: Node = mecha.get_node("PartMeshManager")
	pmm.call("set_cockpit_open", false, false)
	var body := mecha.get_node("Body") as Node3D
	var armour := body.get_node("ArmorMesh") as Node3D
	var carriage := armour.get_node_or_null("SlidingCarriage") as Node3D
	var door := body.get_node("FrameMesh").find_child(PartMeshManagerScript.HATCH_DOOR_NODE, true, false) as Node3D
	var riders: Array = carriage.find_children("*", "MeshInstance3D", true, false) if carriage != null else []
	_check(riders.size() > 0 and door != null, "%s: armour rides the rear hatch (%d meshes on ArmorMesh/SlidingCarriage)" % [label, riders.size()])
	if riders.is_empty() or door == null:
		return
	var front := 0
	for m in riders:
		var c: Vector3 = armour.global_transform.affine_inverse() * ((m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb().get_center())
		if c.z < 0.0:
			front += 1
	_check(front == 0, "%s: no armour in front of the body origin rides the hatch (%d)" % [label, front])
	var fixed := []
	for m in armour.find_children("*", "MeshInstance3D", true, false):
		if not carriage.is_ancestor_of(m):
			fixed.append(m)
	var closed := _places(body, riders + fixed + [door])
	var worst_ride := 0.0
	var worst_fixed := 0.0
	var worst_return := 0.0
	var door_shift := 0.0
	for cycle in 3:
		pmm.call("set_cockpit_open", true, false)
		var open := _places(body, riders + fixed + [door])
		var shift: Vector3 = (open[door] as Vector3) - (closed[door] as Vector3)
		door_shift = shift.length()
		for m in riders:
			worst_ride = maxf(worst_ride, ((open[m] as Vector3) - (closed[m] as Vector3)).distance_to(shift))
		for m in fixed:
			worst_fixed = maxf(worst_fixed, (open[m] as Vector3).distance_to(closed[m] as Vector3))
		pmm.call("set_cockpit_open", false, false)
		var back := _places(body, riders + fixed + [door])
		for m in back:
			worst_return = maxf(worst_return, (back[m] as Vector3).distance_to(closed[m] as Vector3))
	_check(door_shift > 0.3 and worst_ride < 0.001, "%s: open, every armour rider moves with the hatch door (door %.3f m, worst off %.4f)" % [label, door_shift, worst_ride])
	_check(worst_fixed < 0.001, "%s: open, the rest of the armour stays put (worst %.4f)" % [label, worst_fixed])
	_check(worst_return < 0.001, "%s: three open/close cycles return the hatch and its armour (worst drift %.4f)" % [label, worst_return])


## Body-local positions (metres) of each node.
func _places(body: Node3D, nodes: Array) -> Dictionary:
	var inv := body.global_transform.affine_inverse()
	var out := {}
	for n in nodes:
		out[n] = inv * (n as Node3D).global_position
	return out


## Triangles (3 points each) of the visible meshes under `roots`, minus the subtrees of `skip`, in `space`.
func _soup(space: Node3D, roots: Array, skip: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := space.global_transform.affine_inverse()
	for r in roots:
		var meshes: Array = (r as Node).find_children("*", "MeshInstance3D", true, false)
		if r is MeshInstance3D:
			meshes.append(r)
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var skipped := false
			for s in skip:
				if s == mi or (s as Node).is_ancestor_of(mi):
					skipped = true
			if skipped:
				continue
			var xf: Transform3D = inv * mi.global_transform
			for v in mi.mesh.get_faces():
				out.append(xf * v)
	return out


## Centre of each mesh under `root` (the pilot's boxes and head), in `space`.
func _part_centres(space: Node3D, root: Node) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := space.global_transform.affine_inverse()
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh != null:
			out.append(inv * (mi.global_transform * mi.get_aabb().get_center()))
	return out


func _soup_box(soup: PackedVector3Array) -> AABB:
	var box := AABB(soup[0], Vector3.ZERO)
	for p in soup:
		box = box.expand(p)
	return box


## Crossings between two triangle soups (an edge of either through a face of the other), plus each probe point of
## `a` (a point inside each closed part of it) that lies inside a watertight part of `b`. 0 when they are apart. Only
## triangles near the other soup are compared (two rounds of bounds filtering).
func _clash(a: PackedVector3Array, b: PackedVector3Array, probes: PackedVector3Array) -> int:
	if a.is_empty() or b.is_empty():
		return 0
	var hits := 0
	var solid := _watertight(b) if not probes.is_empty() else PackedVector3Array()
	for p in probes:
		if not solid.is_empty() and _soup_box(solid).has_point(p) and _inside_skewed(solid, p):
			hits += 1
	var near_a := _near(a, _soup_box(b).grow(0.003))
	var near_b := _near(b, _tris_box(near_a).grow(0.003)) if not near_a.is_empty() else []
	if near_b.is_empty():
		return hits
	near_a = _near_tris(near_a, _tris_box(near_b).grow(0.003))
	for ta in near_a:
		for tb in near_b:
			if not (ta[3] as AABB).intersects(tb[3] as AABB):
				continue
			if _edges_cross(ta, tb) or _edges_cross(tb, ta):
				hits += 1
	return hits


## Triangles of `soup` whose bounds meet `box`, as [a, b, c, bounds].
func _near(soup: PackedVector3Array, box: AABB) -> Array:
	var out := []
	var i := 0
	while i + 2 < soup.size():
		var tb := AABB(soup[i], Vector3.ZERO).expand(soup[i + 1]).expand(soup[i + 2]).grow(0.0005)
		if tb.intersects(box):
			out.append([soup[i], soup[i + 1], soup[i + 2], tb])
		i += 3
	return out


func _near_tris(tris: Array, box: AABB) -> Array:
	var out := []
	for t in tris:
		if (t[3] as AABB).intersects(box):
			out.append(t)
	return out


func _tris_box(tris: Array) -> AABB:
	var box: AABB = tris[0][3]
	for t in tris:
		box = box.merge(t[3] as AABB)
	return box


## True when an edge of triangle `s` passes through triangle `t`.
func _edges_cross(s: Array, t: Array) -> bool:
	for k in 3:
		var p: Vector3 = s[k]
		var q: Vector3 = s[(k + 1) % 3]
		var d := q - p
		var e1: Vector3 = t[1] - t[0]
		var e2: Vector3 = t[2] - t[0]
		var h := d.cross(e2)
		var det := e1.dot(h)
		if absf(det) < 1e-12:
			continue
		var f := 1.0 / det
		var w: Vector3 = p - t[0]
		var u := f * w.dot(h)
		if u < 0.0 or u > 1.0:
			continue
		var qv := w.cross(e1)
		var v := f * d.dot(qv)
		if v < 0.0 or u + v > 1.0:
			continue
		var r := f * e2.dot(qv)
		if r > 1e-6 and r < 1.0 - 1e-6:
			return true
	return false


## The triangles of `soup` that belong to watertight parts: connected parts (vertices welded within 0.1 mm) whose
## every edge is shared by exactly two triangles. Only these have an inside: a point in a cockpit walled by open
## sheets (the Standard body) is enclosed, not inside a member, and ray parity through open sheets means nothing.
func _watertight(soup: PackedVector3Array) -> PackedVector3Array:
	var ids := {}
	var vid := PackedInt32Array()
	vid.resize(soup.size())
	for i in soup.size():
		var k := Vector3i((soup[i] * 10000.0).round())
		if not ids.has(k):
			ids[k] = ids.size()
		vid[i] = int(ids[k])
	var n_tris := soup.size() / 3
	var parent := PackedInt32Array()
	parent.resize(n_tris)
	for t in n_tris:
		parent[t] = t
	var edges := {}  # edge key -> [uses, first triangle]
	for t in n_tris:
		for e in 3:
			var a := vid[t * 3 + e]
			var b := vid[t * 3 + (e + 1) % 3]
			var key := mini(a, b) * 4194304 + maxi(a, b)
			if edges.has(key):
				edges[key][0] += 1
				var ra := _root(parent, t)
				var rb := _root(parent, int(edges[key][1]))
				if ra != rb:
					parent[ra] = rb
			else:
				edges[key] = [1, t]
	var open := {}
	for key in edges:
		if int(edges[key][0]) != 2:
			open[_root(parent, int(edges[key][1]))] = true
	var out := PackedVector3Array()
	for t in n_tris:
		if not open.has(_root(parent, t)):
			out.append(soup[t * 3])
			out.append(soup[t * 3 + 1])
			out.append(soup[t * 3 + 2])
	return out


func _root(parent: PackedInt32Array, t: int) -> int:
	while parent[t] != t:
		t = parent[t]
	return t


## Inside a closed triangle soup: odd crossings along at least two of three skewed rays.
func _inside_skewed(tris: PackedVector3Array, p: Vector3) -> bool:
	var odd := 0
	for d in RAY_DIRS:
		var dir := (d as Vector3).normalized()
		var hits := 0
		var i := 0
		while i + 2 < tris.size():
			if _ray_tri(p, dir, tris[i], tris[i + 1], tris[i + 2]):
				hits += 1
			i += 3
		odd += hits % 2
	return odd >= 2


## Direct-child meshes of `holder` (or of its CockpitTub-style children) named as nodes of the model file.
func _model_meshes(holder: Node, path: String) -> int:
	var model := _instance(path)
	if model == null:
		return 0
	var names := {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		names[String(n.name)] = true
	model.free()
	var hits := 0
	for n in holder.find_children("*", "MeshInstance3D", true, false):
		if names.has(String(n.name)) and (n as MeshInstance3D).is_visible_in_tree():
			hits += 1
	return hits


func _points_world(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := mi.global_transform
	for s in mi.mesh.get_surface_count():
		for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			out.append(xf * (v as Vector3))
	return out
