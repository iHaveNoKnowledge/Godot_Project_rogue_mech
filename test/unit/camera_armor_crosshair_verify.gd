extends Node
## CAMERA ARMOUR CROSSHAIR VERIFY (issue #6) — visible armour covering the crosshair is detected
## (so the camera zooms out), and nothing else is.
##  1. An armour plate straddling the aim line at 9 m covers the crosshair.
##  2. An armour plate well off the aim line does not.
##  3. A frame mesh on the aim line does not count (only armour occludes).
##  4. A hidden armour plate on the aim line does not count.
##  5. An armour plate behind the camera does not count.
##  6. The zoom-out grows while covered, is bounded, and returns to zero when clear.

const CameraRigScript := preload("res://scripts/camera/camera_rig.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("CAM_ARMOR OK: " + name)
	else:
		_fails += 1
		printerr("CAM_ARMOR FAIL: " + name)


func _box(parent: Node, mesh_name: String, pos: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi


func _ready() -> void:
	var cam := Camera3D.new()
	cam.fov = 76.0
	add_child(cam) # at the origin, looking down -Z like the mech's forward
	var centre: Vector2 = get_viewport().get_visible_rect().size / 2.0
	var radius: float = CameraRigScript.CROSSHAIR_CLEAR_RADIUS_PX

	var mecha := Node3D.new()
	mecha.name = "Mecha"
	add_child(mecha)
	var torso := Node3D.new()
	torso.name = "Torso"
	mecha.add_child(torso)

	# 1. Armour on the aim line.
	var plate := _box(torso, "ArmorMesh", Vector3(0, 0, -9), Vector3(2, 2, 0.5))
	_check(CameraRigScript.armor_covers_crosshair(cam, mecha, centre, radius), "armour on the aim line covers the crosshair")

	# 2. Armour far off the aim line.
	plate.position = Vector3(5, 0, -9)
	_check(not CameraRigScript.armor_covers_crosshair(cam, mecha, centre, radius), "armour off the aim line does not cover it")
	plate.position = Vector3(0, 0, -9)

	# 3. Frame on the aim line does not count.
	plate.name = "FrameMesh"
	_check(not CameraRigScript.armor_covers_crosshair(cam, mecha, centre, radius), "frame mesh on the aim line does not count")
	plate.name = "ArmorMesh"

	# 4. Hidden armour does not count.
	plate.visible = false
	_check(not CameraRigScript.armor_covers_crosshair(cam, mecha, centre, radius), "hidden armour does not count")
	plate.visible = true

	# 5. Armour behind the camera does not count.
	plate.position = Vector3(0, 0, 5)
	_check(not CameraRigScript.armor_covers_crosshair(cam, mecha, centre, radius), "armour behind the camera does not count")
	plate.position = Vector3(0, 0, -9)

	# 6. Zoom-out: grows while covered, stays bounded, returns to zero when clear.
	var grow: float = CameraRigScript.next_armor_zoom_extra(0.0, true, 0.1)
	_check(grow > 0.0 and grow < CameraRigScript.ARMOR_ZOOM_OUT_MAX, "covered camera starts zooming out")
	var settled: float = CameraRigScript.next_armor_zoom_extra(0.0, true, 60.0)
	_check(is_equal_approx(settled, CameraRigScript.ARMOR_ZOOM_OUT_MAX), "zoom-out stops at the maximum")
	var back: float = CameraRigScript.next_armor_zoom_extra(settled, false, 60.0)
	_check(is_equal_approx(back, 0.0), "clear camera zooms back in to the default")
	_check(CameraRigScript.ARMOR_ZOOM_OUT_MAX > 0.0 and CameraRigScript.ARMOR_ZOOM_OUT_MAX <= 6.0, "zoom-out maximum is bounded (0, 6] m")

	print("CAM_ARMOR SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
