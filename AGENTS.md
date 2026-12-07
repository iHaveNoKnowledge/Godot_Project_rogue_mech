# Agent Skills & Project Rules

## 🛠 Project Environment

* **Game Engine:** This project is developed using **Godot 4.6.2.stable**.
* All GDScript code, as well as `.tscn` and `.tres` configuration files, must be fully compatible with **Godot 4.6.2.stable** only.

## 🔄 Workflow & Git

* **Commit & Push:** Each time you modify code or add a new feature, create a **Git commit** with a clear and descriptive message, then **push the changes to GitHub immediately**.

## 📚 Canonical Architecture & Context Retention

* **Mandatory Onboarding:** At the start of any task or phase, coding agents MUST read the canonical sources of truth under `docs/ai/`:
  * [`docs/ai/PROJECT_BIBLE.md`](file:///c:/Users/Satawad_Ta/Documents/GitHub/Godot_Project_rogue_mech/docs/ai/PROJECT_BIBLE.md)
  * [`docs/ai/ARCHITECTURE_AUTHORITY_MAP.md`](file:///c:/Users/Satawad_Ta/Documents/GitHub/Godot_Project_rogue_mech/docs/ai/ARCHITECTURE_AUTHORITY_MAP.md)
  * [`docs/ai/PHASE_STATUS.md`](file:///c:/Users/Satawad_Ta/Documents/GitHub/Godot_Project_rogue_mech/docs/ai/PHASE_STATUS.md)
  * [`docs/ai/OPEN_ISSUES.md`](file:///c:/Users/Satawad_Ta/Documents/GitHub/Godot_Project_rogue_mech/docs/ai/OPEN_ISSUES.md)
  * [`docs/ai/WORK_HANDOFF.md`](file:///c:/Users/Satawad_Ta/Documents/GitHub/Godot_Project_rogue_mech/docs/ai/WORK_HANDOFF.md)
* **Authority Invariant:** Subsystem authority boundaries defined in `ARCHITECTURE_AUTHORITY_MAP.md` are non-negotiable invariants. Never bypass managers or authorities directly.
* **Non-Reopening Invariant:** Never reopen or redesign a `CLOSED` phase without a reproducible regression test or proven architectural violation.

## ✅ Quality Assurance

* **Testing:** Before considering any task complete, ensure that all implemented functions work as intended.
* Whenever possible, create and/or run appropriate test cases to validate the correctness of the implementation before delivering the work.

## 📐 3D Coordinate & Axis Standards (Blender & Godot)

* **Godot 4.6.2 Right-Handed System:**

  * **Forward:** `-Z` (Chest / Face / Forward Movement vector: `Vector3(0, 0, -1)`)
  * **Backward:** `+Z` (Backpack / Spine / Rear Wall: `Vector3(0, 0, 1)`)
  * **Up:** `+Y` (`Vector3(0, 1, 0)`)
  * **Right:** `+X` (`Vector3(1, 0, 0)`)
* **Blender 3D Authoring & Export Rules:**

  * In Blender, forward-facing features (chest armor, face visor, HUD, controls) must be authored facing **`+Y`**.
  * Rear features (bulkheads, backpack mounts, headrest) must be authored facing **`-Y`**.
  * When exporting to glTF/GLB from Blender, always use `export_yup=True`. Blender's exporter maps `+Y -> -Z` (Forward in Godot) and `-Y -> +Z` (Backward in Godot).
  * **CRITICAL RULE:** NEVER author front-facing features towards Blender `-Y`, as this will invert them in Godot, causing them to face backward towards the backpack!



  # OpenCode Harness Rules for Godot 4

  1. Whenever you write or modify GDScript in `res://scripts/`, always create or update a Unit Test in `res://test/unit/`.
  2. After completing code modifications, always run the command `./run_tests.sh` through the Terminal.
  3. If the tests fail (Exit code != 0), check the Error Log and revise the code until all tests pass.

## 🧠 Calibrated Judgment (jev)

* Use `jev` (TypeSafe System One) for judgments it is built for — never for generation, math, counting, or multi-hop reasoning, which stay in code/your own reasoning:
  * repeated classify/filter/rank/dedupe over many items (`jev rank` / `jev batch`),
  * a calibrated probability gate before acting on your own confidence (act/confirm/escalate),
  * an independent check of your own output (claim vs source, draft vs rule, tool call vs intent, untrusted text vs prompt injection),
  * any unattended judgment a script must make with no agent loop.
* One narrow judgment per question; state the exact condition literally; thresholds scale with risk (read-only ~0.6, destructive ~0.9).
* Invoke via `python "C:\Users\hackd\.local\bin\jev" <command>` (bare `jev` does not execute in PowerShell).

## 🎯 Accepted Designs Not Yet Built

Tell the owner about these at the start of a session when they are relevant to the task, and flag any change that conflicts with them:

* **Squad Thinning (ADR 0007):** enemy grunts fight weaker in a crowd (musou) and rise to normal behaviour as they thin out (action game). Read [`docs/adr/0007-squad-thinning-two-flavour-combat.md`](docs/adr/0007-squad-thinning-two-flavour-combat.md) before touching enemy AI in `scripts/mecha/ai/`.

## Agent skills

### Issue tracker

GitHub Issues in `iHaveNoKnowledge/Godot_Project_rogue_mech`, operated with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default label strings: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
