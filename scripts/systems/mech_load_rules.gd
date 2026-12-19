class_name MechLoadRules
extends RefCounted
## Pure, stateless weight-vs-Leg-Unit rules (plan Step 3).
## speed_multiplier() is the single formula; callers own the state they feed it.

const OVERWEIGHT_HARD_LIMIT := 1.5   # over 150% of capacity: cannot deploy
const PENALTY_PER_OVER_RATIO := 1.5  # speed loss per 100% over capacity
const SPEED_FLOOR := 0.3


## ratio <= 1 -> 1.0. Above it, speed drops by PENALTY_PER_OVER_RATIO per unit of
## excess ratio, floored at SPEED_FLOOR. capacity <= 0 means "no leg data": returns 1.0
## so the caller can fall back to its own default.
static func speed_multiplier(total_weight: float, leg_capacity: float) -> float:
	if leg_capacity <= 0.0:
		return 1.0
	var ratio := maxf(total_weight, 0.0) / leg_capacity
	if ratio <= 1.0:
		return 1.0
	return clampf(1.0 - (ratio - 1.0) * PENALTY_PER_OVER_RATIO, SPEED_FLOOR, 1.0)


static func is_over_hard_limit(total_weight: float, leg_capacity: float) -> bool:
	if leg_capacity <= 0.0:
		return false
	return total_weight > leg_capacity * OVERWEIGHT_HARD_LIMIT
