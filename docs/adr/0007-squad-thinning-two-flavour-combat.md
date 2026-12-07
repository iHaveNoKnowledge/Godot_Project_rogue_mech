---
status: accepted
date: 2026-12-08
---

# ADR 0007: Squad Thinning (two-flavour combat)

The design owner decided this on 2026-12-08. It is **not built yet**.

## Intent

Real-time combat should have two flavours in the same fight:

- **Many enemies → musou.** The player mows through a crowd. Enemies are easy to hit and do not all fight at full strength. If a crowd fought at full strength, the game would be unplayable.
- **Few enemies left → action game.** The last few fight like a normal action-game enemy: they dodge, move, and pressure the player.

Like a film: the hero cuts through the crowd, and the few who are left are the good ones, which is why they survived.

**This is NOT a difficulty spike.** At one enemy left, behaviour is **100% of the unit's normal values**, not above them. The rule only *lowers* enemy behaviour while the crowd is large. It never makes the last enemy stronger than normal.

## Decision

- **Scope:** only the rank-and-file enemy units (the standard mass-production Valkren the owner calls "ลูกน้อง" / grunts) in a real-time combat scene.
  - **Excluded: elite machines.** These always fight at their normal values. That means any Valkyrion (the apex, advanced-technology type inside the Valkren family: the "Gundam" of this world, while a standard Valkren is the "mobile suit"), and also enemy high-end Valkren that are about as strong as a Valkyrion (in the spirit of Zeong or Sazabi). Being an elite depends on the machine's power and role, not on whether it is a Valkyrion.
  - Enemies can field a Valkyrion, but rarely.
  - Note: ADR 0005 removed Grunt as a campaign troop type (troops are pilots). This ADR is about how mass-production enemy units *behave in combat*, not about the campaign troop model.
- **One multiplier** drives the behaviour, from the share of the group still alive:

  ```gdscript
  # alive = living members, initial = members at the start of the fight
  func thinning_mult(alive: int, initial: int, min_mult: float) -> float:
      if initial <= 1:
          return 1.0
      var t := float(alive - 1) / float(initial - 1)  # 1 = full crowd, 0 = last one
      return lerp(1.0, min_mult, t)
  ```

  - Last one alive → `1.0` (normal values).
  - Full crowd → `min_mult` (tunable, e.g. 0.3; never 0).
  - Counted **per enemy squad** (`EnemySquadCoordinator`), not across the whole scene, so a fresh squad that arrives later starts in musou mode.
  - Use the share, not the raw count, so a squad of 4 and a squad of 20 both work.
- **What the multiplier scales** (all on the same multiplier, so the change from musou to action is smooth, with no sudden mode switch):
  1. **Dodging** (the original idea). Dodging must be visible movement (side-step, dash, moving to cover), **not** a hidden random miss chance. In third-person real-time, a shot that visibly lands but "misses" feels unfair.
  2. **Attack frequency**: in a crowd, only a few enemies fire or strike at a time; at the end they attack at the normal rate. The existing attacker-token queue in `EnemySquadCoordinator` is the natural place for this.
  3. **Movement**: in a crowd they hold formation and are easy to hit; at the end they flank and use cover.
  4. **Stagger**: in a crowd they stagger or are knocked back more easily; at the end, normal poise.
- Tuning numbers (`min_mult`, curve shape) live in the balance data and are set by playtesting.
- The player should be able to *see* the change (animation, sound or effect when an enemy shifts toward action mode), so the shift does not feel like a hidden stat.

## Open (interesting to the owner, not decided)

- **Veterans survive naturally:** in a mixed squad, higher-grade units hang back in the formation and lower-grade units push in front and die first. The survivors at the end are then actually the better units, which matches the film image. Discuss before building.
- Whether the player's own AI squad uses the same rule against enemies.

## Consequences

- Touches the enemy AI only (`scripts/mecha/ai/`: `EnemySquadCoordinator`, the state machine states, `mecha_ai_controller.gd`). No campaign-layer change.
- Needs a unit test in `test/unit/` for `thinning_mult` (1 left → 1.0, full → min_mult, initial ≤ 1 → 1.0) and for each behaviour that reads it.
- **Agents:** any change to enemy dodge, attack rate, movement or stagger must respect this ADR. If a change would make enemies fight at full strength in a crowd, or make the last enemy stronger than normal, flag it to the owner as a conflict with ADR 0007 instead of doing it silently.
