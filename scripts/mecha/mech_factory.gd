class_name MechFactory
extends RefCounted

## ---------------------------------------------------------------------------
## MECH FACTORY — the single place that turns a MechBlueprint into a configured
## mech. Step 1 covers enemy energy economy only. Frame assembly, armour,
## modules, paint, and weapons still live in their existing owners and move
## here one slice at a time.
## ---------------------------------------------------------------------------


## Applies the enemy archetype's energy profile to an enemy node. Keys absent
## from the profile keep the node's current value. Returns the number of
## fields written, so callers and tests can check the profile was applied.
static func apply_enemy_energy_profile(enemy: Object, archetype: int) -> int:
	var profile := MechBlueprint.enemy_energy_profile(archetype)
	var written := 0
	for key in profile:
		enemy.set(key, profile[key])
		written += 1
	return written


## Frame entries a grunt may wear. Valkyrion-tier frames are blueprint-only.
static func is_blueprint_frame(entry: Dictionary) -> bool:
	return str(entry.get("type", "")).contains("Valkyrion")


## Heaviest (heaviest=true) or lightest armour by HP among the given plates.
static func pick_armor_by_tier(eligible: Array, heaviest: bool) -> Dictionary:
	var best := eligible[0] as Dictionary
	for entry in eligible:
		var hp: float = float(entry.get("hp", 0.0))
		var best_hp: float = float(best.get("hp", 0.0))
		if heaviest and hp > best_hp:
			best = entry
		elif not heaviest and hp < best_hp:
			best = entry
	return best


## Armour by faction tier: 1 = lightest third, 2 = middle, 3 = heaviest.
static func pick_armor_by_faction_tier(eligible: Array, faction_tier: int) -> Dictionary:
	if eligible.is_empty():
		return {}
	var sorted := eligible.duplicate()
	sorted.sort_custom(func(a, b): return float(a.get("hp", 0.0)) < float(b.get("hp", 0.0)))
	var idx: int = 0
	if faction_tier == 1:
		idx = 0
	elif faction_tier == 2:
		idx = int(sorted.size() * 0.5)
	else:
		idx = sorted.size() - 1
	idx = clampi(idx, 0, sorted.size() - 1)
	return sorted[idx] as Dictionary


## Paint per slot. Faction paint from the run theme wins; a commander keeps the
## base colour except head and arms, which take the accent.
static func archetype_palette(archetype: int, faction_paint: Dictionary = {}, squad_role: String = "") -> Dictionary:
	if not faction_paint.is_empty():
		var base: Color = faction_paint.get("base", Color(0.6, 0.6, 0.6))
		var accent: Color = faction_paint.get("accent", base)
		var trim: Color = faction_paint.get("trim", base)
		var is_commander := squad_role == "commander"
		return {
			"default": base,
			"head": accent if is_commander else trim,
			"arm_left": accent if is_commander else base,
			"arm_right": accent if is_commander else base,
		}
	return MechBlueprint.enemy_palette(archetype)


## Grunt mech loadout from the GlobalData catalogs: { slot: {"frame":{}, "armor":{}} }.
## Single source for the enemy fallback and PilotGenerator. faction_id "" uses
## the archetype's heaviest/lightest plate; a faction id picks by faction tier.
## Returns {} when the catalogs are not loaded.
static func generate_mech_loadout(archetype: int, faction_paint: Dictionary = {}, squad_role: String = "", faction_id: String = "") -> Dictionary:
	var gd = _global_data()
	if gd == null or gd.armor_catalog.size() == 0:
		return {}
	var armor_cat: Dictionary = gd.armor_catalog
	var frame_cat: Dictionary = gd.frame_catalog
	var palette := archetype_palette(archetype, faction_paint, squad_role)
	var wants_heavy := archetype == 2
	var faction_tier: int = _faction_tier_for(faction_id)
	var loadout: Dictionary = {}
	for slot in GlobalData.MECHA_SLOTS:
		var frame_entry: Dictionary = {}
		var frames = frame_cat.get(slot, [])
		var eligible_frames: Array = []
		if frames is Array:
			for entry in frames:
				if entry is Dictionary and not is_blueprint_frame(entry):
					eligible_frames.append(entry)
		if eligible_frames.size() > 0:
			var f_idx: int = clampi(MechBlueprint.enemy_frame_tier(archetype), 0, eligible_frames.size() - 1)
			frame_entry = (eligible_frames[f_idx] as Dictionary).duplicate(true)
		var armor_entry: Dictionary = {}
		var eligible: Array = []
		var armors = armor_cat.get(slot, [])
		if armors is Array:
			for entry in armors:
				# The body catalog also lists the head plates (ADR 0001); a torso wears a torso plate.
				if slot == "body" and "/parts/head/" in str(entry.get("path", "")):
					continue
				if not entry.get("blueprint_only", false):
					eligible.append(entry as Dictionary)
		if eligible.size() > 0:
			if faction_tier >= 1 and faction_tier <= 3:
				armor_entry = pick_armor_by_faction_tier(eligible, faction_tier).duplicate(true)
			else:
				armor_entry = pick_armor_by_tier(eligible, wants_heavy).duplicate(true)
		if not armor_entry.is_empty():
			armor_entry["equipped"] = true
			armor_entry["color"] = palette.get(slot, palette.get("default", Color(0.7, 0.15, 0.15)))
		loadout[slot] = {"frame": frame_entry, "armor": armor_entry}
	return loadout


## Restores a stored loadout (from a save or the board roster): Colors saved as
## {r,g,b,a} dicts are converted back, and missing slots are filled empty.
static func heal_stored_loadout(stored: Dictionary) -> Dictionary:
	var healed: Dictionary = {}
	for slot in stored:
		var entry = stored[slot]
		if not (entry is Dictionary):
			healed[slot] = entry
			continue
		var dup: Dictionary = (entry as Dictionary).duplicate(true)
		for sub in ["frame", "armor"]:
			var part = dup.get(sub, null)
			if part is Dictionary and part.get("color") is Dictionary:
				var cd: Dictionary = part["color"]
				part["color"] = Color(float(cd.get("r", 0.5)), float(cd.get("g", 0.5)), float(cd.get("b", 0.5)), float(cd.get("a", 1.0)))
		healed[slot] = dup
	for slot in GlobalData.MECHA_SLOTS:
		if not healed.has(slot):
			healed[slot] = {"frame": {}, "armor": {}}
	return healed


static func _global_data() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root:
		return (loop as SceneTree).root.get_node_or_null("GlobalData")
	return null


static func _faction_tier_for(faction_id: String) -> int:
	if faction_id == "":
		return 0
	if not ResourceLoader.exists("res://scripts/systems/faction_system.gd"):
		return 0
	var FS = load("res://scripts/systems/faction_system.gd")
	if faction_id == "outland":
		# Outland wanderers draw a random tier from the scrap mix.
		return randi_range(1, 3) if FS.get_time_days() >= 15 else randi_range(1, 2)
	return FS.get_tier(faction_id)


## Writes the ammo fields for an enemy: magazine, reload time, and reserve.
## Returns the number of fields written.
static func apply_enemy_ammo_profile(enemy: Object, archetype: int, is_boss: bool, is_ace: bool) -> int:
	var p := MechBlueprint.enemy_ammo_profile(archetype, is_boss, is_ace)
	var written := 0
	for key in p:
		enemy.set(key, p[key])
		written += 1
	return written


## Writes the shield plate fields. Non-shield archetypes end up with no shield.
static func apply_enemy_shield_profile(enemy: Object, archetype: int) -> void:
	var p := MechBlueprint.enemy_shield_profile(archetype)
	var hp: float = float(p["max_hp"])
	enemy.set("shield_max_hp", hp)
	enemy.set("shield_current_hp", hp)
	enemy.set("shield_type", str(p["type"]))
	if hp > 0.0:
		enemy.set("shield_active", true)


## Writes base combat stats (speed, range, damage, cooldown) from the blueprint.
## Returns false for an archetype with no stats, so the caller can stop early
## exactly as before.
static func apply_enemy_base_stats(enemy: Object, archetype: int, is_full: bool = false) -> bool:
	var stats := MechBlueprint.enemy_stats(archetype, is_full)
	if stats.is_empty():
		return false
	enemy.set("move_speed", float(stats["move_speed"]))
	enemy.set("roller_speed", float(stats.get("roller_speed", 14.0)))
	enemy.set("attack_range", float(stats["attack_range"]))
	# An enemy's hit is its own weapon's damage times its Valkren's damage_scale; the model's when it has none.
	var own := enemy.get("valkren") as Valkren
	enemy.set("attack_damage", own.hit_damage("right") if own != null and own.held("right") != null else float(stats["attack_damage"]))
	enemy.set("attack_cooldown", float(stats["attack_cooldown"]))
	return true



## Builds the joint tree of mecha_base.tscn on a mech scene that lacks it: the pivots PartMeshManager mounts
## meshes into (FrameVariantData.STANDARD_REST) and the sockets the limbs hang from (MechSocketLayout), so an
## arm follows its body on every mech. STANDARD_REST lists parents before children. Idempotent: existing nodes
## are kept.
static func ensure_socket_nodes(root: Node3D) -> void:
	for path in FrameVariantData.STANDARD_REST.keys():
		_ensure_node(root, path, FrameVariantData.STANDARD_REST[path], false)
	_ensure_node(root, "Body/Backpack", BACKPACK_POS, false)
	_ensure_node(root, MechSocketLayout.LEG_UNIT_NODE, Vector3.ZERO, false)
	var sockets: Dictionary = FrameVariantData.get_variant(FrameVariantData.STANDARD_ID).get("sockets", {})
	for pair in [[MechSocketLayout.BODY_NODE, "body"], [MechSocketLayout.LEG_UNIT_NODE, "legs"]]:
		var table: Dictionary = sockets.get(pair[1], {})
		for socket in table:
			_ensure_node(root, "%s/%s" % [pair[0], socket], table[socket], true)


## mecha_base.tscn's Body/Backpack.
const BACKPACK_POS := Vector3(0, 1.36, 0.95)


static func _ensure_node(root: Node3D, path: String, at: Vector3, marker: bool) -> void:
	if root.has_node(path):
		return
	var node: Node3D = Marker3D.new() if marker else Node3D.new()
	node.name = path.get_file()
	node.position = at
	var parent: Node = root if path.get_base_dir() == "" else root.get_node(path.get_base_dir())
	parent.add_child(node)
