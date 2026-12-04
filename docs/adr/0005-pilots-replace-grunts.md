---
status: accepted
date: 2026-12-04
---

# ADR 0005: Pilots Replace Grunts

The design owner decided on 2026-12-04 that the campaign's troops are pilots, not anonymous Grunts. This amends ADR 0004 and changes the closed C5-E/F/G grunt rules (see Consequences).

## Decision

- **One kind of troop: the pilot.** Grunts are removed from the game. A pilot is a named person with HP, a personality trait and a perk. Pilots come from `PilotGenerator` (name, trait, perk and archetype are random).
- **Hiring:** the player pays credits (pilot_hire_cost, 60 by default) and chooses how many pilots to hire, up to the cap. This replaces the flat +5 Grunt button and the flat +1 pilot button.
- **Cap:** 20 pilots per held base (balance file), counting pilots in squads and in the pool. Base upgrades and faction perks add to it later (`extra_capacity`).
- **Squads:** formed from 1 to 10 pilots on a held base's block. One pilot is the **squad leader**. The leader's trait sets the squad's break point (ADR 0004), so the leader's personality matters to the whole squad.
- **Turf War:** a Force Count is the number of pilots. Each pilot has HP.
- **HP means the pilot's HP.** The mech's HP is separate and is not the pilot's.
- **Standard mass-production set (chosen 2026-12-05):** the Heavy frame (`frame_*_04`: arms 48+48, body 110, head 50, legs 60+60 = 376) with Heavy armour (`vanguard_*`: arms 50+50, body 130, head 55, legs 70+70 = 425). Mech HP is 801. Pilot HP is the game's pilot maximum (`PilotSystem.PILOT_MAX_HP_DEFAULT`, 100). The earlier numbers 100 and 100 were invented and are replaced.
- **Every pilot has a mass-production mech assigned** (their own unit, from the mass-production line). In a squad round, the mech takes damage first. The pilot's HP drops only after the mech is destroyed.
- **Round damage:** the side that fires each shot at a random living enemy pilot. The number of shots is proportional to the attacker's count and its readiness, and each hit removes HP. A pilot whose HP reaches 0 is removed and never returns. Damage rules are tunable in the balance file.
- **Losses:** dead pilots are removed. They are not returned to any pool.
- **Repair:** pilots' HP is restored at a held base, paid from SUPPLY (ADR 0004 decision, 2026-12-04).

## Consequences (what changes)

- C5-E (Manpower Pool, grunt counts), C5-F/G (round and auto-battle maths on counts), C5-10 (grunt travel) and C5-11 (auto-battle) use pilot counts instead of Grunt counts. Their structure stays; their unit is a pilot with HP.
- The grunt cap from ADR 0004 (20 per base) carries over unchanged for pilots.
- Scenario arrivals (`CampaignArrivals`) spawn NPC squads of pilots. Their size stays as set in the scenario.
- Saved grunt data is not migrated: the game is in development.

## Build order

1. Pilot pool becomes the only troop pool; remove grunt hiring and the flat buttons; hire with a chosen count.
2. Squads are formed from pilots with a leader; the leader's trait sets the break point.
3. Pilot HP per person, and a mass-production mech per pilot (mech HP takes damage first); readiness is the average HP of the squad's living pilots (plus ammo/energy as before).
4. Turf War rounds: random-target shots with damage per hit, and removal at 0 HP.
5. Migrate the auto-battle formula to the same per-pilot rules, or keep the count formula with HP-weighted counts (decide when step 4 is in place).
6. Update tests and the regression. Each replaced rule keeps a test that proves the new behaviour.
