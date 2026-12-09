---
name: verify-valkren-source-picker
description: Drives the real Godot campaign squad panel in a window and checks the SOURCE picker (models and saved templates). Use when a change touches campaign_player_force_panel.gd, the source picker logic in campaign_squad_phase.gd (source_options, set_source), or templates, and before claiming the picker works for a player.
---

# Verify: the squad source picker

Surface: the Godot game, windowed (real rendering), campaign detachment panel. Not headless: the screenshots need a renderer.

## Launch

The driver is `tools/verify/source_picker_drive.tscn`. It starts the campaign scenario, seeds a squad at a held base, presses SOURCE and picks a template, and checks the result. It needs a display. It does not save the run.

```
"$GODOT_EXE" --headless --path . --import          # once, after script changes
"$GODOT_EXE" --path . res://tools/verify/source_picker_drive.tscn
```

Ready means the process prints `SOURCE_PICKER_DRIVE PASS ...` lines. Exit 0 means every check passed, exit 1 means at least one failed. The driver exits by itself, so there is nothing to tear down.

## Doctor

Before you trust a run, check that the driver ran against the current code: `"$GODOT_EXE" --headless --path . --import` finishes without `Parse Error` or `Compile Error`. A stale import can make the driver call a function that no longer exists.

## Drive

The driver uses the same signals a player's clicks emit:

1. `panel._model_button.pressed.emit()` is the SOURCE button.
2. `panel._source_menu.id_pressed.emit(index)` is a click on one list row, found by its text.

Use these handles, not coordinates. The row text is `TEMPLATE: <name>  (<line> line)` for templates and `MODEL: <name>  (<cost> cr per pilot)` for models.

## Evidence

The driver writes to `%APPDATA%/Godot/app_userdata/Mecha Roguelike Action 3rd-Person/verify_evidence/source_picker/`:

- `1_panel_before.png`: the panel before anything is pressed.
- `2_list_open.png`: the list open, with the current source checked.
- `3_template_chosen.png`: the panel after the template is picked.
- `result.txt`: one PASS or FAIL line per check.

Read `2_list_open.png` yourself when a check fails. It shows what a player sees.

## Cleanup

Nothing to tear down: the driver starts nothing outside its own process and does not write the run's save. Evidence is kept on purpose. Delete the folder only when the user asks.

## Prove the driver can fail

Break the picker on purpose, then confirm the driver fails. The break below was run once, with the commit that adds this skill:

- Make `CampaignSquadPhase.set_source` skip `set_template` for `kind == "template"`. The driver reports `FAIL picking the template changes the squad to it` and `FAIL the SOURCE button shows NONE while a template is in use`, and exits 1.
- Make `CampaignSquadPhase.set_source` return a failure for `kind == "model"`. The driver reports `FAIL picking Standard from the list returns the squad to the model`, and exits 1.

Restore the file (`git checkout -- scripts/systems/campaign_squad_phase.gd`) and rerun. It must exit 0.

## Coverage

- Covered: the SOURCE button, the list, a template pick, the NONE label, a model pick from the list (Standard, back from a template), the SOURCE label after a model pick.
- Not covered: picking a model other than Standard, the cost in credits, the status line after a failed pick, other panels, and any screen outside the detachment panel. See `features/`.
