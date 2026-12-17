class_name ValkrenPart
extends Resource
## One owned piece of a Valkren (frame, module, armor, backpack or weapon).
## Subclasses wrap a catalog entry by id; `inline_def` overrides the catalog
## for pieces that are not in a catalog.
## Copy a whole mech with Valkren.copy(), or one part with ValkrenPart.from_dict(to_dict()); never Resource.duplicate() — fields are not exported, so duplicate() gives an empty object.

var uid: String = ""
var inline_def: Dictionary = {}


func kind() -> String:
	return ""


## The catalog definition for this piece. Subclasses override catalog_definition().
func definition() -> Dictionary:
	if not inline_def.is_empty():
		return inline_def
	return catalog_definition()


func catalog_definition() -> Dictionary:
	return {}


func to_dict() -> Dictionary:
	return {"kind": kind(), "uid": uid, "inline_def": inline_def.duplicate(true)}


## Subclasses extend this to read their own fields.
func _apply_dict(d: Dictionary) -> void:
	uid = str(d.get("uid", ""))
	var idef: Variant = d.get("inline_def", {})
	inline_def = (idef as Dictionary).duplicate(true) if idef is Dictionary else {}


static func from_dict(d: Dictionary) -> ValkrenPart:
	var part: ValkrenPart = null
	match str(d.get("kind", "")):
		"frame":
			part = FrameItem.new()
		"module":
			part = ModuleItem.new()
		"armor":
			part = ArmorItem.new()
		"backpack":
			part = BackpackItem.new()
		"weapon":
			part = WeaponItem.new()
		_:
			return null
	part._apply_dict(d)
	return part


static func new_uid(prefix: String) -> String:
	return GlobalData._new_uid(prefix)


## Finds a catalog entry by id across every slot list. Returns {"slot", "entry"} or {}.
static func find_in_catalog(catalog: Dictionary, id: String) -> Dictionary:
	for slot: Variant in catalog:
		for entry: Variant in catalog[slot]:
			if entry is Dictionary and str(entry.get("id", "")) == id:
				return {"slot": str(slot), "entry": entry}
	return {}
