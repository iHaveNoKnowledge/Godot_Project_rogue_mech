extends Node
## Verifies PartMeshManager._matte_dark_metal_surfaces: dark, highly metallic authored steel
## (metallic 0.92 / roughness 0.22, renders as flat black with no reflections) is matted on a
## per-surface duplicate. Bright rails, the HUD, and the shared source material are left alone.

const PartMeshManagerScript = preload("res://scripts/mecha/part_mesh_manager.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("COCKPIT_MATTE_OK: " + test_name)
	else:
		_fails += 1
		printerr("COCKPIT_MATTE_FAIL: " + test_name)


func _steel(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	return m


func _mesh_with(mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.mesh.surface_set_material(0, mat)
	return mi


func _ready() -> void:
	print("\n=== COCKPIT DARK METAL MATTE VERIFICATION ===")
	var pmm = PartMeshManagerScript.new()
	var root := Node3D.new()
	add_child(root)

	var dark_src := _steel(Color(0.2478, 0.2717, 0.3133), 0.92, 0.22)
	var rail_src := _steel(Color(0.9453, 0.964, 0.9822), 0.92, 0.22)
	var hud_src := _steel(Color(0.1, 0.1, 0.1), 0.92, 0.22)

	var dark := _mesh_with(dark_src)
	var rail := _mesh_with(rail_src)
	var hud := _mesh_with(hud_src)
	hud.name = "HoloHUD_Display"
	root.add_child(dark)
	root.add_child(rail)
	root.add_child(hud)

	pmm._matte_dark_metal_surfaces(root, hud)

	var dark_mat := dark.get_active_material(0) as StandardMaterial3D
	_check(dark_mat != null and dark_mat != dark_src, "[1] dark steel gets a per-surface duplicate")
	_check(dark_mat != null and is_equal_approx(dark_mat.metallic, 0.3), "[2] dark steel metallic lowered to 0.3")
	_check(dark_mat != null and is_equal_approx(dark_mat.roughness, 0.6), "[3] dark steel roughness raised to 0.6")
	_check(is_equal_approx(dark_src.metallic, 0.92) and is_equal_approx(dark_src.roughness, 0.22),
		"[4] shared source material is not mutated")

	var rail_mat := rail.get_active_material(0) as StandardMaterial3D
	_check(rail_mat == rail_src, "[5] bright rail (not dark) keeps its material")

	_check(hud.get_active_material(0) == hud_src, "[6] HUD (skip node) keeps its material")

	pmm.free()
	print("\n=== COCKPIT MATTE SUMMARY ===")
	print("Checks: %d, Failures: %d" % [_checks, _fails])
	if _fails == 0:
		print("ALL_COCKPIT_MATTE_TESTS_PASSED")
		get_tree().quit(0)
	else:
		printerr("COCKPIT_MATTE_TESTS_FAILED")
		get_tree().quit(1)
