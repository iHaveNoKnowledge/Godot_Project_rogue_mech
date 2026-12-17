extends Node
## WEAPON VISIBILITY VERIFY
## A held weapon must actually draw and stay in the hand. The weapon parts once used the shared
## mecha_master_pbr shader, which drew the box/cylinder primitives invisible from every camera.
## A ranged rifle's grip must sit on the fist, in both hands.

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

	# 2. A ranged rifle's grip sits on the fist in both hands.
	var mecha_scene := load(MECHA_SCENE) as PackedScene
	var mecha: Node3D = mecha_scene.instantiate()
	add_child(mecha)
	await get_tree().process_frame
	var rifle: WeaponPart = load("res://resources/mech/stock/weapon_beam_carbine.tres")
	var fist := FrameVariantResolver.hand_mount_local_for(mecha)

	var right := WeaponVisualFactory.mount_hand(mecha, "right", rifle, "WeaponMesh_right")
	_check(right.position.distance_to(fist) < 0.01, "right rifle grip sits on the fist (%.3f m)" % right.position.distance_to(fist))

	var left := WeaponVisualFactory.mount_hand(mecha, "left", rifle, "WeaponMesh_left")
	_check(left.position.distance_to(FrameVariantResolver.hand_mount_local_for(mecha)) < 0.01, "left rifle grip sits on the fist")

	mecha.queue_free()

	print("RESULT: %d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
