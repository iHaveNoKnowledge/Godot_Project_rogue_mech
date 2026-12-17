# Valkren Assembly and Hangars — Design

Date: 2026-12-02. Status: draft for the design owner's approval.

## 1. Intent

Mech code today is tangled: the mech the player uses is one set of global variables
(`GlobalData.weapons`: `equipped_frames`, `equipped_parts`, `part_damage`, `frame_modules`,
`attachments`, `weapon_loadout`, `equipped_backpack`, `scrap_patches`), and 39 scripts read or write
it directly (health, repair, HUD, every hangar panel, loot, saves, board, war). The hangar roster
(`HangarManager`) stores each parked mech as a dictionary snapshot and copies it in and out of those
globals when the player switches. Enemies (`enemy_dummy`), allies (`ally_dummy`,
`backup_mech_spawner`) and the Training Room (`training_room_controller`) each assemble mechs their
own way.

The design owner wants a modular structure instead: one way to build a mech, one object that is the
mech, places that store mechs, and game modes that only take mechs from those places.

## 2. Goals

1. **Valkren object.** A typed object that is one mech: its frames, the modules in each frame, its
   armor, backpack and weapons, and the condition of each part. It can be created empty.
2. **Assembly methods.** Installing and removing parts are methods on the Valkren (used by the
   hangar's customize page to build from salvaged, researched or found parts). Each method checks the
   rules and reports why a part does not fit.
3. **Mass production.** A factory function builds a complete standard Valkren from a named model
   (a recipe: which part goes in each slot). It creates an empty Valkren and runs the same assembly
   methods, so there is one path that installs parts.
4. **Hangars.** One `Hangar` class that stores Valkren objects. Three instances: the player's hangar,
   the enemy hangar, and a test hangar.
5. **Game modes take mechs from hangars.** Player-side battle, the repair screen and campaign
   training use the player's hangar; the Training Room uses the test hangar; enemy spawns use the
   enemy hangar.
6. **One scene builder.** A spawner turns a Valkren into a mech node (model, weapons, stats). The mech
   node and its systems read their own Valkren, never a global.

## 3. Non-goals

- No change to combat feel, balance numbers, or the catalogs' content.
- No new UI design. Existing hangar panels keep their layout; only where they read and write data
  changes.
- Gameplay meaning of the enemy hangar (finite stock vs. a list of models to copy) is not decided
  here. The code supports both (section 7.4); the first version copies.
- Armor drawn on the skinned frame model (armor plates attached to skinned bones) is separate work.

## 4. Anti-goals (would make this a failure even if it works)

- A second global "current mech" that replaces `GlobalData.weapons` under another name.
- More than one code path that installs a part (for example mass production writing fields
  directly).
- A phase that leaves the game unplayable or `./run_tests.sh` failing.
- Old saves that no longer load.

## 5. Approaches considered

- **A. Typed classes (chosen).** `Valkren` and its part items are Godot `Resource` classes with
  methods. The test hangar can be authored as `.tres` in the editor. Saves go through `SaveGameIO`
  as dictionaries via `to_dict()` / `from_dict()`. Costs a converter both ways.
- **B. Plain dictionaries** (like today's `HangarManager` snapshots). Easiest to save, but no types:
  a misspelled key is never caught, and test mechs would be written as code. Rejected.
- **C. Keep the globals as "the active mech" and wrap them.** Smallest change, but the 39 readers
  keep reading globals, so the tangle stays. Rejected: it works against the reason for the change.

The design owner chose A, with the shape described in section 6.

## 6. The objects

### 6.1 Part items (instances)

A part item is one physical piece the player can own. It has a unique id, a reference to its
definition, and its own condition. The definition stays where it is today (catalog entries,
`ArmorPart`, `WeaponPart`, module table).

| Item | Definition it points at | Condition it carries |
|---|---|---|
| `FrameItem` | `frame_catalog` entry id (`frame_arm_left_01`, ...) | frame damage 0..1 |
| `ModuleItem` | `FrameModuleSystem` module id | none for now |
| `ArmorItem` | `armor_catalog` entry id / `ArmorPart` path | armor damage 0..1, durability, upgrade level (today's armor instance fields) |
| `BackpackItem` | backpack definition id | none for now |
| `WeaponItem` | `WeaponPart` resource path | durability, ammo (today's weapon state) |

Rules:
- **One owner.** An item is in exactly one place: a part inventory or one Valkren. Installing moves it
  in, removing moves it out.
- **Condition travels with the item.** A damaged arm frame moved to another Valkren is still damaged.
  This replaces the slot-keyed `part_damage` dictionary.

### 6.2 Valkren

```gdscript
class_name Valkren extends Resource
var id: String                 # unique
var display_name: String
var model_id: String           # mass-production model it came from, "" if custom-built
var frames: Dictionary         # slot -> FrameItem   (slots: body, arm_left, arm_right, leg)
var modules: Dictionary        # slot -> Array[ModuleItem], one entry per socket (null = empty)
var armor: Dictionary          # slot -> ArmorItem
var backpack: BackpackItem
var weapons: Dictionary        # left, right, shoulder_left, shoulder_right -> WeaponItem; carry -> Array
var scrap_patches: Dictionary  # slot -> patch data (today's format)
var archetype: int             # AI fighting style when an AI drives it (today's roster field)

func _init() -> void                  # empty Valkren: no parts
# Assembly. Each returns a Result {ok: bool, reason: String}; on failure nothing changes.
func install_frame(slot, item) / remove_frame(slot) -> FrameItem
func install_module(slot, socket, item) / remove_module(slot, socket) -> ModuleItem
func equip_armor(slot, item) / unequip_armor(slot) -> ArmorItem
func equip_backpack(item) / unequip_backpack() -> BackpackItem
func equip_weapon(mount, item) / unequip_weapon(mount) -> WeaponItem
# Queries
func is_complete() -> bool            # body + leg frames present (today's REQUIRED_WALKING_FRAMES)
func frame_type() -> String           # shared frame type, or "" when mixed (decides the skinned model)
func stats() -> Dictionary            # frames + modules + armor + backpack (moves from LoadoutSystem / FrameModuleSystem math)
func to_loadout() -> Dictionary       # PartMeshManager.refresh_from_loadout() input, for drawing
func to_dict() -> Dictionary / static from_dict(d) -> Valkren
static func mass_produce(model_id: String) -> Valkren
```

Assembly rules (moved from where they live today, not new):
- Frame slot must match the frame's slot (`arm_left` frame only in `arm_left`).
- Module socket count per frame from `FrameModuleSystem.get_socket_count`; module category must be
  compatible with the slot (`is_slot_compatible`).
- Armor slot must match; armor needs a frame in that slot.
- Weight: total carried weight within capacity from frames' `carry_bonus` (today's `LoadoutSystem`).
- Removing a frame first removes what depends on it (its modules and armor go back to the caller as
  items), so nothing is left mounted on a missing frame.

### 6.3 Mass-production models

A model is data: `MassProductionModel` resource (`res://resources/valkren_models/*.tres`) listing, per
slot, the frame catalog id, module ids, armor catalog id, plus backpack and weapons. Example:
`standard_mk1` = every slot "Standard ..." frame, the standard module set, the standard armor set.

`Valkren.mass_produce("standard_mk1")` = `Valkren.new()`, then for each recipe entry create a fresh item
and call the matching assembly method. A recipe that breaks a rule fails loudly (a model must be a
legal mech); a unit test produces every model.

### 6.4 Hangar

```gdscript
class_name Hangar extends RefCounted
var hangar_id: String          # "player", "enemy", "test"
func store(v: Valkren) -> bool
func get_valkren(id: String) -> Valkren   # the stored object (edits persist)
func copy_valkren(id: String) -> Valkren  # deep copy with new ids (sandbox, templates)
func take(id: String) -> Valkren          # removes it from the hangar
func list() -> Array[Valkren]
func remove(id: String) -> bool
func to_dict() / static from_dict(d)
```

`Hangars` (one small registry, owned by the run state) holds the three instances:
`Hangars.player()`, `Hangars.enemy()`, `Hangars.test()`.

- **Player hangar:** saved in the run save. Keeps today's roster features as Valkren fields or
  hangar metadata: berth slot, assigned pilot, capacity (convoy berths), active Valkren id.
- **Test hangar:** built at load from a `.tres` list of Valkren (or mass-production model ids). Not
  saved; the Training Room never changes it.
- **Enemy hangar:** filled from mass-production models (one per enemy archetype, from today's
  `enemy_dummy` per-archetype tables). Not saved in the first version.

### 6.5 Spawner

```gdscript
class_name ValkrenSpawner extends RefCounted
static func spawn(v: Valkren, side: String, parent: Node) -> Node3D
```

Instantiates the right mech scene for the side (player `mecha_base.tscn` + controller, enemy/ally
dummies), sets `mecha.valkren = v`, draws it (`PartMeshManager.refresh_from_loadout(v.to_loadout())`;
the frame type picks the skinned model as today), mounts weapons and backpack, applies stats. This is
where `MechFactory`'s job ends up.

### 6.6 Who uses which hangar

| Mode | Hangar | Object used |
|---|---|---|
| Player battle (campaign) | player | the stored Valkren (damage persists) |
| Repair screen / customize page | player | the stored Valkren the player picks |
| Campaign training | player | a copy (training damage does not persist) |
| Training Room (sandbox) | test | a copy |
| Enemy spawn | enemy | a copy of the model's Valkren |
| Ally spawn | player (parked mechs with AI pilots) | a copy (ally damage is not written back, as today; see 10.4) |
| War Mode player | test | a copy (section 11) |

## 7. Runtime and data flow

### 7.1 During battle
Systems on the mech read `mecha.valkren` (or a small accessor on the mech) instead of
`GlobalData.weapons`. Damage writes the hit part item's condition. Because player battles use the
stored object, there is no copy-back step after battle.

### 7.2 Save
`SaveGameIO` writes `Hangars.player().to_dict()` and the part inventory. `CURRENT_SCHEMA_VERSION`
goes from 1 to 2. Loading a version 1 save converts: each `hangar_mechs` snapshot becomes a Valkren
(frames, parts, damage, modules, backpack, weapons, scrap patches mapped field by field), and the
working-set globals of the active mech become the active Valkren. Converter is tested against a
saved version 1 file.

### 7.3 Part inventory
Today's scattered owned-part lists (`armor_inventory`, weapon inventory, module stash, backpack
stash) become one `PartInventory` holding items. The customize page moves items between it and a
Valkren only through the assembly methods.

### 7.4 Enemy hangar semantics
Code supports both: `copy_valkren` (templates, first version) and `take` (finite stock, later, if
the design owner wants enemies to be limited and produced, e.g. by `war_production_queue`).

## 8. Phases (each leaves the game playable and the suite green)

1. **Core + Training Room.** `Valkren`, part items, assembly methods, `MassProductionModel` +
   `standard_mk1`, `Hangar`, `Hangars.test()`, `ValkrenSpawner` (drawing + weapons). The Training
   Room spawns its player and AI from the test hangar; its loadout dropdowns edit a copied Valkren
   through assembly methods. Nothing else changes; no save change.
2. **Enemies and allies.** Enemy archetypes become mass-production models in the enemy hangar;
   `enemy_dummy` / `ally_dummy` / `backup_mech_spawner` spawn through `ValkrenSpawner`. `MechFactory`
   / `MechBlueprint` energy tables become model data.
3. **Player side.** Player hangar replaces `HangarManager` snapshots and the `GlobalData.weapons`
   working set; migrate the 39 readers one subsystem at a time (health/damage, weapons, repair,
   HUD, each hangar panel, loot, board/war); save schema 2 with converter. `GlobalData.weapons`
   working-set fields are removed at the end of this phase, not wrapped.

Phase 3 is the largest and is planned separately when phase 2 is done.

## 9. Testing

- Unit tests per class: assembly rules (each failure reason), one-owner moves, condition travels with
  an item, `is_complete`, `frame_type` (mixed -> ""), `to_dict`/`from_dict` round trip,
  `mass_produce` for every model, hangar store/get/copy/take.
- Spawner test: a Valkren spawns a mech whose drawn loadout and weapons match it (Standard frame
  -> skinned model).
- Training Room test (existing `training_room_verify`) keeps passing on the new path.
- Phase 3: save converter test on a version 1 save file; each migrated subsystem keeps its tests.

## 10. Decisions from the builder check

Answers to a reviewer's read of this document. "Call" = decided by the author (Claude) as the default
that keeps current gameplay; the design owner can override any of them.

1. **Training Room AI in phase 1 (call).** Phase 1 moves only the Training Room's player mech onto
   the test hangar. Its AI keep today's path until phase 2, when enemy models exist. The AI TYPE
   picker keeps its six archetype entries in both phases (no UI change); in phase 2 each entry maps
   to that archetype's enemy model.
2. **Enemy model variation (call).** One mass-production model per enemy archetype (its frames,
   modules, base armor, weapons). Today's spawn-time variation (faction tier picks the armor, heavy
   archetype takes the heaviest plate, faction/role/archetype paint, archetype body scale, simple /
   full / boss / ace / tank scene) is applied at spawn on the copy: armor through `equip_armor`,
   paint/scale/scene as `ValkrenSpawner.spawn()` parameters. Enemy armor and HP stay exactly as today
   (balance non-goal). Archetype combat tables (AI states, damage, ammo, shield, energy) stay
   archetype data in `MechBlueprint`; the Valkren holds parts only. Enemy weapon visuals come from
   the model.
3. **Board patrol mechs (call).** In phase 2, a patrol pilot's saved `mech_loadout` is converted to
   a Valkren at spawn (no save change in phase 2). Storing patrol mechs as Valkren moves to phase 3
   with the save schema change.
4. **Allies and the reserve mech (call).** Phase 2 converts a `HangarManager` snapshot into a
   Valkren copy when an ally or reserve mech spawns. Ally battle damage keeps today's rule (not
   written back; only destruction removes the berth): allies use a copy, not the stored Valkren.
   The table in 6.6 is read accordingly. In phase 3, boarding a reserve mech makes that Valkren the
   one the player drives.
5. **Per-mech state (call).** `chassis_id`, `attachments`, the carried ammo allocation
   (`weapon_loadout.ammo`), `frame_bindings`, `power_core_id` and `frame_upgrade_level` are Valkren
   fields, and `stats()` includes them (chassis speed, weight limit, movement type, grip; attachment
   weight; ammo weight). `part_hit_meta` moves onto the hit part item's condition. `frame_type()`
   does not replace `chassis_id`; whether chassis stays as a concept is a later design question.
6. **War Mode.** In scope: its mechs read `GlobalData.weapons` today, so removing the globals would
   break it. Its AI spawn through `ValkrenSpawner` in phase 2. Its player moves to a test-hangar
   copy in phase 2 as well (section 11), since that needs no player hangar.
7. **Research / technology rules (call).** One rule engine on the Valkren. The assembly methods
   check mech-internal rules: the ones in 6.2, plus frame technology support with bridge modules and
   "a hand weapon needs an intact arm" (from `LoadoutSystem.validate_equip_request`). "Has the player
   researched this technology" is an ownership rule, passed in as an optional policy object: the
   customize page passes the player's research policy; mass production passes none, so enemy models
   never depend on the player's research.
8. **Campaign training (answered).** Not a mode that exists. The design owner's rule is recorded for
   when it is built: a training mode inside the campaign uses a copy from the player hangar. Not part
   of phases 1–3.
9. **Parts outside the catalogs (call).** An item either points at a catalog id or carries an inline
   definition (the dictionary it has today), so legacy, salvaged, generated (`park_ally_mech`) and
   war-event parts load with the same stats. The converter does not remap them to catalog entries.
   A uid shared by two berths stays with the first berth; the others get a duplicate item with a new
   uid.

## 11. War Mode (decided by the design owner)

War Mode is entered from the main menu, outside the campaign. Its player takes a copy from the test
hangar, like the Training Room, and never touches the campaign mechs. (Today it uses the player's
current campaign mech; that link is removed.) Its AI spawn from the enemy hangar's models.

## 12. Left to the builder

- File locations (`scripts/valkren/` suggested) and exact method signatures.
- The `Result` shape for assembly failures.
- How hangar metadata (berth, pilot, active id) is split between `Hangar` and `Valkren`.
- Order of subsystem migration inside phase 3.
