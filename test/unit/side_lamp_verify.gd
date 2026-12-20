extends Node
## SIDE LAMP VERIFY — team lamps in armour (SideLamp): blue for the player and allies, red for enemies. The main
## lamp is on the head (required); the WA-52 Sentry adds an extra on its left collarbone. Both show from the front,
## and are set again when the mech's side is known only after its armour.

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
	found = found.filter(func(l): return not String(l.get_parent().name).contains("Head"))
	return found[0] as SideLamp if found.size() > 0 else null


func _ready() -> void:
	_check(SideLamp.color_for(null) == SideLamp.ALLY, "no mech reads as ally")
	var ally := _mech(false)
	await get_tree().process_frame
	var lamp := _lamp(ally)
	_check(SideLamp.has_main_lamp(ally), "the Sentry shows its main lamp on the head")
	_check(lamp != null and String(lamp.get_parent().name) == "SideLampChest", "and an extra lit lamp on the chest")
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

	# The head carries a second lamp, lit the same, beside its glass.
	var head_lamps: Array = ally.get_node("Body/ArmorMesh").find_children("Lamp", "SideLamp", true, false).filter(
		func(l): return String(l.get_parent().name).contains("Head"))
	_check(head_lamps.size() == 1 and (head_lamps[0] as SideLamp).light.light_color == SideLamp.ALLY, "the head lamp is lit blue")
	var hl: SideLamp = head_lamps[0] if head_lamps.size() > 0 else null
	if hl != null:
		var hb := hl.mesh.mesh.get_aabb()
		var armor2 := ally.get_node("Body/ArmorMesh") as Node3D
		var inv2 := armor2.global_transform.affine_inverse()
		var hc: Vector3 = inv2 * hl.mesh.global_transform * hb.get_center()
		var hs := hc + Vector3(0, 0, -hb.size.z * 0.5 - 0.01)
		var hits := 0
		for mi in armor2.find_children("Body*", "MeshInstance3D", true, false):
			var xf: Transform3D = inv2 * (mi as MeshInstance3D).global_transform
			var faces: PackedVector3Array = (mi as MeshInstance3D).mesh.get_faces()
			for k in range(0, faces.size(), 3):
				if Geometry3D.ray_intersects_triangle(hs, Vector3(0, 0, -1), xf * faces[k], xf * faces[k + 1], xf * faces[k + 2]) != null:
					hits += 1
		_check(hits == 0 and hc.x < 0.0, "the head lamp shows from the front, on the left (%d plates in front)" % hits)
	var head_part: Node = ally.get_node_or_null("Head/ArmorMesh")
	if head_part != null and head_part.find_children("SideLamp*", "MeshInstance3D", true, false).size() > 0:
		_check(head_part.find_children("Lamp", "SideLamp", true, false).size() == 1, "the head armour's own lamp is lit too")

	var enemy := _mech(true)
	await get_tree().process_frame
	lamp = _lamp(enemy)
	_check(lamp != null and lamp.light.light_color == SideLamp.ENEMY, "enemy lamp is red")
	for l in enemy.find_children("Lamp", "SideLamp", true, false):
		_check((l as SideLamp).light.light_color == SideLamp.ENEMY, "every enemy lamp is red (%s)" % l.get_parent().name)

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
