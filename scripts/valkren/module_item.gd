class_name ModuleItem
extends ValkrenPart

var module_id: String = ""


func kind() -> String:
	return "module"


static func from_id(id: String) -> ModuleItem:
	if not FrameModuleSystem.MODULE_CATALOG.has(id):
		return null
	var item := ModuleItem.new()
	item.uid = ValkrenPart.new_uid("module")
	item.module_id = id
	return item


func catalog_definition() -> Dictionary:
	return FrameModuleSystem.get_module(module_id)


func category() -> String:
	return str(definition().get("category", "universal"))


func to_dict() -> Dictionary:
	var d: Dictionary = super.to_dict()
	d["module_id"] = module_id
	return d


func _apply_dict(d: Dictionary) -> void:
	super._apply_dict(d)
	module_id = str(d.get("module_id", ""))
