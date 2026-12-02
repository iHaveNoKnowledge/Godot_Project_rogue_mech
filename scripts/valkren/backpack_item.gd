class_name BackpackItem
extends ValkrenPart

var backpack_id: String = ""


func kind() -> String:
	return "backpack"


static func from_id(id: String) -> BackpackItem:
	if BackpackSystem.get_backpack_def(id).is_empty():
		return null
	var item := BackpackItem.new()
	item.uid = ValkrenPart.new_uid("backpack")
	item.backpack_id = id
	return item


func catalog_definition() -> Dictionary:
	return BackpackSystem.get_backpack_def(backpack_id)


func carry_bonus() -> float:
	return float(definition().get("carry_bonus", 0.0))


func weight() -> float:
	return float(definition().get("weight", 0.0))


func to_dict() -> Dictionary:
	var d: Dictionary = super.to_dict()
	d["backpack_id"] = backpack_id
	return d


func _apply_dict(d: Dictionary) -> void:
	super._apply_dict(d)
	backpack_id = str(d.get("backpack_id", ""))
