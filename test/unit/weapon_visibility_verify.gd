extends Node
## WEAPON VISIBILITY VERIFY
## A held weapon must actually draw and sit clear of the fist. The weapon parts once used the shared
## mecha_master_pbr shader, which drew the box/cylinder primitives invisible from every camera.
## A ranged rifle also needs its grip moved outward from the hand so the barrel is not hidden behind it.

const MECHA_SCENE := "res://scenes/mecha/mecha_base.tscn"
const WEAPON_PATHS := [
	"res://resources/mech/stock/weapon_beam_carbine.tres",
	"res://resources/mech/stock/weapon_assault_cannon.tres",
	"res://resources/mech/stock/weapon_beam_rifle.tres",
	"res://resources/mech/stock/weapon_combat_shotgun.tres",
]

var _checks := 0
var _fails := 0

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  PASS: " + msg)
	else:
		_fails += 1
		printerr("  FAIL: " + msg)

func _ready() -> void:
	print("--- Running weapon_visibility_verify ---")
	await get_tree().process_frame

	# 1. Every weapon part draws with a standard PBR material (not the mecha master shader).
	for path in WEAPON_PATHS:
		var weapon: WeaponPart = load(path)
		_check(weapon != null, "weapon resource loads: %s" % path.get_file())
		if weapon == null:
			continue
		var model := WeaponVisualFactory.build(weapon)
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() > 0, "%s builds visible meshes (%d)" % [path.get_file(), meshes.size()])
		var all_standard := true
		for mi in meshes:
			if not ((mi as MeshInstance3D).material_override is StandardMaterial3D):
				all_standard = false
		_check(all_standard, "%s parts use StandardMaterial3D (draw-safe)" % path.get_file())
		model.free()

	# 2. A ranged rifle held in the right hand is pushed outward (+X) from the fist; the left hand mirrors it.
	var mecha_scene := load(MECHA_SCENE) as PackedScene
	var mecha: Node3D = mecha_scene.instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var rifle: WeaponPart = load("res://resources/mech/stock/weapon_beam_carbine.tres")
	var fist := FrameVariantResolver.hand_mount_local_for(mecha)

	var right := WeaponVisualFactory.mount_hand(mecha, "right", rifle, "WeaponMesh_right")
	var right_off := right.position - fist
	_check(right_off.x > 0.4, "right rifle grip sits outward from the fist (x offset %.2f)" % right_off.x)

	var left := WeaponVisualFactory.mount_hand(mecha, "left", rifle, "WeaponMesh_left")
	var left_off := left.position - FrameVariantResolver.hand_mount_local_for(mecha)
	_check(left_off.x < -0.4, "left rifle grip sits outward from the fist (x offset %.2f)" % left_off.x)

	mecha.queue_free()

	print("RESULT: %d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
