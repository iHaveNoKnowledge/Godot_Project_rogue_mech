# ADR 0012: Each player mech owns its gear

Date: 2026-12-27. Status: accepted (owner: "so that later we can tell whose mech is whose, and states never overwrite each
other"). First step of phase 3 of `docs/superpowers/specs/2026-12-02-valkren-assembly-and-hangars-design.md`.

## Context
The campaign kept one shared set of equipment variables in `GlobalData.weapons`. Switching mechs copied values into and
out of it, field by field, and saved it to whichever mech was active.
- `frame_upgrade_level`, `power_core_id`, `frame_bindings` and `part_hit_meta` were not copied, so all mechs shared them.
- A new build started with the last mech's modules, scrap patches and wraps still in the set.
- While the customize page had another berth open, a save of "the active mech" wrote that berth's gear over it. Several
  screens carried code to put it back.
- War Mode read and wrote the campaign's set, and equipping something in its hangar wrote the campaign save.

## Decision
- **`MechGear`** holds everything one open mech wears and carries. `GlobalData.weapons.worn` is the open mech's.
  The old names (`GlobalData.weapons.part_damage`, ...) forward to it, so the systems that read them did not change.
- **Opening another mech puts another `MechGear` there** (`HangarManager.load_mech_state`). Nothing is copied between
  mechs, and a reference kept to one mech's data never reaches another.
- **Gear knows its berth** (`mech_id`) and is only ever saved to it. A build without a berth (a new registration, a
  template design) is a draft (`is_draft`) and is saved to none.
- **The four shared values are per mech** (spec, 10.5). Mechs from older saves keep the level and core that all shared.
- **War Mode is a sandbox** (`GlobalData.begin_sandbox` / `end_sandbox`): a copy of the test hangar's mech, a stash and
  hangar of its own, no saving. The campaign's come back untouched. This is section 11 of the spec.
- **The save stays at schema 1.** New keys only: the four values on each berth, and `worn_mech_id`.

## Still open in phase 3
- The hangar's berths are still dictionaries; ally and reserve mechs become `Valkren` copies when they spawn, and the
  player's grip and arm power already use `Valkren`'s rules. Storing the berths as `Valkren` objects, save schema 2, and
  removing the forwarding names are the next steps.

Pinned by `player_mech_ownership_verify`.
