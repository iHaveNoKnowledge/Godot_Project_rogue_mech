# Open Issues & Known Limitations

This document tracks unresolved investigations, technical debt, and known runtime limitations with concrete evidence.

---

## 1. Active Investigations

### Issue 1: Animation & Combat Lunge Synchronization
- **Category:** Combat / Animation Pipeline
- **Status:** **PARTIALLY RESOLVED / IN-GAME FIXTURE VERIFIED** (Locomotion fixture resolved; live combat lunge unverified)
- **Symptom Description:**
  - Original symptom: Mecha attack logic may move or lunge the character before the imported attack animation visually plays. Full-body motion may not be visible; only certain body parts may appear animated during certain attacks.
  - Test fixture symptom (Resolved): `test/unit/clip_ingame_verify.tscn` exhibited 4/10 failures with leg swing limited to ~5.0° and 0 cadence crossings inside `mecha_base.tscn`.
- **Root Cause & Resolution (In-Game Locomotion Fixture — R20-I1..R20-I3):**
  - **Root Cause:** The original `clip_ingame_verify.gd` test fixture assigned `mecha.velocity` directly on `CharacterBody3D` without setting movement command buffers (`cmd_world_direction`). On every physics frame, `MechaController._apply_movement()` calculated `desired_velocity = Vector3.ZERO` and overwrote horizontal velocity to 0.0. Consequently, `MechaAnimation` observed `velocity.length() <= 0.8`, aborted clip retargeting, and fell back to `procedural_idle`. The observed 5.0° "swing" was merely the mecha's initial asymptotic lerp from 0.0° into its 8.0° standing combat idle crouch.
  - **Resolution:** In R20-I3, `test/unit/clip_ingame_verify.gd` was corrected to drive locomotion via the authoritative public controller interface: `mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)`.
  - **Verification Evidence (2026-10-27, Godot 4.6.2.stable, headless):**
    - `test/unit/clip_ingame_verify.tscn` — **14/14 PASS (Exit code 0)**:
      - Horizontal velocity sustained at ~10.5 m/s (above 0.8 m/s threshold).
      - Active animation branch: `clip_sprint_kimodo`.
      - Forward run leg swing: **80.9°** (exceeds 5.0° threshold).
      - Cadence crossings: **7 crossings** over 120 frames.
      - Arm loss robustness: **78.0°** leg swing persists after left arm destruction.
      - Speed scaling: fast speed (7.0 m/s) exhibits **7 crossings** vs slow speed (2.0 m/s) **2 crossings**; slow speed strides at **77.1°**.
      - Airtime grace: **32.3°** motion with `clip_sprint_kimodo` retained across brief airborne pulse.
      - Stop deceleration: returns cleanly to `procedural_idle`.
    - Canonical regression suite `./run_tests.sh` passed cleanly with exit code 0.
- **Remaining Open Limitations:**
  - Interactive-window visual and perceptual animation rendering was not performed (headless only).
  - Combat-attack lunge synchronization during active weapon/melee attacks remains to be verified in live combat scenes.

### Issue 6: Isolated Retarget Verification Missing "run" Clip on GLB Source
- **Category:** Animation Pipeline / Retargeting Verification
- **Status:** **RESOLVED / SKELETAL RETARGET VERIFIED** (Asset restored & retargeting fixture verified; visual parity unverified)
- **Symptom Description:**
  - Standalone verification scene `test/unit/clip_retarget_verify.tscn` originally failed with exit code 1:
    `CLIP_RETARGET FAIL: run clip present on retarget source`
- **Root Cause & Resolution (R20-I5..R20-I10):**
  - **Root Cause:** In commit `6011fa43`, `scenes/mecha/animations/innerframe_run_cycle_clean.glb` was re-exported from `innerframe_animation_handmade.blend` with unbaked bone channels, generic 37-bone Blender names (`Bone.*`), and action name `"RunCycle"` instead of `"run"`. Consequently, `MechaClipRetarget._build_source()` discarded the clip. Even when aliased, `_bone_idx()` lookups for `MechaRig` canonical bone names (`Bone_Thigh_L`, etc.) failed (`-1`), producing zero swing deltas across all body pivots.
  - **Resolution:**
    1. In R20-I6, `MechaClipRetarget` added `CLIP_ALIASES` to support `"RunCycle"` if present, and exposed `get_source_animation_name()`.
    2. In R20-I8, the canonical 24-bone GLB asset with active animated skeletal channels was restored from historical commit `af08c13da808cd670089fed029804b166e14a5a3`.
    3. In R20-I9, Godot 4.6.2 executed a controlled `--import` pass, recompiling `.godot/imported/...scn` to the restored 24-bone rig.
    4. In R20-I10, `test/unit/clip_retarget_verify.gd` aligned its assertion to accept either canonical `"run"` or legacy alias `"RunCycle"`.
- **Verification Evidence (2026-10-27, Godot 4.6.2.stable, headless):**
  - `res://test/unit/innerframe_rig_verify.tscn` — **8/8 PASS (Exit code 0)**:
    - All 16 `MechaRig` bones present, 24 bones total, head scale verified at 4.28m, `"run"` clip confirmed.
  - `res://test/unit/clip_retarget_verify.tscn` — **16/16 PASS (Exit code 0)**:
    - Run clip present, resolved animation valid (`"run"`), source skeleton valid, all pivots finite.
    - Leg swing: Left **105.6°**, Right **103.7°** (exceeds 10.0° threshold).
    - Antiphase correlation: **-0.78** (below -0.3 threshold).
    - Knee flexion: **65.4°** (exceeds 10.0° threshold).
    - Arm pump: **70.0°** (exceeds 5.0° threshold).
    - Hip bob: **0.021 m** (exceeds 0.005m threshold).
    - Torso pitch mean: **-33.3°** (within [-40°, -20°] window).
    - Speed rate scaling and missing-pivot robustness verified.
  - `res://test/unit/clip_ingame_verify.tscn` — **14/14 PASS (Exit code 0)**:
    - Zero regression to live mecha locomotion.
- **Remaining Open Limitations:**
  - Visual parity of the restored 45-mesh asset against the 78-mesh model (Round 3 thigh cylinder resculpt) remains unverified (note: meshes are freed at runtime by `_free_meshes(inst)` as it operates purely as a skeletal pose driver).
  - Interactive-window visual animation rendering remains outstanding (headless test only).

### Issue 2: Offline LSP Server Environment
- **Category:** Developer Tooling / Serena Semantic Analysis
- **Status:** **ACTIVE WORKAROUND**
- **Description:**
  - Serena's GDScript LSP language backend expects Godot Editor running with LSP enabled on port 6008.
  - When Godot is not running in editor mode, LSP-based tools (`find_symbol`, `get_symbols_overview`, `find_referencing_symbols`) return connection errors.
- **Remediation / Standard Operating Procedure:**
  - Use exact text pattern search (`search_for_pattern`), direct file inspection (`view_file`), and Godot headless CLI test runners (`& 'D:\godot\Godot_v4.6.2-stable_win64_console.exe' --headless ...`) for symbol and architecture validation.

### Issue 5: Pose-Bone Local-Location Channels Do Not Deform Mesh (Blender 5.2, innerframe blend)
- **Category:** Asset Tooling / Blender 5.2 Animation Authoring (`scratch/innerframe_animation_handmade.blend`)
- **Status:** OPEN INVESTIGATION — root cause unknown; safe workaround proven in production. Do NOT retry pose-loc key authoring on skinned/bone-parented pieces without a reproducible probe.
- **Description:** Authoring pose-bone local `location` keyframes over the RunCycle action never reached deformed world vertices on skinned and bone-parented pieces, while quaternion channels from the same action evaluate live and pose correctly in the same build. Resolution path taken: revert all `Bone.001` local-location keys to 0.0 and carry piece motion in mesh data transforms instead (torso raise +0.40, session note §8 of `WORK_HANDOFF.md`) — verified coherent.
- **Evidence (2026-10-19):**
  - Same channelbag, same slot: `rotation_quaternion` fcurves read live per-frame; locally-added `location` fcurves on the same pose bone produced zero world-extent delta at every sampled frame (legs, thighs) regardless of `frame_set` flip (25→26) for re-evaluation.
  - Rigid-affirmation vs negation: typing values into the same channel verifies in the channel and predicted on a probe empty, yet measured deformed extents stayed identical — prediction and mesh measurement disagreed by a constant, independent of frame.
  - Quaternion path empirically healthy: legs read swinging across frames (channels + evaluated bone children), so this is not slot/bag staleness in general.
- **Open questions:** why local location is consumed differently from rot/quat on this rig build (5.2), whether `armature.data.pose_position`, slot handle binding, or a hidden parent-conjugation path is involved, and whether other Blender 5.2 files reproduce it.
- **Deliverable gate:** reopen only with a minimal repro blend showing a loc-only channel that DOES deform a vertex — or confirm by reversing the above. Ref authoring rule until then: pose quaternion only; positional changes in mesh data.

---

## 2. Resolved Issues (Reference)
- **Phase C2.8 Scene Transition Seam (Resolved in `c67f8b1`):**
  - Exiting Hangar or finishing tactical combat previously returned unconditionally to `res://scenes/board/game_board.tscn`.
  - Resolved by adding campaign state check to `GameManager.return_to_board()`: if `current_campaign_player_node_id`, scenario ID, or registered campaign nodes are present, route to `res://scenes/ui/campaign_node_map.tscn`.
- **Shoulder-Bridge Right-Side Floating Pieces (Resolved 2026-10-19, fix9):**
  - Symptom: `JointBallBody_R` / `JointBracket_R` rendered floating far off the mirror plane (world x≈3.0–3.25, z≈8.9–9.2 instead of x≈1.6, z≈4.6).
  - Root cause: their local mesh vertices were displaced by a uniform (+1.48, +0.65, +4.39) from the x-flip of the `_L` twins; the animation matrices were already exact X=0 mirrors and untouched.
  - Resolution: the two `_R` local meshes rewritten as exact x-flips of `_L` (fix9); brute-force world/local verification passes frames 0–36; deployed to `scratch/innerframe_animation_handmade.blend` (hash `8BB9A1AADC43D57C`…). User decision: no purge of `_R` actions / pinv restore (they were proven correct).
  - Lesson: `mathutils.kdtree.KDTree.find()` returns `(co, index, dist)` — vertex-mirror checks that read the first element as a distance false-pass; use brute-force comparison. Headless render checks must assign `sc.camera` explicitly and place the camera exactly on the mirror plane (x=0).

---

## 3. Known Pre-existing Test Failures (Unrelated to C4)

The following failures were observed during C4 regression runs and classified with baseline evidence. None is caused by C4 Heat/Detection/Threat/Turn/Persistence/Hook work (C4 hooks run strictly post-success and return receipts unmodified, so they cannot produce `ok:false` results). Do not fix them in a C4 task; triage separately.

### Issue 3: Repair Professional-Repair Constant Undefined
- **Category:** Hangar / Repair Persistence
- **Status:** PRE-EXISTING FAILURE (36 checks, 1 failure in `repair_persistence_cycle_verify.tscn`)
- **Symptom Description:**
  - `SCRIPT ERROR: Invalid access to property or key 'PROFESSIONAL_REPAIR_CREDITS_PER_ARMOR_HP' on a base object of type 'Node (global_data.gd)'` at `repair_system.gd:189`.
  - Failing assertion: professional repair cost is positive (0 credits).
- **Evidence:** The constant is referenced exactly once (`repair_system.gd:189`) and defined nowhere in the repository. Causally disjoint from all C4 files.
- **Recommended triage:** Define the constant or correct the lookup in a dedicated repair-system task with its own regression run.

### Issue 4: Dispatch / Movement / Action Contract Suite Drift
- **Category:** Campaign Action Contract Tests (setup/world drift, test bugs, missing globals)
- **Status:** PRE-EXISTING FAILURES (reproduced without C4 changes where re-verified)
- **Symptom Description:**
  - `campaign_player_action_intent_dispatch_contract_verify.tscn`: 39 passed, 1 failed (Q1 depot intent expects `action_not_implemented`). Reproduced identically on a pristine `e7b99529` worktree (39/1, same Q1).
  - `campaign_attack_action_verify.tscn`: TEST J Attack/Capture succeed (2 failures). Reproduced identically with C4 production edits stashed.
  - `campaign_action_resupply_contract_verify.tscn`: G4/G5 city-resupply success (59 passed, 2 failed). Reproduced identically on a pristine worktree; root cause class is test fuel/world setup (G4 expects success where setup yields rejection), not exposure hooks.
  - `campaign_player_route_movement_contract_verify.tscn`: B2/F1/G1/G2/H4/H5/H6/R1/R6 (position/source expectations) plus `GlobalData.in_combat` missing-member script error in the test path.
  - `campaign_capture_action_verify.tscn`: E4/E6 expect `node_cannot_capture`, got `player_not_at_node` (validation-order setup drift).
  - `campaign_trade_action_verify.tscn`: C9 expects `node_cannot_trade` (node-type/world setup drift).
  - `campaign_action_investigate_contract_verify.tscn`: J3/J4/L1/L2 plus invalid-cast script errors at test lines 349/391 (test-code cast bug).
  - `campaign_multi_action_coexistence_verify.tscn`: J1 plus the same test-file cast error at line 391.
  - `campaign_node_action_capability_contract_verify.tscn`: T4 ×4 (expected vs actual rejection reasons; setup drift).
- **Evidence:** Failures assert `ok:false`/setup-dependent values in validation paths that execute before any C4 hook; hooks cannot convert success to failure by construction. Pristine-baseline reproduction performed for the dispatch, attack, and resupply suites; remainder classified by failure-message causal analysis (missing globals, test cast bugs, fuel/world assumptions).
- **Recommended triage:** Per-suite setup alignment in dedicated tasks; do not bundle with C4 closure.

---

## 4. Phase C5 Turf War & Territory Open Items (in progress)

Source design: `docs/ai/C5_CAMPAIGN_TERRITORY_TURFWAR_PLAN.md` (Section 4.3 and Section 7 confirmed decisions). Glossary: `GLOSSARY.md`.

### Issue C5-1: Territory yields are not persisted yet
- **Category:** Persistence (belongs to Phase C5-J)
- **Status:** OPEN, deferred by phase boundary
- **Description:** `category`, `income_credits`, and `income_scrap` are stored in `CampaignTerritory` (Phase C5-A) but `CampaignTerritory.serialize()` does not write them, so a save/load round-trip resets every territory to unclassified with zero income.
- **Recommended resolution:** Add these keys to the `"territories"` rows in Phase C5-J, with legacy-missing-key defaults, and extend the save round-trip test.

### Issue C5-2: `validate_adjacency()` name differs from the plan
- **Category:** Naming / plan drift
- **Status:** RESOLVED IN CODE, plan wording not updated
- **Description:** Phase C5-A asks for `validate_adjacency()`. Adjacency validation is implemented inside `CampaignTerritory.validate()` (symmetry, duplicates, self-links, dangling references). No separate method exists.
- **Recommended resolution:** Either accept `validate()` as the authority and update the plan, or add a thin wrapper that filters adjacency-only problems.

### Issue C5-3: Balance values are unset placeholders
- **Category:** Balance / Tuning
- **Status:** OPEN by decision (Q3, Q5c)
- **Description:** Claim cost, recruit cost, daily income, mission rewards, Battle Segment length, and Grunt travel time have no confirmed values. The C5-A yield values in scenario data are placeholders, not tuned numbers.
- **Recommended resolution:** Tune in a dedicated pass with `tools/campaign_balance_sim`, then record the values in the data resources.

### Issue C5-4: Turf War combat rules are not implemented
- **Category:** Feature gap (Phases C5-F through C5-H)
- **Status:** OPEN
- **Description:** Confirmed rules (Battle Segment clock advance, NPC and player reinforcements, round-carried force counts, victory and defeat by zero count, Mecha counted as one unit, withdrawal continuing as Grunt, Strategic Heat on withdrawal) have no code yet.
- **Recommended resolution:** Implement in phases C5-F, C5-G, and C5-H in order, each with its own verify scene.

### Issue C5-5: Strategic Heat on withdrawal is not wired
- **Category:** Cross-phase dependency (C4 heat system)
- **Status:** OPEN
- **Description:** The confirmed rule adds a small Strategic Heat amount on withdrawal. `CampaignStrategicHeat` exists (C4-B1), but no producer calls it from a Turf War withdrawal yet.
- **Recommended resolution:** Connect when C5-H implements withdrawal.

### Issue C5-6: Non-territory "Grunt manpower pool" not yet built
- **Category:** Feature gap (Phase C5-E)
- **Status:** OPEN
- **Description:** `CampaignPlayerManpowerPool` does not exist. Grunt counts in the confirmed Turf War rules depend on it.
- **Recommended resolution:** Implement in Phase C5-E before C5-F.

### Issue C5-7: Exit-time resource-leak warnings in combat scenes (pre-existing, not C5)
- **Category:** Test hygiene (outside C5)
- **Status:** OPEN (baseline confirmed; root cause not investigated)
- **Description:** Headless runs of `dynamic_encounter_director_verify`, `missile_lock_release_verify`, `missile_lock_cone_sweep_verify`, `weapon_drop_side_effects_verify`, and `harbor_combat_map_verify` print "resources still in use at exit" or "ObjectDB instances leaked" after all checks pass. A run of the same scenes on `f501a0ed`, the commit before C5-B, printed the same warnings with exit 0. `missile_dual_trigger_contention_verify` printed them on one run and not another, so the warning is intermittent.
- **Recommended resolution:** Track down the leaking resources in a separate combat-cleanup task. Do not fold this into the campaign phases.

### Status update (C5-E through C5-K)
- **C5-1 (yields not persisted): RESOLVED in C5-J.** Yields and claim cost are serialized with territories.
- **C5-4, C5-5, C5-6: partly resolved.** Pool (C5-E), Turf War and resolution (C5-F/G), and heat on withdrawal (C5-H) exist. Live combat wiring is still open (C5-14).

### Issue C5-8: Boundary guard flags the mission registry file name
- **Status:** OPEN, needs your decision.
- `campaign_action_orchestration_boundary_verify` forbids any file whose name contains `campaign_mission`. `scripts/systems/campaign_mission_registry.gd` (C5-I, the plan's named mission owner) matches, so that check fails. Permission to add a narrow exception was denied by the tool guard, so the test was NOT changed.
- **Options:** (a) approve a one-file allowlist entry for `campaign_mission_registry.gd`; (b) rename the owner; (c) narrow the pattern.

### Issue C5-9: Rare persistence flake
- **2026-12-04:** `campaign_turn_player_entry_verify` failed once in a full regression at `[U] Load run succeeds` and `[U] Turn survives save/load exactly`. It passed three runs in isolation, `run_tests.sh`, and a second full regression (131/131). Same kind of flake as above; the cause is still unknown.
- **Status:** OPEN, unexplained.
- In one full regression run, `campaign_c5_persistence_verify` restored an empty node registry and empty territories after `load_run`. It passed on repeat runs and when run in the same order as the failing run. The root cause is not known.

### Issue C5-10: Turf War reinforcements and Battle Segments not implemented
- **Status:** OPEN (C5-F/G scope gap). NPC and player reinforcements, the Battle Segment clock, and Grunt travel time are not built.

### Issue C5-13: Tie at zero is a defeat
- **Status:** Decided by implementation, not confirmed by the user. Simultaneous zero keeps the territory with the defender.

### Issue C5-14: Live combat bridge not wired
- **Status:** CODE WIRED (2026-11-30), NEEDS IN-GAME PLAYTEST. `CampaignTurfCombatBridge` (`scripts/systems/campaign_turf_combat_bridge.gd`) deploys the Mecha, enters tactical combat as "grunt" from SEND MECHA, and maps `combat_ended` (victory / defeat), `combat_escaped`, and the `GameManager.return_to_board` / `return_to_node_map` / `game_over` exit funnels onto `apply_tactical_result`. Verified headless by `campaign_c5_turf_combat_bridge_verify.tscn` (33/33). Not yet verified: a real tactical fight launched from the node map, and the scene return path.

### Issue C5-15: Placeholder balance and content
- **Status:** OPEN (C5-3 extended). Daily mission templates and rewards, the Grunt loss rate, hire prices, withdrawal heat, and claim costs are placeholders. Hire price and loss rate are passed in as configuration.

### Status update (C5-10, C5-13, C5-8, C5-15 after the user decisions)
- **C5-8 (guard flags the mission file): RESOLVED.** One narrow exception was approved and added for `campaign_mission_registry.gd` and its `.uid`.
- **C5-10 (segments and travel): RESOLVED.** Battle Segment clock, travelling Grunts, and NPC reinforcements join at segment boundaries. Travelling Grunts return in full if the war is decided first.
- **C5-13 (tie at zero): RESOLVED by user decision.** Simultaneous zero is a mutual wipe and leaves the territory empty.
- **C5-15 (placeholder balance): PARTLY RESOLVED.** Values moved to `resources/data/campaign/c5_balance.tres`. All values remain placeholders until tuned.
- **C5-9 (persistence flake): OPEN, not reproduced** in five consecutive runs.
- **C5-14 (live combat wiring): CODE WIRED, PLAYTEST PENDING.** See the C5-14 entry above.
- **C5-16 (auto-battle UI): RESOLVED.** The AUTO-RESOLVE button is wired in the Turf War panel (C5-UI, `campaign_c5_territory_ui_verify` 16/16).
- **C5-5 (heat on withdrawal): RESOLVED.** Withdrawal, escape, and abandon add `withdraw_heat` at the territory's first member node through `CampaignTurfCombatBridge`.

### Issue C5-17: Squad tokens, steps 2 and 3
- **Status:** RESOLVED. Step 1 (tokens shown, C5-TOK1), step 2 (click to move, C5-TOK2), the move limit (C5-TOK3) and step 3 (Outland arrivals, C5-TOK4) are done.
- **Step 2 (move by clicking): RESOLVED (C5-TOK2).** Moves go through the detachment panel and the convoy's TRAVEL.
- **Move limit: RESOLVED (C5-TOK3).** User decision 2026-12-02: each squad and the convoy move one block per campaign turn, and moving costs nothing. `CampaignMoveLedger` counts moves per turn; the player orders `CampaignPlayerForceAction.order_move` and `CampaignPlayerMovement.order_move` enforce it. The one-hop primitives stay unlimited for internal callers; a guard test keeps player UI on the orders.
- **Step 3 (Outland arrivals): RESOLVED (C5-TOK4).** User decision 2026-12-02: a small owner may create NPC squads during play. `CampaignArrivals` holds the scenario's arrival schedule (`ScenarioDefinition.scheduled_arrival_specs`) and registers each squad through `CampaignForce.register_force` when its turn begins. block_frontier: Outland enters at blk_03 on turn 3 and at blk_10 on turn 6 (2 units, 20 strength each, PROVISIONAL). This is a fixed schedule, not random events: a strategic event system is still C9.
- **Decision made (ADR 0004, 2026-12-02):** the pilot gets 4 action points per turn, and squads keep one hop per turn without spending them. The convoy's one move per turn (C5-TOK3) will be replaced by action points. The earlier conflict note follows. ADR 0003 (Proposed, written in parallel the same day) describes a different time model: a shared pool of about 3 to 4 action points per day, where moving one block costs one point. Its point 4 still says moves are unlimited, which C5-TOK3 has since changed. The design owner must choose: per-unit moves (built) or a shared daily action-point pool. All player moves go through the two `order_move` functions, so either model only changes `CampaignMoveLedger` and those two orders.
- **Follow-ups:**
  - Arrived squads do not move yet. NPC squads have no AI; this is ADR 0004 step 6.
  - **Resolved 2026-12-02 (C5-MAPREAD):** Outland is now hostile to every faction in block_frontier.
  - **Resolved 2026-12-02 (C5-MAPREAD):** map colours follow faction slots (the player is always blue, then red, green, yellow), so the convoy and Outland no longer look alike.
  - Recorded for the battle scene (not started): mass-production mechs keep their default paint, custom mechs may use custom paint, and a squad leader gets red (or another standout colour) shoulder armour.

### Issue C5-39: Mech capsule fitted to the loadout (2026-12-10)
- **Mech capsule, fitted to the loadout (2026-12-10):** `MechCollisionFit` sizes the capsule from the assembled meshes after every part build (`PartMeshManager`, one frame later). Height is the visible mesh height, radius the torso half-width. Game-scale: Standard 5.06 m, Heavy 5.62 m, Extended 6.05 m, radius 0.96 m. The scene default in `mecha_base.tscn` is now the Standard values (5.06 m, 0.96 m, centred at 2.53 m). Capsule base stays at the origin. The feet float about 0.18 m above the floor on `main`, because the pelvis grounding (commit 3a13e02b, `idle_grounding_verify`) lives only on `feat/valkren-phase1`. Moving the capsule does not fix that. Pose-dependent measurements (idle bob) are compared with a 0.35 m tolerance in the dummy and resolver checks. Enemies and allies refit to their own loadouts. Not caused by this change: `enemy_cover_collide_verify` is flaky, and `escape_zone_verify` and `melee_helpers_verify` fail on the previous commit.
- **Open: heavy legs lift vs mesh height (2026-12-11):** measured in `socket_rest_follows_frames_verify` (`_dbg` probe, reverted). Standard: body y 3.841, lowest visible point 1.612, highest 7.988. Heavy: body y 4.880 (+1.039, the full rest lift), lowest visible point 1.810 (+0.198), highest 8.619 (+0.631). So the pelvis rises by the full lift but the visible leg meshes only move the bottom by 0.2 m. Inferred: the heavy leg meshes do not stretch to the raised hip, so the legs stop about 0.8 m short of it. The capsule follows the mesh, so it grows by 0.46 m. Decide: stretch or re-socket the heavy legs, or cap the lift. Confirm in game before changing geometry.

### Issue C5-21: Pilots replace Grunts (ADR 0005, accepted 2026-12-04)
- **Status:** OPEN, not implemented. Grunts become pilots with HP. The pilot is the only troop; the cap stays at 20 per base; the squad leader's trait sets the break point; rounds use random-target shots until HP is 0. Replaces the Grunt rules in C5-E/F/G and the flat hire buttons. Build order is in ADR 0005.

### Issue C5-19: ADR 0004 not implemented yet
- **Status:** OPEN (design accepted 2026-12-02, no code yet). ADR 0004 sets the turn phases (War, Pilot, Squad, Enemy), the pilot's 4 action points, hiring Grunts at bases, forming Squads, Readiness and Relief, Supply Lines, and bases on `block_frontier`. It lists a six-step build order. It replaces C5-TOK3 (convoy move), C5-10 (Battle Segments), the HIRE/COMMIT buttons in the Turf War panel, and RAISE DETACHMENT (C8-B). Each replaced behaviour needs a regression test when it changes.
- **Progress:** step 1 is partly done (2026-12-02).
  - Bases on block_frontier: federation home on blk_01, Zeon home on blk_24, three unowned forward bases on blk_12, blk_21 and blk_09 (`campaign_block_scenario_verify` 24/24).
  - Pilot action points: `CampaignPilotPoints` gives 4 per turn. The convoy move, map orders, claim, Turf War start and SEND MECHA each cost 1 point through `run_order` / `dispatch_order`. The convoy no longer uses `CampaignMoveLedger` (`campaign_pilot_points_verify` 30/30).
  - Hiring and forming squads: `CampaignHiring` (`campaign_hiring_verify` 20/20). Hire from any held base, cap 20 per held base counting squads and the garrison, squads of 1-10 Grunts at 10 strength each. The Turf War panel's HIRE/COMMIT is gone.
  - RAISE DETACHMENT is retired from the UI (2026-12-03): the panel no longer has the button, and `raise_player_detachment` stays as an internal primitive, guarded by `campaign_player_force_action_verify`.
  - Squad phase (2026-12-03): `CampaignSquadPhase` runs at END TURN. Readiness (HP 50 / ammo 30 / energy 20), relief threshold (default 40%), lock, walking one hop toward the nearest held base, paid refill at base, and joining a war on the squad's block. `campaign_squad_phase_verify` 23/23.
  - Joined squads now STAY on the map and fight in the war. Their units count in the war, round and auto-battle losses are shared back onto them (`CampaignTurfWarManager._apply_attacker_losses`), and each END TURN in a war costs them 10 points per part (`SIEGE_WEAR_PER_TURN`). When the war is decided they are free again.
  - Pilot pool built 2026-12-04 (`CampaignPilotPool`): pay credits (60 each by default) to hire pilots, choose how many up to the cap (2 per held base; base upgrades and perks will add to it via `extra_capacity`). Hired pilots are generated by `PilotGenerator.generate_hire_pool` (random name, trait, perk). A pooled pilot can lead a squad, which takes the pilot's trait and so its break point. `campaign_pilot_pool_verify` 13/13. Not yet built: pilots dying, healing, and the pilot's own HP; base upgrades raising the cap.
  - Built 2026-12-04: break point from the leader's trait (`AIPilotTraits` flee threshold; aggressive 10%, cautious 45%, standard 25%). A broken, unlocked squad leaves its war (`CampaignTurfWarManager.withdraw_squad`) and falls back to the nearest base; at base it refills. Checked by `campaign_squad_phase_verify` (K). No UI yet to set the leader's trait.
  - Decided 2026-12-04: squads' repair costs come from the central SUPPLY pool (built as the base refill).
  - Still open: a squad's units are not returned to the Manpower Pool when it dies; the war's `mecha` battle result does not yet write squad readiness; supply-line cuts and the ambush roll are not built. The panel now has LOCK / UNLOCK SQUAD and a RELIEF threshold button (steps 0 to 100 by 10), checked in `campaign_squad_phase_verify` (I).

### Issue C5-20: A test overwrites the player's save file
- **Status:** OPEN. During a full regression run, some suite writes `user://savegame.json` and does not restore it: it clears `active_hangar_mech_id` and regenerates armour uids. Running tests on a machine with a real save changes that save. Find the suite and make it back up and restore the save, like the campaign suites do.

### Issue C5-18: Route lines cross other blocks
- **Status:** RESOLVED 2026-12-02 (C5-MAPREAD). An exact geometry check on the current map found no centre-to-centre line actually crossing a third block's outline. The lines did cut diagonally across street corners, so it was hard to see which street linked two blocks. Each route now runs from the block centre to its edge, crosses the shared street straight across, and runs on to the other centre (`CampaignMapBlocks.route_path`). `campaign_map_readability_verify` checks every route and finds no crossings.
- **Remaining:** the Detachments panel still uses its own large fonts. ADR 0004 step 1 rebuilds it as squad management.

---

## 5. Mech Blueprint / Factory Migration (2026-11-30)

Goal: one source of truth for mech construction. Enemies first, then allies, backup mechs, and the player roster.

### Done
- Energy profile per archetype: `MechBlueprint.ENEMY_ENERGY_PROFILES` + `MechFactory.apply_enemy_energy_profile()`.
- Grunt loadout (frame tier, armour pick, faction paint, heal of stored loadouts): `MechFactory.generate_mech_loadout()` / `heal_stored_loadout()`. `enemy_dummy._enemy_loadout()` and `PilotGenerator.generate_mech_loadout()` both delegate to it. The duplicate copy in `pilot_generator.gd` was removed.
- Body scale per archetype: `MechBlueprint.enemy_body_scale()`.
- Socket tree (Head/Body/Arms/Legs + forearm/shin/foot containers): `MechFactory.ensure_socket_nodes()` builds it from `FrameVariantData.STANDARD_REST` plus `MechBlueprint.DUMMY_SOCKET_OVERRIDES`. `enemy_dummy` and `ally_dummy` delegate; their duplicate tables were removed. Verified by `mech_socket_single_source_verify` 7/7. Head 4.681 stays an explicit override because `mecha_combat_refinements_verify` pins it.

### Still open (not yet migrated)
- `ally_dummy.apply_mech_loadout()` and `backup_mech_spawner.gd` still build bodies with their own code paths.
- Weapon/attack profile per archetype (`EnemyAttackTemplates`, `_build_fire_core`, `_mount_visual_loadout`) lives in `enemy_dummy.gd`.
- Frame family (Valkren / Valkyrie) is only a `frame_variant` string handled by `FrameVariantResolver`; there is no blueprint type yet.
- Player roster mechs (`GlobalData` roster + `mecha_base.tscn`) do not go through the factory.
- `patrol_system._build_faction_paint` fallback table is a different mapping (fleet archetype strings), not the enemy palette. Its comment that it "mirrors enemy_dummy._archetype_palette" is stale.

### Errors found during the migration (status)
1. **Stale global class cache** (`.godot/global_script_class_cache.cfg`): `save_game_io.gd` failed to parse and broke many suites. Fixed by `Godot --headless --import`. Run it after adding any `class_name` script.
2. **Static `reset_state()` in the turf bridge did not clear state** in headless runs (body never executed). Renamed to `clear_live_state()`. Cause not identified.
3. **Duplicate grunt loadout logic** in `pilot_generator.gd` and `enemy_dummy.gd` had drifted (faction-tier pick existed only in the pilot path). Fixed by consolidation.
4. **Enemy dash/energy** (regen during cooldown): fixed in `39f9d43d`.
5. **`tests/enemy_melee_anim_verify.tscn` fails 10/10 (environmental, not code).** `Mech_00_Anim.fbx` lives under `download/`, which is gitignored, and is not present in this checkout. `MechaActionAnimator` then returns false and the test fails. Fix: copy `download/Mech_00/Char_Anim/Mech_00_Anim.fbx` from the machine that has it. This suite is not in `run_tests.sh`.
6. **`clip_retarget_verify` format-string leak** (`mean=%.1f` printed raw): not reproducible in the current file; the format is applied correctly. Marked resolved.
7. **`tests/melee_verify.tscn` fails 5/13 (stale, pre-existing).** It expects a rusher `attack_range` of 3.5 and a collision-based swing. R21 (melee pacing) changed the rusher to an 8.5 range with a telegraphed lunge, and the test was not updated. It already failed at HEAD before the migration. It is not in `run_tests.sh`. Fix: rewrite the scenario around the lunge model.
8. **`tests/test_faction_economy_and_ai.gd` cannot run with `-s`.** Compiling `global_data.gd` needs the `EventBus` autoload, which is not loaded in script mode. Run it as a scene, or drop it. It is not in `run_tests.sh`.


### Slice 4: base combat stats (done)
- `EnemyAttackTemplates` keeps its API as a facade. The numbers moved to `MechBlueprint.enemy_stats()` / `enemy_hp()`, copied from the source with the enum names replaced by integers.
- `MechFactory.apply_enemy_base_stats()` writes the stats. `enemy_dummy._apply_archetype_stats()` calls it.

# Open Issues & Known Limitations

This document tracks unresolved investigations, technical debt, and known runtime limitations with concrete evidence.

---

## 1. Active Investigations

### Issue 1: Animation & Combat Lunge Synchronization
- **Category:** Combat / Animation Pipeline
- **Status:** **PARTIALLY RESOLVED / IN-GAME FIXTURE VERIFIED** (Locomotion fixture resolved; live combat lunge unverified)
- **Symptom Description:**
  - Original symptom: Mecha attack logic may move or lunge the character before the imported attack animation visually plays. Full-body motion may not be visible; only certain body parts may appear animated during certain attacks.
  - Test fixture symptom (Resolved): `test/unit/clip_ingame_verify.tscn` exhibited 4/10 failures with leg swing limited to ~5.0° and 0 cadence crossings inside `mecha_base.tscn`.
- **Root Cause & Resolution (In-Game Locomotion Fixture — R20-I1..R20-I3):**
  - **Root Cause:** The original `clip_ingame_verify.gd` test fixture assigned `mecha.velocity` directly on `CharacterBody3D` without setting movement command buffers (`cmd_world_direction`). On every physics frame, `MechaController._apply_movement()` calculated `desired_velocity = Vector3.ZERO` and overwrote horizontal velocity to 0.0. Consequently, `MechaAnimation` observed `velocity.length() <= 0.8`, aborted clip retargeting, and fell back to `procedural_idle`. The observed 5.0° "swing" was merely the mecha's initial asymptotic lerp from 0.0° into its 8.0° standing combat idle crouch.
  - **Resolution:** In R20-I3, `test/unit/clip_ingame_verify.gd` was corrected to drive locomotion via the authoritative public controller interface: `mecha.set_drive_commands(Vector3(0, 0, -1), Vector3.ZERO)`.
  - **Verification Evidence (2026-10-27, Godot 4.6.2.stable, headless):**
    - `test/unit/clip_ingame_verify.tscn` — **14/14 PASS (Exit code 0)**:
      - Horizontal velocity sustained at ~10.5 m/s (above 0.8 m/s threshold).
      - Active animation branch: `clip_sprint_kimodo`.
      - Forward run leg swing: **80.9°** (exceeds 5.0° threshold).
      - Cadence crossings: **7 crossings** over 120 frames.
      - Arm loss robustness: **78.0°** leg swing persists after left arm destruction.
      - Speed scaling: fast speed (7.0 m/s) exhibits **7 crossings** vs slow speed (2.0 m/s) **2 crossings**; slow speed strides at **77.1°**.
      - Airtime grace: **32.3°** motion with `clip_sprint_kimodo` retained across brief airborne pulse.
      - Stop deceleration: returns cleanly to `procedural_idle`.
    - Canonical regression suite `./run_tests.sh` passed cleanly with exit code 0.
- **Remaining Open Limitations:**
  - Interactive-window visual and perceptual animation rendering was not performed (headless only).
  - Combat-attack lunge synchronization during active weapon/melee attacks remains to be verified in live combat scenes.

### Issue 6: Isolated Retarget Verification Missing "run" Clip on GLB Source
- **Category:** Animation Pipeline / Retargeting Verification
- **Status:** **RESOLVED / SKELETAL RETARGET VERIFIED** (Asset restored & retargeting fixture verified; visual parity unverified)
- **Symptom Description:**
  - Standalone verification scene `test/unit/clip_retarget_verify.tscn` originally failed with exit code 1:
    `CLIP_RETARGET FAIL: run clip present on retarget source`
- **Root Cause & Resolution (R20-I5..R20-I10):**
  - **Root Cause:** In commit `6011fa43`, `scenes/mecha/animations/innerframe_run_cycle_clean.glb` was re-exported from `innerframe_animation_handmade.blend` with unbaked bone channels, generic 37-bone Blender names (`Bone.*`), and action name `"RunCycle"` instead of `"run"`. Consequently, `MechaClipRetarget._build_source()` discarded the clip. Even when aliased, `_bone_idx()` lookups for `MechaRig` canonical bone names (`Bone_Thigh_L`, etc.) failed (`-1`), producing zero swing deltas across all body pivots.
  - **Resolution:**
    1. In R20-I6, `MechaClipRetarget` added `CLIP_ALIASES` to support `"RunCycle"` if present, and exposed `get_source_animation_name()`.
    2. In R20-I8, the canonical 24-bone GLB asset with active animated skeletal channels was restored from historical commit `af08c13da808cd670089fed029804b166e14a5a3`.
    3. In R20-I9, Godot 4.6.2 executed a controlled `--import` pass, recompiling `.godot/imported/...scn` to the restored 24-bone rig.
    4. In R20-I10, `test/unit/clip_retarget_verify.gd` aligned its assertion to accept either canonical `"run"` or legacy alias `"RunCycle"`.
- **Verification Evidence (2026-10-27, Godot 4.6.2.stable, headless):**
  - `res://test/unit/innerframe_rig_verify.tscn` — **8/8 PASS (Exit code 0)**:
    - All 16 `MechaRig` bones present, 24 bones total, head scale verified at 4.28m, `"run"` clip confirmed.
  - `res://test/unit/clip_retarget_verify.tscn` — **16/16 PASS (Exit code 0)**:
    - Run clip present, resolved animation valid (`"run"`), source skeleton valid, all pivots finite.
    - Leg swing: Left **105.6°**, Right **103.7°** (exceeds 10.0° threshold).
    - Antiphase correlation: **-0.78** (below -0.3 threshold).
    - Knee flexion: **65.4°** (exceeds 10.0° threshold).
    - Arm pump: **70.0°** (exceeds 5.0° threshold).
    - Hip bob: **0.021 m** (exceeds 0.005m threshold).
    - Torso pitch mean: **-33.3°** (within [-40°, -20°] window).
    - Speed rate scaling and missing-pivot robustness verified.
  - `res://test/unit/clip_ingame_verify.tscn` — **14/14 PASS (Exit code 0)**:
    - Zero regression to live mecha locomotion.
- **Remaining Open Limitations:**
  - Visual parity of the restored 45-mesh asset against the 78-mesh model (Round 3 thigh cylinder resculpt) remains unverified (note: meshes are freed at runtime by `_free_meshes(inst)` as it operates purely as a skeletal pose driver).
  - Interactive-window visual animation rendering remains outstanding (headless test only).

### Issue 2: Offline LSP Server Environment
- **Category:** Developer Tooling / Serena Semantic Analysis
- **Status:** **ACTIVE WORKAROUND**
- **Description:**
  - Serena's GDScript LSP language backend expects Godot Editor running with LSP enabled on port 6008.
  - When Godot is not running in editor mode, LSP-based tools (`find_symbol`, `get_symbols_overview`, `find_referencing_symbols`) return connection errors.
- **Remediation / Standard Operating Procedure:**
  - Use exact text pattern search (`search_for_pattern`), direct file inspection (`view_file`), and Godot headless CLI test runners (`& 'D:\godot\Godot_v4.6.2-stable_win64_console.exe' --headless ...`) for symbol and architecture validation.

### Issue 5: Pose-Bone Local-Location Channels Do Not Deform Mesh (Blender 5.2, innerframe blend)
- **Category:** Asset Tooling / Blender 5.2 Animation Authoring (`scratch/innerframe_animation_handmade.blend`)
- **Status:** OPEN INVESTIGATION — root cause unknown; safe workaround proven in production. Do NOT retry pose-loc key authoring on skinned/bone-parented pieces without a reproducible probe.
- **Description:** Authoring pose-bone local `location` keyframes over the RunCycle action never reached deformed world vertices on skinned and bone-parented pieces, while quaternion channels from the same action evaluate live and pose correctly in the same build. Resolution path taken: revert all `Bone.001` local-location keys to 0.0 and carry piece motion in mesh data transforms instead (torso raise +0.40, session note §8 of `WORK_HANDOFF.md`) — verified coherent.
- **Evidence (2026-10-19):**
  - Same channelbag, same slot: `rotation_quaternion` fcurves read live per-frame; locally-added `location` fcurves on the same pose bone produced zero world-extent delta at every sampled frame (legs, thighs) regardless of `frame_set` flip (25→26) for re-evaluation.
  - Rigid-affirmation vs negation: typing values into the same channel verifies in the channel and predicted on a probe empty, yet measured deformed extents stayed identical — prediction and mesh measurement disagreed by a constant, independent of frame.
  - Quaternion path empirically healthy: legs read swinging across frames (channels + evaluated bone children), so this is not slot/bag staleness in general.
- **Open questions:** why local location is consumed differently from rot/quat on this rig build (5.2), whether `armature.data.pose_position`, slot handle binding, or a hidden parent-conjugation path is involved, and whether other Blender 5.2 files reproduce it.
- **Deliverable gate:** reopen only with a minimal repro blend showing a loc-only channel that DOES deform a vertex — or confirm by reversing the above. Ref authoring rule until then: pose quaternion only; positional changes in mesh data.

---

## 2. Resolved Issues (Reference)
- **Phase C2.8 Scene Transition Seam (Resolved in `c67f8b1`):**
  - Exiting Hangar or finishing tactical combat previously returned unconditionally to `res://scenes/board/game_board.tscn`.
  - Resolved by adding campaign state check to `GameManager.return_to_board()`: if `current_campaign_player_node_id`, scenario ID, or registered campaign nodes are present, route to `res://scenes/ui/campaign_node_map.tscn`.
- **Shoulder-Bridge Right-Side Floating Pieces (Resolved 2026-10-19, fix9):**
  - Symptom: `JointBallBody_R` / `JointBracket_R` rendered floating far off the mirror plane (world x≈3.0–3.25, z≈8.9–9.2 instead of x≈1.6, z≈4.6).
  - Root cause: their local mesh vertices were displaced by a uniform (+1.48, +0.65, +4.39) from the x-flip of the `_L` twins; the animation matrices were already exact X=0 mirrors and untouched.
  - Resolution: the two `_R` local meshes rewritten as exact x-flips of `_L` (fix9); brute-force world/local verification passes frames 0–36; deployed to `scratch/innerframe_animation_handmade.blend` (hash `8BB9A1AADC43D57C`…). User decision: no purge of `_R` actions / pinv restore (they were proven correct).
  - Lesson: `mathutils.kdtree.KDTree.find()` returns `(co, index, dist)` — vertex-mirror checks that read the first element as a distance false-pass; use brute-force comparison. Headless render checks must assign `sc.camera` explicitly and place the camera exactly on the mirror plane (x=0).

---

## 3. Known Pre-existing Test Failures (Unrelated to C4)

The following failures were observed during C4 regression runs and classified with baseline evidence. None is caused by C4 Heat/Detection/Threat/Turn/Persistence/Hook work (C4 hooks run strictly post-success and return receipts unmodified, so they cannot produce `ok:false` results). Do not fix them in a C4 task; triage separately.

### Issue 3: Repair Professional-Repair Constant Undefined
- **Category:** Hangar / Repair Persistence
- **Status:** PRE-EXISTING FAILURE (36 checks, 1 failure in `repair_persistence_cycle_verify.tscn`)
- **Symptom Description:**
  - `SCRIPT ERROR: Invalid access to property or key 'PROFESSIONAL_REPAIR_CREDITS_PER_ARMOR_HP' on a base object of type 'Node (global_data.gd)'` at `repair_system.gd:189`.
  - Failing assertion: professional repair cost is positive (0 credits).
- **Evidence:** The constant is referenced exactly once (`repair_system.gd:189`) and defined nowhere in the repository. Causally disjoint from all C4 files.
- **Recommended triage:** Define the constant or correct the lookup in a dedicated repair-system task with its own regression run.

### Issue 4: Dispatch / Movement / Action Contract Suite Drift
- **Category:** Campaign Action Contract Tests (setup/world drift, test bugs, missing globals)
- **Status:** PRE-EXISTING FAILURES (reproduced without C4 changes where re-verified)
- **Symptom Description:**
  - `campaign_player_action_intent_dispatch_contract_verify.tscn`: 39 passed, 1 failed (Q1 depot intent expects `action_not_implemented`). Reproduced identically on a pristine `e7b99529` worktree (39/1, same Q1).
  - `campaign_attack_action_verify.tscn`: TEST J Attack/Capture succeed (2 failures). Reproduced identically with C4 production edits stashed.
  - `campaign_action_resupply_contract_verify.tscn`: G4/G5 city-resupply success (59 passed, 2 failed). Reproduced identically on a pristine worktree; root cause class is test fuel/world setup (G4 expects success where setup yields rejection), not exposure hooks.
  - `campaign_player_route_movement_contract_verify.tscn`: B2/F1/G1/G2/H4/H5/H6/R1/R6 (position/source expectations) plus `GlobalData.in_combat` missing-member script error in the test path.
  - `campaign_capture_action_verify.tscn`: E4/E6 expect `node_cannot_capture`, got `player_not_at_node` (validation-order setup drift).
  - `campaign_trade_action_verify.tscn`: C9 expects `node_cannot_trade` (node-type/world setup drift).
  - `campaign_action_investigate_contract_verify.tscn`: J3/J4/L1/L2 plus invalid-cast script errors at test lines 349/391 (test-code cast bug).
  - `campaign_multi_action_coexistence_verify.tscn`: J1 plus the same test-file cast error at line 391.
  - `campaign_node_action_capability_contract_verify.tscn`: T4 ×4 (expected vs actual rejection reasons; setup drift).
- **Evidence:** Failures assert `ok:false`/setup-dependent values in validation paths that execute before any C4 hook; hooks cannot convert success to failure by construction. Pristine-baseline reproduction performed for the dispatch, attack, and resupply suites; remainder classified by failure-message causal analysis (missing globals, test cast bugs, fuel/world assumptions).
- **Recommended triage:** Per-suite setup alignment in dedicated tasks; do not bundle with C4 closure.

---

## 4. Phase C5 Turf War & Territory Open Items (in progress)

Source design: `docs/ai/C5_CAMPAIGN_TERRITORY_TURFWAR_PLAN.md` (Section 4.3 and Section 7 confirmed decisions). Glossary: `GLOSSARY.md`.

### Issue C5-1: Territory yields are not persisted yet
- **Category:** Persistence (belongs to Phase C5-J)
- **Status:** OPEN, deferred by phase boundary
- **Description:** `category`, `income_credits`, and `income_scrap` are stored in `CampaignTerritory` (Phase C5-A) but `CampaignTerritory.serialize()` does not write them, so a save/load round-trip resets every territory to unclassified with zero income.
- **Recommended resolution:** Add these keys to the `"territories"` rows in Phase C5-J, with legacy-missing-key defaults, and extend the save round-trip test.

### Issue C5-2: `validate_adjacency()` name differs from the plan
- **Category:** Naming / plan drift
- **Status:** RESOLVED IN CODE, plan wording not updated
- **Description:** Phase C5-A asks for `validate_adjacency()`. Adjacency validation is implemented inside `CampaignTerritory.validate()` (symmetry, duplicates, self-links, dangling references). No separate method exists.
- **Recommended resolution:** Either accept `validate()` as the authority and update the plan, or add a thin wrapper that filters adjacency-only problems.

### Issue C5-3: Balance values are unset placeholders
- **Category:** Balance / Tuning
- **Status:** OPEN by decision (Q3, Q5c)
- **Description:** Claim cost, recruit cost, daily income, mission rewards, Battle Segment length, and Grunt travel time have no confirmed values. The C5-A yield values in scenario data are placeholders, not tuned numbers.
- **Recommended resolution:** Tune in a dedicated pass with `tools/campaign_balance_sim`, then record the values in the data resources.

### Issue C5-4: Turf War combat rules are not implemented
- **Category:** Feature gap (Phases C5-F through C5-H)
- **Status:** OPEN
- **Description:** Confirmed rules (Battle Segment clock advance, NPC and player reinforcements, round-carried force counts, victory and defeat by zero count, Mecha counted as one unit, withdrawal continuing as Grunt, Strategic Heat on withdrawal) have no code yet.
- **Recommended resolution:** Implement in phases C5-F, C5-G, and C5-H in order, each with its own verify scene.

### Issue C5-5: Strategic Heat on withdrawal is not wired
- **Category:** Cross-phase dependency (C4 heat system)
- **Status:** OPEN
- **Description:** The confirmed rule adds a small Strategic Heat amount on withdrawal. `CampaignStrategicHeat` exists (C4-B1), but no producer calls it from a Turf War withdrawal yet.
- **Recommended resolution:** Connect when C5-H implements withdrawal.

### Issue C5-6: Non-territory "Grunt manpower pool" not yet built
- **Category:** Feature gap (Phase C5-E)
- **Status:** OPEN
- **Description:** `CampaignPlayerManpowerPool` does not exist. Grunt counts in the confirmed Turf War rules depend on it.
- **Recommended resolution:** Implement in Phase C5-E before C5-F.

### Issue C5-7: Exit-time resource-leak warnings in combat scenes (pre-existing, not C5)
- **Category:** Test hygiene (outside C5)
- **Status:** OPEN (baseline confirmed; root cause not investigated)
- **Description:** Headless runs of `dynamic_encounter_director_verify`, `missile_lock_release_verify`, `missile_lock_cone_sweep_verify`, `weapon_drop_side_effects_verify`, and `harbor_combat_map_verify` print "resources still in use at exit" or "ObjectDB instances leaked" after all checks pass. A run of the same scenes on `f501a0ed`, the commit before C5-B, printed the same warnings with exit 0. `missile_dual_trigger_contention_verify` printed them on one run and not another, so the warning is intermittent.
- **Recommended resolution:** Track down the leaking resources in a separate combat-cleanup task. Do not fold this into the campaign phases.

### Status update (C5-E through C5-K)
- **C5-1 (yields not persisted): RESOLVED in C5-J.** Yields and claim cost are serialized with territories.
- **C5-4, C5-5, C5-6: partly resolved.** Pool (C5-E), Turf War and resolution (C5-F/G), and heat on withdrawal (C5-H) exist. Live combat wiring is still open (C5-14).

### Issue C5-8: Boundary guard flags the mission registry file name
- **Status:** OPEN, needs your decision.
- `campaign_action_orchestration_boundary_verify` forbids any file whose name contains `campaign_mission`. `scripts/systems/campaign_mission_registry.gd` (C5-I, the plan's named mission owner) matches, so that check fails. Permission to add a narrow exception was denied by the tool guard, so the test was NOT changed.
- **Options:** (a) approve a one-file allowlist entry for `campaign_mission_registry.gd`; (b) rename the owner; (c) narrow the pattern.

### Issue C5-9: Rare persistence flake
- **2026-12-04:** `campaign_turn_player_entry_verify` failed once in a full regression at `[U] Load run succeeds` and `[U] Turn survives save/load exactly`. It passed three runs in isolation, `run_tests.sh`, and a second full regression (131/131). Same kind of flake as above; the cause is still unknown.
- **Status:** OPEN, unexplained.
- In one full regression run, `campaign_c5_persistence_verify` restored an empty node registry and empty territories after `load_run`. It passed on repeat runs and when run in the same order as the failing run. The root cause is not known.

### Issue C5-10: Turf War reinforcements and Battle Segments not implemented
- **Status:** OPEN (C5-F/G scope gap). NPC and player reinforcements, the Battle Segment clock, and Grunt travel time are not built.

### Issue C5-13: Tie at zero is a defeat
- **Status:** Decided by implementation, not confirmed by the user. Simultaneous zero keeps the territory with the defender.

### Issue C5-14: Live combat bridge not wired
- **Status:** CODE WIRED (2026-11-30), NEEDS IN-GAME PLAYTEST. `CampaignTurfCombatBridge` (`scripts/systems/campaign_turf_combat_bridge.gd`) deploys the Mecha, enters tactical combat as "grunt" from SEND MECHA, and maps `combat_ended` (victory / defeat), `combat_escaped`, and the `GameManager.return_to_board` / `return_to_node_map` / `game_over` exit funnels onto `apply_tactical_result`. Verified headless by `campaign_c5_turf_combat_bridge_verify.tscn` (33/33). Not yet verified: a real tactical fight launched from the node map, and the scene return path.

### Issue C5-15: Placeholder balance and content
- **Status:** OPEN (C5-3 extended). Daily mission templates and rewards, the Grunt loss rate, hire prices, withdrawal heat, and claim costs are placeholders. Hire price and loss rate are passed in as configuration.

### Status update (C5-10, C5-13, C5-8, C5-15 after the user decisions)
- **C5-8 (guard flags the mission file): RESOLVED.** One narrow exception was approved and added for `campaign_mission_registry.gd` and its `.uid`.
- **C5-10 (segments and travel): RESOLVED.** Battle Segment clock, travelling Grunts, and NPC reinforcements join at segment boundaries. Travelling Grunts return in full if the war is decided first.
- **C5-13 (tie at zero): RESOLVED by user decision.** Simultaneous zero is a mutual wipe and leaves the territory empty.
- **C5-15 (placeholder balance): PARTLY RESOLVED.** Values moved to `resources/data/campaign/c5_balance.tres`. All values remain placeholders until tuned.
- **C5-9 (persistence flake): OPEN, not reproduced** in five consecutive runs.
- **C5-14 (live combat wiring): CODE WIRED, PLAYTEST PENDING.** See the C5-14 entry above.
- **C5-16 (auto-battle UI): RESOLVED.** The AUTO-RESOLVE button is wired in the Turf War panel (C5-UI, `campaign_c5_territory_ui_verify` 16/16).
- **C5-5 (heat on withdrawal): RESOLVED.** Withdrawal, escape, and abandon add `withdraw_heat` at the territory's first member node through `CampaignTurfCombatBridge`.

### Issue C5-17: Squad tokens, steps 2 and 3
- **Status:** RESOLVED. Step 1 (tokens shown, C5-TOK1), step 2 (click to move, C5-TOK2), the move limit (C5-TOK3) and step 3 (Outland arrivals, C5-TOK4) are done.
- **Step 2 (move by clicking): RESOLVED (C5-TOK2).** Moves go through the detachment panel and the convoy's TRAVEL.
- **Move limit: RESOLVED (C5-TOK3).** User decision 2026-12-02: each squad and the convoy move one block per campaign turn, and moving costs nothing. `CampaignMoveLedger` counts moves per turn; the player orders `CampaignPlayerForceAction.order_move` and `CampaignPlayerMovement.order_move` enforce it. The one-hop primitives stay unlimited for internal callers; a guard test keeps player UI on the orders.
- **Step 3 (Outland arrivals): RESOLVED (C5-TOK4).** User decision 2026-12-02: a small owner may create NPC squads during play. `CampaignArrivals` holds the scenario's arrival schedule (`ScenarioDefinition.scheduled_arrival_specs`) and registers each squad through `CampaignForce.register_force` when its turn begins. block_frontier: Outland enters at blk_03 on turn 3 and at blk_10 on turn 6 (2 units, 20 strength each, PROVISIONAL). This is a fixed schedule, not random events: a strategic event system is still C9.
- **Decision made (ADR 0004, 2026-12-02):** the pilot gets 4 action points per turn, and squads keep one hop per turn without spending them. The convoy's one move per turn (C5-TOK3) will be replaced by action points. The earlier conflict note follows. ADR 0003 (Proposed, written in parallel the same day) describes a different time model: a shared pool of about 3 to 4 action points per day, where moving one block costs one point. Its point 4 still says moves are unlimited, which C5-TOK3 has since changed. The design owner must choose: per-unit moves (built) or a shared daily action-point pool. All player moves go through the two `order_move` functions, so either model only changes `CampaignMoveLedger` and those two orders.
- **Follow-ups:**
  - Arrived squads do not move yet. NPC squads have no AI; this is ADR 0004 step 6.
  - **Resolved 2026-12-02 (C5-MAPREAD):** Outland is now hostile to every faction in block_frontier.
  - **Resolved 2026-12-02 (C5-MAPREAD):** map colours follow faction slots (the player is always blue, then red, green, yellow), so the convoy and Outland no longer look alike.
  - Recorded for the battle scene (not started): mass-production mechs keep their default paint, custom mechs may use custom paint, and a squad leader gets red (or another standout colour) shoulder armour.

### Issue C5-23: Template design workspace in the hangar (ADR 0006), logic done
- **Status:** PARTLY DONE (2026-12-06). `TemplateDesign` opens a design over the fielded mech (saves it first), closes it (keeps the draft, loads the fielded mech back), and saves a template only when every frame slot is filled. The draft is saved with `CampaignTemplates`. `HangarManager.apply_snapshot_to_live` lets any snapshot load into the live set. `template_design_verify` 5/5. Hangar buttons built (2026-12-06): a TEMPLATE DESIGN submenu item opens the design over the customize page; SAVE TEMPLATE and CLOSE DESIGN appear in the rail only while a design is open; EXIT HANGAR closes an open design first, so the fielded mech is never overwritten. Frame set presets built (2026-12-06): one button per unlocked model fills the four frame slots from that model's frame family (`TemplateDesign.apply_frame_preset`, `template_preset_verify` 5/5). Armour and full-set presets built (2026-12-06): factory armour is stock (flagged design_stock) until the template is saved; saving pays `factory_armour_cost_per_piece` (15 per piece, PROVISIONAL) per stock piece, refunds if the template fails, and drops stock no part uses. The armour set is four pieces (body, arms, leg; the head is part of the body). `template_armour_verify` 8/8. A name field appears in the design rail; an empty name falls back to 'Template N' (2026-12-06). In-game check (2026-12-06): the hangar opens with Template Design in the menu; the design opens and shows the toolbar under the status line (preset dropdown, APPLY PRESET, name field, SAVE TEMPLATE, CLOSE DESIGN). Save and close are not yet clicked in-game.

### Issue C5-26: Squad pilots: add, remove, leader (ADR 0005), built
- **Status:** BUILT (2026-12-07). At a held base, with no war, the squad panel has ADD PILOT (the first waiting pilot), REMOVE PILOT (the last pilot who is not the leader goes back to the pool with his record) and LEADER (cycles the squad's pilots; the squad takes that pilot's trait, so the break point follows). A squad's pilots keep their records (`records`). When the leader leaves or dies, the first pilot left leads. A squad with units but no crew (the starting garrison) gets pilots for its units at run start (`ensure_all_crews`), so every unit is a pilot (ADR 0005). `campaign_squad_pilots_verify` 23/23.
- **Fixed with it:** the pilot cap counted only squad leaders, not every squad pilot (ADR 0005 says the cap counts pilots in squads and in the pool). `total_pilots` now counts every unit. `assign_leader` puts the pilot in the crew too.

### Issue C5-39: Legacy suites investigated (2026-12-10)
- **Real bug fixed, ally frame HP:** the ally's body frame HP included the player's frame-set bonus. `FrameSetSystem.set_hp_flat` and `LoadoutSystem.get_frame_set_hp_bonus` read `GlobalData.weapons.equipped_frames`, so an ally got +25 HP from the player's set (100 instead of 75). The set functions now take the mech's own frames (`null` keeps the player default), and `ally_dummy` passes its frames. `ally_loadout_verify` is the regression check.
- **Real bug fixed, double weapon pickup:** an arm destruction spawned two pickups. `drop_weapon_from_destroyed_arm` emits `weapon_dropped` (pinned by `weapon_drop_side_effects_verify`), and `mecha_health_base._drop_hand_weapon_pickup` spawned a second one. The `weapon_dropped` handler is now the only spawn. `arm_destruction_weapon_drop_verify` 17/0.
- **Stale expectations, ADR 0001 (head merged into body):** phase_2e T7 body armor is 120 (80 + head 40) and body frame 90 (60 + head 30). `ally_loadout_verify` total armor is 250 (body plate 110 + arms 30 + 30 + leg 80); the old 290 counted a head part the humanoid layout no longer has.
- **Stale fixtures:** the arm test looked for `MechaHealth` and a `WeaponManager` that `mecha_base.tscn` does not contain. It now uses `HealthSystem` and adds a `WeaponManager` child the way `game_world.tscn` does, and it waits one frame before checking the mount, because `queue_free` runs at frame end. The fist-select test picked w1 by carry index, but the carry is sorted by weapon class; it now scrolls to w1 by its preview. The tier test selects the upgraded instance in the list before it reads the tier box, since the box follows the selection.
- **Runner:** `run_tests.sh` now includes the five fixed suites. Full run before that change: exit 0. Those five pass individually after it. `pilot_weapons_verify` is not in the runner, because it is red until the decision below.
- **Pilot body invisible (fixed):** the authored pilot kit (`scenes/pilot/pilot_pistol_kit.glb`) has MASK materials with base alpha 0 and no texture, so Godot discarded the body and only the pistol and visor drew. `pilot_controller` now gives those surfaces alpha 1 on per-instance copies. `pilot_kit_body_visible_verify` 6/6.
- **Pilot height:** the pilot's default collision height is now 1.75 m (the user's figure; the mesh code already scales from 1.75 m). `pilot_weapons_verify` checks it.
- **Mech capsule, fitted to the loadout (2026-12-10):** `MechCollisionFit` sizes the capsule from the assembled meshes after every part build (`PartMeshManager`, one frame later). Height is the visible mesh height, radius the torso half-width. Game-scale: Standard 5.06 m, Heavy 5.62 m, Extended 6.05 m, radius 0.96 m. The scene default in `mecha_base.tscn` is now the Standard values (5.06 m, 0.96 m, centred at 2.53 m). Capsule base stays at the origin. The feet float about 0.18 m above the floor on `main`, because the pelvis grounding (commit 3a13e02b, `idle_grounding_verify`) lives only on `feat/valkren-phase1`. Moving the capsule does not fix that. Pose-dependent measurements (idle bob) are compared with a 0.35 m tolerance in the dummy and resolver checks. Enemies and allies refit to their own loadouts. Not caused by this change: `enemy_cover_collide_verify` is flaky, and `escape_zone_verify` and `melee_helpers_verify` fail on the previous commit.

### Issue C5-38: Follow-up batch (2026-12-09)
- **C5-32 fixed:** `missile_salvo_execution_verify` counted every projectile in the group, including ones from earlier sections still being freed. It now counts only projectiles created by the call. Ran 3/3 passes.
- **Fabrication costs 150 credits** (PROVISIONAL). `campaign_mech_stats_verify` L; `campaign_research_panel_verify` B.
- **Generic versions of the factory modules:** `raptor_stride_basic` (+7% speed) and `bastion_plate_basic` (+10% load) are the loot counterparts of RAPTOR Stride Drive and BASTION Plate Servos. `campaign_mech_stats_verify` Q.
- **Legacy `test/unit/mecha/frame_swap_compat_audit`:** its shrink case assumed 2 sockets for `module_slots` 2. ADR 0001 gives torso + head, so the case now uses `module_slots` 1 (2 sockets). Passes 25/25.
- **Still failing:** see C5-39 (the six legacy suites were investigated there).
- **Open:** the roster label has no panel test; the set HP is in the FRAME HP total but has no line of its own; the sight mount has no effect; the Thanatos balance is a placeholder.

### Issue C5-37: UI for blueprints, source picker, fielded model (2026-12-09)
- **Done:** the campaign research section lists a BLUEPRINT button per genuine module (FABRICATE once owned). `campaign_research_panel_verify` B. The squad source picker is tested through the panel (`campaign_source_picker_verify`, new, 7/7). The hangar roster label shows the fielded model ("MODEL: BASTION"), from `HangarManager.body_model_name()` (`campaign_mech_stats_verify` R).
- **Still open:** fabrication has no cost; the roster label is not covered by a panel test (the function is); the blueprint buttons are unstyled.

### Issue C5-36: Batch 2026-12-09, what is still open
- **Done in this batch:** squad source picker (one list of unlocked models and saved templates; a template takes its body's line, which sets its base stats); the player's mech base follows its body's model (Standard unchanged); a full set's HP goes to the body frame and its load to the mech; a Thanatos frame (body, arms, legs) is in the catalog; the backpack has module sockets (2 by default, `module_slots` on the item); a held weapon hosts `module_sockets` modules (default 1); loot turns a genuine module without its blueprint into its generic counterpart.
- **Open, not wired:**
  1. Blueprint UI: no button to research a blueprint or fabricate a genuine module. Fabrication has no cost yet (PROVISIONAL).
  2. Only Stride Servo has a generic grade; other modules have one grade.
  3. Weapon modules: they sit on the physical weapon (`weapon_inventory` entry `modules`, owner decision 2026-12-16), not on a hand. Extended Magazine works (+30% magazine, at least 1 round). Open: the sight mount has no effect yet, and nothing grants a weapon module on purpose. The hangar fits them in the WEAPON MODULES box on the L.HAND / R.HAND tabs.
  4. Backpack: the cargo rack's effect is on load only; no backpack UI for its sockets.
  5. Squad picker: logic and labels are tested; the popup itself is not covered by a UI test.
  6. Player mech: the body's model sets speed and load, but the hangar does not show the model name or line.
  7. Thanatos frame: pieces are in the catalog, but HP (150) and stats are placeholders until balanced in play.
  8. Set HP reaches the body frame only; the intermission and hangar read it, but no UI shows it as a separate line.
  9. Flaky: `missile_salvo_execution_verify` (C5-32) can fail in a full run; passes alone.
  10. Older suites that already fail (see the list in C5-31 and earlier notes) are unchanged.

### Issue C5-35: Module blueprints (2026-12-09, logic done, UI not wired)
- **Rule:** generic (level 1) modules are bought or salvaged with no blueprint. A genuine (level 2) module can only be fabricated when the base owns its blueprint.
- **Done:** `CampaignResearch` keeps the owned blueprints (saved and loaded with the research state). `research_blueprint` costs 1 data core (PROVISIONAL). `research(model)` grants the model's factory-module blueprint. `fabricate_genuine` puts a genuine module into the inventory. `raptor_stride_drive` and `bastion_plate_servos` are now level 2. `campaign_mech_stats_verify` L.
- **Open:** no UI to research or fabricate yet. Loot (`loot_system.gd`) still drops modules straight into the inventory, so a genuine module can still come from loot without its blueprint. Decide whether loot drops only generic modules or gives a blueprint. Fabrication has no cost yet.

### Issue C5-34: THANATOS research line (2026-12-08, data only)
- **Done:** THANATOS is its own research line (`thanatos_1`, cost 1 data core, speed 120, load 110, PROVISIONAL). Its frame type is "Thanatos Frame" and it brings the `thanatos_core_servo` body module (+10% speed) as its factory module. Mech HP = frame 150 + line armour 210. Research panel shows three lines. `campaign_mech_stats_verify` K, `campaign_research_panel_verify` A.
- **Not done:** no Thanatos frame exists in `resources/data/mech_catalogs.tres`, so the hangar cannot buy or fit one yet. Its frame HP (150) is a placeholder until that frame is authored.

### Issue C5-33: Module grades and mech names (2026-12-08, done)
- **Module grade:** each module entry has a `level` (1 generic, 2 genuine). Stride servos: a generic one (`stride_servo_basic_l/_r`, tier scrap, +5% speed) and a genuine one (`stride_servo_l/_r`, +10%). `campaign_mech_stats_verify` I.
- **Mech name:** a property of the mech (`hangar_mechs[].name`), not of its parts. The default is the body's model name plus the slot ("BASTION 03", "RAPTOR 01"); unknown body: "Mech NN". A blank rename falls back to that. Renaming never changes a part. `campaign_mech_stats_verify` J. Existing saves keep their names.

### Issue C5-32: missile_salvo_execution_verify flakes in the full run
- **Status:** OPEN. Failed once in each of three full regressions ("shoulder-denied: unarmed shoulder salvo creates no projectile"), passes 3/3 when run alone and in the final `run_tests.sh` (exit 0). Not caused by the stat or module work. Cause not found.

### Issue C5-31: Stats per model, module bonuses, one authority (ADR 0006 stats direction), built (2026-12-07)
- **Status:** BUILT, PROVISIONAL VALUES. `MechStats` is the single stat authority. Model base stats are in `CampaignResearch.MODELS` (speed, max_load); each model's `factory_module` is its default fit (a model frame preset fits it; it can be removed and swapped). Modules have no line restriction: any module's bonus counts wherever it is fitted. Stat modules add percentage bonuses (`stats: {speed_pct, max_load_pct}`), capped by `stat_bonus_cap_pct` (0.5). `speed_per_extra_hop` (150) sets the hops. The fielded mech's chassis speed and load include its module bonuses (`LoadoutSystem.get_chassis_stats`). `hops_per_turn` moved from `CampaignResearch` to `MechStats`. `campaign_mech_stats_verify` 15/15.
- **Set bonus (fixed 2026-12-08):** the full-set movement bonus (valkyrion tier 3, +10%) now reaches the fielded mech's speed through `MechStats`. The dead `apply_set_bonuses_to_stats` (hp, carry, recoil were never read by anything) is removed. Set hp and carry bonuses are still not applied anywhere; they need a consumer before they are wired.
- **Load (2026-12-08):** a squad's refill per turn is scaled by its load: 90 points for Standard (load 100), 63 for RAPTOR (70), up to 151 for BASTION MKI (168 with its plate servos). `campaign_mech_stats_verify` H. PROVISIONAL.
- **Open: the tactical use of a squad's model (the fielded mech has no model); the stat modules are four (`stride_servo_l/r`, `raptor_stride_drive`, `bastion_plate_servos`). A model preset whose section has no free socket fits no factory module (the preset reports `no_free_socket`).

### Issue C5-29: One module system (ADR 0006), built (2026-12-07)
- **Status:** BUILT. Owner decision: modules belong to a frame, and there is one module system. `FrameModuleSystem` is the only store: `weapons.frame_modules[slot][socket]` (fitted), `weapons.module_inventory` (owned, not fitted) and `weapons.module_placements` (where a fitted module sits on the mech). Removed: `weapons.attachments`, the second module catalog `frame_property_catalog` (its 13 entries are all in `MODULE_CATALOG`), the attachment catalog (a list of boosters and sensors that the catalog panel read with the wrong index), and the migration that kept modules in both places. Legacy saves move their attachments into the store on load (`FrameModuleSystem.migrate_legacy`); a legacy item that is no module is dropped and reported.
- **Hangar:** the module list shows the owned and fitted modules for a section; EQUIP fits an owned module into an empty compatible socket (free); taking one out costs `module_removal_cost` credits in a campaign and returns it to the inventory (only at a held base). Weight counts each fitted module once (the loadout used to count it twice). Drag placement is kept per socket.
- **Behaviour change:** the hangar no longer hands out any module for free. A module must be owned (loot, war rewards, dropped pickups, the transplant). A new campaign starts with none.
- **Armour** carries no modules. **Weapons** may carry modules of their own: recorded in ADR 0006; sockets and the first effect are built (see item 3). **Backpacks** keep their own field; the owner has not decided whether they should exist.
- Tests: `module_single_store_verify` 18/18; `campaign_module_transplant_verify` 17/17; `mecha_equipment_phase1_verify` (legacy migration); `test/unit/hangar_panels_verify` 546/546; `test/unit/frame_properties_and_sockets_verify` passes. In game: the module list, EQUIP and the [E] marker work (screenshot-free probe).
- **Known failing before this change, unchanged:** `test/unit/mecha/frame_swap_compat_audit` ("shrunk frame reports 2 sockets", "module array resized to new frame capacity on read"), `test/unit/weapon_equip_badge_verify` (6), `test/unit/hangar_stats_and_equip_verify` (degraded HP), `test/unit/arm_destruction_weapon_drop_verify` (2), `test/unit/phase_2e_25_runtime_combat_execution_boundary_verify` (4), `test/unit/ally_loadout_verify` (1), `test/unit/pilot_weapons_verify` (1), `test/unit/weapon_drop_and_fist_select_verify` (2). The same counts appear at commit e1cd8ef2.

### Issue C5-30: Remaining work from ADR 0004 and 0006 (not built)
- **Legacy Grunt pool and segment clock (ADR 0004 and 0005 consequences):** `CampaignPlayerManpowerPool`, `commit_grunts`, the Battle Segment clock (`segment_days`, `_tick_segment`, `queue_npc_reinforcement`) and the count-based `resolve_round` remain as primitives. The game does not reach commit_grunts from the UI, but `apply_tactical_result` (the live combat bridge) still works on counts, and about 13 test files use the old functions. Removing them is one migration: the bridge must map battle results onto pilots first.
- **Battle carry-over, round time limit, supply trucks, stalling AI (ADR 0004 steps 3 to 5):** these change the live battle scene. Not built; needs the combat scene and a playtest.
- **Enemy map AI (ADR 0004 step 6):** Zeon and Outland squads do not move or start wars by the squad rules yet.
- **SEND MECHA result and squad readiness (ADR 0004 note):** a tactical battle does not change the squads in the war. Open decision.
- **Dealer stock beyond armour and weapons (ADR 0006):** frames (no frame inventory or hangar fitting), backpacks and modules (no catalogue).
- **Template line (ADR 0006):** a template has no model line, so a template squad walks and repairs as Standard. Open decision.
- **Base upgrades and enemy research:** no design yet (ADR 0005 mentions `extra_capacity`; ADR 0006 says enemy research is later).
- **Balance placeholders (C5-3, C5-15):** every new value in this session is PROVISIONAL (dealer, ambush, module removal, data core chance, BASTION and RAPTOR multipliers). They need a tuning pass.
- **Flakes:** C5-9 (persistence flake, not reproduced) and C5-7 (exit-time leak warnings in combat scenes) are unchanged.

### Issue C5-28: AI routes and ambush (ADR 0004 step 2), built
- **Status:** BUILT (2026-12-07). Squads that the AI moves (refill, falling back, walking to a base) take the cheapest route: own block 1, unowned 2, enemy block without a garrison 3, enemy block with a garrison 6 (`CampaignSquadPhase.route_cost`, `_next_hop`). Stepping into a garrisoned enemy block may spring an ambush (`ambush_chance` 0.3, PROVISIONAL): each part takes `ambush_wear` (20). The turn receipt lists the moves, the fall-backs and the ambushes. `campaign_ai_routes_verify` 10/10. Open: the player-facing summary of AI changes at END TURN is the receipt only; the ambush is a chance roll, not an event (C9).

### Issue C5-27: Arms dealer (ADR 0006), partly built
- **Status:** PARTLY BUILT (2026-12-07). `CampaignDealer`: a dealer appears on a block that is not a player base (`dealer_appear_chance` 0.3 per day while none is out, PROVISIONAL), stays `dealer_stay_turns` (3) days, and is not replaced on the day it leaves. The convoy must be at its block to trade. One part per visit: a purchase ends the visit. Price `dealer_price` (180 credits, PROVISIONAL), one pilot action point (`buy_part`). BUY & INSTALL: the part is ready at once, at most `dealer_install_per_turn` (1) per day. BUY & RESEARCH: costs 1 data core and waits `dealer_research_turns` (2) days in production, and nobody can use it meanwhile. Bought parts travel in the convoy and are delivered at a held base. Stock: armour (the armour catalog) and weapons (resources/mech/stock). The map shows a magenta diamond; the block panel shows the offer and the buy buttons. `campaign_dealer_verify` 24/24. **Not built:** frames (no frame inventory or hangar fitting for them yet), backpacks and modules (no catalogue of them in the project yet). Tier and price by tier are fixed (tier 1) until the parts carry a tier.

### Issue C5-25: Data core points on blocks (ADR 0006), built
- **Status:** BUILT (2026-12-07). `CampaignDataCorePoints`: block_frontier places six points (blk_04 1, blk_07 1, blk_12 2, blk_18 1, blk_22 1; PROVISIONAL). A player's squad or convoy that enters a block rolls each open point once (`data_core_point_chance` 0.5, PROVISIONAL); a point that comes up pays `data_cores_per_point` (1) and is used up. A block held by another faction guards its points until it is taken. Points are saved with the run (`campaign_data_core_points`). Shown as gold discs (grey when guarded) and in the block panel. `campaign_data_core_points_verify` 16/16. Open: the placements are authored in code (a scenario field is the proper home); data cores from other sources (looting, scans) are later (ADR 0006).

### Issue C5-24: Squads use saved templates (ADR 0006), built
- **Status:** BUILT (2026-12-07). At a held base a squad can choose a saved template (`CampaignSquadPhase.set_template`): its mechs get the template's HP, the switch costs credits per pilot (as a model switch). The last choice applies: a model replaces a template and a template replaces the model. A deleted template falls back to the research default model. The detachment panel has a TEMPLATE button that cycles the templates, then NONE; while a template is in use the MODEL button reads NONE, TEMPLATE IN USE. `campaign_template_choice_verify` 13/13. In-game check (2026-12-07): at the home base the TEMPLATE button shows under MODEL, pressing it switches the squad to the template (mech HP 300 to 110) and charges 40 credits for 2 pilots. Cycling checked in-game: NONE, Heavy Test (110), Arms Test (140), NONE (300), each press 40 credits. Design fixes (2026-12-07, found by the in-game flow): closing a design without saving now drops the unpaid stock from the inventory and the draft (ADR 0006: a preview adds nothing to the inventory); while a design is open, roster writes are frozen (`HangarManager.set_design_frozen`), because the menu sync (`show_hangar_menu` -> `save_active`) was writing the draft into the fielded mech. `template_armour_verify` F and G. Losing war: `campaign_template_combat_verify` D (one pilot on a template against 12 defenders: defeat, squad freed, pilot gone). In-game (2026-12-07): research BASTION I (cores 3 to 2, default model BASTION), hire 1 pilot (60), form a squad, MODEL button cycle (40 for 2 pilots). Fixed (2026-12-07): the territory panel read the old Grunt pool and showed 0 with a pilot waiting; it now counts the pilots available to form squads (`campaign_c5_territory_ui_verify` 21/21). A model switch to a lower model is charged too, as ADR 0006 says (credit per pilot changed). Combat checked by `campaign_template_combat_verify` 11/11: a template squad starts its war at the template HP (125), takes damage in the round, and no mech goes above the template HP.

### Issue C5-22: Research screen and model stats (ADR 0006, accepted 2026-12-05)
- **Status:** PARTLY DONE. 2026-12-07: line rules built and tunable in the balance file: RAPTOR squads walk 2 hops per turn (`raptor_hops_per_turn`), BASTION switches cost `bastion_switch_multiplier` (2.0) and BASTION repairs cost `bastion_repair_multiplier` (1.5); a template squad walks and repairs as Standard (a template has no line yet; open decision). `campaign_model_lines_verify` 12/12. `CampaignResearch` holds the lines (BASTION, RAPTOR; three steps each; data cores 1/2/3) and the unlocks; the map sidebar has a RESEARCH section with one button per next step (`campaign_research_verify` 12/12, `campaign_research_panel_verify` 5/5). Squad model choice built: each squad has a model (default: the highest unlocked tier); the detachment panel's MODEL button changes it at a held base, paid per pilot (`model_switch_cost_per_pilot`, 20, PROVISIONAL; `campaign_model_choice_verify` 9/9). Model stats built (`CampaignResearch.mech_hp`, `campaign_model_stats_verify` 6/6), counted over the four mech slots as in the game (corrected 2026-12-06 after an in-game check): Standard 300, BASTION I 566, MKII 581, MKIII 606; RAPTOR I 389, MKII 479, MKIII 519. Each is the sum of catalog frame and armour parts (PROVISIONAL). A model change refits every mech in the squad to full HP. Still to do: the template in custom hangar, and the base-upgrade effects.

### Issue C5-21: Pilots replace Grunts (ADR 0005, accepted 2026-12-04)
- **Status:** MOSTLY DONE (2026-12-07). AUTO-RESOLVE uses the pilots' own rounds (`CampaignSquadPhase.auto_resolve_war`, up to `auto_battle_max_rounds`); the count formula stays only for a war with no squad (`campaign_auto_resolve_pilots_verify` 16/16). Mission rewards give free pilots through the pilot pool, under the cap (`CampaignPilotPool.award`, `campaign_pilot_award_verify` 6/6); the reward keys are `reward_pilots`. The old Grunt pool (`CampaignPlayerManpowerPool`) and `commit_grunts` are no longer reachable from the UI, but the primitives and about 17 test files still use them; removing them is the remaining step. Step 1 done (2026-12-04): the grunt hire buttons are gone; the player hires 1 or 5 pilots (credits, cap 20 per held base); squads are formed from pilots, the first named is the leader (`CampaignHiring.form_squad`); each hired pilot gets its faction's mass-production frame (Heavy for both). Step 3 done (2026-12-04): each squad pilot has HP and a mech (100 each). The mech takes damage first; the pilot's HP drops after it; a pilot at 0 HP dies, leaves the crew and the squad loses one unit; squad HP is the average of living pilots (`campaign_pilot_crew_verify` 10/10). Step 4 done (2026-12-04): a War Phase round for the pilots in a war is `CampaignSquadPhase.resolve_war_round` (button FIGHT ROUND). Pilots and defenders fire at random living targets for `round_volleys` (3) volleys; a shot is `pilot_shot_damage` (40); a defender has `defender_hp` (200). Pilots' mechs take damage first. Losses go back to the crews; the war settles through `CampaignTurfWarManager.settle_counts` using the existing victory / defeat / mutual rules. `campaign_pilot_round_verify` 8/8. Interpretation to confirm: one round = 3 volleys, and the war continues over several rounds until one side is gone. Defenders are still counts, not named pilots. AUTO-RESOLVE still uses the old formula (step 5). Mech HP and pilot HP now come from the game: mech 801 (the Heavy set, see ADR 0005), pilot 100 (`PilotSystem.PILOT_MAX_HP_DEFAULT`). Earlier steps used invented 100s; fixed 2026-12-05. Still to do: steps 5-6. The Turf War still counts Grunts (`CampaignPlayerManpowerPool`) until step 4. Grunts become pilots with HP. The pilot is the only troop; the cap stays at 20 per base; the squad leader's trait sets the break point; rounds use random-target shots until HP is 0. Replaces the Grunt rules in C5-E/F/G and the flat hire buttons. Build order is in ADR 0005.

### Issue C5-19: ADR 0004 not implemented yet
- **Status:** OPEN (design accepted 2026-12-02, no code yet). ADR 0004 sets the turn phases (War, Pilot, Squad, Enemy), the pilot's 4 action points, hiring Grunts at bases, forming Squads, Readiness and Relief, Supply Lines, and bases on `block_frontier`. It lists a six-step build order. It replaces C5-TOK3 (convoy move), C5-10 (Battle Segments), the HIRE/COMMIT buttons in the Turf War panel, and RAISE DETACHMENT (C8-B). Each replaced behaviour needs a regression test when it changes.
- **Progress:** step 1 is partly done (2026-12-02).
  - Bases on block_frontier: federation home on blk_01, Zeon home on blk_24, three unowned forward bases on blk_12, blk_21 and blk_09 (`campaign_block_scenario_verify` 24/24).
  - Pilot action points: `CampaignPilotPoints` gives 4 per turn. The convoy move, map orders, claim, Turf War start and SEND MECHA each cost 1 point through `run_order` / `dispatch_order`. The convoy no longer uses `CampaignMoveLedger` (`campaign_pilot_points_verify` 30/30).
  - Hiring and forming squads: `CampaignHiring` (`campaign_hiring_verify` 20/20). Hire from any held base, cap 20 per held base counting squads and the garrison, squads of 1-10 Grunts at 10 strength each. The Turf War panel's HIRE/COMMIT is gone.
  - RAISE DETACHMENT is retired from the UI (2026-12-03): the panel no longer has the button, and `raise_player_detachment` stays as an internal primitive, guarded by `campaign_player_force_action_verify`.
  - Squad phase (2026-12-03): `CampaignSquadPhase` runs at END TURN. Readiness (HP 50 / ammo 30 / energy 20), relief threshold (default 40%), lock, walking one hop toward the nearest held base, paid refill at base, and joining a war on the squad's block. `campaign_squad_phase_verify` 23/23.
  - Joined squads now STAY on the map and fight in the war. Their units count in the war, round and auto-battle losses are shared back onto them (`CampaignTurfWarManager._apply_attacker_losses`), and each END TURN in a war costs them 10 points per part (`SIEGE_WEAR_PER_TURN`). When the war is decided they are free again.
  - Pilot pool built 2026-12-04 (`CampaignPilotPool`): pay credits (60 each by default) to hire pilots, choose how many up to the cap (2 per held base; base upgrades and perks will add to it via `extra_capacity`). Hired pilots are generated by `PilotGenerator.generate_hire_pool` (random name, trait, perk). A pooled pilot can lead a squad, which takes the pilot's trait and so its break point. `campaign_pilot_pool_verify` 13/13. Not yet built: pilots dying, healing, and the pilot's own HP; base upgrades raising the cap.
  - Built 2026-12-04: break point from the leader's trait (`AIPilotTraits` flee threshold; aggressive 10%, cautious 45%, standard 25%). A broken, unlocked squad leaves its war (`CampaignTurfWarManager.withdraw_squad`) and falls back to the nearest base; at base it refills. Checked by `campaign_squad_phase_verify` (K). No UI yet to set the leader's trait.
  - Decided 2026-12-04: squads' repair costs come from the central SUPPLY pool (built as the base refill).
  - Still open: a squad's units are not returned to the Manpower Pool when it dies; the war's `mecha` battle result does not yet write squad readiness; supply-line cuts and the ambush roll are not built. The panel now has LOCK / UNLOCK SQUAD and a RELIEF threshold button (steps 0 to 100 by 10), checked in `campaign_squad_phase_verify` (I).

### Issue C5-20: A test overwrites the player's save file
- **Status:** FIXED AT THE RUNNER (2026-12-07). About 26 suites write `user://savegame.json` through `save_run` without backing it up. Rather than edit each one, `run_tests.sh` now copies the player's savegame before the run and restores it when the run ends (or removes a file the suites created). Verified: the save's hash is unchanged after a full `run_tests.sh`. The individual suites still write the file while they run, so do not run them against a save you need outside the runner. During a full regression run, some suite writes `user://savegame.json` and does not restore it: it clears `active_hangar_mech_id` and regenerates armour uids. Running tests on a machine with a real save changes that save. Find the suite and make it back up and restore the save, like the campaign suites do.

### Issue C5-18: Route lines cross other blocks
- **Status:** RESOLVED 2026-12-02 (C5-MAPREAD). An exact geometry check on the current map found no centre-to-centre line actually crossing a third block's outline. The lines did cut diagonally across street corners, so it was hard to see which street linked two blocks. Each route now runs from the block centre to its edge, crosses the shared street straight across, and runs on to the other centre (`CampaignMapBlocks.route_path`). `campaign_map_readability_verify` checks every route and finds no crossings.
- **Remaining:** the Detachments panel still uses its own large fonts. ADR 0004 step 1 rebuilds it as squad management.

---

## 5. Mech Blueprint / Factory Migration (2026-11-30)

Goal: one source of truth for mech construction. Enemies first, then allies, backup mechs, and the player roster.

### Done
- Energy profile per archetype: `MechBlueprint.ENEMY_ENERGY_PROFILES` + `MechFactory.apply_enemy_energy_profile()`.
- Grunt loadout (frame tier, armour pick, faction paint, heal of stored loadouts): `MechFactory.generate_mech_loadout()` / `heal_stored_loadout()`. `enemy_dummy._enemy_loadout()` and `PilotGenerator.generate_mech_loadout()` both delegate to it. The duplicate copy in `pilot_generator.gd` was removed.
- Body scale per archetype: `MechBlueprint.enemy_body_scale()`.
- Socket tree (Head/Body/Arms/Legs + forearm/shin/foot containers): `MechFactory.ensure_socket_nodes()` builds it from `FrameVariantData.STANDARD_REST` plus `MechBlueprint.DUMMY_SOCKET_OVERRIDES`. `enemy_dummy` and `ally_dummy` delegate; their duplicate tables were removed. Verified by `mech_socket_single_source_verify` 7/7. Head 4.681 stays an explicit override because `mecha_combat_refinements_verify` pins it.

### Still open (not yet migrated)
- `ally_dummy.apply_mech_loadout()` and `backup_mech_spawner.gd` still build bodies with their own code paths.
- Weapon/attack profile per archetype (`EnemyAttackTemplates`, `_build_fire_core`, `_mount_visual_loadout`) lives in `enemy_dummy.gd`.
- Frame family (Valkren / Valkyrie) is only a `frame_variant` string handled by `FrameVariantResolver`; there is no blueprint type yet.
- Player roster mechs (`GlobalData` roster + `mecha_base.tscn`) do not go through the factory.
- `patrol_system._build_faction_paint` fallback table is a different mapping (fleet archetype strings), not the enemy palette. Its comment that it "mirrors enemy_dummy._archetype_palette" is stale.

### Errors found during the migration (status)
1. **Stale global class cache** (`.godot/global_script_class_cache.cfg`): `save_game_io.gd` failed to parse and broke many suites. Fixed by `Godot --headless --import`. Run it after adding any `class_name` script.
2. **Static `reset_state()` in the turf bridge did not clear state** in headless runs (body never executed). Renamed to `clear_live_state()`. Cause not identified.
3. **Duplicate grunt loadout logic** in `pilot_generator.gd` and `enemy_dummy.gd` had drifted (faction-tier pick existed only in the pilot path). Fixed by consolidation.
4. **Enemy dash/energy** (regen during cooldown): fixed in `39f9d43d`.
5. **`test/unit/enemy_melee_anim_verify.tscn` fails 10/10 (environmental, not code).** `Mech_00_Anim.fbx` lives under `download/`, which is gitignored, and is not present in this checkout. `MechaActionAnimator` then returns false and the test fails. Fix: copy `download/Mech_00/Char_Anim/Mech_00_Anim.fbx` from the machine that has it. This suite is not in `run_tests.sh`.
6. **`clip_retarget_verify` format-string leak** (`mean=%.1f` printed raw): not reproducible in the current file; the format is applied correctly. Marked resolved.
7. **`test/unit/melee_verify.tscn` fails 5/13 (stale, pre-existing).** It expects a rusher `attack_range` of 3.5 and a collision-based swing. R21 (melee pacing) changed the rusher to an 8.5 range with a telegraphed lunge, and the test was not updated. It already failed at HEAD before the migration. It is not in `run_tests.sh`. Fix: rewrite the scenario around the lunge model.
8. **`test/unit/test_faction_economy_and_ai.gd` cannot run with `-s`.** Compiling `global_data.gd` needs the `EventBus` autoload, which is not loaded in script mode. Run it as a scene, or drop it. It is not in `run_tests.sh`.


### Slice 4: base combat stats (done)
- `EnemyAttackTemplates` keeps its API as a facade. The numbers moved to `MechBlueprint.enemy_stats()` / `enemy_hp()`, copied from the source with the enum names replaced by integers.
- `MechFactory.apply_enemy_base_stats()` writes the stats. `enemy_dummy._apply_archetype_stats()` calls it.

