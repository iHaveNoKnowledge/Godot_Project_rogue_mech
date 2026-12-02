class_name ArmorItem
extends ValkrenPart

var catalog_id: String = ""
var slot: String = ""
var damage: float = 0.0


func kind() -> String:
	return "armor"


static func from_catalog(armor_id: String) -> ArmorItem:
	var hit: Dictionary = ValkrenPart.find_in_catalog(GlobalData.armor_catalog, armor_id)
	if hit.is_empty():
		return null
	var item := ArmorItem.new()
	item.uid = ValkrenPart.new_uid("armor")
	item.catalog_id = armor_id
	item.slot = str(hit["slot"])
	return item


func catalog_definition() -> Dictionary:
	var hit: Dictionary = ValkrenPart.find_in_catalog(GlobalData.armor_catalog, catalog_id)
	if hit.is_empty():
		return {}
	return hit["entry"]


func tech_id() -> String:
	return str(definition().get("tech_id", ""))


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
