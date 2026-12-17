# Squad source picker

## Sub-features
- Pick a saved template as the squad's source (driven).
- Pick an unlocked model as the squad's source (driven: Standard, back from a template).
- The SOURCE label shows NONE while a template is used (driven).

## How to get to it (user POV)
Campaign map, select a detachment that is at a held base, press SOURCE in the detachment panel.

## Driving it with the Godot driver
`tools/verify/source_picker_drive.tscn`: press `_model_button`, emit `id_pressed` on the row whose text starts with `TEMPLATE:`.

## Gotchas
- The list is only enabled at a held base. The driver seeds a squad at `blk_01`.
- A template with a line (`THANATOS line`) shows the line in its row text.
