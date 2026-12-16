---
name: mech-style-designer
description: Design new mechs locked to the house style (top-heavy military mech, reverse-joint legs, blocky camo) and generate concept images or 3D models through ComfyUI. Use whenever asked to design, concept, draw, or model a mech, robot, wanzer, enemy unit or player frame, or to make a ComfyUI prompt/workflow for one.
---

# Mech Style Designer

Every mech you design must look like it belongs in the same army as the
reference images in `references/`. The style is fixed; only the role,
loadout and silhouette variation change.

## Step 0 — Load the style (every time)

1. Open every image in `references/` with the Read tool. Do not skip this, even if
   you think you remember the style.
2. Read `references/style-guide.md` (the rules) and `references/glossary.md` (the words).
3. If new reference images were added since `style-guide.md` was last updated,
   compare them with the guide and tell the user about any rule they contradict
   before designing. Do not silently change the guide.

## Step 1 — Design brief

Write a short brief before generating anything:

- **Role**: e.g. assault, sniper, scout, heavy support, boss.
- **Silhouette variation**: what is different from the reference (shoulder pods
  swapped for a cannon, longer legs, etc.). Change at most 2 major blocks per design;
  everything else stays on-model.
- **Loadout**: weapons and where they mount.
- **Markings**: unit number (2-digit stencil), camo scheme variant from the guide.

If the user gave a vague request ("make an enemy"), choose sensible values,
state them in the brief, and continue.

## Step 2 — Style check

Check the brief against every MUST and MUST NOT in `style-guide.md`.
List any rule the brief breaks and fix it. If the user explicitly asks to break a
rule, do it, but say which rule is broken.

## Step 3 — Output

Default output is a ComfyUI job (see below). If the user only wants text, give:

- **Image prompt** (English, positive + negative), built from the templates in `style-guide.md`.
- **3D modeling spec**: block breakdown (head, torso, shoulder pods, arms, pelvis,
  thighs, shins, feet), approximate proportions relative to torso width, joint
  types, panel line density, material/texture notes, poly budget if the user gave one.

## ComfyUI

Read `workflows/comfyui-guide.md` before the first ComfyUI call in a session.
Summary of the pipeline:

1. **Concept image**: text-to-image with the style prompt **plus** the reference
   images through an image-reference node (IPAdapter or equivalent). Text alone
   will drift off-style; the reference image is what locks it.
2. **Model sheet**: for 3D, generate a clean front view (T-pose or A-pose, neutral
   grey background, full body in frame, no cropping, orthographic feel).
3. **Review**: open the generated image with Read and check it against the
   style guide. If it fails a MUST / MUST NOT, adjust the prompt or raise the
   reference weight and regenerate (max 3 tries, then show the user the best one
   and say what is still off).
4. **Image to 3D**: feed the approved front view into the image-to-3D workflow
   and save a GLB.
5. Report: file paths of image(s) and GLB, the prompt used, seed, and anything off-style.

Never invent node names. Check what is installed first (see the guide).

## This project (Godot_Project_rogue_mech)

- ComfyUI: this repo's `.mcp.json` sets up the `comfyui-mcp` server
  (ComfyUI at `http://127.0.0.1:8188`). Use its tools when they are loaded; fall back
  to the HTTP API in `workflows/comfyui-guide.md` only if they are not.
- Concept images go to `imgs/mechs/<design-name>/`.
- A whole-body GLB is a concept model, not a game asset. To put a design in the game,
  follow `MECH_MODEL_GUIDE.md`: split by slot (head, body, arm_left, arm_right,
  leg_left, leg_right), clean the AI mesh (section 4.1b: flat shading, mirror at X=0,
  pivots at joints), true-meter scale, Forward -Z / Up +Y, then place under
  `scenes/mecha/parts/{slot}/` and bind an ArmorPart in `resources/mech/parts/{slot}/`.
- Blender work follows the axis rules in `AGENTS.md` (front faces Blender +Y,
  export with `export_yup=True`).
- Commit and push new concept images and any updated style-guide per `AGENTS.md`.
