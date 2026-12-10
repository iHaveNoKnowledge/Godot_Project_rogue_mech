# House Mech Style Guide

Derived from `ref-01-front.webp`. Update this file when more references are added.

## Silhouette (Structure)

- MUST be top-heavy: the upper body and shoulders are clearly wider and heavier than the hips.
- MUST have a small head sunk low between the shoulders. No long neck, no tall head.
- MUST have big boxy shoulder units (armor or weapon pods) that rise above head height.
- MUST have long arms with large rectangular forearm armor blocks.
- MUST have reverse-joint (digitigrade) legs with thick, armored shins.
- MUST have flat, splayed feet with 3 claw-like toes. Wide stance.
- Overall read: heavy, stable, industrial walking tank, not a humanoid hero.

## Mechanical Details

- Armor is made of flat, angular plates stacked in layers. Hard 90° and 45° edges.
- Joints are mostly hidden behind armor; small glimpses of dark mechanical parts are fine.
- Moderate panel lines; small vents, bolts and hatches. Function over decoration.
- MUST NOT use curved, organic, smooth sci-fi shell shapes.
- MUST NOT use spikes, wings, capes, horns, or ornamental crests.

## Surface & Finish

- Camo: blocky military camo in olive green, grey-green and dusty off-white / bone.
- Markings: white stenciled 2-digit unit numbers (like "08") on shoulders and limbs.
- Finish: matte paint, light wear and dirt. No gloss, no chrome.
- MUST NOT use neon, glowing lines, emissive panels, or bright saturated colors.
- Lighting for concept images: soft neutral studio light on a flat grey background.

## Prompt templates (ComfyUI)

Positive (fill in the brackets):

```
full body military mech, [ROLE] variant, heavy top-heavy silhouette, small head sunk between broad shoulders,
large boxy shoulder [ARMOR PODS / WEAPON], long arms with rectangular forearm armor, [ARM WEAPON],
reverse-joint digitigrade legs with thick armored shins, flat splayed three-toed claw feet, wide stance,
layered angular armor plates, panel lines, small vents and bolts,
blocky camouflage in olive green, grey-green and off-white, white stenciled unit number "[NN]",
matte paint, light weathering, realistic military hardware, front view, neutral grey background,
soft studio lighting, 3D render, highly detailed
```

Negative:

```
neon, glowing lines, emissive, chrome, glossy, curved organic armor, anime hero robot, wings, spikes,
horns, cape, fantasy ornament, bright colors, human face, long neck, slim waist hero proportions,
cropped, cut off feet, multiple mechs, busy background, text watermark
```

For a 3D model sheet, add to positive: `T-pose, symmetrical, orthographic front view, centered, full body in frame`.
