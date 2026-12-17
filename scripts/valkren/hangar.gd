class_name Hangar
extends RefCounted
## A store of Valkren mechs. Stored order is kept for list().
## get_valkren() returns the stored object itself, so edits persist.
## copy_valkren() and take() are the only other ways a caller gets a mech out.

var hangar_id: String = ""

var _valkrens: Array = []


## False for null or when a Valkren with the same id is already stored.
func store(v: Valkren) -> bool:
	if v == null or _index_of(v.id) >= 0:
		return false
	_valkrens.append(v)
	return true


## The stored object itself (edits persist), or null when the id is missing.
func get_valkren(id: String) -> Valkren:
	var i := _index_of(id)
	if i < 0:
		return null
	return _valkrens[i] as Valkren


## A deep copy of the stored Valkren (new id and part uids), or null when missing.
func copy_valkren(id: String) -> Valkren:
	var stored := get_valkren(id)
	if stored == null:
		return null
	return stored.copy()


## Removes the stored Valkren and returns it, or null when missing.
func take(id: String) -> Valkren:
	var i := _index_of(id)
	if i < 0:
		return null
	var v: Valkren = _valkrens[i] as Valkren
	_valkrens.remove_at(i)
	return v


func remove(id: String) -> bool:
	var i := _index_of(id)
	if i < 0:
		return false
	_valkrens.remove_at(i)
	return true


## The stored Valkren in stored order.
func list() -> Array:
	return _valkrens.duplicate()


func size() -> int:
	return _valkrens.size()


func to_dict() -> Dictionary:
	var entries: Array = []
	for v: Valkren in _valkrens:
		entries.append(v.to_dict())
	return {"hangar_id": hangar_id, "valkrens": entries}


static func from_dict(d: Dictionary) -> Hangar:
	var h := Hangar.new()
	h.hangar_id = str(d.get("hangar_id", ""))
	var entries: Array = d.get("valkrens", [])
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var v: Valkren = Valkren.from_dict(entry as Dictionary)
		if v != null:
			h.store(v)
	return h


func _index_of(id: String) -> int:
	for i in _valkrens.size():
		if (_valkrens[i] as Valkren).id == id:
			return i
	return -1
