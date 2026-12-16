---
name: formal-blueprint-gate
description: Bounded exhaustive check that a genuine (level 2) Inner Frame module never enters the module inventory without its blueprint. Use when a change touches CampaignResearch blueprints, fabricate_genuine, loot_module_id, the loot module branch in loot_system.gd, or the research save/load in save_game_io.gd, and before claiming the blueprint gate still holds.
---

# Formal check: the blueprint gate

## The property

Harm it prevents: a player gets a genuine module they never earned by researching its blueprint.

At every reachable state, every genuine module in `GlobalData.weapons.module_inventory` has its blueprint owned (`CampaignResearch.has_blueprint`). Credits and data cores never go negative.

## What is checked, and how

`test/formal/blueprint_gate_model_check.gd` replays every operation sequence of length up to 4 over 8 operations, from a clean state, on the real functions:

| Operation | Real code it calls |
|---|---|
| `blueprint_stride`, `blueprint_drive` | `CampaignResearch.research_blueprint` |
| `fabricate_stride`, `fabricate_drive` | `CampaignResearch.fabricate_genuine` |
| `loot_stride`, `loot_drive` | `CampaignResearch.loot_module_id`, then the append that `scripts/systems/loot_system.gd` does |
| `research_raptor` | `CampaignResearch.research("raptor_1")`, which grants the factory blueprint |
| `save_load` | `CampaignResearch.serialize` then `deserialize` |

Scope: 2 genuine modules (`stride_servo_l`, `raptor_stride_drive`), 1 model, depth 4. The result is 4,681 sequences. Longer sequences are not checked.

## Run it

```
"$GODOT_EXE" --headless --path . --import
"$GODOT_EXE" --headless res://test/formal/blueprint_gate_model_check.tscn
```

- Exit 0, `FORMAL blueprint_gate: sequences=4681 depth=4 violations=0`: the property holds in scope.
- Exit 1, `PROPERTY FAILS. shortest counterexample: [...]`: the list is the shortest operation sequence that breaks it. Each name is in the table above.

## Read a failure

1. Replay the counterexample by hand in the game's terms. Is each step something a player can do, in that order?
2. If yes, it is a bug in the code the operation calls. Fix the code, not the check.
3. If no (for example the model resets state the game never resets), it is a modelling error. Fix the model and say what changed in it.
4. Never weaken the property to pass.

## Re-prove the check after a change to the code

Break the gate on purpose, then confirm the check fails. Both breaks were run at commit bd18f9a0:

- Delete the `has_blueprint` early return in `fabricate_genuine`: shortest counterexample `["fabricate_stride"]`.
- Make `loot_module_id` return the module id unconditionally: shortest counterexample `["loot_stride"]`.

Restore the file afterward (`git checkout -- scripts/systems/campaign_research.gd`) and rerun the check. It must pass.

## Coverage record

- Covered code: `scripts/systems/campaign_research.gd` (`research_blueprint`, `fabricate_genuine`, `loot_module_id`, `research`, `serialize`, `deserialize`, `has_blueprint`, `is_genuine`) and the module branch in `scripts/systems/loot_system.gd`.
- Not covered: the UI buttons (`scripts/ui/campaign_node_map.gd`), the module inventory's other writers, and sequences longer than 4 operations.
- Last in sync with the code at commit: `a0f949b2` (checked 2026-12-10: no covered code changed since bd18f9a0; the check passes, and the broken fabrication gate still fails).

Move the sync commit forward only after you confirm that the check still describes the covered code at the new commit: rerun it, and confirm that the operations table still matches the functions.
