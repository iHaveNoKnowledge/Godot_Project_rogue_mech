class_name ValkrenSpawner
extends RefCounted
## Draws a Valkren on a mech: frames and armor through PartMeshManager, hand weapons
## through WeaponManager, and the backpack visual. Shoulder and carry weapon visuals stay
## with their current owners until the phase 3 work.

const PLAYER_SCENE := "res://scenes/mecha/mecha_base.tscn"
const META_KEY := "valkren"
## Hands dress() writes to WeaponManager unless options["hands"] says otherwise.
const DEFAULT_HANDS := ["left", "right"]


## Creates a mech for `side` at `at` under `parent` and dresses it with `v`.
## Only the "player" side exists in phase 1; other sides return null.
static func spawn(v: Valkren, side: String, parent: Node, at: Vector3) -> Node3D:
	if side != "player":
		push_error("ValkrenSpawner: side '%s' is not supported before phase 2" % side)
		return null
	if v == null:
		push_error("ValkrenSpawner: cannot spawn a null Valkren")
		return null
	var packed := load(PLAYER_SCENE) as PackedScene
	if packed == null:
		push_error("ValkrenSpawner: player mech scene missing")
		return null
	var mech := packed.instantiate() as Node3D
	if mech == null:
		push_error("ValkrenSpawner: player mech scene is not a Node3D")
		return null
	mech.add_to_group("player")
	mech.position = at
	parent.add_child(mech)
	dress(mech, v)
	return mech


## Applies `v` to an existing mech. Returns false when the mech has no PartMeshManager.
static func dress(mecha: Node3D, v: Valkren, options: Dictionary = {}) -> bool:
	if mecha == null or v == null:
		return false
	mecha.set_meta(META_KEY, v)
	var paint: Color = options.get("paint", Color(0, 0, 0, 0))

	var pmm: Node = mecha.get_node_or_null("PartMeshManager")
	if pmm == null or not pmm.has_method("refresh_from_loadout"):
		return false
	pmm.call("refresh_from_loadout", v.to_loadout(paint))

	var wm: Node = mecha.get_node_or_null("WeaponManager")
	if wm != null:
		# Only the listed hands are written; the others keep whatever WeaponManager holds.
		var hands: Array = options.get("hands", DEFAULT_HANDS)
		if "left" in hands:
			var left_item: WeaponItem = v.weapons.get("left", null) as WeaponItem
			wm.set("left_hand", left_item.weapon() if left_item != null else null)
		if "right" in hands:
			var right_item: WeaponItem = v.weapons.get("right", null) as WeaponItem
			wm.set("right_hand", right_item.weapon() if right_item != null else null)
		if wm.has_method("_update_weapon_visuals"):
			wm.call("_update_weapon_visuals")

	var bp_def: Dictionary = {}
	if v.backpack != null:
		bp_def = v.backpack.definition()
	BackpackVisualFactory.mount_backpack(mecha, bp_def)
	return true


## The Valkren a mech was dressed with, or null.
static func valkren_of(mecha: Node) -> Valkren:
	if mecha == null or not mecha.has_meta(META_KEY):
		return null
	return mecha.get_meta(META_KEY) as Valkren
