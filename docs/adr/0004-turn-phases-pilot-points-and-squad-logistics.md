---
status: accepted
date: 2026-12-02
---

# ADR 0004: Turn Phases, Pilot Action Points, and Squad Logistics

The design owner settled these points one question at a time on 2026-12-02. They refine the time model of ADR 0003 and replace several closed C5 behaviours (listed under Consequences). Each one is a user decision, so reopening those phases is justified. Each replaced behaviour still needs a regression test when it changes.

## Decision

### One turn, four phases
One turn is one day on the Campaign Clock. It runs in this order:

1. **War phase.** Every unfinished Turf War fights one Round.
   - Where the pilot is present, the Round is a real-time battle scene with a time limit. HP, ammo, energy and survivors carry over to the next Round. Continuing a battle costs no action points.
   - Wars without the pilot are resolved by formula from Force Count, Readiness and supply.
   - Whatever happened last turn shows up in this Round: squads that arrived, swapped squads, supply trucks.
2. **Pilot phase.** The pilot spends action points. At 0 points the pilot can do nothing more, but the player can keep planning squads until END TURN. The day never ends by itself.
3. **Squad phase.** The squad orders the player planned in the pilot phase run here, together with the AI-managed actions.
4. **Enemy phase.** Enemies act under the same rules as the player's squads.

Battle Segments are removed. A squad that arrives at a war during a turn fights in the next Round, so the lead time shown to the player is the real time.

### Pilot action points
- **Points per day:** 4 (tunable).
- **Moving:** one block costs 1 point.
- **Actions:** each costs 1 point (tunable):
  - INVESTIGATE, CLAIM, START TURF WAR
  - ENGAGE, CAPTURE BASE, DEFEND BASE
  - RESUPPLY, TRADE
- **Squad actions** never spend the pilot's points.

### Squads and manpower
- **Hiring:** pay credits for Grunts, choosing how many.
  - Only at a base the player holds, but it can be ordered from anywhere. The pilot does not have to be there.
  - Total Grunts are capped at 20 per held base (tunable). If the cap drops below the current count, the extra Grunts stay, but no more can be hired.
- **Forming a squad:** take 1 to 10 Grunts (cap tunable) from the Manpower Pool. The squad deploys on that base's block.
- **Movement:** a squad moves its speed in route hops per turn. Speed is 1 for now; vehicle squads will be 2. Moving costs no points and never triggers pilot events.
- **Reinforcing:** a squad that walks into a block with an unfinished war joins the attackers from the next Round.
- **SEND MECHA** stays as the pilot's own way into a battle.

### Readiness and rotation
- **What a squad tracks:** HP %, energy % and ammo %, as squad-wide aggregates. Dead members count as 0.
  - Readiness = HP 50 % + ammo 30 % + energy 20 % (weights tunable).
  - Battle scenes set these at the end of a Round; formula Rounds lower them by formula.
  - Per-weapon ammo and energy exist only on individual mechs in the battle scene, never on map squads.
- **Relief threshold:** set per squad by the player (default 40 %). Below it, the squad asks for relief and holds until relief arrives.
- **Break threshold:** comes from the squad leader's personality (the flee threshold in `ai_pilot_traits`). At it, the squad falls back at once without waiting.
- **No relief coming:** the squad holds if its own supply truck is on the way. Otherwise it fights on or flees, according to the leader's personality.
- **Squad management window:**
  - The player assigns squads, and the AI may adjust any squad that is not locked.
  - A locked squad is never touched by the AI, and an order the player gave always wins over the AI.
  - The end-of-turn summary reports every change the AI made.
  - Lead time (turns to arrive) is shown for every assignment.
- **Routes for AI-moved squads:**
  - A squad may cross any block.
  - The AI prefers safe routes: own blocks, then unowned blocks, then enemy blocks with no garrison. It uses a garrisoned enemy block only when there is no other way.
  - Crossing a garrisoned enemy block can trigger an ambush through a random event. It is a simple chance roll until the tabletop-style event system exists (C9).
- **Refilling at a base:** takes several turns, depending on damage (for example +30 % per turn, tunable). It costs SUPPLY for what is missing. The squad window warns when supply is short.
- **Supply line:**
  - A squad connected to a player base through held blocks is supplied. A cut-off squad loses more each Round.
  - Squads in a war use SUPPLY each Round.
  - At 0 SUPPLY, squads can still fight but cannot be refilled (the ADR 0003 crisis rule).

### Bases on the block map
`block_frontier` gets:
- a home base for the player on blk_01,
- a home base for Zeon on blk_24,
- two or three unowned forward bases in the middle of the map for the factions to capture.

## Build order
1. **Turn phases and the pilot's points:**
   - turn phases, with formula Rounds in the war phase
   - pilot action points
   - hire, form and deploy squads
   - squad orders queued for the squad phase
   - reinforcing by walking in
   - Readiness fields on squads
   - bases in `block_frontier`
2. **Supply and rotation:**
   - supply line
   - Readiness thresholds, falling back, and refilling at a base
   - relief and the squad management window
   - AI routes and the ambush roll
3. **Battle carry-over:** Round time limit, and battle state carried from turn to turn.
4. **Supply trucks:** a map unit that appears in the next Round's battle scene.
5. **Stalling AI:** battle AI that stalls when its own supply truck is coming.
6. **Enemy map AI:** using the same squad rules.

## Consequences
These closed or recorded behaviours are replaced:
- **C5-TOK3:** the convoy's one move per turn becomes the pilot's action points. Squads keep one hop per turn.
- **ADR 0003, point 4:** settled by this ADR.
- **C5-10:** the Battle Segment clock and timed Grunt travel are removed.
- **C5-E/F UI:** HIRE +5 and COMMIT +5 in the Turf War panel are replaced by hiring at bases and squads walking in.
- **C8-B:** RAISE DETACHMENT at a flat 120 credits is replaced by forming a squad from hired Grunts.

## Implementation notes (2026-12-03)
- **Dead Grunts** are removed from the squad and are not returned to the Manpower Pool.
- **Supply line** (built): a squad is supplied when its block is held by the player and a route of held blocks leads to a block with a player base. A cut-off squad loses 5 points per part at each END TURN and cannot refill.
- **Joined squads** stay on the map and share war losses (built); each END TURN in a war costs them 10 points per part.
- **Open decisions:**
  - Repair cost for the squads' mechs: DECIDED 2026-12-04. Paid from the central SUPPLY pool, as the base refill already is. Built in `CampaignSquadPhase._refill` (1 SUPPLY per 10 points).
  - The SEND MECHA result does not yet change squad readiness.
- **Still to build:** the squad management window (partly built as LOCK / RELIEF), AI routing and the ambush roll, and the Outland map AI (steps 2 to 6 in the build order).
