@tool
class_name CityPart
extends Node3D

## One thing standing in a city segment: a building, ramp, car, lamp and so on. Its origin is the
## middle of its base. Segment scenes are layouts only: CityBuilder reads the parts and makes the
## real, batched objects. In the editor each part shows as a plain coloured box.

enum Kind { BUILDING, PLATFORM, RAMP, CANOPY, CAR, CONTAINER, BARRIER, LAMP, SIGNAL, TREE, SIGN }

const PREVIEW_COLORS := [Color(0.6, 0.55, 0.5), Color(0.5, 0.5, 0.55), Color(0.45, 0.6, 0.45),
	Color(0.8, 0.7, 0.3), Color(0.7, 0.3, 0.3), Color(0.3, 0.45, 0.7), Color(0.75, 0.75, 0.7),
	Color(0.9, 0.85, 0.4), Color(0.3, 0.8, 0.4), Color(0.25, 0.5, 0.2), Color(0.8, 0.4, 0.7)]

enum Style { CITY, WAREHOUSE, SILO, HOUSE }

@export var kind: Kind = Kind.BUILDING:
	set(v):
		kind = v
		_refresh_preview()
## Width, height, depth in metres. A ramp climbs towards its own -Z.
@export var size := Vector3(8, 12, 8):
	set(v):
		size = v
		_refresh_preview()
## Buildings only: each battle picks a height between size.y and this. 0 keeps size.y.
@export var height_max := 0.0
## Buildings only: what it is. A house's front, with its porch, faces its own -Z.
@export var style: Style = Style.CITY
## How often the part appears, from 0 to 1.
@export_range(0.0, 1.0) var chance := 1.0

var _preview: MeshInstance3D


func _ready() -> void:
	_refresh_preview()


func _refresh_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _preview == null:
		_preview = MeshInstance3D.new()
		add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	if kind == Kind.RAMP:
		var prism := PrismMesh.new()
		prism.left_to_right = 0.0
		prism.size = Vector3(size.z, size.y, size.x)
		_preview.mesh = prism
		_preview.rotation.y = -PI / 2.0
	else:
		var box := BoxMesh.new()
		box.size = size
		_preview.mesh = box
		_preview.rotation.y = 0.0
	_preview.position.y = size.y * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = PREVIEW_COLORS[kind]
	_preview.material_override = mat
