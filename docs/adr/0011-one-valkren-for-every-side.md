# ADR 0011: One Valkren class builds the mech of every side, at one size

Date: 2026-12-27. Status: accepted (owner). Carries out phase 2 of
`docs/superpowers/specs/2026-12-02-valkren-assembly-and-hangars-design.md` for enemies, allies, the reserve mech and
the war AI. Phase 3 (the campaign player's own working set, `GlobalData.weapons`) starts with ADR 0012.

## Context
`Valkren` and `ValkrenSpawner` existed, but only the Training Room player used them. Enemies, allies, the reserve mech
and war mechs each assembled their own body, weapons and size, so a rule added to one side was missing on the others.
The same Standard mech stood 8.41 m (Training Room, reserve, war: root 1.382), 6.99 m (ally: 1.15), 6.08 m (battle
player and most enemies: 1.0), 6.27 m (support: 1.03) or 6.69 m (heavy: 1.10).

## Decision
- **`Valkren` owns what a mech is and does with it**: parts, arm power, and the grip rule of ADR 0010
  (`arm_power_of`, `two_hand_side`, `settle_hands`). No side has its own copy.
- **`ValkrenSpawner.dress()` is the only builder.** It sets the size, the joint and socket tree, frames, armor, hand
  weapons and backpack. A side adds its driver (input or AI) and its combat tables, nothing else.
- **`MechHands`** holds the weapons of a mech without a `WeaponManager`; `MechaAnimation` reads both by the same names.
- **Enemies come from the enemy hangar** (`Hangars.enemy()`): one `MassProductionModel` per archetype with its frames,
  chassis and weapons. The faction's armor and paint go on the copy at spawn, as before.
- **Allies and the reserve mech** are Valkren copies of their berth (`Valkren.from_snapshot`).
- **`MechaScaleSystem.ROOT_SCALE` is 1.0 and the only size**, written by `dress()`. The per-archetype scale table and the
  scales in the scenes are gone. Mechs still differ in height by the frames they wear (Heavy legs stand taller).

## Consequences
- An enemy or ally fielding a heavy gun holds it by its own arm power.
- `WeaponManager` asks the mech's own Valkren for arm power, so the Training Room no longer reads the campaign mech's arms.
- The pelvis easing constants were tuned at 1.382 and made the legs twitch at 1.0; they are now set for 1.0.
- **A hit is the held weapon's damage times the mech's `damage_scale`** (`Valkren.hit_damage`). The weapon owns its
  damage, the enemy model (`MassProductionModel.damage_scale`) owns the difficulty, the AI owns the pace of fire. The
  player's side is 1.0. The scales are set so every enemy hits as hard as before (Heavy: 75 x 0.67 = 50). Magazine,
  reload, tracer and damage type are still the archetype's (`MechBlueprint`).
- An enemy's torso wears a torso plate. The body catalog also lists the head plates (ADR 0001), and the lightest entry
  was one: the lightest torso plate has 22 HP instead of 20.
- Enemy AI is unchanged. Heavy and Support enemies have a smaller body (and hitbox) than before.
- Pinned by `valkren_one_class_verify`.
