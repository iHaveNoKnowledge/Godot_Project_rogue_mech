# GDScript review checklist

A short checklist for reviewing GDScript in `scripts/` against Godot 4.6.2. It is a reference for reviewers and for
new code. It does not override `AGENTS.md`, and it does not ask for a rewrite of existing files.

## Apply to new and changed code

- **Typed declarations.** Use `var x: Type = ...` or `var x := ...` in new code and in lines you change. Untyped
  `var x = ...` lets the compiler skip optimisations and hides mistakes. Do not retype untouched lines just to
  satisfy this list.
- **Cache node lookups.** Do not use `$Node` or `get_node()` inside `_process` or `_physics_process`. Cache them
  with `@onready var` once.
- **Signals for events, methods for calls.** Use a signal when the sender does not need a result. Use a method
  when the caller needs an answer right away.
- **Godot 4 syntax only.** No `yield()`. Connect signals with `signal.connect(callable)`, not with a string name.
- **Typed data over raw dictionaries.** For a fixed structure that several files read, prefer a typed `Resource`
  or a class with `class_name`. A dictionary is fine for loose data read in one place.
- **No god autoloads.** An autoload should hold one job. Split it when it starts to manage unrelated state.
- **Composition over deep inheritance.** Prefer a child node with a small script to a long inheritance chain.
- **Scene connections in code.** Connect signals in code, not only in the editor, so the link is visible in review.
  Scene-file connections that already exist stay as they are.

## Checks before a change lands

- `./run_tests.sh` exits 0 (see `AGENTS.md`).
- No new `yield(` or string-based `connect("` appears in `scripts/`.
  A quick check: `grep -rn "yield(\|\.connect(\"" scripts/ --include=*.gd`.
- Changed `.tscn` and `.tres` files still load in Godot 4.6.2.

## Not adopted

- Retyping the existing `var x = ...` lines in `scripts/` in bulk. Doing that touches thousands of lines with no
  behaviour change, so it is left for files that are edited anyway.
