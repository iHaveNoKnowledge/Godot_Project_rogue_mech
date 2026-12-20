extends Node
## SIDE LAMP VERIFY — the team lamp in armour (SideLamp): blue for the player and allies, red for enemies, lit on
## the WA-52 Sentry's left collarbone, and set again when the mech's side is known only after its armour.

var _checks := 0
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("LAMP FAIL: " + msg)


func _mech(enemy_before: bool) -> Node3D:
	var m: Node3D = (load("res://scenes/mecha/mecha_base.tscn") as PackedScene).instantiate()
	if enemy_before:
		m.add_to_group("enemy")
	add_child(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var loadout := {}
	for slot in GlobalData.MECHA_SLOTS:
		var section := "leg_left" if slot == "leg" else String(slot)
		var f: Dictionary = GlobalData.get_frame_catalog_entry("frame_%s_01" % section).duplicate()
		f["equipped"] = true
		var a: Dictionary = GlobalData.get_armor_catalog_entry("wanzer_%s_002" % section).duplicate()
		if not a.is_empty():
			a["equipped"] = true
		loadout[slot] = {"frame": f, "armor": a}
	m.get_node("PartMeshManager").refresh_from_loadout(loadout)
	return m


func _lamp(m: Node3D) -> SideLamp:
	var found := m.get_node("Body/ArmorMesh").find_children("Lamp", "SideLamp", true, false)
	return found[0] as SideLamp if found.size() > 0 else null


func _ready() -> void:
	_check(SideLamp.color_for(null) == SideLamp.ALLY, "no mech reads as ally")
	var ally := _mech(false)
	await get_tree().process_frame
	var lamp := _lamp(ally)
	_check(lamp != null, "the Sentry body carries a lit lamp")
	if lamp != null:
		_check(lamp.light.light_color == SideLamp.ALLY, "ally lamp is blue")
		_check((lamp.mesh.material_override as StandardMaterial3D).emission == SideLamp.ALLY, "ally bulb glows blue")
		var bulb := lamp.mesh.mesh.get_aabb()
		var c: Vector3 = (ally.get_node("Body/ArmorMesh") as Node3D).global_transform.affine_inverse() * lamp.mesh.global_transform * bulb.get_center()
		_check(c.x < 0.0, "the lamp sits on the left (x %.2f)" % c.x)
		# Nothing of the armour stands in front of it: a ray from the bulb straight ahead hits no torso plate.
		var armor := ally.get_node("Body/ArmorMesh") as Node3D
		var inv := armor.global_transform.affine_inverse()
		var start := c + Vector3(0, 0, -bulb.size.z * 0.5 - 0.01)
		var covered := 0
		for mi in armor.find_children("Body*", "MeshInstance3D", true, false):
			var xf: Transform3D = inv * (mi as MeshInstance3D).global_transform
			var faces: PackedVector3Array = (mi as MeshInstance3D).mesh.get_faces()
			for k in range(0, faces.size(), 3):
				if Geometry3D.ray_intersects_triangle(start, Vector3(0, 0, -1), xf * faces[k], xf * faces[k + 1], xf * faces[k + 2]) != null:
					covered += 1
		_check(covered == 0, "the lamp shows from the front (%d plates in front of it)" % covered)

	var enemy := _mech(true)
	await get_tree().process_frame
	lamp = _lamp(enemy)
	_check(lamp != null and lamp.light.light_color == SideLamp.ENEMY, "enemy lamp is red")

	# Side known only after the armour was built: the first frame puts it right.
	var late := _mech(false)
	late.add_to_group("enemy")
	lamp = _lamp(late)
	lamp.process_mode = Node.PROCESS_MODE_ALWAYS
	lamp.set_process(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(lamp.light.light_color == SideLamp.ENEMY, "a mech that joins the enemy after its armour turns red")
	lamp.refresh(ally)
	_check(lamp.light.light_color == SideLamp.ALLY, "refresh takes the given side")

	print("LAMP SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
