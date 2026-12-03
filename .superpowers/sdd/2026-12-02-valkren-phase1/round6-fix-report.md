# Round 6 fix: refuse two-hand pick when carry is full
Commit: 0b95285c
Code: scripts/ui/training_room_controller.gd set_hand_weapon (carry check ~line 494), _holster_needs_more_room, REFUSE_CARRY_FULL, _refusal_text; _forget_holstered removed, _mirror_holstered_hands no longer drops.
Test: test/unit/training_room_valkren_verify.gd _check_carry_full_refusal
RED (757eb776 behaviour):
TRAINING_VALKREN_FAIL: carry-full: two-hand pick with a full carry is refused
TRAINING_VALKREN_FAIL: carry-full: the left weapon stays in its hand
TRAINING_VALKREN_FAIL: carry-full: the previous right weapon is still in the hand
TRAINING_VALKREN_FAIL: carry-full: WeaponManager is untouched
TRAINING_VALKREN_FAIL: carry-full: the status says carry full
TRAINING_VALKREN SUMMARY: 78 checks, 5 failed
GREEN:
TRAINING_VALKREN SUMMARY: 78 checks, 0 failed
Full suite: GODOT_EXE=... ./run_tests.sh exit 0
