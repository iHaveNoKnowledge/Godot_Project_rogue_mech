# ADR 0003: Campaign Direction — Pilot-Centric Roguelite with Territory War

Status: Proposed (drafted from design discussion; not yet accepted or committed)

## Context
The project has a strategic campaign spec (`docs/ai/CAMPAIGN_DESIGN_V2_MASTER_SPEC.md`) and a real-time 3rd-person combat core (`README.md`, `docs/ai/PROJECT_BIBLE.md`). The design owner has since settled the core loop, starting conditions, base scope, economy shape and time model. This ADR records those decisions so later work does not drift.

## Decision

### Genre and run identity
- Roguelite. The base and its upgrades carry over between runs. Pilot perks do not carry over in the first version.
- Pilot survival is run survival. A pilot's death ends the run. Losing a mech does not.
- Theme: a lone pilot who starts with almost nothing and fights to topple a dominant authority in a multi-faction war. Not a gang or heist game.

### Combat
- Real-time 3rd-person, unchanged from the current core.
- In a zone battle the player controls their own pilot. Squads selected before the event are controlled by AI. The player does not issue orders during combat.

### Campaign loop
- The map is a city of blocks. The player takes territory and pushes until enemy territory is gone.
- Each contested zone is a combat scene in which forces fight for it.
- Forward bases can be captured or destroyed. A forward base the player holds produces supply.
- Time: days are the main unit. Each day has a small number of action points (about 3 to 4). Moving one block costs one point, and events cost time. When points run out or the player ends the day, the world advances one day: enemies move, supply arrives, and base units work.

### Starting state
- The player chooses an archetype at run start, or picks "random" as one option.
- Archetypes set the pilot, starting mech, supply, the starting ally, faction relations, and the opening objective. Core rules do not change per archetype.
- The default lone-pilot start has one pilot, one mech, a small amount of resources, and one named ally with a clear role.

### Bases
- Every run begins with at least one base. If the home base is destroyed during a run, the next run starts with a minimal rebuilt base, and previous upgrades are kept.
- All bases offer the same services: repair, equipment purchase, resupply, and grunt capacity.
- Grunt capacity is pooled across all bases the player holds. Capacity comes from base upgrades.
- Forward bases can add perks to the whole network. Territory captured can also give small modifiers that vary by playstyle. Exact values are set by playtesting.
- Bases are capability hubs, not deep management simulators. There is no layout and no staffing.

### Grunts
- Grunts are a resource bought once with credit. There is no ongoing upkeep for now.
- Grunts can be traded to take territory, can garrison territory, and fight in squads.
- If capacity drops below the current grunt count, the extra grunts stay. The player cannot recruit more until capacity is upgraded.
- Base upgrades can raise grunts' gear and frames to a newer mid tier. Valkyrion-tier parts require a blueprint.

### Currencies
- **Credit:** main currency. Buys grunts, equipment, and base upgrades.
- **Supply:** operations fuel and the crisis gauge. Comes from held forward bases, daily income from territory, and ambushing enemy convoys.
- **Materials:** crafts parts for the Hangar from processed salvage.
- **Data:** research and intel.
- Salvage is a source, not a currency.

### Supply crisis
- Enters when supply reaches 0.
- Exits when supply reaches about one fifth of maximum capacity. This threshold is tunable.
- During a crisis only supply-costing actions are restricted: repair, refilling the force, and production. Travel and combat are not restricted.

### Research and blueprints
- Research advances one step at a time along a line.
- Blueprints unlock parts and skip the research line. A blueprint appears as an event on the node map: the player hears that a block holds one. It is carried by a neutral NPC convoy or sits on that block. Rival factions can hunt for it too.
- Each run guarantees at least one reachable blueprint path.

## Consequences
- The campaign spec's Base section ("not a management simulator") must be updated to match the capability-hub model above.
- The spec's Starting State section must be updated to the archetype model.
- Existing systems that overlap with this design need a review before implementation (see Open Questions).
- Non-Reopening invariant: the existing board (Convoy 25x25) and any CLOSED phases in `docs/ai/PHASE_STATUS.md` must be checked. If the block-city campaign replaces them, that needs an explicit decision and its own ADR.

## Open Questions
- Is the blueprint guarantee a fixed path (for example after a research threshold) or a required event? Currently: at least one path per run, exact form not chosen.
- Exact values for territory bonuses, base capacity per upgrade level, and supply income.
- Whether ambushed convoys always give supply, or only some.
- Whether the crisis restriction list should grow beyond supply-costing actions.
- Whether pilot perks carry over in a later version.
