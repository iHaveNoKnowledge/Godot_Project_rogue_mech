class_name MechHands
extends RefCounted
## The hands of a mech that has no WeaponManager: allies, enemies, parked and war mechs. ValkrenSpawner.dress
## gives every such mech one. What it holds and how (one hand or two) is asked of its Valkren; this only draws
## it and carries the moment's aim. MechaAnimation reads it by the same names as the player's WeaponManager,
## so every mech poses its arms by one set of rules.

const META_KEY := "mech_hands"
const HANDS := ["right", "left"]

var mecha: Node3D = null
var valkren: Valkren = null
var fire_left_holding := false
var fire_right_holding := false
var aim_point := Vector3.ZERO

var left_hand: WeaponPart:
	get:
		return valkren.held("left")
var right_hand: WeaponPart:
	get:
		return valkren.held("right")

var _two_hand := ""


## Hangs `v` in the hands of `mech` and draws it.
static func attach(mech: Node3D, v: Valkren) -> MechHands:
	var hands := MechHands.new()
	hands.mecha = mech
	hands.valkren = v
	mech.set_meta(META_KEY, hands)
	hands.redraw()
	return hands


static func of(mech: Node) -> MechHands:
	return mech.get_meta(META_KEY) as MechHands if mech != null and mech.has_meta(META_KEY) else null


## Draws the held weapons and settles the grip. Call after the Valkren's weapons change.
func redraw() -> void:
	valkren.settle_hands()
	_two_hand = valkren.two_hand_mount()
	for hand: String in HANDS:
		var weapon := valkren.held(hand)
		if weapon != null or mount_of(hand) != null:
			WeaponVisualFactory.mount_hand(mecha, hand, weapon, FrameHandPose.MOUNT_PREFIX + hand)


## The drawn weapon in `hand`, or null.
func mount_of(hand: String) -> Node3D:
	var side := hand.capitalize()
	return mecha.get_node_or_null("Arm%s/Forearm%s/%s%s" % [side, side, FrameHandPose.MOUNT_PREFIX, hand]) as Node3D


## Puts `item` in `hand` in place of what it held (which goes to the carry).
func swap(hand: String, item: WeaponItem) -> void:
	valkren.stow(hand)
	valkren.equip_weapon(hand, item)
	redraw()


## The guns come up on the aim line while `target` is within `reach`.
func track(target: Node3D, reach: float) -> void:
	var on := target != null and is_instance_valid(target) \
			and mecha.global_position.distance_to(target.global_position) <= reach
	fire_left_holding = on
	fire_right_holding = on
	aim_point = target.global_position + Vector3(0.0, 3.0, 0.0) if on else Vector3.ZERO


func is_two_hand_gripped_hand(hand: String) -> bool:
	return _two_hand == hand


func _hand_usable(hand: String) -> bool:
	var health: Node = mecha.get_node_or_null("HealthSystem")
	return health == null or not health.has_method("is_part_destroyed") or not health.is_part_destroyed("arm_" + hand)
