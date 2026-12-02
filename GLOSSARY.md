# Campaign Territory & Turf War

The strategic campaign layer: districts the player and factions hold, the Turf Wars fought to take them, and the manpower used to fight. Tactical mech combat is described in the tactical docs, not here.

## Map & Territory

**Territory**:
A geographic district on the strategic map. May contain zero, one, or several Nodes.
_Avoid_: Region, zone, sector

**Node**:
A discrete point on the strategic map used for travel, encounters, bases, and missions.
_Avoid_: Location, tile

**Route**:
A direct link between two Nodes used for travel. Routes do not define Territory adjacency.
_Avoid_: Path, road

**Territory Adjacency**:
A neighbour relation between two Territories. It exists independently of Routes, so a Route crossing a border does not by itself make two Territories adjacent.
_Avoid_: Border, connection

**Control**:
The state of a Territory: **Uncontrolled** (no faction holds it), **Controlled** (one faction holds it), or **Contested** (a Turf War is unresolved over it).
_Avoid_: Ownership (when referring to the control state)

**Campaign Clock**:
The single in-game day timeline. Every timed activity in the campaign, including battles, advances it.
_Avoid_: Turn, timer (for the campaign day)

## Forces & Manpower

**Mecha**:
The player's customized mech, piloted in direct tactical combat. Counts as one unit in a Force Count while piloted.
_Avoid_: Robot, frame

**Grunt**:
A standard mass-production soldier. Counts as one unit in a Force Count. A Grunt lost in battle is permanently gone.
_Avoid_: Infantry, trooper

**Manpower Pool**:
The player's reserve of Grunts that are not currently committed to a battle.
_Avoid_: Roster, army

**Force Count**:
The number of units one side has in a battle at a given moment: Grunts plus a piloted Mecha. This is the number that decides victory and defeat.
_Avoid_: Strength, HP

**In Transit**:
Units that have been dispatched toward a battle but have not yet arrived. They are not part of the Force Count until they arrive.
_Avoid_: Incoming (ambiguous with arrival)

## Turf War

**Turf War**:
A battle a player starts to take a Controlled territory held by an enemy faction, where the territory is adjacent to one the player controls.
_Avoid_: Raid, siege, assault

**Dispatch**:
The choice made when committing to a Turf War: either deploy the **Mecha** into tactical combat, or deploy as a **Grunt**.
_Avoid_: Deploy (alone, ambiguous), mission

**Round**:
One **Battle Segment** of a Turf War. Force Counts carry over from one round to the next.
_Avoid_: Turn, phase

**Battle Segment**:
A fixed amount of in-battle time. When it elapses, the Campaign Clock advances by that amount, other campaign events happen, and the Turf War continues unless it has been decided.
_Avoid_: Timer (alone, ambiguous with the Campaign Clock)

**Reinforcement**:
Units that arrive at an ongoing Turf War's Node during a Battle Segment boundary, either from an NPC squad or from the player's Manpower Pool. An NPC reinforcement joins the side of the faction it belongs to.
_Avoid_: Backup, support

**Defender**:
The enemy faction that holds the territory under attack in a Turf War.
_Avoid_: Garrison (for the faction)

**Victory**:
A Turf War is won when the defender's Force Count reaches zero in a round. The territory then becomes Controlled by the player.
_Avoid_: Win (alone)

**Defeat**:
A Turf War is lost when the player's Force Count reaches zero in a round. The territory stays with the defender.
_Avoid_: Loss (alone)

**Withdrawal**:
The player leaves the Mecha mid-battle and continues as a Grunt until the Turf War is decided. A Withdrawal adds a small amount of **Strategic Heat**. It does not trigger an immediate counter-attack.
_Avoid_: Retreat (ambiguous with leaving the battle entirely)

**Strategic Heat**:
A campaign-level measure of how much attention the player has drawn. Defined in the C4 heat and detection design.
_Avoid_: Alert, notoriety

## Mech Parts

**Leg Unit**:
The single leg slot of a Mecha. Holds both legs (left and right nodes stay separate in the 3D scene) and owns the Leg Unit's load capacity.
_Avoid_: Legs (as a slot name), leg_left/leg_right (as slots)

**Body**:
The torso slot of a Mecha. Includes the head: head effects (spread, lock-on, HUD, pilot light) are driven by Body wear.
_Avoid_: Torso (in new code), Head (as a separate part)

**Upper Body Facing**:
The mech root's yaw. For the player it always follows camera aim, so torso, arms and weapons aim together.
_Avoid_: Torso yaw (as a separate node)

**Lower Body Facing (Legs Facing)**:
The hip yaw of the legs relative to the upper body. It follows travel direction but never exceeds 90 deg from aim. Travel behind aim is backward locomotion.
_Avoid_: Leg rotation (ambiguous with gait pitch)

**Valkren**:
The mass-produced mech family and the main combat unit class. Built on mass-production lines, with stats close to each other across generations. Sits below Valkyrion in the hierarchy.
_Avoid_: Mobile suit (in code)

**Valkyrion**:
The apex type inside the Valkren family (`family "valkren"`, `type "valkyrion"`). Uses rare technology and materials, so it is expensive to maintain and repair, and hard to replicate. Its stats are far above a standard Valkren, and it receives new technology and modules before standard Valkren of the same generation (for example an efficient reactor core). Its rest pose is not designed yet. Until it is, `FrameVariantData` marks it `rest_status "placeholder"`. Repair cost is tied to SUPPLY with a x2 multiplier over a standard Valkren (decided, not yet wired: `RepairSystem.get_professional_repair_supply_cost` takes only a slot today).
_Avoid_: Valkyrie (spelling in code and docs)

**Valkren object**:
One assembled mech (`Valkren`), built from part items. It is assembled only through its assembly methods (install, equip and remove calls), which each return `{ok, reason, removed}` and leave the mech unchanged on failure.
_Avoid_: Mech record, mech dictionary, Valkren data

**Part item**:
One owned piece of a Valkren (frame, module, armor, backpack or weapon) with its own uid and condition (damage, ammo). Frames, modules, armor and backpacks are built from a catalog definition; a weapon is built from a weapon resource path (`WeaponItem.from_path`). The definition or resource is never shared with the item (each item loads its own copy).
_Avoid_: Part (alone, ambiguous with the Mech Parts slots), catalog entry

**Mass-production model**:
A recipe resource (`MassProductionModel`, in `res://resources/valkren_models/`) naming the part for each slot. `Valkren.mass_produce` builds a Valkren from it through the assembly methods, and returns null when the recipe breaks a rule.
_Avoid_: Blueprint (that is the legacy `MechBlueprint` enemy table), template

**Hangar**:
A store of Valkren objects (`Hangar`), kept by id. The planned kinds are the **player** hangar (saved with the run), the **enemy** hangar (filled from mass-production models) and the **test** hangar. Phase 1 builds only the test hangar.
_Avoid_: Garage (the UI screen name), storage

**Test hangar**:
The Hangar seeded from `resources/hangars/test_hangar.tres` (a list of mass-production model ids). `Hangars.test()` builds it once and caches it, and it is never saved. The Training Room takes copies with `copy_valkren`. War Mode is specified to take copies too but is not wired in phase 1.
_Avoid_: Sandbox hangar (for the stored copy), training hangar
