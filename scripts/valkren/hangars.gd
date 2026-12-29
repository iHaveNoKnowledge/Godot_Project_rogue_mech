class_name Hangars
extends RefCounted
## Static registry of named hangars. The test and enemy hangars are built once from their seed
## resource by mass-producing each listed model, and cached until reset(). A model that fails
## to produce is skipped with push_error, and the partial hangar is cached.

const TEST_SEED := "res://resources/hangars/test_hangar.tres"
const ENEMY_SEED := "res://resources/hangars/enemy_hangar.tres"

static var _test_hangar: Hangar = null
static var _enemy_hangar: Hangar = null


## The test Hangar, built on first call from TEST_SEED. Null when the seed cannot load.
static func test() -> Hangar:
	if _test_hangar == null:
		_test_hangar = _build(TEST_SEED)
	return _test_hangar


## The enemy Hangar: one mass-production model per enemy archetype, built on first call from ENEMY_SEED.
static func enemy() -> Hangar:
	if _enemy_hangar == null:
		_enemy_hangar = _build(ENEMY_SEED)
	return _enemy_hangar


## A fresh copy of the enemy model for `archetype`. Null when the hangar has none.
static func enemy_copy(archetype: int) -> Valkren:
	var hangar := enemy()
	if hangar == null:
		return null
	for v: Valkren in hangar.list():
		if v.archetype == archetype:
			return v.copy()
	return null


static func _build(seed_path: String) -> Hangar:
	var seed_res := load(seed_path) as HangarSeed
	if seed_res == null:
		push_error("Hangars: cannot load seed %s" % seed_path)
		return null
	var h := Hangar.new()
	h.hangar_id = seed_res.hangar_id
	for model_id: String in seed_res.model_ids:
		var v: Valkren = Valkren.mass_produce(model_id)
		if v == null:
			push_error("Hangars: model %s did not produce" % model_id)
			continue
		h.store(v)
	return h


## Drops the cached hangars; the next call rebuilds them.
static func reset() -> void:
	_test_hangar = null
	_enemy_hangar = null
