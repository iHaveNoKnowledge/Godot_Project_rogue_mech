extends Node
## HANGAR VERIFY — store/get/copy/take/remove of Valkren in a Hangar, its
## serialization, and the Hangars test registry built from the seed resource.

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("HANGAR OK: " + name)
	else:
		_fails += 1
		printerr("HANGAR FAIL: " + name)


func _setup_ok(r: Dictionary, name: String) -> void:
	if not bool(r["ok"]):
		_fails += 1
		printerr("HANGAR SETUP FAIL: %s (%s)" % [name, str(r["reason"])])


func _mk1() -> Valkren:
	var v: Valkren = Valkren.mass_produce("standard_mk1")
	if v == null:
		_fails += 1
		printerr("HANGAR SETUP FAIL: standard_mk1 did not produce")
	return v


func _ready() -> void:
	await get_tree().process_frame

	# store / get / list / size
	var hangar := Hangar.new()
	hangar.hangar_id = "unit"
	var a := _mk1()
	var b := _mk1()
	var c := _mk1()
	_check(a != null and b != null and c != null, "three standard_mk1 Valkren produced")
	if a == null or b == null or c == null:
		print("HANGAR SUMMARY: %d checks, %d failures" % [_checks, _fails])
		get_tree().quit(1)
		return

	_check(hangar.size() == 0, "new hangar is empty")
	_check(hangar.store(a), "store first Valkren returns true")
	_check(hangar.store(b), "store second Valkren returns true")
	_check(hangar.store(c), "store third Valkren returns true")
	_check(hangar.size() == 3, "size is 3 after three stores")
	_check(not hangar.store(a), "storing the same Valkren twice returns false")
	_check(hangar.size() == 3, "duplicate store does not grow the hangar")
	_check(not hangar.store(null), "storing null returns false")
	_check(hangar.size() == 3, "null store does not grow the hangar")
	_check(is_same(hangar.get_valkren(a.id), a), "get_valkren returns the stored object itself")
	_check(hangar.get_valkren("missing_id") == null, "get_valkren of a missing id is null")

	var order: Array = hangar.list()
	_check(order.size() == 3 and is_same(order[0], a) and is_same(order[1], b) and is_same(order[2], c), "list keeps stored order")

	# copy_valkren returns an independent deep copy
	var copy: Valkren = hangar.copy_valkren(a.id)
	_check(copy != null, "copy_valkren returns a Valkren")
	if copy != null:
		_check(not is_same(copy, a) and copy.id != a.id, "copy_valkren is a new object with a new id")
		_setup_ok(copy.unequip_armor("body"), "copy body armor removed")
		_check(not copy.armor.has("body"), "copy lost its body armor")
		var stored_a: Valkren = hangar.get_valkren(a.id)
		_check(stored_a.armor.has("body"), "stored Valkren keeps body armor after copy edit")
	_check(hangar.copy_valkren("missing_id") == null, "copy_valkren of a missing id is null")
	_check(hangar.size() == 3, "copy_valkren does not add to the hangar")

	# take removes and returns the stored object
	var taken: Valkren = hangar.take(b.id)
	_check(is_same(taken, b), "take returns the stored Valkren")
	_check(hangar.get_valkren(b.id) == null, "get_valkren after take is null")
	_check(hangar.size() == 2, "size is 2 after take")
	_check(hangar.take(b.id) == null, "take of an already taken id is null")

	# remove
	_check(not hangar.remove("missing_id"), "remove of a missing id returns false")
	_check(hangar.remove(a.id), "remove of a stored id returns true")
	_check(hangar.get_valkren(a.id) == null and hangar.size() == 1, "removed Valkren is gone")

	# Serialization keeps ids and order
	var h2 := Hangar.new()
	h2.hangar_id = "round"
	_check(h2.store(_mk1()) and h2.store(_mk1()) and h2.store(_mk1()), "round-trip hangar stores three Valkren")
	var h2_ids: Array = []
	for v: Valkren in h2.list():
		h2_ids.append(v.id)
	var back: Hangar = Hangar.from_dict(h2.to_dict())
	_check(back != null, "Hangar.from_dict returns a Hangar")
	if back != null:
		_check(back.hangar_id == "round", "round trip keeps hangar_id")
		var back_ids: Array = []
		for v: Valkren in back.list():
			back_ids.append(v.id)
		_check(back_ids == h2_ids, "round trip keeps Valkren ids and order")
		_check(back.get_valkren(h2_ids[0]) != null and back.get_valkren(h2_ids[0]).model_id == "standard_mk1", "round trip Valkren keeps model_id")

	# Hangars test registry
	var t1: Hangar = Hangars.test()
	_check(t1 != null, "Hangars.test() returns a Hangar")
	if t1 != null:
		_check(t1.hangar_id == "test", "test hangar id is test")
		_check(t1.size() == 1, "test hangar holds one Valkren")
		var only: Array = t1.list()
		_check(only.size() == 1 and (only[0] as Valkren).model_id == "standard_mk1", "test hangar Valkren is standard_mk1")
		var t2: Hangar = Hangars.test()
		_check(is_same(t1, t2), "second Hangars.test() call returns the same Hangar")
		Hangars.reset()
		var t3: Hangar = Hangars.test()
		_check(t3 != null and not is_same(t1, t3), "after Hangars.reset() a new test Hangar is built")

	print("HANGAR SUMMARY: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
