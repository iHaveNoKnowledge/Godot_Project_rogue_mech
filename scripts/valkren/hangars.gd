class_name Hangars
extends RefCounted
## Static registry of named hangars. The test hangar is built once from its seed
## resource by mass-producing each listed model, and cached until reset(). A model that fails
## to produce is skipped with push_error, and the partial hangar is cached.

const TEST_SEED := "res://resources/hangars/test_hangar.tres"

static var _test_hangar: Hangar = null


## The test Hangar, built on first call from TEST_SEED. Null when the seed cannot load.
static func test() -> Hangar:
	if _test_hangar != null:
		return _test_hangar
	var seed_res := load(TEST_SEED) as HangarSeed
	if seed_res == null:
		push_error("Hangars.test: cannot load seed %s" % TEST_SEED)
		return null
	var h := Hangar.new()
	h.hangar_id = seed_res.hangar_id
	for model_id: String in seed_res.model_ids:
		var v: Valkren = Valkren.mass_produce(model_id)
		if v == null:
			push_error("Hangars.test: model %s did not produce" % model_id)
			continue
		h.store(v)
	_test_hangar = h
	return _test_hangar


## Drops the cached test hangar; the next test() call rebuilds it.
static func reset() -> void:
	_test_hangar = null
