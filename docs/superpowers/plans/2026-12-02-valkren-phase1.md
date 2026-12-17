# Valkren Phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the Valkren object (parts, assembly methods, mass production), the Hangar class with a
test hangar, and one spawner, and make the Training Room's player mech come from the test hangar.

**Architecture:** New typed classes under `scripts/valkren/`. A `Valkren` holds part items; every part
goes in through its assembly methods. `Valkren.mass_produce()` builds a model from a recipe resource
using those methods. `Hangars.test()` is seeded from a resource. `ValkrenSpawner` draws a Valkren on a
mech through the existing `PartMeshManager.refresh_from_loadout()`. The Training Room keeps its public
API; its dropdowns now edit a copied Valkren.

**Tech Stack:** Godot 4.6.2 GDScript; headless unit tests in `test/unit/` run by `./run_tests.sh`.

**Spec:** `docs/superpowers/specs/2026-12-02-valkren-assembly-and-hangars-design.md` (phase 1 of
section 8; decisions 10.1, 10.5, 10.7, 10.9 apply).

## Global Constraints

- Godot 4.6.2.stable only (AGENTS.md).
- Every GDScript change in `scripts/` gets a unit test in `test/unit/`; `./run_tests.sh` must exit 0
  after each task; each new test scene is added to `run_tests.sh`.
- Commit and push after each task. Commit messages end with the session's `Co-Authored-By` line.
- One install path: no code outside `Valkren`'s assembly methods writes `frames`, `modules`, `armor`,
  `backpack`, `weapons` or `carry` (spec section 4).
- No balance change: values come from the existing catalogs and systems.
- Phase 1 touches no save data and no other game mode. Training Room AI keep today's path (10.1).
- Slots: `body`, `arm_left`, `arm_right`, `leg` (`GlobalData.MECHA_SLOTS`). Weapon mounts: `left`,
  `right`, `shoulder_left`, `shoulder_right`, plus the `carry` list.
- Carry capacity = `GlobalData.FIELD_PACK_BASE_CAPACITY` (40.0) + each frame's `carry_bonus` +
  backpack `carry_bonus` (today's `LoadoutSystem.get_field_pack_capacity`). Carry weight = hand
  weapons + carry weapons; shoulder weapons do not count (today's `get_hand_carry_weight`).

## Review Focus

1. Removing a frame that still holds modules, armor or a hand weapon: every removed item comes back
   in `removed`; nothing is lost and nothing stays mounted (Task 2 test).
2. Installing into an occupied slot, socket or mount fails and changes nothing (Task 2 and 3 tests).
3. A part with an inline definition (not in any catalog) survives `to_dict`/`from_dict` with the same
   stats (Task 4 test).
4. Editing a copy never changes the stored Valkren; the Training Room never changes the test hangar
   (Task 5 and 7 tests).
5. `mass_produce` with an unknown model id, or a recipe that breaks a rule, returns null and reports an
   error instead of returning a half-built mech (Task 4 test).

---

### Task 1: Part items

**Files:**
- Create: `scripts/valkren/valkren_part.gd`, `scripts/valkren/frame_item.gd`,
  `scripts/valkren/module_item.gd`, `scripts/valkren/armor_item.gd`,
  `scripts/valkren/backpack_item.gd`, `scripts/valkren/weapon_item.gd`
- Test: `test/unit/valkren_part_items_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Produces:
  - `class_name ValkrenPart extends Resource`: `var uid: String`, `var inline_def: Dictionary`,
    `func kind() -> String`, `func definition() -> Dictionary` (returns `inline_def` when not empty),
    `func to_dict() -> Dictionary` (always has `"kind"`, `"uid"`, `"inline_def"`),
    `static func from_dict(d: Dictionary) -> ValkrenPart` (dispatches on `"kind"`; unknown kind -> null),
    `static func new_uid(prefix: String) -> String` (calls `GlobalData._new_uid(prefix)`).
  - `class_name FrameItem extends ValkrenPart`: `var catalog_id: String`, `var slot: String`,
    `var damage: float = 0.0`; `static func from_catalog(frame_id: String) -> FrameItem` (finds the slot
    by searching `GlobalData.frame_catalog`; null if absent); `func frame_type() -> String`
    (`definition()["type"]`); `func is_destroyed() -> bool` (`damage >= 1.0`). kind `"frame"`.
  - `class_name ModuleItem extends ValkrenPart`: `var module_id: String`;
    `static func from_id(module_id: String) -> ModuleItem` (null if not in
    `FrameModuleSystem.MODULE_CATALOG`); `func category() -> String` (default `"universal"`). kind `"module"`.
  - `class_name ArmorItem extends ValkrenPart`: `var catalog_id: String`, `var slot: String`,
    `var damage: float = 0.0`; `static func from_catalog(armor_id: String) -> ArmorItem` (search
    `GlobalData.armor_catalog`); `func tech_id() -> String`. kind `"armor"`.
  - `class_name BackpackItem extends ValkrenPart`: `var backpack_id: String`;
    `static func from_id(id: String) -> BackpackItem` (null if `BackpackSystem.get_backpack_def(id)` is
    empty); `func carry_bonus() -> float`; `func weight() -> float`. kind `"backpack"`.
  - `class_name WeaponItem extends ValkrenPart`: `var weapon_path: String`, `var ammo: int = -1`
    (-1 = full); `static func from_path(path: String) -> WeaponItem` (null if the resource is missing);
    `func weapon() -> WeaponPart` (loads and `duplicate()`s once per item, cached in a non-exported
    var, so each item owns its own ammo core like the Training Room does today); `func weight() -> float`;
    `func tech_id() -> String`. kind `"weapon"`.
- Each `from_*` sets a fresh `uid` (`new_uid("frame")`, `"module"`, `"armor"`, `"backpack"`, `"weapon"`).

- [ ] **Step 1: Write the failing test** `valkren_part_items_verify.gd` (pattern of
  `test/unit/legs_facing_verify.gd`: `_check(cond, name)`, summary line, `quit(0/1)`). Checks:
  - `FrameItem.from_catalog("frame_arm_left_01")`: `slot == "arm_left"`, `frame_type() == "Standard Frame"`,
    `definition()["carry_bonus"] == 3.0`, uid not empty, two calls give different uids.
  - `FrameItem.from_catalog("frame_leg_left_01").slot == "leg"`; `from_catalog("nope") == null`.
  - `ArmorItem.from_catalog("tankmech_body").slot == "body"`; `from_catalog("nope") == null`.
  - `ModuleItem.from_id("v8_twin_turbo").category() == "leg"`; `from_id("nope") == null`.
  - `WeaponItem.from_path("res://resources/mech/stock/weapon_beam_rifle.tres")`: `weapon() != null`,
    same object on a second call, different object from another item of the same path; `weight() > 0`.
  - Round trip: `ValkrenPart.from_dict(item.to_dict())` keeps kind, uid, catalog id, slot, damage for a
    frame with `damage = 0.5`.
  - Inline definition: a `FrameItem` with `catalog_id = "standard_body"` (not in the catalog),
    `slot = "body"`, `inline_def = {"id": "standard_body", "type": "Standard Frame", "hp": 50.0,
    "carry_bonus": 8.0}` round-trips and `definition()["hp"] == 50.0`.
- [ ] **Step 2: Run it to verify it fails**
  Run: `"$GODOT_EXE" --headless "res://test/unit/valkren_part_items_verify.tscn"`
  Expected: parse error / FAIL (classes missing).
- [ ] **Step 3: Implement the six classes** with the interfaces above.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: test summary `0 failures`, suite exit 0.
- [ ] **Step 5: Commit** `feat(valkren): part items (frame, module, armor, backpack, weapon)`.

---

### Task 2: Valkren frames, modules and armor

**Files:**
- Create: `scripts/valkren/valkren.gd`
- Test: `test/unit/valkren_assembly_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Consumes: Task 1 classes.
- Produces `class_name Valkren extends Resource`:
  - Reason constants: `R_OK = "ok"`, `R_UNKNOWN = "unknown_part"`, `R_WRONG_SLOT = "wrong_slot"`,
    `R_OCCUPIED = "occupied"`, `R_EMPTY = "empty"`, `R_NO_FRAME = "no_frame"`, `R_BAD_SOCKET = "bad_socket"`,
    `R_INCOMPATIBLE = "incompatible"`, `R_TECH_UNSUPPORTED = "tech_unsupported"`,
    `R_TECH_LOCKED = "tech_locked"` (Task 3 adds `R_BAD_MOUNT`, `R_ARM_DESTROYED`, `R_OVERWEIGHT`).
  - Every assembly method returns `{"ok": bool, "reason": String, "removed": Array}`; on failure the
    Valkren is unchanged and `removed` is empty.
  - Fields: `id` (set in `_init` from `ValkrenPart.new_uid("valkren")`), `display_name`, `model_id`,
    `frames: Dictionary`, `modules: Dictionary` (slot -> Array with one entry per socket, `null` = empty),
    `armor: Dictionary`, plus per-mech fields stored for later phases (10.5): `chassis_id := "standard"`,
    `archetype := 1`, `attachments: Array`, `ammo_loadout: Dictionary`, `frame_bindings: Dictionary`,
    `power_core_id: String`, `frame_upgrade_level: int`, `scrap_patches: Dictionary`.
  - `install_frame(slot: String, item: FrameItem) -> Dictionary`; on success `modules[slot]` gets
    `FrameSystem.get_frame_module_slots(item.definition(), slot)` nulls.
  - `remove_frame(slot: String) -> Dictionary`: `removed` = the frame, then that slot's installed
    modules, then its armor (Task 3 extends it with the hand weapon for an arm slot).
  - `install_module(slot: String, socket: int, item: ModuleItem) -> Dictionary` (category check:
    `FrameModuleSystem.is_slot_compatible(item.category(), slot)`); `remove_module(slot, socket) -> Dictionary`.
  - `equip_armor(slot: String, item: ArmorItem, policy: Callable = Callable()) -> Dictionary`;
    `unequip_armor(slot: String) -> Dictionary`.
  - `installed_module_ids() -> Array` (ids of every installed module, any slot).
  - Technology rule (10.7), used by `equip_armor` and Task 3's weapons: an item with a non-empty
    `tech_id()` fails `R_TECH_LOCKED` when `policy.is_valid()` and `policy.call(tech_id)` is false, and
    `R_TECH_UNSUPPORTED` when `FrameSystem.evaluate_technology_compatibility(frame.definition(), tech_id,
    installed_module_ids())["is_supported"]` is false for the frame in that slot.
  - `is_complete() -> bool` (body and leg frames present); `frame_type() -> String` (the shared
    `frame_type()` of all four frames; "" if any is missing or they differ).

- [ ] **Step 1: Write the failing test** `valkren_assembly_verify.gd`. Checks:
  - New Valkren: id not empty, no frames, `is_complete()` false, `frame_type() == ""`.
  - Frames: installing `frame_body_01` in `"arm_left"` -> `R_WRONG_SLOT`; in `"body"` -> ok and
    `modules["body"].size() == FrameSystem.get_frame_module_slots(def, "body")`; installing a second
    body frame -> `R_OCCUPIED` and the first frame is still there; null item -> `R_UNKNOWN`.
  - After body + leg: `is_complete()`; with all four Standard frames `frame_type() == "Standard Frame"`;
    swap `arm_left` for `frame_arm_left_04` (Heavy) -> `frame_type() == ""`.
  - Modules: socket out of range -> `R_BAD_SOCKET`; `v8_twin_turbo` (leg) into `body` -> `R_INCOMPATIBLE`;
    into `leg` socket 0 -> ok; again into socket 0 -> `R_OCCUPIED`; no frame -> `R_NO_FRAME`.
  - Armor: `tankmech_body` on `arm_left` -> `R_WRONG_SLOT`; on `body` with no body frame -> `R_NO_FRAME`;
    with frame -> ok; second armor -> `R_OCCUPIED`.
  - Policy: an armor item given an inline `tech_id` and a policy that returns false -> `R_TECH_LOCKED`
    and nothing equipped.
  - `remove_frame("leg")` with a module installed and leg armor equipped: `removed` holds exactly the
    frame, the module and the armor (same objects); `frames`, `modules`, `armor` no longer have `leg`.
  - `remove_frame("body")` on an empty slot -> `R_EMPTY`.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL (Valkren missing).
- [ ] **Step 3: Implement** the interfaces above in `scripts/valkren/valkren.gd`.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: 0 failures, exit 0.
- [ ] **Step 5: Commit** `feat(valkren): Valkren frames, modules and armor assembly`.

---

### Task 3: Valkren weapons, backpack, capacity and drawing data

**Files:**
- Modify: `scripts/valkren/valkren.gd`
- Test: `test/unit/valkren_loadout_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Consumes: Task 2.
- Produces on `Valkren`:
  - Constants `HAND_MOUNTS = ["left", "right"]`, `SHOULDER_MOUNTS = ["shoulder_left", "shoulder_right"]`;
    reasons `R_BAD_MOUNT = "bad_mount"`, `R_ARM_DESTROYED = "arm_destroyed"`, `R_OVERWEIGHT = "overweight"`.
  - Fields `backpack: BackpackItem`, `weapons: Dictionary` (mount -> WeaponItem), `carry: Array`.
  - `equip_weapon(mount: String, item: WeaponItem, policy: Callable = Callable()) -> Dictionary`:
    `mount` is a hand, a shoulder, or `"carry"` (appends). Hands need that arm's frame (`R_NO_FRAME`)
    not destroyed (`R_ARM_DESTROYED`); hands and carry fail `R_OVERWEIGHT` when
    `carry_weight() + item.weight() > carry_capacity()`; technology rule against the arm frame (hands)
    or body frame (shoulders, carry).
  - `unequip_weapon(mount: String, carry_index: int = -1) -> Dictionary`.
  - `equip_backpack(item: BackpackItem) -> Dictionary`, `unequip_backpack() -> Dictionary`.
  - `remove_frame` of `arm_left` / `arm_right` also removes the weapon on that hand (after the armor).
  - `carry_capacity() -> float`, `carry_weight() -> float` (Global Constraints formulas);
    `stats() -> Dictionary` with keys `"carry_capacity"`, `"carry_weight"`, `"frame_hp"` (sum of
    `FrameSystem.get_frame_hp(def)`). Phase 3 moves the remaining stat math here.
  - `to_loadout(paint: Color = Color(0, 0, 0, 0)) -> Dictionary`: same shape as the output of
    `build_loadout()` in `training_room_controller.gd`: for each of `GlobalData.MECHA_SLOTS`,
    `{"frame": frame definition copy or {}, "armor": armor definition copy with "equipped": true and
    "color": paint when paint.a > 0, or {}}`.

- [ ] **Step 1: Write the failing test** `valkren_loadout_verify.gd`. Checks:
  - With the four Standard frames, `carry_capacity() == 40 + 8 + 3 + 3 + 4` (58.0).
  - `equip_weapon("middle", w)` -> `R_BAD_MOUNT`; `"left"` with no arm frame -> `R_NO_FRAME`; arm frame
    with `damage = 1.0` -> `R_ARM_DESTROYED`; healthy arm -> ok; second left weapon -> `R_OCCUPIED`.
  - Overweight: a `WeaponItem` whose loaded `weapon()` has `weight = 100.0` -> `R_OVERWEIGHT`, nothing
    equipped. A shoulder weapon of any weight does not change `carry_weight()`.
  - `"carry"` twice -> `carry.size() == 2`; `unequip_weapon("carry", 0)` returns that item.
  - `remove_frame("arm_right")` with armor and a right-hand weapon: `removed` = frame, armor, weapon.
  - Backpack: `equip_backpack` ok, second -> `R_OCCUPIED`; capacity rises by its `carry_bonus()`.
  - `to_loadout(Color(0.42, 0.44, 0.40))`: every slot present; `body.frame.id == "frame_body_01"`;
    armor entry has `equipped == true` and that color; a slot without armor has `armor == {}`.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL (methods missing).
- [ ] **Step 3: Implement** the additions.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: 0 failures, exit 0.
- [ ] **Step 5: Commit** `feat(valkren): weapons, backpack, carry capacity, drawing data`.

---

### Task 4: Serialization, copy and mass production

**Files:**
- Modify: `scripts/valkren/valkren.gd`
- Create: `scripts/valkren/mass_production_model.gd`, `resources/valkren_models/standard_mk1.tres`
- Test: `test/unit/valkren_mass_production_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Consumes: Tasks 1-3.
- Produces:
  - `Valkren.to_dict() -> Dictionary`, `static Valkren.from_dict(d: Dictionary) -> Valkren` (parts via
    `ValkrenPart.from_dict`; rebuilds `modules` arrays with nulls), `Valkren.copy() -> Valkren` (deep;
    new Valkren id and new part uids; same catalog ids, damage and fields).
  - `class_name MassProductionModel extends Resource` with exports `model_id: String`,
    `display_name: String`, `frames: Dictionary` (slot -> frame catalog id), `modules: Dictionary`
    (slot -> Array of module ids by socket), `armor: Dictionary` (slot -> armor catalog id),
    `backpack_id: String`, `weapons: Dictionary` (mount -> weapon resource path), `carry: Array`;
    `const MODEL_DIR := "res://resources/valkren_models"`;
    `static func load_model(model_id: String) -> MassProductionModel` (null when the file is missing).
  - `static Valkren.mass_produce(model_id: String) -> Valkren`: `Valkren.new()`, sets `model_id` and
    `display_name`, then frames, modules, armor, backpack, weapons, carry through the assembly methods
    in that order. Any failed call: `push_error` naming the model, entry and reason, and return null.
  - `standard_mk1.tres` (call: modules and weapons empty; armor = the Training Room's current default,
    the first eligible entry per slot, so its entry state does not change): `display_name =
    "Valkren Standard Mk1"`, frames `{body: frame_body_01, arm_left: frame_arm_left_01, arm_right:
    frame_arm_right_01, leg: frame_leg_left_01}`, armor `{body: tankmech_body, arm_left:
    tankmech_arm_left, arm_right: tankmech_arm_right, leg: tankmech_leg_left}`.

- [ ] **Step 1: Write the failing test** `valkren_mass_production_verify.gd`. Checks:
  - `mass_produce("standard_mk1")`: not null, `model_id == "standard_mk1"`, `is_complete()`,
    `frame_type() == "Standard Frame"`, armor on all four slots.
  - Every `.tres` in `MODEL_DIR` produces a non-null Valkren.
  - `mass_produce("nope") == null`; a model built in the test with frame `frame_body_01` under slot
    `leg` returns null (via a helper `Valkren.produce_from(model: MassProductionModel) -> Valkren` that
    `mass_produce` calls; add it to the interface).
  - Round trip: `from_dict(v.to_dict())` gives the same id, frame ids, armor ids, module ids, weapon
    paths, `carry` size, and per-part damage (set a frame to 0.5 first); a frame with an inline
    definition keeps `definition()["hp"]`.
  - `copy()`: different id, different part uids, same frame ids; changing the copy's armor leaves the
    original's armor unchanged.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL.
- [ ] **Step 3: Implement** serialization, `produce_from`, `mass_produce`, the model class and the
  `.tres`.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: 0 failures, exit 0.
- [ ] **Step 5: Commit** `feat(valkren): serialization, copy and mass production (standard_mk1)`.

---

### Task 5: Hangar and the test hangar

**Files:**
- Create: `scripts/valkren/hangar.gd`, `scripts/valkren/hangar_seed.gd`, `scripts/valkren/hangars.gd`,
  `resources/hangars/test_hangar.tres`
- Test: `test/unit/hangar_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Consumes: Task 4 (`mass_produce`, `copy`, `to_dict`, `from_dict`).
- Produces:
  - `class_name Hangar extends RefCounted`: `var hangar_id: String`; `store(v: Valkren) -> bool`
    (false for null or an id already stored); `get_valkren(id: String) -> Valkren`;
    `copy_valkren(id: String) -> Valkren` (`copy()` of the stored one); `take(id: String) -> Valkren`;
    `list() -> Array` (stored order); `remove(id: String) -> bool`; `size() -> int`;
    `to_dict() -> Dictionary`, `static from_dict(d: Dictionary) -> Hangar`. Missing ids return null/false.
  - `class_name HangarSeed extends Resource`: `@export var hangar_id: String`,
    `@export var model_ids: Array[String]`.
  - `class_name Hangars extends RefCounted`: `const TEST_SEED := "res://resources/hangars/test_hangar.tres"`;
    `static func test() -> Hangar` (built once from the seed with `mass_produce`, cached in a static var);
    `static func reset() -> void` (drops the cache; for tests).
  - `test_hangar.tres`: `hangar_id = "test"`, `model_ids = ["standard_mk1"]`.

- [ ] **Step 1: Write the failing test** `hangar_verify.gd`. Checks:
  - store / get / list / size; storing the same Valkren twice -> false; storing null -> false.
  - `copy_valkren` returns a different object with a different id; editing the copy
    (`unequip_armor("body")`) leaves `get_valkren(id).armor` with body.
  - `take` removes it (`get_valkren` -> null afterwards); `remove` of a missing id -> false.
  - `Hangar.from_dict(h.to_dict())` keeps ids and order.
  - `Hangars.test()`: `hangar_id == "test"`, one Valkren with `model_id == "standard_mk1"`; a second
    call returns the same Hangar object; after `Hangars.reset()` a new one.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL.
- [ ] **Step 3: Implement** the three classes and the seed resource.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: 0 failures, exit 0.
- [ ] **Step 5: Commit** `feat(valkren): Hangar, HangarSeed and the test hangar`.

---

### Task 6: ValkrenSpawner

**Files:**
- Create: `scripts/valkren/valkren_spawner.gd`
- Test: `test/unit/valkren_spawner_verify.gd` + `.tscn`; add to `run_tests.sh`

**Interfaces:**
- Consumes: `Valkren.to_loadout`, `WeaponItem.weapon`, `PartMeshManager.refresh_from_loadout`,
  `PartMeshManager.skinned_frame_model()` (existing).
- Produces `class_name ValkrenSpawner extends RefCounted`:
  - `const PLAYER_SCENE := "res://scenes/mecha/mecha_base.tscn"`, `const META_KEY := "valkren"`.
  - `static func spawn(v: Valkren, side: String, parent: Node, at: Vector3) -> Node3D`: `side ==
    "player"`: instantiate `PLAYER_SCENE`, `add_to_group("player")`, set `position = at`, add to
    `parent`, `dress()`; return the mech. Other sides: `push_error` ("phase 2") and return null.
  - `static func dress(mecha: Node3D, v: Valkren, options: Dictionary = {}) -> bool`: sets meta
    `META_KEY`; `PartMeshManager.refresh_from_loadout(v.to_loadout(options.get("paint", Color(0,0,0,0))))`;
    if the mech has a child `WeaponManager`, sets its `left_hand` / `right_hand` to the hand items'
    `weapon()` (or null) and calls `_update_weapon_visuals()` when present; mounts the backpack visual
    with `BackpackVisualFactory.mount_backpack(mecha, v.backpack.definition() if v.backpack else {})`.
    Shoulder and carry weapon visuals stay with their current owners until phase 3. False when there is
    no PartMeshManager.
  - `static func valkren_of(mecha: Node) -> Valkren` (meta or null).

- [ ] **Step 1: Write the failing test** `valkren_spawner_verify.gd`. Checks:
  - `spawn(mass_produce("standard_mk1"), "player", self, Vector3(1, 0, 2))`: not null, in group
    `player`, position `(1, 0, 2)`, `valkren_of(mech)` is that Valkren.
  - Its PartMeshManager: `slot_frame_types` all `"Standard Frame"` and `skinned_frame_model()` equals
    `FrameVariantData.skinned_model_for_frame_type("Standard Frame")`.
  - A Valkren with a Heavy left-arm frame dressed on the same mech: `skinned_frame_model() == ""`.
  - With a `WeaponManager` child added (as the Training Room does) and a right-hand weapon equipped on
    the Valkren, `dress` sets `WeaponManager.right_hand` to that item's `weapon()` and `left_hand` null.
  - A Valkren with a backpack equipped: after `dress` the mech has the backpack mount node
    (`BackpackVisualFactory.MOUNT_NODE_NAME`) with at least one child.
  - `spawn(v, "enemy", self, Vector3.ZERO) == null`.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL.
- [ ] **Step 3: Implement** `ValkrenSpawner`.
- [ ] **Step 4: Run the test, then `./run_tests.sh`.** Expected: 0 failures, exit 0.
- [ ] **Step 5: Commit** `feat(valkren): ValkrenSpawner draws a Valkren on a mech`.

---

### Task 7: Training Room player from the test hangar

**Files:**
- Modify: `scripts/ui/training_room_controller.gd` (`_ready`, `_load_catalog_options`, `_spawn_player`,
  `_apply_player_loadout`, `set_armor_choice`, `set_frame_choice`, `set_hand_weapon`)
- Test: `test/unit/training_room_valkren_verify.gd` + `.tscn`; add to `run_tests.sh`;
  `test/unit/training_room_verify.gd` must keep passing unchanged.

**Interfaces:**
- Consumes: Tasks 1-6.
- Produces on the controller: `var valkren: Valkren` (the sandbox copy). Public methods keep their
  signatures and return values (`set_armor_choice`, `set_frame_choice`, `set_hand_weapon`,
  `visible_player_mesh_count`, statics such as `build_loadout`, `eligible_frames`, `eligible_armor`).

Behavior:
- `_ready`: `valkren = Hangars.test().copy_valkren(Hangars.test().list()[0].id)`; the dropdown choices
  (`_frame_choice`, `_armor_choice`) are set from the ids in `valkren` (index of the matching catalog
  entry in the option lists; armor index is 1-based, 0 = bare). Keep a `_weapon_paths` array parallel to
  `_weapon_options` (from `list_stock_weapon_paths()`).
- `_spawn_player`: `player_mecha = ValkrenSpawner.spawn(valkren, "player", self, PLAYER_START)`, then add
  the sandbox `WeaponManager` as today.
- `_apply_player_loadout`: `ValkrenSpawner.dress(player_mecha, valkren, {"paint": STEEL_PAINT})`.
- `set_armor_choice(slot, i)`: same validation as today; `valkren.unequip_armor(slot)`; when `i > 0`,
  `valkren.equip_armor(slot, ArmorItem.from_catalog(option id))` and return false if it fails.
- `set_frame_choice(slot, i)`: same validation; `remove_frame(slot)`, `install_frame` the new frame,
  then re-equip the removed armor and hand weapon items (the same objects). An item that no longer fits
  (for example overweight on a weaker frame) is dropped and its choice reset to 0.
- `set_hand_weapon(hand, i)`: same validation; `unequip_weapon(hand)`; when `i > 0`,
  `equip_weapon(hand, WeaponItem.from_path(_weapon_paths[i - 1]))`, false if it fails; then `dress`, and
  top up the core and reserve from the item's `weapon()` exactly as today (`_core_for_weapon`,
  `add_battle_reserve(..., SANDBOX_AMMO_RESERVE)`, `_enforce_two_hand_grip`).

- [ ] **Step 1: Write the failing test** `training_room_valkren_verify.gd` (instantiates
  `res://scenes/training/training_room.tscn` like `training_room_verify.gd`). Checks:
  - `room.valkren` not null, `model_id == "standard_mk1"`, and
    `ValkrenSpawner.valkren_of(room.player_mecha) == room.valkren`.
  - It is a copy: `room.valkren.id != Hangars.test().list()[0].id`.
  - `set_frame_choice("arm_left", k)` for the Heavy left arm's index: `room.valkren.frames["arm_left"]`
    is that frame and the arm armor is still equipped (same uid as before the swap).
  - `set_armor_choice("body", 0)`: `room.valkren.armor` has no body; the test hangar's stored Valkren
    still has body armor.
  - `set_hand_weapon("right", 1)`: `room.valkren.weapons["right"]` exists and
    `room.weapon_manager.right_hand == room.valkren.weapons["right"].weapon()`.
- [ ] **Step 2: Run it to verify it fails.** Expected: FAIL (`valkren` missing).
- [ ] **Step 3: Implement** the controller changes.
- [ ] **Step 4: Run both Training Room tests, then `./run_tests.sh`.** Expected: both 0 failures, exit 0.
- [ ] **Step 5: Visual check.** Run windowed `res://tools/snap_training_play.tscn -- <out_dir>` and
  confirm idle / run / swing frames still show the skinned Standard frame with weapons in hand.
- [ ] **Step 6: Commit** `feat(training): Training Room player comes from the test hangar`.
