# Frame concepts

Chosen by the design owner on 2026-12-11, one per catalog frame model. They guide the shape of each
model's Blender recipe (`tools/frames/recipes/`). They are silhouette and detail references only:

- every model keeps the shared joint layout, so all models are the same height;
- thickness follows the ladder in the frame shapes design (Pre-Cog 0.70, Standard and Valkyrion 1.00,
  Medium 1.20, Heavy 1.45), even where the picture is thicker or thinner;
- no model has a head: a top bump or dome in a picture becomes a camera sensor flush in the body;
- colours in the pictures are ignored (frames share one dark frame material).

| Model | File | Source image |
|---|---|---|
| Standard | standard.jpg | standard_1 (SDXL waiIllustrious, seed 111) |
| Valkyrion | valkyrion.jpg | valkyrion_3 (seed 302) |
| Medium / High-Mobility | medium.jpg | medium_3 (seed 303) |
| Heavy | heavy.jpg | heavy_3 (seed 304) |
| Pre-Cog | precog.jpg | precog_3 (seed 615) |

Design: `docs/superpowers/specs/2026-12-11-frame-shapes-design.md`.

**Superseded (2026-12-11).** The design owner rejected these concepts: they read as armoured mechs,
and as tall, slender humanoids instead of the project's stocky, top-heavy house mechs. Frames now
follow the house style in the frame shapes design §4.3. These images are kept only as a record.
