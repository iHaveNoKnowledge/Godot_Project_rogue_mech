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

## Existing Implementation Context
Documentation review (`docs/ai/PHASE_STATUS.md`, `docs/ai/ARCHITECTURE_AUTHORITY_MAP.md`, `PLAN.md`). Code was not re-verified in this review.

Already built and CLOSED, so this ADR extends them and does not redefine them:
- Block-city campaign: `block_frontier` with 24 blocks and 41 routes is the canonical scenario (C5-MAP).
- Territory control, adjacency, claims, passive income, and map visualization (C5-A to C5-D).
- Grunt manpower pool, grunt-led rounds, Turf War lifecycle, and auto-resolve (C5-E to C5-G, C5-11).
- Player detachments, base defence, and assault (C8-A to C8-D).
- Supply ledger with `SUPPLY`, `MATERIALS`, and `SALVAGE`, +4 per turn from base production, and base upkeep (C6-A, C6-B).

Points where this ADR differs from closed behaviour. Each needs a decision before implementation:
1. **Salvage as currency:** closed `CampaignSupply` treats `SALVAGE` as a ledger resource. This ADR treats it as a source only. Either keep the closed ledger and document salvage as a currency, or reopen C6-A with a reason.
2. **Supply income:** closed income is a fixed +4 per turn from base production. This ADR adds income from held forward bases, territory, and ambushes. Adding sources is an extension; replacing the fixed income would reopen C6-A.
3. **Crisis enforcement:** closed ledger only sets a crisis flag and leaves enforcement to consumers. This ADR defines the restricted actions. Enforcement is not yet wired in the consumers.
4. **Move limits:** closed behaviour allows unlimited moves per turn, recorded as a rule gap in OPEN_ISSUES C5-17. The daily action-point model in this ADR closes that gap. Settled by ADR 0004: the pilot uses action points, and squads move one route hop per turn without spending them.
5. **Claims:** closed claims take no turn time. This ADR says events cost time. Claims need an explicit rule: free or costing action points.
6. **Two existing modes:** `PLAN.md` describes the original Campaign (Board) on a 25x25 Convoy board, and a planned War Mode on a 2000x2000 open world. Neither matches the block-city design. Each must be kept as a legacy mode or replaced by an explicit decision and its own ADR.

## Consequences
- The campaign spec's Base section ("not a management simulator") must be updated to match the capability-hub model above.
- The spec's Starting State section must be updated to the archetype model.
- Closed phases are not reopened by this ADR. Points 1–6 above need decisions first.
- Non-Reopening invariant applies to every CLOSED phase listed above.

## Open Questions
- Is the blueprint guarantee a fixed path (for example after a research threshold) or a required event? Currently: at least one path per run, exact form not chosen.
- Exact values for territory bonuses, base capacity per upgrade level, and supply income.
- Whether ambushed convoys always give supply, or only some.
- Whether the crisis restriction list should grow beyond supply-costing actions.
- Whether pilot perks carry over in a later version.
