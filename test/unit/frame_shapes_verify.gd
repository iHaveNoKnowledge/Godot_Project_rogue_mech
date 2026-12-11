extends Node
## FRAME SHAPES VERIFY — every frame model stands on the one shared joint layout (ADR 0007) and differs
## only in shape and thickness (docs/superpowers/specs/2026-12-11-frame-shapes-design.md).
## MODELS lists the catalog models that have their own frame models; each new model adds a row.
##  a. For every catalog model (all five suffixes), the composed rest puts each joint at the layout height.
##  b. A mech wearing a row's frames draws its model in every section: the body only the model's parts (no
##     procedural chassis), each arm and leg its model pieces, the leg unit its pelvis. The head draws no frame
##     (the camera is built into the body).
##  c. Triangle budgets: body 4000, arm one side (hand excluded) 2000, leg one side 2500, leg unit 1500.
##  d. Thickness: mid-upper-arm and mid-thigh width (x spread of the mesh within 0.05 container units of the
##     segment's mid-length) divided by the row's thickness factor lie within 15% of the median over all rows;
##     widths rise along the ladder (equal factors: within 10%).
##  e. The body model carries CockpitTub, SlidingCarriage and the four body sockets.
##  f. Kneel: powered down, the lowest leg mesh point is within 0.12 m of the floor.
##  g. Mixed: each row's upper arm, hung on each model body (its own included), keeps its inner edge outside
##     the body's half-width at shoulder height (0.05 m tolerance).

## [label, frame suffix (body and arms), leg suffix]
const MODELS := [
	["Heavy", "04", "04"],
]
const SUFFIXES := ["01", "02", "03", "04", "vagrant"]
## The shared joint layout (mecha-local metres): pivot heights, and limb joints below their parent.
const LAYOUT_Y := {
	"Body": 3.841,
	"ArmLeft": 4.261, "ArmRight": 4.261,
	"ArmLeft/ForearmLeft": -0.6384, "ArmRight/ForearmRight": -0.6384,
	"LegLeft": 3.001, "LegRight": 3.001,
	"LegLeft/ShinLeft": -1.34, "LegRight/ShinRight": -1.34,
	"LegLeft/ShinLeft/FootLeft": -1.291, "LegRight/ShinRight/FootRight": -1.291,
}
const BUDGET := {"body": 4000, "arm": 2000, "leg": 2500, "leg_unit": 1500}
const ELBOW_DROP_C := 0.6384 / MechaScaleSystem.WORLD_SCALE
const KNEE_DROP_C := 1.34 / MechaScaleSystem.WORLD_SCALE
const BAND_C := 0.05  # half-height of the mid-segment slice, container units
const SHOULDER_BAND := 0.10  # half-height of the shoulder slice, metres
const BODY_PIECES := ["CockpitTub", "SlidingCarriage", "WaistCore"]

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
		var t := _tris(body, func(_n: String) -> bool: return true)
		_check(t <= int(BUDGET["body"]), "%s: body %d triangles (budget %d)" % [label, t, BUDGET["body"]])
		body.free()
	for side in ["arm_left", "arm_right"]:
		var arm := _instance(String(paths[side]))
		_check(arm != null, "%s: %s model loads" % [label, side])
		if arm != null:
			var t := _tris(arm, func(n: String) -> bool: return not n.to_lower().contains("hand"))
			_check(t > 0 and t <= int(BUDGET["arm"]), "%s: %s %d triangles (budget %d)" % [label, side, t, BUDGET["arm"]])
			arm.free()
	var legs := _instance(String(paths["legs"]))
	_check(legs != null, "%s: legs model loads (%s)" % [label, paths["legs"]])
	if legs != null:
		for suffix in ["_l", "_r"]:
			var t := _tris(legs, func(n: String) -> bool: return n.to_lower().ends_with(suffix))
			_check(t > 0 and t <= int(BUDGET["leg"]), "%s: leg%s %d triangles (budget %d)" % [label, suffix, t, BUDGET["leg"]])
		legs.free()
	var unit := _instance(String(paths["leg_unit"]))
	_check(unit != null, "%s: leg unit model loads (%s)" % [label, paths["leg_unit"]])
	if unit != null:
		var t := _tris(unit, func(_n: String) -> bool: return true)
		_check(t > 0 and t <= int(BUDGET["leg_unit"]), "%s: leg unit %d triangles (budget %d)" % [label, t, BUDGET["leg_unit"]])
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

func _test_mixed_shoulders() -> void:
	var s := MechaScaleSystem.WORLD_SCALE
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
		for arm_row in MODELS:
			var paths := _paths(arm_row)
			for side in ["L", "R"]:
				var arm := _instance(String(paths["arm_left" if side == "L" else "arm_right"]))
				if arm == null:
					continue
				var inner := INF
				for p in _points(arm, func(n: String) -> bool: return n == "arm_upper_" + side):
					# Left arm: inboard is +x local; right arm: -x local.
					var x_mech := absf(shoulder.x) + (-p.x if side == "L" else p.x) * s
					inner = minf(inner, x_mech)
				arm.free()
				_check(inner >= half - 0.05, "%s upper arm %s on the %s body: inner edge %.3f m, body half-width at the shoulders %.3f m"
					% [arm_row[0], side, body_row[0], inner, half])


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

	# f. Kneel when powered down.
	mecha.call("power_down")
	for i in 120:
		await get_tree().physics_frame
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
