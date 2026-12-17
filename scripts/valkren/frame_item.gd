class_name FrameItem
extends ValkrenPart

var catalog_id: String = ""
var slot: String = ""
var damage: float = 0.0


func kind() -> String:
	return "frame"


static func from_catalog(frame_id: String) -> FrameItem:
	var hit: Dictionary = ValkrenPart.find_in_catalog(GlobalData.frame_catalog, frame_id)
	if hit.is_empty():
		return null
	var item := FrameItem.new()
	item.uid = ValkrenPart.new_uid("frame")
	item.catalog_id = frame_id
	item.slot = str(hit["slot"])
	return item


func catalog_definition() -> Dictionary:
	return GlobalData.get_frame_catalog_entry(catalog_id)


func frame_type() -> String:
	return str(definition().get("type", ""))


func is_destroyed() -> bool:
	return damage >= 1.0


func to_dict() -> Dictionary:
	var d: Dictionary = super.to_dict()
	d["catalog_id"] = catalog_id
	d["slot"] = slot
	d["damage"] = damage
	return d


func _apply_dict(d: Dictionary) -> void:
	super._apply_dict(d)
	catalog_id = str(d.get("catalog_id", ""))
	slot = str(d.get("slot", ""))
	damage = float(d.get("damage", 0.0))
