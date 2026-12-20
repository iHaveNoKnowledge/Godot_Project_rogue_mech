class_name SideLamp
extends Node3D

## ---------------------------------------------------------------------------
## SIDE LAMP — a small lamp in the armour that shows which side a mech fights for: blue for the player and
## allies, red for enemies (the board's ally and enemy colours). Armour marks it with a mesh named LAMP_NODE;
## PartMeshManager.light_side_lamps() lights it. The side is read from the mech's groups ("enemy"), which the
## mech joins in its own _ready, so the colour is set on the first frame after that and again on request.
## ---------------------------------------------------------------------------

const LAMP_NODE := "SideLamp"
const ALLY := Color(0.25, 0.6, 1.0)
const ENEMY := Color(1.0, 0.22, 0.15)
const ENERGY := 4.0

var mesh: MeshInstance3D
var light: OmniLight3D
var _mat := StandardMaterial3D.new()


static func color_for(mecha: Node) -> Color:
	return ENEMY if mecha != null and mecha.is_in_group("enemy") else ALLY


## Lights every lamp mesh under `armor` on `mecha`. Safe to call on every rebuild.
static func light_all(armor: Node, mecha: Node) -> void:
	if armor == null:
		return
	for n in armor.find_children(LAMP_NODE + "*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_node_or_null("Lamp") != null:
			continue
		var lamp := SideLamp.new()
		lamp.name = "Lamp"
		lamp.mesh = mi
		mi.add_child(lamp)
		lamp.refresh(mecha)


func _ready() -> void:
	light = OmniLight3D.new()
	light.omni_range = 0.6
	light.light_energy = 1.2
	light.shadow_enabled = false
	add_child(light)
	if mesh != null:
		light.position = mesh.mesh.get_aabb().get_center() if mesh.mesh != null else Vector3.ZERO
		light.position.z -= 0.05
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.emission_enabled = true
	_mat.emission_energy_multiplier = ENERGY
	refresh(_mecha())
	set_process(true)


## The mech joins its groups in its own _ready, after its armour: look once more on the first frame.
func _process(_delta: float) -> void:
	refresh(_mecha())
	set_process(false)


func refresh(mecha: Node) -> void:
	var c := color_for(mecha)
	_mat.albedo_color = c
	_mat.emission = c
	if mesh != null:
		mesh.material_override = _mat
	if light != null:
		light.light_color = c


func _mecha() -> Node:
	var n: Node = get_parent()
	while n != null and not (n is CharacterBody3D or n.is_in_group("enemy") or n.is_in_group("ally")):
		n = n.get_parent()
	return n
