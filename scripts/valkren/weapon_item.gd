class_name WeaponItem
extends ValkrenPart

var weapon_path: String = ""
## Rounds left; -1 means a full magazine.
var ammo: int = -1
var _weapon: WeaponPart = null


func kind() -> String:
	return "weapon"


static func from_path(path: String) -> WeaponItem:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if not (res is WeaponPart):
		return null
	var item := WeaponItem.new()
	item.uid = ValkrenPart.new_uid("weapon")
	item.weapon_path = path
	return item


## This item's own copy of the weapon resource (loaded once, then cached), so
## its ammo core is never shared with another item of the same path.
func weapon() -> WeaponPart:
	if _weapon == null and weapon_path != "":
		var res: Resource = load(weapon_path)
		if res is WeaponPart:
			_weapon = (res as WeaponPart).duplicate()
	return _weapon


func weight() -> float:
	var w: WeaponPart = weapon()
	return w.weight if w != null else 0.0


func tech_id() -> String:
	var w: WeaponPart = weapon()
	return w.tech_id if w != null else ""


func to_dict() -> Dictionary:
	var d: Dictionary = super.to_dict()
	d["weapon_path"] = weapon_path
	d["ammo"] = ammo
	return d


func _apply_dict(d: Dictionary) -> void:
	super._apply_dict(d)
	weapon_path = str(d.get("weapon_path", ""))
	ammo = int(d.get("ammo", -1))
