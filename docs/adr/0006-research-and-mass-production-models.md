---
status: proposed
date: 2026-12-05
---

# ADR 0006: Base Upgrades, Research and Mass-Production Models

Design direction from the owner, 2026-12-05. Not built yet. Several points are still open (see below).

## Decision (as stated)

- **Base upgrades** make the troops stronger or move them to a newer model.
- **Retrofit at base:** a squad outside a base that has been upgraded must go back to a base before it receives the new model. It is not updated in the field.
- **Model naming:** a new model may keep the same frame and armour name with a revision suffix (for example MKII, MKIII, MKIV), or be a different model name. Which one is decided by the research direction.
- **Research:** the research screen lets the player choose which model becomes the faction's mass-production model. Research sets the direction: the armour, the frame, or a new line.
- **Pilots and squads** keep their existing HP (ADR 0005). A model change changes the mech, not the pilot.

## Open questions (need the owner)

1. When a base is upgraded, do pilots already in the field get the new model when they return to a base (retrofit), or only pilots hired and formed after the upgrade?
2. Does research pick the model directly (a tree with choices), or does it unlock parts that the player then assembles into a model?
3. Is the mass-production model per faction, or shared by the player's whole army?
4. Are upgrade costs in credits, SUPPLY, materials, or a mix?

## Consequences

- Needs a model record (frame, armour, HP, name, revision) that the squad rows point to, instead of the constant 801 in `CampaignSquadPhase`.
- The base upgrade raises pilot capacity (ADR 0005, `extra_capacity`) and changes the model used at formation.
- `mass_frame_by_faction` in the balance file becomes the research result, not a fixed setting.
