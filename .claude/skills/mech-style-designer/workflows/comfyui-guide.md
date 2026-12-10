# ComfyUI Guide

## Connect

- If `comfyui-mcp` tools are loaded (see the repo's `.mcp.json`), use them instead of curl for everything below.

- Default server: `http://127.0.0.1:8188`. If the user's project sets another address
  (env var `COMFYUI_URL`, a config file, or CLAUDE.md), use that.
- Check it is up: `curl -s $COMFYUI_URL/system_stats`. If it fails, tell the user
  to start ComfyUI and stop; do not guess.

## Find out what is installed (do this before building a workflow)

- `curl -s $COMFYUI_URL/object_info | python3 -c "import json,sys; print('\n'.join(sorted(json.load(sys.stdin))))"`
  lists every node class name. Build workflows only from names in that list.
- `curl -s $COMFYUI_URL/object_info/<NodeName>` shows a node's inputs, including
  which model files are available (checkpoints, IPAdapter models, 3D models).
- If a saved workflow exists in this folder (`*.api.json`), prefer it and only
  change prompt text, seed, and the reference image.

## API basics

- Workflows must be in **API format** (in ComfyUI: Settings → enable dev mode → "Save (API)").
- Upload a reference image:
  `curl -s -F "image=@references/ref-01-front.webp" -F "overwrite=true" $COMFYUI_URL/upload/image`
  → returns the filename to put into a LoadImage node.
- Queue: `POST $COMFYUI_URL/prompt` with body `{"prompt": <workflow json>}` → returns `prompt_id`.
- Poll: `GET $COMFYUI_URL/history/<prompt_id>` until it contains `outputs`.
- Download: `GET $COMFYUI_URL/view?filename=<f>&subfolder=<s>&type=output`.
- Save concept images into the project at `imgs/mechs/<design-name>/` (create it), not in a temp folder.

## Concept image workflow (style-locked)

Typical chain (exact node names depend on what is installed):

checkpoint loader → CLIP text encode (positive / negative from style-guide.md)
→ **IPAdapter** (or another image-reference / style-transfer node) fed with the
reference images from `references/` → KSampler → VAE decode → save image.

- Start IPAdapter weight around 0.6–0.8. Too low: drifts off-style. Too high: copies
  the reference pose and design instead of making a new mech.
- Use a fixed seed while tuning; record it in the report.
- If no image-reference node is installed, tell the user: text prompts alone will not
  hold the style reliably. Recommend installing an IPAdapter node pack, and continue
  with text only if they say so.

## Image-to-3D workflow

- Input: the approved front-view model sheet (one mech, centered, plain background).
  Remove the background first if a background-removal node is available.
- Use whatever image-to-3D nodes are installed (e.g. Hunyuan3D or TRELLIS based
  nodes). Check `object_info` for them; if none are installed, tell the user and stop.
- Save the raw `.glb` next to the concept images in `imgs/mechs/<design-name>/`; it only becomes a game part after the cleanup in `MECH_MODEL_GUIDE.md`.
- Generated meshes are dense and not rigged. Say so in the report; for game use they
  need retopology/decimation and rigging before going into the engine.

## Report back

Image paths, GLB path, positive/negative prompt, seed, reference weight, and a
one-line style check (passes / what is off).
