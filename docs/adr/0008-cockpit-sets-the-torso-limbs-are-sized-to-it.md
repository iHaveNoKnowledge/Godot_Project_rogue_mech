# ADR 0008: The cockpit sets the torso's size; limbs are sized to it

Status: Accepted (owner, 2026-12-16). Amends ADR 0007 for mechs wearing re-authored armour.

## Context
A pilot has to fit in the cockpit, so its tub has one fixed size (about 1.35 m wide and 2.6 m deep in
mecha-local metres). On ADR 0007's limb lengths the torso around it looked too big for the arms and legs.
The owner decided that the cockpit is the base measure: it is never resized to fix proportions, the limbs are.

## Decision
- The cockpit tub, the body frame and the body armour keep their size.
- `ArmorPart.limb_scale` (arm and leg armour) sizes a limb: frame, armour, joint spacing and the held
  weapon together. Longer legs raise the hips, and the body stands on them.
- `shoulder_half_span` and `hip_half_span` may go past ADR 0007's ranges to keep gaps around bigger limbs.
- First users: WA-45 Bulwark and WA-38 Drover, limbs 1.25, shoulders 1.55, hips 0.95.

## Consequences
- These mechs stand higher than the others (hips at 3.75 instead of 3.00). `rest_lift` and the collision
  capsule follow; the same clip turns the joints by the same angles but takes longer strides.
- Other armour and bare frames stay on ADR 0007's layout. Making 1.25 the layout for every frame is open:
  it needs the Standard frame off its skinned model first (frame shapes spec 4.4 step 4).
- Gameplay numbers (melee reach, move speed) are not changed by `limb_scale`.
- Pinned by `test/unit/wanzer_armor_sets_verify`.
