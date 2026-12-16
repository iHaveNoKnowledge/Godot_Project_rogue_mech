extends Node3D

## Shows the modules fitted on the mech (ADR 0006: the one module store is FrameModuleSystem).
## Each fitted module is a small box under its frame section, where its placement puts it.
## It owns no data: it reads the sockets and writes a dragged placement back to the store.
const BODY_SLOTS: Array[String] = GlobalData.MECHA_SLOTS
var mounted_nodes: Dictionary = {}


func _ready() -> void:
	call_deferred("rebuild_from_global_data")


func rebuild_from_global_data() -> void:
	for node in mounted_nodes.values():
		if is_instance_valid(node): node.queue_free()
	mounted_nodes.clear()
	for entry in FrameModuleSystem.installed_entries():
		mount_module(entry)


## Key of a socket's mount: "slot:socket" (two copies of one module never share a mount).
static func mount_key(slot: String, socket: int) -> String:
	return "%s:%d" % [slot, socket]


func mount_module(data: Dictionary) -> Node3D:
	var slot := str(data.get("slot", ""))
	if slot not in BODY_SLOTS: return null
	var parent := _get_slot_node(slot)
	if parent == null: return null
	var key := mount_key(slot, int(data.get("socket", 0)))
	var node := Node3D.new()
	node.name = "Module_%s" % key.replace(":", "_")
	parent.add_child(node)
	node.position = _vector_from_data(data.get("position", Vector3.ZERO))
	node.rotation = _vector_from_data(data.get("rotation", Vector3.ZERO))
	node.scale = _vector_from_data(data.get("scale", Vector3.ONE))
	node.set_meta("module_id", str(data.get("id", "")))
	node.set_meta("module_slot", slot)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.35, 0.35)
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = data.get("color", Color(0.2, 0.7, 1.0))
	material.metallic = 0.75
	material.roughness = 0.25
	mesh.material_override = material
	node.add_child(mesh)
	mounted_nodes[key] = node
	return node


## A dragged module: its placement is stored, and the mount moves with it.
func update_module_placement(slot: String, socket: int, position: Vector3, rotation: Vector3 = Vector3.ZERO) -> bool:
	var pl := FrameModuleSystem.placement_of(slot, socket)
	FrameModuleSystem.set_placement(slot, socket, {"position": position, "rotation": rotation, "scale": pl.get("scale", Vector3.ONE)})
	var node = mounted_nodes.get(mount_key(slot, socket))
	if node and is_instance_valid(node):
		node.position = position
		node.rotation = rotation
	return true


func get_module_capacity(slot: String) -> float:
	var info := LoadoutSystem.get_chassis_stats()
	var capacities: Dictionary = info.get("attachment_capacity", {})
	return float(capacities.get(slot, 0.0))


func _get_slot_node(slot: String) -> Node3D:
	var node_name: String = GlobalData.SLOT_TO_NODE.get(slot, "")
	if node_name == "":
		return null
	return get_parent().get_node_or_null(node_name)


func _vector_from_data(value) -> Vector3:
	if value is Vector3: return value
	if value is Dictionary:
		return Vector3(float(value.get("x", 0.0)), float(value.get("y", 0.0)), float(value.get("z", 0.0)))
	return Vector3.ZERO
