---
status: accepted
date: 2026-12-05
---

# ADR 0006: Research Lines, Models and Templates

The owner settled this design tree on 2026-12-05, one question per round. Not built yet.

## Decision

### Research
- **Start:** the player begins with **Standard** only. Every pilot hired before Heavy is researched gets the highest unlocked standard model, which is Standard at the start.
- **Tree:** research grows as **lines** from Standard. Standard branches into **two lines**: **BASTION** (armour) and **RAPTOR** (mobility). Each line has **three steps**.
- **Naming:** the first model of each line is named after the line (BASTION, RAPTOR). Continuing a line gives a revision (BASTION MKII, BASTION MKIII). Branching gives a new model name.
- **Cost:** each step costs **data cores**. Costs rise with each step: the first step is cheap, later steps are expensive.
- **Line roles:** BASTION is the armour line: its models are tougher and cost more to switch to and to repair. RAPTOR is the mobility line: a squad of RAPTOR moves **2** route hops per turn, while BASTION and Standard move **1**.
- **Gating:** research does **not** depend on base level. (The alternative, base-level gating, is kept for later.)

### Using models in squads
- There is **no single mass-production model** per faction. Each squad chooses its model in the squad management window, from the models unlocked in research.
- A squad can use a **template** or the **standard default**.
  - **Template:** designed anywhere (a template is a saved design, not a change to a mech in the field). Changing the mech a squad actually fights with, in the hangar, is **only at a base**. The current hangar lets players change mechs anywhere; that is a loophole and will be closed.
  - **Template (detail):** built in the custom hangar, **only at a base**, the same rule the hangar already has for customising a mech. It stores the whole mech (model and weapons) and is saved for squads. Templates are **shared** across all the player's squads. A template can mix modules from different lines; the set bonus is lost in that case, which is accepted.
  - **Standard default:** the highest unlocked model on any line. The player can pick it with one button, with no template needed.
- **Template list starts empty.** Nothing is pre-made for the player.
- **Building a template:** the player fills the design slots in the design workspace. Each slot (frame body, arms, legs, armour, weapons) offers the parts of the models unlocked by research. Presets add a whole set at once: a **full set** (frames and armour of one unlocked model), a **frame set** only, or an **armour set** only. A preset is a factory set; the player can change any part afterwards.
- **Saving** a template needs every required part filled.
- **Factory costs (owner, 2026-12-06):** the starting Standard set of each faction is free. Factory armour for a researched model costs credits **per armour piece, charged when the template is saved**, not when a preset is applied. Preview without saving costs nothing and adds nothing to the inventory. The price per piece is provisional (cheaper than a hired pilot, more for later models).
- **Template HP** is the sum of the HP of the frame and armour actually installed (the same rule as models). Mech HP of each model counts the four mech slots (body, arms, leg), as in the game: the head is part of the body and the legs are one slot (corrected 2026-12-06).
- **Choice of model or template:** the one chosen last applies. Choosing a model after a template replaces the template, and choosing a template replaces the model.
- **Editing a template** does not change squads that already use it. A squad gets the edited template only when it is chosen again at a base.
- **Switching** a squad's model is done **only at a base**, in the Valkren management panel of that squad. The cost is credit per pilot changed.
- A squad **outside** a base does **not** change model when research unlocks something new. The player chooses at the base.

### Data cores
- Data cores are the research currency. This ADR does not change the existing currency.
- In the first version, data cores come from **points on blocks**. A point appears as a marker or bubble on a block (player's or enemy's) saying that a data core is here. Entering may be a random roll; some points are guarded by Outland troops that must be fought first.
- Looting, scanning missions across a wider map, and other sources come later.

### Enemies
- Zeon and Outland use **fixed models per faction**. They do not use research. A research system for them is a later decision.

### Other sources of parts (owner, 2026-12-06)
- **Frames, weapons, backpacks and modules** can also be **bought** from a dealer that appears as an event on the map (an arms dealer). Bought parts can be **installed at once** (a limited number), or **sent to research** to start production. During that research nobody can use that part; production starts only after research finishes. Starting-kit weapons can be researched too, to move along their lines. A researched purchase costs the same data cores as the line step it equals (the player chose this, 2026-12-06).
- **Carrying:** parts bought from a dealer are carried to a base by the **convoy** (the player's existing convoy on the map). The convoy moves and carries them. The convoy carries any number of parts (no cap).
- **Dealer stock:** a dealer may sell any type (frame, weapon, backpack or module).
- **One part per dealer visit.** Each visit sells one part, so the player must find the dealer again to get more.
- **Dealer prices** are paid in credits per part, more than the price of one hired pilot. Data cores are kept for research.
- **Dealer appearances** are occasional and random during play. The player must find the dealer; there is no fixed schedule.
- **Buying must cost time** (balance), so one purchase cannot equip the whole squad at once.
- **Modules belong to a frame (owner decision, 2026-12-07).** A module sits in one of its frame's sockets, and it is the only module system in the game (`FrameModuleSystem`): one catalog, one store. A module that is not fitted waits in the owner's module inventory. It is removed and fitted only in the hangar, at a base (the same rule as any change to a mech). Removing a module costs credits per module (the owner chose credit over free or over damage). A module can be removed from one frame and fitted onto another frame's socket of its category, which lets an older frame take a newer model's ability (the Gundam 00 Exia idea). **Armour carries no modules.** **Weapons** may carry modules of their own, inside the weapon: the rule is recorded, but no weapon has module sockets or weapon modules in the data yet. **Backpacks:** undecided by the owner; they keep their own field and are not modules.

## Not decided (later)
- Base-level gating of research (alternative B): kept for later.
- Enemy research: later.
- Exact data core amounts and credit cost per pilot switch: balance values, to be tuned.
- Stats of each model (armour, speed, HP) come from the catalog parts of each model.
- The research screen layout and the template screen layout.
- Data core events beyond the block points.

## Consequences
- The constant 801 mech HP in `CampaignSquadPhase` is replaced by the HP of the squad's chosen model. Standard is the starting model.
- `mass_frame_by_faction` in the balance file is no longer the rule. New hires receive the highest unlocked standard model (see above).
- Template storage belongs to the player, not to a squad.

## Stats (owner direction, 2026-12-07; PROVISIONAL values)
- Each model has its own **base** stats: speed (Standard = 100) and load. RAPTOR is light and fast, BASTION heavy and slow.
- **Modules add percentage bonuses** on top of the base, like equipment on a character. The total bonus on one stat is **capped** (`stat_bonus_cap_pct`, 50%), so tuning stops somewhere. A module works in any frame that has a socket for its section, and its bonus counts wherever it is fitted.
- **A model's factory module** is the module its frame comes with from the factory (RAPTOR: stride drive, +15% speed; BASTION: plate servos, +20% load). It is a **default fit, not a lock**: it can be taken out and swapped like any module. A model frame preset fits it in a free socket; a model squad uses it as its default; a template squad uses the modules of its own design.
- **One authority:** `MechStats`. The fielded mech's speed and load are its chassis times its module bonuses (`LoadoutSystem.get_chassis_stats`). A squad's hops come from its model's speed (`speed_per_extra_hop` = 150 per extra hop). A template squad uses Standard and the modules of its design.
- **Intent:** a tuned old model closes the gap but does not match the newer model, which keeps its higher base and its newer factory module.
- **Not built yet:** stat modules for the fielded mech beyond the four in the catalog; the load of a campaign squad (no campaign rule reads it yet); the tactical use of a squad's model (the fielded mech has no model).
