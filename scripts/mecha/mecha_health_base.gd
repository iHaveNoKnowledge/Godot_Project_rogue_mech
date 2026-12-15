class_name MechaHealthBase
extends Node3D

signal health_changed(slot_name: String, layer: String, current_hp: float, max_hp: float)
signal armor_broken(slot_name: String)
signal part_destroyed(slot_name: String)
signal mecha_destroyed()

@export var is_player: bool = false

var parts: Dictionary = {}
var total_armor_hp: float = 0.0
var total_frame_hp: float = 0.0
var max_total_armor: float = 0.0
var max_total_frame: float = 0.0

var current_health: float:
	get:
		return total_frame_hp + total_armor_hp

var max_health: float:
	get:
		return max_total_frame + max_total_armor

var is_destroyed: bool = false
var _near_death_recorded: bool = false  # tracks if near-death bond has already been awarded

# Monotonic wreck sequence so repeated destroys of the same slot produce
# uniquely named wreck nodes. Without this, Godot auto-renames colliding
# siblings to "@RigidBody3D@N" and slot wreckage becomes unaddressable.
static var _scrap_seq: int = 0

var _original_colors: Dictionary = {}
var _armor_color: Color = Color(0.6, 0.65, 0.7, 1)
var _frame_color: Color = Color(0.4, 0.4, 0.45, 1)
var _damage_color: Color = Color(0.8, 0.2, 0.2, 1)
var _broken_color: Color = Color(0.2, 0.2, 0.2, 1)

# --- Pilot status light + damage sparks ---------------------------------------
# A mech with a pilot on board wears a status light at its head (blue for the
# player's side, red for hostiles) and throws electrical sparks from destroyed
# part joints. An EMPTY mech shows no light and throws no sparks — nothing is
# running the machine.
var _piloted: bool = true
var _pilot_light: OmniLight3D = null
var _spark_timer: float = 0.0

# Friendly-side override: the health system's _ready() runs BEFORE its parent
# mech joins the "ally" group (children ready first), so the auto-detection in
# _is_friendly() can't see an ally yet and paints its head light red. Allies
# call set_friendly_light(true) from their own _ready() to correct the color.
var _friendly_light_override: int = -1  # -1 = auto, 0 = hostile, 1 = friendly

# Core-breach heat glow: an OmniLight3D on the body that ramps up while the
# machine warns before detonation — reads as the heat building up to blow.
var _breach_glow: OmniLight3D = null
var damage_visuals: ArmorDamageVisuals = null


func _ready() -> void:
	_init_parts()
	_find_meshes()
	_calculate_totals()
	damage_visuals = ArmorDamageVisuals.new(self)
	for slot in parts:
		var p = parts[slot]
		var max_a: float = float(p.get("max_armor", 0.0))
		var max_f: float = float(p.get("max_frame", 0.0))
		if max_a > 0.0:
			damage_visuals.update_slot_layer_damage(slot, ArmorDamageVisuals.LAYER_ARMOR,
				1.0 - (float(p.get("armor_hp", max_a)) / max_a))
		if max_f > 0.0:
			damage_visuals.update_slot_layer_damage(slot, ArmorDamageVisuals.LAYER_FRAME,
				1.0 - (float(p.get("frame_hp", max_f)) / max_f))

	EventBus.damage_received.connect(_on_damage_received)
	_setup_pilot_light()
	# Only the PLAYER's health system follows the occupancy signal — enemy /
	# ally mechs manage their own pilot state via set_piloted().
	if is_player:
		EventBus.mecha_occupancy_changed.connect(_on_mecha_occupancy_changed)
		if GlobalData.has_signal("armor_destroyed_permanently"):
			GlobalData.armor_destroyed_permanently.connect(_on_armor_destroyed_permanently)
	# A MANUAL drop (hold 1/3 + scroll + X) must leave the weapon as a
	# recoverable pickup at the mech's feet — the signal used to fire into
	# nothing, so the weapon simply vanished.
	var mecha := get_parent()
	if mecha != null:
		var wm := mecha.get_node_or_null("WeaponManager")
		if wm != null and wm.has_signal("weapon_dropped"):
			wm.weapon_dropped.connect(_on_weapon_dropped)


func _init_parts() -> void:
	pass


func _find_meshes() -> void:
	pass


## Normalizes every damage-type string down to the three attack types
## (heat / pierce / blunt). Legacy labels (kinetic, explosive, beam, melee)
## map onto the new system so armor/shield defenses always compare one of the
## three. Anything already one of the three passes through untouched.
static func normalize_damage_type(t: String) -> String:
	match str(t).to_lower():
		"heat", "beam", "energy", "thermal", "plasma", "fire", "explosive":
			return "heat"
		"pierce", "piercing", "kinetic", "rail", "bullet", "shell":
			return "pierce"
		"blunt", "impact", "crush", "melee", "force":
			return "blunt"
		_:
			return str(t).to_lower()


## Authoritative armor damage calculation path: applies resistance and durability mitigation.
static func calculate_armor_damage(raw_damage: float, damage_type: String, armor_data: Variant, durability_multiplier: float = 1.0) -> float:
	return DamageCalculator.calculate_armor_damage(raw_damage, damage_type, armor_data, durability_multiplier)


func _calculate_totals() -> void:
	total_armor_hp = 0.0
	total_frame_hp = 0.0
	max_total_armor = 0.0
	max_total_frame = 0.0
	for slot in parts:
		total_armor_hp += parts[slot]["armor_hp"]
		total_frame_hp += parts[slot]["frame_hp"]
		max_total_armor += parts[slot]["max_armor"]
		max_total_frame += parts[slot]["max_frame"]


func take_damage(amount: float, damage_type: String = "kinetic") -> void:
	if is_destroyed:
		return

	var target_slot = _select_target()
	if target_slot == "":
		return

	var part = parts[target_slot]

	if not part["armor_broken"]:
		_apply_armor_damage(target_slot, amount, damage_type)
	else:
		_apply_frame_damage(target_slot, amount, damage_type)

	# Convoy Defense: during defense missions, player damage also damages the convoy.
	if is_player and GlobalData.board.convoy_defense_active:
		var scene = get_tree().current_scene if get_tree() else null
		var convoy = scene.get_node_or_null("ConvoyEscort") if scene else null
		if convoy and convoy.has_method("_damage_convoy"):
			convoy._damage_convoy(amount * 0.1)  # 10% of damage spills to convoy


# `layer` routes damage straight to a surface: "armor" hits armor first (only
# while it is intact), "frame" always hits the frame. Empty means the classic
# armor-first behaviour (armor absorbs until it breaks, then frame takes over).
# `hit_pos` is the world-space impact point when known (for hit-localized cracks).
func take_damage_to_part(slot_name: String, amount: float, damage_type: String = "kinetic", layer: String = "", hit_pos: Vector3 = Vector3.ZERO) -> void:
	if is_destroyed:
		return
	# Drop tank intercept: body hits that land on the torso can damage external
	# fuel tanks before the armor plate. A percentage of the damage is absorbed
	# by the tanks (they are bolted to the back, so they catch some fire).
	if slot_name == "body" and is_player and _intercept_drop_tank_damage(amount):
		amount *= 0.7  # tanks absorbed 30% of the hit
	if not parts.has(slot_name):
		slot_name = _select_target()
	if slot_name == "":
		return

	var part = parts[slot_name]
	if part["destroyed"]:
		return

	match layer.to_lower():
		"armor":
			if not part["armor_broken"]:
				_apply_armor_damage(slot_name, amount, damage_type, hit_pos)
			else:
				_apply_frame_damage(slot_name, amount, damage_type, hit_pos)
			return
		"frame":
			_apply_frame_damage(slot_name, amount, damage_type, hit_pos)
			return

	if not part["armor_broken"]:
		_apply_armor_damage(slot_name, amount, damage_type, hit_pos)
	else:
		_apply_frame_damage(slot_name, amount, damage_type, hit_pos)

	# Flinch animation on heavy impact
	if amount >= 35.0:
		var mecha := get_parent()
		if mecha:
			var anim = mecha.get_node_or_null("MechaAnimation")
			if anim and anim.get("action_animator") != null:
				anim.action_animator.play_get_hit()


# Location-based damage: the impact point decides which part AND which surface
# (armor plate vs exposed frame) takes the hit.
# When the attack is explosive (missiles, rockets, grenades, detonating barrels),
# the blast also radiates splash damage across adjacent parts on the mech.
func take_damage_at_point(amount: float, world_pos: Vector3, damage_type: String = "kinetic") -> void:
	if is_destroyed:
		return

	if damage_type.to_lower() == "explosive":
		_take_explosive_damage_at_point(amount, world_pos, damage_type)
		return

	if world_pos != Vector3.ZERO:
		EffectManager.spawn_hit_spark(world_pos, Vector3.UP, damage_type)

	var hit := _resolve_hit(world_pos)
	if hit["slot"] != "":
		take_damage_to_part(hit["slot"], amount, damage_type, hit["layer"], world_pos)


func _take_explosive_damage_at_point(amount: float, world_pos: Vector3, damage_type: String = "explosive") -> void:
	var primary_hit := _resolve_hit(world_pos)
	var primary_slot: String = primary_hit.get("slot", "")

	# Resolve slot centers for splash distance.
	var slot_centers: Dictionary = {}
	for slot in parts:
		slot_centers[slot] = _get_slot_center(slot)

	apply_explosive_blast(amount, world_pos, damage_type, primary_slot, primary_hit.get("layer", ""), slot_centers, func(slot: String, dmg: float, pos: Vector3) -> void:
		take_damage_to_part(slot, dmg, damage_type, _resolve_layer_for_slot(slot, pos), pos)
	)


func _get_slot_center(slot_name: String) -> Vector3:
	var section := _get_section_node(slot_name)
	if section != null and is_instance_valid(section):
		return section.global_position

	var mecha = get_parent()
	var base_pos: Vector3 = mecha.global_position if (mecha and mecha is Node3D) else (global_position if self is Node3D else Vector3.ZERO)
	var fwd: Vector3 = -mecha.global_transform.basis.z if (mecha and mecha is Node3D) else Vector3.FORWARD
	var right: Vector3 = mecha.global_transform.basis.x if (mecha and mecha is Node3D) else Vector3.RIGHT
	var up: Vector3 = mecha.global_transform.basis.y if (mecha and mecha is Node3D) else Vector3.UP
	# Use GlobalData.SLOT_OFFSETS for the fallback local-space offset.
	var offset: Vector3 = GlobalData.SLOT_OFFSETS.get(slot_name, Vector3.ZERO)
	return base_pos + up * offset.y + fwd * offset.z + right * offset.x


# Drop tank damage intercept: routes a portion of body damage to external
# fuel canisters. Returns true when drop tanks absorbed some damage.
func _intercept_drop_tank_damage(amount: float) -> bool:
	var mecha = get_parent()
	if mecha == null:
		return false
	var energy_sys = mecha.get_node_or_null("EnergySystem")
	if energy_sys == null or not energy_sys.has_method("apply_drop_tank_damage"):
		return false
	if not energy_sys._drop_tank_active:
		return false
	# 30% of body damage is deflected to the drop tanks.
	energy_sys.apply_drop_tank_damage(amount * 0.3)
	return true



## Shared explosive blast calculation used by both the player's health system
## and enemy dummies.  Resolves the primary hit, applies 65% direct damage,
## then radiates 35% splash across adjacent parts within the blast radius.
##
## `primary_slot`:  which part takes the direct hit ("" = none).
## `primary_layer":  armor/frame surface for the primary hit.
## `slot_centers":   Dictionary mapping slot name -> world position.
## `apply_damage`:   Callable(slot_name, damage, world_pos) that applies the
##                   damage to the correct surface on the correct health system.
static func apply_explosive_blast(
		amount: float, world_pos: Vector3, damage_type: String,
		primary_slot: String, primary_layer: String,
		slot_centers: Dictionary, apply_damage: Callable) -> void:
	const BLAST_RADIUS := 3.8

	# 1. Primary hit part absorbs direct blast impact (65%)
	if primary_slot != "" and slot_centers.has(primary_slot):
		apply_damage.call(primary_slot, amount * 0.65, world_pos)

	# 2. Adjacent parts take lighter radial splash damage (35% x falloff)
	for slot in slot_centers:
		if slot == primary_slot:
			continue
		var slot_pos: Vector3 = slot_centers[slot]
		var dist: float = world_pos.distance_to(slot_pos)
		if dist <= BLAST_RADIUS:
			var falloff: float = clampf(1.0 - 0.6 * (dist / BLAST_RADIUS), 0.2, 1.0)
			apply_damage.call(slot, amount * 0.35 * falloff, world_pos)


# Variant used by enemy mechas: they resolve the part themselves (their meshes
# have no armor/frame split), we only need to resolve the surface layer here.
func take_damage_to_part_at(slot_name: String, amount: float, world_pos: Vector3, damage_type: String = "kinetic") -> void:
	if is_destroyed:
		return
	if not parts.has(slot_name):
		take_damage_at_point(amount, world_pos, damage_type)
		return
	var layer := _resolve_layer_for_slot(slot_name, world_pos)
	take_damage_to_part(slot_name, amount, damage_type, layer, world_pos)


## Convenience overload that resolves parts from local-space coordinates
## (used by enemy dummies whose meshes have no armor/frame split).
func take_damage_at_local_point(amount: float, local_pos: Vector3, world_pos: Vector3, damage_type: String = "kinetic") -> void:
	if is_destroyed:
		return
	var target_part := _determine_hit_from_local(local_pos)
	if target_part == "" or not parts.has(target_part) or parts[target_part]["destroyed"]:
		target_part = _find_alive_part()
	if target_part == "":
		return
	var layer := _resolve_layer_for_slot(target_part, world_pos)
	take_damage_to_part(target_part, amount, damage_type, layer)


## Resolves which slot a local-space impact point hits (simple y/x heuristic).
func _determine_hit_from_local(local_pos: Vector3) -> String:
	if local_pos.y > 2.0:
		return "body"   # head is part of the body (ADR 0001)
	elif local_pos.y > 0.5:
		if local_pos.x < -0.3:
			return "arm_left"
		elif local_pos.x > 0.3:
			return "arm_right"
		else:
			return "body"
	else:
		return "leg"   # both legs are one unit


## Returns the first non-destroyed slot name, or "" when all are destroyed.
func _find_alive_part() -> String:
	for slot in parts:
		if not parts[slot]["destroyed"]:
			return slot
	return ""


func _select_target() -> String:
	var candidates = []
	for slot in parts:
		if not parts[slot]["destroyed"]:
			candidates.append(slot)

	if candidates.is_empty():
		return ""

	candidates.sort_custom(func(a, b):
		var hp_a = parts[a]["armor_hp"] if not parts[a]["armor_broken"] else parts[a]["frame_hp"]
		var hp_b = parts[b]["armor_hp"] if not parts[b]["armor_broken"] else parts[b]["frame_hp"]
		return hp_a < hp_b
	)

	return candidates[0]


# Resolves which slot + surface layer a world-space impact point hits.
# The armor protects its covered area. Frame geometry whose AABB overlaps the
# armor AABB (it pokes through the armor) is also protected — hits there damage
# armor while it is intact. Only frame geometry that never overlaps any armor
# AABB (e.g. spikes mounted beside the armor) is exposed and takes frame damage.
func _resolve_hit(world_pos: Vector3) -> Dictionary:
	var armor_slot := ""
	var armor_dist := INF
	var shielded_slot := ""
	var shielded_dist := INF
	var exposed_slot := ""
	var exposed_dist := INF

	var fallback_slot := ""
	var fallback_dist := INF

	for slot in parts:
		if parts[slot]["destroyed"]:
			continue

		var armor_meshes := _get_slot_surfaces(slot, "ArmorMesh")
		var frame_meshes := _get_slot_surfaces(slot, "FrameMesh")
		var armor_intact: bool = not parts[slot]["armor_broken"]

		if armor_intact:
			for mesh in armor_meshes:
				var d := _surface_hit_distance(mesh, world_pos)
				if d >= 0.0 and d < armor_dist:
					armor_dist = d
					armor_slot = slot
			for mesh in frame_meshes:
				if _frame_shielded_by_armor(mesh, armor_meshes):
					var d := _surface_hit_distance(mesh, world_pos)
					if d >= 0.0 and d < shielded_dist:
						shielded_dist = d
						shielded_slot = slot

		for mesh in frame_meshes:
			if armor_intact and _frame_shielded_by_armor(mesh, armor_meshes):
				continue
			var d := _surface_hit_distance(mesh, world_pos)
			if d >= 0.0 and d < exposed_dist:
				exposed_dist = d
				exposed_slot = slot

		var section := _get_section_node(slot)
		if section:
			var d := world_pos.distance_to(section.global_position)
			if d < fallback_dist:
				fallback_dist = d
				fallback_slot = slot

	if armor_slot != "":
		return {"slot": armor_slot, "layer": "armor"}
	if shielded_slot != "":
		return {"slot": shielded_slot, "layer": "armor"}
	if exposed_slot != "":
		return {"slot": exposed_slot, "layer": "frame"}
	return {"slot": fallback_slot, "layer": ""}


# True when a frame mesh passes through the area an armor plate covers, meaning
# the armor is mounted over it and shields it from direct frame damage.
func _frame_shielded_by_armor(frame_mesh: MeshInstance3D, armor_meshes: Array) -> bool:
	var frame_aabb := _mesh_global_aabb(frame_mesh)
	if frame_aabb.size == Vector3.ZERO:
		return false
	for armor_mesh in armor_meshes:
		var armor_aabb := _mesh_global_aabb(armor_mesh)
		if armor_aabb.size != Vector3.ZERO and armor_aabb.intersects(frame_aabb):
			return true
	return false


func _resolve_layer_for_slot(slot_name: String, world_pos: Vector3) -> String:
	if not parts.has(slot_name) or parts[slot_name]["destroyed"]:
		return ""
	var armor_meshes := _get_slot_surfaces(slot_name, "ArmorMesh")
	var frame_meshes := _get_slot_surfaces(slot_name, "FrameMesh")
	var armor_intact: bool = not parts[slot_name]["armor_broken"]

	var armor_dist := INF
	var frame_dist := INF
	if armor_intact:
		for mesh in armor_meshes:
			var d := _surface_hit_distance(mesh, world_pos)
			if d >= 0.0:
				armor_dist = minf(armor_dist, d)
		for mesh in frame_meshes:
			if _frame_shielded_by_armor(mesh, armor_meshes):
				var d := _surface_hit_distance(mesh, world_pos)
				if d >= 0.0:
					armor_dist = minf(armor_dist, d)
	for mesh in frame_meshes:
		if armor_intact and _frame_shielded_by_armor(mesh, armor_meshes):
			continue
		var d := _surface_hit_distance(mesh, world_pos)
		if d >= 0.0:
			frame_dist = minf(frame_dist, d)

	if armor_dist < frame_dist:
		return "armor"
	if frame_dist < INF:
		return "frame"
	return ""


# Returns the distance to a mesh surface if world_pos is inside its AABB,
# or -1.0 when the point misses that mesh.
func _surface_hit_distance(mesh: MeshInstance3D, world_pos: Vector3) -> float:
	var aabb := _mesh_global_aabb(mesh)
	if aabb.size == Vector3.ZERO or not aabb.has_point(world_pos):
		return -1.0
	return world_pos.distance_to(mesh.global_position)


func _mesh_global_aabb(mesh: MeshInstance3D) -> AABB:
	var local := mesh.get_aabb()
	if local.size == Vector3.ZERO:
		return AABB()
	var t := mesh.get_global_transform()
	var p := local.position
	var e := local.size
	var corners := PackedVector3Array([
		t * (p + Vector3(0, 0, 0)),
		t * (p + Vector3(e.x, 0, 0)),
		t * (p + Vector3(0, e.y, 0)),
		t * (p + Vector3(0, 0, e.z)),
		t * (p + Vector3(e.x, e.y, 0)),
		t * (p + Vector3(e.x, 0, e.z)),
		t * (p + Vector3(0, e.y, e.z)),
		t * (p + Vector3(e.x, e.y, e.z)),
	])
	var aabb := AABB(corners[0], Vector3.ZERO)
	for c in corners:
		aabb = aabb.expand(c)
	return aabb


# Collects every rendered mesh under a slot's ArmorMesh/FrameMesh containers
# (including lower-joint containers such as Forearm/Shin sub-meshes).
func _get_slot_surfaces(slot_name: String, container_name: String) -> Array:
	var result: Array = []
	# ADR 0001: the body slot owns the Head node too, so head surfaces must be hit-tested.
	var sections: Array = []
	var section := _get_section_node(slot_name)
	if section == null:
		return result
	sections.append(section)
	if slot_name == "body" and get_parent() != null:
		var head_node := get_parent().get_node_or_null("Head") as Node3D
		if head_node != null:
			sections.append(head_node)
	for sec in sections:
		_collect_surface_meshes(sec, container_name, result)
	return result


func _collect_surface_meshes(node: Node, container_name: String, into: Array) -> void:
	if node is Node3D and node.name == container_name:
		_collect_mesh_descendants(node, into)
		return
	for child in node.get_children():
		_collect_surface_meshes(child, container_name, into)


func _collect_mesh_descendants(node: Node, into: Array) -> void:
	if node is MeshInstance3D:
		into.append(node)
	for child in node.get_children():
		_collect_mesh_descendants(child, into)


func _apply_armor_damage(slot_name: String, amount: float, damage_type: String, hit_pos: Vector3 = Vector3.ZERO) -> void:
	var part = parts[slot_name]
	var dur := 1.0
	if is_player:
		dur = GlobalData.get_part_durability(slot_name)
	var def_mult := ArmorSystem.get_durability_def_multiplier(dur)

	var reduced = calculate_armor_damage(amount, damage_type, part, def_mult)
	var cur_armor: float = float(part["armor_hp"])
	var overflow_ratio: float = 0.0
	if reduced > cur_armor and reduced > 0.0:
		overflow_ratio = (reduced - cur_armor) / reduced

	part["armor_hp"] = maxf(part["armor_hp"] - reduced, 0.0)

	# In-combat durability wear from taking direct damage hits
	if is_player:
		var dur_wear := clampf(reduced * 0.0004, 0.0005, 0.02)
		GlobalData.degrade_part_durability(slot_name, dur_wear)
		dur = GlobalData.get_part_durability(slot_name)

	# Visual & Audio: Low Durability (<40%) metal sparks & fragment debris burst + vibration
	if is_player and dur < 0.40 and dur > 0.0:
		var fx_pos := hit_pos if hit_pos != Vector3.ZERO else _get_slot_center(slot_name)
		EffectManager.spawn_armor_fragments(fx_pos, false)
		_vibrate_damaged_section(slot_name)

	_update_part_visual(slot_name)
	health_changed.emit(slot_name, "armor", part["armor_hp"], part["max_armor"])
	# Metallic clank at the mech: rounds pinging off the armor plate.
	if AudioManager:
		AudioManager.play_mech_hit(global_position)

	# Persist damage to GlobalData so Hangar shows correct state after combat.
	# Key format: "slot_name" for armor damage ratio (0.0 = full, 1.0 = destroyed)
	if is_player and part["max_armor"] > 0.0:
		GlobalData.weapons.part_damage[slot_name] = 1.0 - (part["armor_hp"] / part["max_armor"])

	# Hit-localized cracks: record impact origin so next battle's shader radiates from hit point.
	_push_hit_visual(slot_name, "armor", hit_pos, damage_type)

	if is_player:
		EventBus.damage_received.emit(slot_name, reduced, damage_type)
		if FrameModuleSystem.has_module("dynamo_siphon"):
			_apply_dynamo_siphon(reduced)
	if _is_friendly():
		EventBus.friendly_damage_received.emit(reduced)

	if part["armor_hp"] <= 0.0:
		_on_armor_broken(slot_name, damage_type)
		if overflow_ratio > 0.0:
			var overflow_amount: float = amount * overflow_ratio
			_apply_frame_damage(slot_name, overflow_amount, damage_type, hit_pos)


func _vibrate_damaged_section(slot_name: String) -> void:
	var section := _get_section_node(slot_name)
	if section == null:
		return
	var orig_pos := section.position
	var tween := create_tween()
	for i in range(3):
		var shake := Vector3(randf_range(-0.03, 0.03), randf_range(-0.03, 0.03), randf_range(-0.03, 0.03))
		tween.tween_property(section, "position", orig_pos + shake, 0.03)
	tween.tween_property(section, "position", orig_pos, 0.03)


func _on_armor_destroyed_permanently(slot_name: String, _armor_data: Dictionary) -> void:
	if not parts.has(slot_name):
		return
	parts[slot_name]["armor_hp"] = 0.0
	parts[slot_name]["max_armor"] = 0.0
	parts[slot_name]["armor_broken"] = true
	_show_frame(slot_name)
	_calculate_totals()
	var slot_pos := _get_slot_center(slot_name)
	EffectManager.spawn_armor_fragments(slot_pos, true)
	if AudioManager:
		AudioManager.play_armor_break(slot_pos)


func _apply_frame_damage(slot_name: String, amount: float, damage_type: String, hit_pos: Vector3 = Vector3.ZERO) -> void:
	var part = parts[slot_name]
	part["frame_hp"] = maxf(part["frame_hp"] - amount, 0.0)

	_update_part_visual(slot_name)
	health_changed.emit(slot_name, "frame", part["frame_hp"], part["max_frame"])
	# Duller clank for the exposed frame underneath the broken plate.
	if AudioManager:
		AudioManager.play_mech_hit(global_position, -3.5)

	# Persist frame damage to GlobalData with "_frame" suffix to distinguish from armor.
	# Key format: "slot_name_frame" for frame damage ratio (0.0 = full, 1.0 = destroyed)
	if is_player and part["max_frame"] > 0.0:
		GlobalData.weapons.part_damage[slot_name + "_frame"] = 1.0 - (part["frame_hp"] / part["max_frame"])

	_push_hit_visual(slot_name, "frame", hit_pos, damage_type)

	if is_player:
		EventBus.damage_received.emit(slot_name, amount, damage_type)
		if FrameModuleSystem.has_module("dynamo_siphon"):
			_apply_dynamo_siphon(amount)
		# Near-death escape detection (GDD §5): bond increases when HP drops below 20%.
		# Only fires once per near-death event (tracked by _near_death_recorded flag).
		var hp_ratio := total_frame_hp / maxf(max_total_frame, 1.0)
		if hp_ratio < 0.2 and total_frame_hp > 0.0 and not _near_death_recorded:
			_near_death_recorded = true
			GlobalData.narrative.record_near_death_escape()
	elif not is_player:
		_near_death_recorded = false
	if _is_friendly():
		EventBus.friendly_damage_received.emit(amount)

	if part["frame_hp"] <= 0.0:
		_on_frame_destroyed(slot_name, damage_type)


func _push_hit_visual(slot_name: String, layer: String, hit_pos: Vector3, damage_type: String) -> void:
	if damage_visuals == null:
		return
	var radius := 0.55
	match normalize_damage_type(damage_type):
		"heat":
			radius = 0.85
		"blunt":
			radius = 0.68
		"pierce":
			radius = 0.42
		"explosive":
			radius = 1.25
		"emp":
			radius = 0.95
		_:
			radius = 0.55
	# If we have a world impact point, use it; otherwise pick a random local point so
	# non-positional damage (e.g. generic take_damage) still gets a localized origin
	# instead of a uniform full-body crack.
	if hit_pos != Vector3.ZERO and hit_pos.length() > 0.01:
		damage_visuals.update_slot_hit_from_world(slot_name, layer, hit_pos, radius)
	else:
		# Random fallback: roughly on the plate surface, varies per hit
		var fallback := Vector3(randf_range(-0.22, 0.22), randf_range(-0.18, 0.18), randf_range(-0.12, 0.12))
		damage_visuals.update_slot_hit(slot_name, layer, fallback, radius)


func _on_armor_broken(slot_name: String, damage_type: String = "") -> void:
	parts[slot_name]["armor_broken"] = true
	parts[slot_name]["armor_hp"] = 0.0
	if is_player:
		ArmorSystem.degrade_equipped_armor(slot_name, 0.03)
	# An EMERGENCY SCRAP PATCH behaves exactly like normal armor: when its HP
	# hits zero it shatters and is GONE. Remove the patch from the persistent
	# stash so the crude plates fall off the mech, the hangar stops showing it,
	# and the next battle doesn't re-apply its weak scrap stats.
	if is_player and GlobalData.weapons.scrap_patches.has(slot_name):
		GlobalData.weapons.scrap_patches.erase(slot_name)
		_refresh_patch_visuals(slot_name)
	_show_frame(slot_name)
	armor_broken.emit(slot_name)
	_calculate_totals()
	if AudioManager:
		AudioManager.play_armor_break(global_position + Vector3(0, 1.5, 0))

	# Multiple distinct break VFX (Armor shatter debris, fire explosion, EMP electric arc)
	_play_part_break_vfx(slot_name, false, damage_type)

	# Frame Module: Phantom Decoy Emitter
	if is_player and FrameModuleSystem.has_module("phantom_decoy"):
		_trigger_phantom_decoy()


func _apply_dynamo_siphon(dmg: float) -> void:
	var mecha = get_parent()
	if mecha and "energy_system" in mecha and mecha.energy_system:
		var es = mecha.energy_system
		if "energy" in es and "max_energy" in es:
			var gain := dmg * 0.25
			es.energy = minf(es.energy + gain, es.max_energy)


func _trigger_phantom_decoy() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var center := global_position + Vector3(0, 1.2, 0)
	EffectFactory.spawn_smoke_plume(tree, center, 10, 0.4, 0.8, 1.5)
	EffectFactory.spawn_flash(tree, center, Color(0.75, 0.35, 1.0), 1.2, 0.2, 8.0, true, 3.5)
	if AudioManager:
		AudioManager.play_sfx("cockpit_alert", global_position, 0.5)


# Plays dynamic part destruction VFX depending on damage type and layer (armor vs frame):
# - Kinetic/Pierce/Melee -> Armor shattered into flying metal shards & rich sparks
# - Heat/Explosive -> Fiery explosion blast ball + dark billowing smoke
# - Electric/EMP -> Crackling high-voltage electrical arcs and spark bursts
# - Frame Destroyed -> Catastrophic combined blast with shrapnel and heavy smoke
func _play_part_break_vfx(slot_name: String, is_frame: bool, damage_type: String = "") -> void:
	if not get_tree():
		return
	var slot_pos := _get_slot_center(slot_name)
	var norm_dmg := normalize_damage_type(damage_type)
	var color := _armor_color if not is_frame else _frame_color

	if is_frame:
		# Catastrophic structural frame destruction: Big Fireball + flying metal fragments + heavy smoke
		EffectFactory.spawn_fire_burst(get_tree(), slot_pos, 1.2, 0.6, 8.0)
		EffectFactory.spawn_armor_shatter_debris(get_tree(), slot_pos, 14, 0.35, color)
		EffectFactory.spawn_smoke_plume(get_tree(), slot_pos, 8, 0.35, 0.7, 1.2)
		EffectFactory.spawn_burning_ground(get_tree(), slot_pos, 1.4, 2.5)
	else:
		match norm_dmg:
			"heat":
				# Fire explosion blast style
				EffectFactory.spawn_fire_burst(get_tree(), slot_pos, 0.85, 0.45, 6.0)
				EffectFactory.spawn_smoke_plume(get_tree(), slot_pos, 5, 0.25, 0.5, 0.8)
				EffectFactory.spawn_armor_shatter_debris(get_tree(), slot_pos, 6, 0.2, Color(1.0, 0.5, 0.2))
			"blunt":
				# Heavy impact smash: heavy chunks flying + expanding shockwave
				EffectFactory.spawn_armor_shatter_debris(get_tree(), slot_pos, 12, 0.3, color)
				EffectFactory.spawn_expanding_ring(get_tree(), slot_pos, Color(1.0, 0.8, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(3.0, 0.5, 3.0), 0.25, 3.0)
				EffectFactory.spawn_smoke_plume(get_tree(), slot_pos, 4, 0.2, 0.4, 0.6)
			"emp":
				# Electric arc overload burst
				EffectFactory.spawn_electrical_arc_burst(get_tree(), slot_pos, 10, 0.9, 0.4)
				EffectFactory.spawn_armor_shatter_debris(get_tree(), slot_pos, 8, 0.22, color)
			_: # "pierce" / kinetic / generic
				# Armor shatter debris: multiple flying angular metal plates & sparks
				EffectFactory.spawn_armor_shatter_debris(get_tree(), slot_pos, 12, 0.28, color)
				EffectFactory.spawn_smoke_plume(get_tree(), slot_pos, 4, 0.2, 0.4, 0.6)
				if randf() < 0.4:
					EffectFactory.spawn_fire_burst(get_tree(), slot_pos, 0.5, 0.3, 3.5)

	# Attach continuous smoke & ember emitter to the broken section
	var section := _get_section_node(slot_name)
	if section:
		EffectFactory.spawn_damaged_smoke_emitter(section, Vector3.ZERO)


# After a scrap patch shatters, refresh the mech's visuals so the crude patch
# primitives disappear (the slot reverts to its inner frame / armor state).
# refresh_scrap_patches() rebuilds every patched slot from the stash, so with
# the slot erased above it removes the container and drops the patch meshes.
func _refresh_patch_visuals(_slot_name: String) -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	var pmm = mecha.get_node_or_null("CatalogBody")
	if pmm and pmm.has_method("refresh_scrap_patches"):
		pmm.refresh_scrap_patches()
	if pmm and pmm.has_method("refresh_frame_bindings"):
		pmm.refresh_frame_bindings()


func _on_frame_destroyed(slot_name: String, damage_type: String = "") -> void:
	parts[slot_name]["destroyed"] = true
	parts[slot_name]["frame_hp"] = 0.0
	_hide_part(slot_name)
	if is_player:
		_spawn_scrap_wreckage(slot_name)
		_spawn_part_scrap_pickup(slot_name)
		# The arm frame holding the weapon broke → the weapon on that hand is
		# dropped as a recoverable pickup (the weapon itself is NOT destroyed).
		if slot_name == "arm_left":
			_drop_hand_weapon_pickup("left", slot_name)
		elif slot_name == "arm_right":
			_drop_hand_weapon_pickup("right", slot_name)
	part_destroyed.emit(slot_name)
	_calculate_totals()

	# Dynamic Part Break VFX for Frame Destruction
	_play_part_break_vfx(slot_name, true, damage_type)

	# Any destroyed frame can kill the status light: the head (light is on the
	# head) or the BODY (the engine core is gone — no power for any light).
	if slot_name == "body":
		_update_pilot_light()

	if total_frame_hp <= 0.0 or slot_name == "body":
		if not is_destroyed:
			_on_mecha_destroyed()


# How long the core-breach warning lasts before the machine detonates (safety
# window so the pilot can eject / the player can see the mech is going down).
const CORE_BREACH_DELAY := 1.8
# The breach window of the current death: the player's comes from its generator,
# everything else uses CORE_BREACH_DELAY. Set when the breach starts.
var _breach_window: float = CORE_BREACH_DELAY

# How long the destroyed mech's NODE stays alive after death: the warning
# window + the explosion + a short breather. The dummy scripts (enemy/ally)
# free themselves after this long so the downed machine is seen collapsing,
# flashing, and blowing up instead of vanishing early.
const DESTROYED_NODE_LIFETIME := CORE_BREACH_DELAY + 1.0


## True when the mech this node belongs to is an enemy, ally, or friendly squad mech
## rather than the player's. These all share mecha_base.tscn and its health script.
func _is_non_player_mech() -> bool:
	var owner_mecha := get_parent()
	if owner_mecha == null:
		return false
	return owner_mecha.is_in_group("enemy") or owner_mecha.is_in_group("ally") or owner_mecha.is_in_group("friendly")


func _on_mecha_destroyed() -> void:
	# Team tags can be added after this node enters the tree (war pilot agent tags
	# after add_child), so the player flag is settled again here, before any death path.
	if is_player and _is_non_player_mech():
		is_player = false
	is_destroyed = true
	mecha_destroyed.emit()
	var mecha := get_parent()
	if mecha:
		var anim = mecha.get_node_or_null("MechaAnimation")
		if anim and anim.get("action_animator") != null:
			anim.action_animator.play_die()
	# SAFETY SEQUENCE: the mech goes down and flashes a warning for ~1.8s
	# before the actual detonation — never an instant explosion. This gives the
	# pilot the standard eject window (and makes the destruction readable).
	_start_core_breach_sequence()

	# Handle player death: the pilot ejects and the destroyed machine is removed
	# from the convoy roster. Losing your mech is not automatically a game over —
	# the pilots retreat from the field. If squadmates still hold the convoy, the
	# run continues pilot-only (no mech) until a recovery event grants a new one.
	# A parked reserve mech means the player just falls back to that machine.
	# The 2s delay below (combat end) overlaps the core-breach window, so the
	# eject happens while the warning still plays and the explosion lands with
	# the retreat.
	if is_player:
		if GameManager.is_escaping:
			return
		# The pilot ejects from the destroyed machine and takes eject damage —
		# the pilot's own HP drops (separate from the mech's). Wounded pilots
		# heal with items bought at city nodes / rest before the next sortie.
		PilotSystem.on_mecha_destroyed()
		# PERMANENT DEATH: if the eject drops the pilot's HP to 0 (they were
		# already badly hurt, e.g. shot earlier in the battle) the pilot is dead
		# for good — same rule as being shot on foot. The run ends right here.
		if PilotSystem.is_dead():
			GlobalData.board.run_notice = "Your pilot was killed when the mech went down. The run ends here."
			EventBus.combat_ended.emit(false)
			return
		await get_tree().create_timer(2.0).timeout
		if GameManager.is_escaping:
			return
		EventBus.combat_ended.emit(false)
		HangarManager.remove_mech(GlobalData.hangar.active_hangar_mech_id)
		GlobalData.narrative.mech_less = GlobalData.hangar.hangar_mechs.is_empty()
		# Place wreckage tile at the combat position for the Siphon Protocol.
		if GlobalData.narrative.mech_less and not GameManager.is_escaping:
			GlobalData.fuel.wreckage_tile_pos = GlobalData.board.current_tile
			GlobalData.fuel.wreckage_fuel_remaining = 80.0
			GlobalData.fuel.siphoned_fuel = 0.0
		if HangarManager.can_mechless_retreat():
			GlobalData.board.run_notice = "Your mech is destroyed! The pilot siphons fuel from the wreckage to reboot. Walk to the wreckage tile (burnt orange) to siphon."
		elif GlobalData.narrative.mech_less:
			GlobalData.board.run_notice = "Your mech has been destroyed and no reserves remain."
		else:
			GlobalData.board.run_notice = "Your mech was destroyed, but a reserve machine is still parked in the convoy."


# --- Core-breach death sequence (fall -> warning -> detonate) -------------

func _start_core_breach_sequence() -> void:
	_collapse_mech()
	_play_core_breach_warning()
	_spawn_breach_glow()
	_breach_window = PowerCoreSystem.breach_delay() if is_player else CORE_BREACH_DELAY
	# The countdown banner is for the player's own mech only. Another mech blowing up
	# is not the player's problem, so it gets no popup.
	if is_player:
		_spawn_breach_countdown()
	var elapsed := 0.0
	var flash_on := false
	while elapsed < _breach_window:
		await get_tree().create_timer(0.15).timeout
		if not is_instance_valid(self):
			return
		elapsed += 0.15
		flash_on = not flash_on
		_core_breach_flash(flash_on)
		_update_breach_glow(elapsed / _breach_window, flash_on)
		_update_breach_countdown(elapsed)
	if not is_instance_valid(self):
		return
	_core_breach_flash(false)
	_hide_breach_countdown()
	_detonate_mech()


func _get_all_meshes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node == null:
		return result
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_get_all_meshes(child))
	return result


# The mech goes limp: spawns a TRUE physics ragdoll (RigidBody + PinJoint)
# via MechaRagdoll (no plugin). Falls naturally and flops on the ground.
# Falls back to the legacy tween collapse if ragdoll spawn fails (e.g. headless).
func _collapse_mech() -> void:
	var mecha = get_parent()
	if mecha == null or not is_instance_valid(mecha):
		return
	if mecha is CharacterBody3D:
		mecha.velocity = Vector3.ZERO
		mecha.set_physics_process(false)
	for child in mecha.get_children():
		if child.has_method("set_core_breach"):
			child.set_core_breach(true)
	
	# Trigger pilot ejection
	if is_player:
		var eject = mecha.get_node_or_null("MechaEject")
		if eject and eject.has_method("initiate_eject"):
			eject.initiate_eject()
	elif mecha.has_method("_eject_pilot"):
		mecha.call("_eject_pilot")

	# --- True ragdoll (RigidBody + PinJoint) — no plugin, Godot 4.6.2 built-in ---
	var ragdoll_ok := false
	if mecha is CharacterBody3D:
		var RagdollScript = load("res://scripts/mecha/mecha_ragdoll.gd")
		if RagdollScript != null:
			var result: Dictionary = RagdollScript.spawn_ragdoll(mecha as CharacterBody3D)
			ragdoll_ok = result.has("bodies") and result["bodies"] is Array and not (result["bodies"] as Array).is_empty()

	if ragdoll_ok:
		return

	# Fallback: legacy fake fall (tween the whole CharacterBody)
	var tween = mecha.create_tween().set_parallel(true)
	tween.tween_property(mecha, "rotation:x", deg_to_rad(-82.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(mecha, "position:y", 0.40, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# The heat-glow core light: a small orange OmniLight on the body that swells and
# brightens over the warning window like the reactor heating up to blow.
func _spawn_breach_glow() -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	_breach_glow = OmniLight3D.new()
	_breach_glow.name = "BreachGlow"
	_breach_glow.light_color = Color(1.0, 0.45, 0.15)
	_breach_glow.light_energy = 2.0
	_breach_glow.omni_range = 3.5
	_breach_glow.shadow_enabled = false
	_breach_glow.position = Vector3(0, 1.3, 0)  # body core
	mecha.add_child(_breach_glow)


# Ramps the breach glow toward white-hot as the countdown nears its end; the
# existing red/white emissive flash adds an extra pulse so the heat visibly
# throbs out of the machine.
func _update_breach_glow(progress: float, flash_on: bool) -> void:
	if _breach_glow == null or not is_instance_valid(_breach_glow):
		return
	_breach_glow.light_energy = lerpf(2.0, 10.0, progress) + (2.5 if flash_on else 0.0)
	_breach_glow.omni_range = lerpf(4.0, 12.0, progress)
	_breach_glow.light_color = Color(1.0, 0.45, 0.15).lerp(Color(1.0, 0.95, 0.8), progress)


# Alternating red/white emissive flash across ALL meshes in the machine during the
# warning window — unmistakable from across the battlefield.
func _core_breach_flash(on: bool) -> void:
	var mecha = get_parent()
	if mecha == null or not is_instance_valid(mecha):
		return
	var color := Color(1.0, 0.25, 0.05) if on else Color(1.0, 0.95, 0.8)
	var all_meshes := _get_all_meshes(mecha)
	for mesh_inst in all_meshes:
		if not is_instance_valid(mesh_inst):
			continue
		if mesh_inst.material_override == null:
			var default_mat := StandardMaterial3D.new()
			default_mat.albedo_color = Color(0.65, 0.65, 0.65)
			mesh_inst.material_override = default_mat
		if mesh_inst.material_override is StandardMaterial3D:
			mesh_inst.material_override.emission_enabled = on
			mesh_inst.material_override.emission = color
			mesh_inst.material_override.emission_energy_multiplier = 4.5 if on else 0.0

	if on and get_tree():
		var spark_pos := global_position + Vector3(randf_range(-0.8, 0.8), randf_range(0.5, 1.8), randf_range(-0.8, 0.8))
		EffectFactory.spawn_box_spark(get_tree(), spark_pos, Vector3(0.08, 0.08, 0.2), Color(1.0, 0.8, 0.2), 0.18, 5.0)


# Converts all mech body meshes to charred, smoking blackened wreckage.
func _apply_scorched_wreck() -> void:
	var mecha = get_parent()
	if mecha == null or not is_instance_valid(mecha):
		return
	# If a true ragdoll was spawned, scorch its RigidBody meshes instead of the hidden original
	if mecha.has_meta("ragdoll_bodies"):
		var RagdollScript2 = load("res://scripts/mecha/mecha_ragdoll.gd")
		if RagdollScript2 != null and RagdollScript2.has_method("scorch_ragdolls"):
			RagdollScript2.scorch_ragdolls(mecha)
			return
	var all_meshes := _get_all_meshes(mecha)
	for mesh_inst in all_meshes:
		if not is_instance_valid(mesh_inst):
			continue
		mesh_inst.visible = true
		var scorch_mat := StandardMaterial3D.new()
		scorch_mat.albedo_color = Color(0.06, 0.06, 0.06) # Charred black metal
		scorch_mat.metallic = 0.05
		scorch_mat.roughness = 0.95
		scorch_mat.emission_enabled = true
		scorch_mat.emission = Color(0.95, 0.25, 0.05) # Glowing ember cracks
		scorch_mat.emission_energy_multiplier = 1.0
		mesh_inst.material_override = scorch_mat
		
		if get_tree():
			var cool_tween := mesh_inst.create_tween()
			cool_tween.tween_property(scorch_mat, "emission_energy_multiplier", 0.0, 2.5)


# Warning klaxon for the breach window: the rising attack-alert tone plus the
# descending retreat klaxon layered — reads as "about to blow" without adding
# a brand-new sound asset.
func _play_core_breach_warning() -> void:
	if AudioManager:
		AudioManager.play_enemy_warning(global_position + Vector3(0, 2.0, 0))
		AudioManager.play_sfx("enemy_retreat", global_position + Vector3(0, 2.0, 0), -1.0)


# --- Core-breach countdown label (screen-space) ----------------------------
# A big red "CORE BREACH" banner with a ticking countdown pinned to the center
# of the screen so the player can't miss that the machine is about to blow.
# The label pulses in and out to match the emissive flash rhythm.
var _breach_countdown_layer: CanvasLayer = null
var _breach_countdown_label: Label = null
var _breach_countdown_tween: Tween = null


func _spawn_breach_countdown() -> void:
	var mecha = get_parent()
	if mecha == null or not is_instance_valid(mecha):
		return
	_breach_countdown_layer = CanvasLayer.new()
	_breach_countdown_layer.name = "BreachCountdown"
	_breach_countdown_layer.layer = 10  # above combat HUD (layer 5)
	mecha.add_child(_breach_countdown_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breach_countdown_layer.add_child(root)

	_breach_countdown_label = Label.new()
	_breach_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_breach_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_breach_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_breach_countdown_label.offset_left = -220
	_breach_countdown_label.offset_right = 220
	_breach_countdown_label.offset_top = -40
	_breach_countdown_label.offset_bottom = 40
	_breach_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.85, 0.08, 0.05, 0.88)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_breach_countdown_label.add_theme_stylebox_override("normal", style)
	_breach_countdown_label.add_theme_font_size_override("font_size", 32)
	_breach_countdown_label.add_theme_color_override("font_color", Color.WHITE)
	_breach_countdown_label.text = "CORE BREACH %.1fs" % _breach_window
	root.add_child(_breach_countdown_label)

	# Pulse the alpha so the banner throbs like the emissive flash.
	_breach_countdown_tween = create_tween().set_loops()
	_breach_countdown_tween.tween_property(_breach_countdown_label, "modulate:a", 0.4, 0.3)
	_breach_countdown_tween.tween_property(_breach_countdown_label, "modulate:a", 1.0, 0.3)


func _update_breach_countdown(elapsed: float) -> void:
	if _breach_countdown_label == null or not is_instance_valid(_breach_countdown_label):
		return
	var remaining := maxf(_breach_window - elapsed, 0.0)
	_breach_countdown_label.text = "CORE BREACH %.1fs" % remaining
	# Urgency ramp: the background shifts from red toward white-hot near the
	# end, matching the breach glow's colour ramp.
	var progress := clampf(elapsed / _breach_window, 0.0, 1.0)
	var bg := Color(0.85, 0.08, 0.05, 0.88).lerp(Color(1.0, 0.75, 0.6, 0.95), progress)
	var style: StyleBoxFlat = _breach_countdown_label.get_theme_stylebox("normal") as StyleBoxFlat
	if style:
		style.bg_color = bg


func _hide_breach_countdown() -> void:
	if _breach_countdown_tween and _breach_countdown_tween.is_valid():
		_breach_countdown_tween.kill()
		_breach_countdown_tween = null
	if _breach_countdown_layer != null and is_instance_valid(_breach_countdown_layer):
		_breach_countdown_layer.queue_free()
		_breach_countdown_layer = null
		_breach_countdown_label = null


# The actual detonation (delayed by the core-breach window): explosion effect +
# sound, a white-hot light flash, then transforms into charred black wreckage.
func _detonate_mech() -> void:
	if not is_instance_valid(self):
		return
	var blast_pos := global_position + Vector3(0, 1.5, 0)
	EffectManager.spawn_explosion(blast_pos, 16.0)
	if get_tree():
		EffectFactory.spawn_fire_burst(get_tree(), blast_pos, 4.5, 0.85, 14.0)
		EffectFactory.spawn_smoke_plume(get_tree(), blast_pos, 24, 0.6, 1.6, 3.2)
		EffectFactory.spawn_burning_ground(get_tree(), blast_pos, 4.0, 5.0)
		EffectFactory.spawn_expanding_ring(get_tree(), blast_pos + Vector3(0, 0.2, 0), Color(1.0, 0.6, 0.1), Vector3(1, 1, 1), Vector3(12, 1, 12), 0.45, 4.0)
	
	if AudioManager:
		AudioManager.play_explosion(blast_pos)

	var mecha := get_parent()
	var is_enemy := mecha.is_in_group("enemy") if mecha else true
	EffectManager.apply_area_explosion_damage(blast_pos, 80.0, 12.0, is_enemy, "explosive", mecha)

	# Blast the ragdoll pieces outward so the wreck scatters on detonation
	if mecha != null and mecha.has_meta("ragdoll_bodies"):
		var RagdollScript3 = load("res://scripts/mecha/mecha_ragdoll.gd")
		if RagdollScript3 != null and RagdollScript3.has_method("apply_blast_to_ragdoll"):
			RagdollScript3.apply_blast_to_ragdoll(mecha, blast_pos, 22.0)
	
	# Detonation flash: the breach glow slams white-hot and wide for a beat, then
	# dies with the blast.
	if _breach_glow != null and is_instance_valid(_breach_glow):
		_breach_glow.light_energy = 18.0
		_breach_glow.omni_range = 16.0
		_breach_glow.light_color = Color.WHITE
		var glow := _breach_glow
		var glow_tween := glow.create_tween()
		glow_tween.tween_interval(0.35)
		glow_tween.tween_callback(glow.queue_free)
	
	# Convert model into scorched charred black wreck with smoldering embers!
	_apply_scorched_wreck()


func _get_section_node(slot_name: String) -> Node3D:
	var mecha = get_parent()
	if mecha == null:
		return null
	var node_name: String = GlobalData.SLOT_TO_NODE.get(slot_name, "")
	if node_name == "":
		return null
	return mecha.get_node_or_null(node_name)


func _get_visual_container(slot_name: String, container_name: String) -> Node3D:
	var section = _get_section_node(slot_name)
	if section == null:
		return null
	return section.get_node_or_null(container_name)


func _apply_color_to_container(container: Node3D, color: Color) -> void:
	if container == null:
		return
	for child in container.get_children():
		if child is MeshInstance3D:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.metallic = 0.6
			mat.roughness = 0.4
			child.material_override = mat


func _update_part_visual(slot_name: String) -> void:
	var mesh = parts[slot_name]["mesh"]
	var part = parts[slot_name]

	if part["armor_broken"]:
		var frame_ratio = part["frame_hp"] / maxf(part["max_frame"], 0.001)
		var color = _frame_color.lerp(_damage_color, 1.0 - frame_ratio)
		_apply_color_to_container(_get_visual_container(slot_name, "FrameMesh"), color)
		if mesh and mesh.material_override:
			mesh.material_override.albedo_color = color
	else:
		var armor_ratio = part["armor_hp"] / maxf(part["max_armor"], 0.001)
		var color = _armor_color.lerp(_damage_color, 1.0 - armor_ratio)
		_apply_color_to_container(_get_visual_container(slot_name, "ArmorMesh"), color)
		if mesh and mesh.material_override:
			mesh.material_override.albedo_color = color


func _show_frame(slot_name: String) -> void:
	var armor_container = _get_visual_container(slot_name, "ArmorMesh")
	if armor_container:
		armor_container.visible = false
	var frame_container = _get_visual_container(slot_name, "FrameMesh")
	if frame_container:
		frame_container.visible = true
	var mesh = parts[slot_name]["mesh"]
	if mesh and mesh.material_override:
		mesh.material_override.albedo_color = _frame_color


func _hide_part(slot_name: String) -> void:
	var armor_container = _get_visual_container(slot_name, "ArmorMesh")
	if armor_container:
		armor_container.visible = false
	var frame_container = _get_visual_container(slot_name, "FrameMesh")
	if frame_container:
		frame_container.visible = false
	var mesh = parts[slot_name]["mesh"]
	if mesh:
		mesh.visible = false


func _spawn_scrap_wreckage(slot_name: String) -> void:
	var section = _get_section_node(slot_name)
	if section == null:
		return
	var world = get_tree().current_scene
	if world == null:
		return

	var scrap := RigidBody3D.new()
	_scrap_seq += 1
	scrap.name = "Scrap_%s_%d" % [slot_name, _scrap_seq]
	scrap.position = section.global_position + Vector3(0, 0.5, 0)
	scrap.add_to_group("scrap")
	scrap.collision_layer = 8
	scrap.collision_mask = 1

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = _get_scrap_size(slot_name)
	mesh_inst.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.33, 0.3)
	mat.metallic = 0.7
	mat.roughness = 0.6
	mesh_inst.material_override = mat
	scrap.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	col.shape = shape
	scrap.add_child(col)

	world.add_child(scrap)
	scrap.apply_central_impulse(Vector3(randf_range(-3, 3), randf_range(4, 8), randf_range(-3, 3)))
	scrap.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))


func _get_scrap_size(slot_name: String) -> Vector3:
	return GlobalData.SLOT_SCRAP_SIZE.get(slot_name, Vector3(0.5, 0.5, 0.5))


# The destroyed player part leaves a collectible scrap-material pickup so the
# wreckage actually becomes crafting material (matches the visual debris above).
func _spawn_part_scrap_pickup(slot_name: String) -> void:
	var scrap_amount := 3
	match slot_name:
		"body":
			scrap_amount = 5
		"arm_left", "arm_right":
			scrap_amount = 3
		"leg":
			scrap_amount = 4
	var section = _get_section_node(slot_name)
	if section == null:
		return
	var loot = get_node_or_null("/root/GameWorld/LootSystem")
	if loot == null or not loot.has_method("spawn_scrap_pickup"):
		return
	loot.spawn_scrap_pickup(section.global_position + Vector3(0, 0.5, 0), scrap_amount)


# The arm frame holding the weapon broke → drop the weapon on that hand as a
# recoverable pickup. The weapon itself is NOT destroyed, only the frame was.
func _drop_hand_weapon_pickup(hand: String, arm_slot: String) -> void:
	var mecha = get_parent()
	if mecha == null:
		return
	var wm = mecha.get_node_or_null("WeaponManager")
	if wm == null or not wm.has_method("drop_weapon_from_destroyed_arm"):
		return
	var weapon: WeaponPart = wm.drop_weapon_from_destroyed_arm(hand)
	if weapon == null:
		return

	var section = _get_section_node(arm_slot)
	var drop_pos: Vector3 = global_position + Vector3(0, 1.0, 0)
	if section:
		drop_pos = section.global_position + Vector3(0, 0.5, 0)
	_spawn_weapon_pickup(drop_pos, weapon)


# Pressing X while selecting a weapon drops it as a recoverable pickup.
func _on_weapon_dropped(hand: String, weapon: WeaponPart) -> void:
	if weapon == null:
		return
	var drop_pos: Vector3 = global_position + Vector3(0, 1.0, 0)
	var section = _get_section_node("arm_left" if hand == "left" else "arm_right")
	if section:
		drop_pos = section.global_position + Vector3(0, 0.5, 0)
	_spawn_weapon_pickup(drop_pos, weapon)


func _spawn_weapon_pickup(drop_pos: Vector3, weapon: WeaponPart) -> void:
	var world = get_tree().current_scene
	if world == null:
		return

	var pickup := Area3D.new()
	pickup.collision_layer = 0
	pickup.collision_mask = 1
	pickup.set_script(load("res://scripts/mecha/weapon_pickup.gd"))
	pickup.weapon_resource = weapon
	world.add_child(pickup)
	pickup.global_position = drop_pos

	# Keep the same pickup shape as the stock pickups in game_world.tscn.
	# The weapon model visual is created automatically by weapon_pickup._create_visual().
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.5, 1.3)
	collision.shape = shape
	pickup.add_child(collision)


func _on_damage_received(_slot: String, _amount: float, _type: String) -> void:
	pass


# A friendly unit is the player mech or a fielded ally (group "ally"). An
# explicit set_friendly_light() override wins over the group check (allies set
# it because their group join happens after this system's _ready).
func _is_friendly() -> bool:
	if _friendly_light_override >= 0:
		return _friendly_light_override == 1
	if is_player:
		return true
	var parent = get_parent()
	return parent != null and parent.is_in_group("ally")


func get_health_percent() -> float:
	var max_total = max_total_armor + max_total_frame
	if max_total <= 0.0:
		return 0.0
	return (total_armor_hp + total_frame_hp) / max_total


func get_armor_percent() -> float:
	if max_total_armor <= 0.0:
		return 0.0
	return total_armor_hp / max_total_armor


func get_frame_percent() -> float:
	if max_total_frame <= 0.0:
		return 0.0
	return total_frame_hp / max_total_frame


func is_part_destroyed(slot_name: String) -> bool:
	return parts.get(slot_name, {}).get("destroyed", false)


# ---------------------------------------------------------------------------
# PILOT LIGHT + SPARKS
# ---------------------------------------------------------------------------

# Sets whether a pilot is on board. False turns the head light off and stops
# the damage sparks (an empty mech isn't being run by anyone).
func set_piloted(value: bool) -> void:
	_piloted = value
	_update_pilot_light()


# Overrides the head-light color (blue = friendly, red = hostile). Allies call
# this from their own _ready() because their health system initializes before
# they join the "ally" group, which would otherwise misread them as hostiles.
func set_friendly_light(friendly: bool) -> void:
	_friendly_light_override = 1 if friendly else 0
	if _pilot_light:
		_pilot_light.light_color = Color(0.3, 0.6, 1.0) if friendly else Color(1.0, 0.25, 0.2)


func _on_mecha_occupancy_changed(occupied: bool) -> void:
	set_piloted(occupied)


func _setup_pilot_light() -> void:
	var mecha := get_parent()
	if mecha == null:
		return
	_pilot_light = OmniLight3D.new()
	_pilot_light.name = "PilotLight"
	_pilot_light.light_color = Color(0.3, 0.6, 1.0) if _is_friendly() else Color(1.0, 0.25, 0.2)
	_pilot_light.light_energy = 2.5
	_pilot_light.omni_range = 4.0
	var head := mecha.get_node_or_null("Head")
	if head != null:
		_pilot_light.position = Vector3(0, 0.15, 0)
		head.add_child(_pilot_light)
	else:
		_pilot_light.position = Vector3(0, 2.4, 0)
		add_child(_pilot_light)
	_update_pilot_light()


func _update_pilot_light() -> void:
	if _pilot_light == null:
		return
	# The head light dies with the machine: no pilot, wrecked mech, lost head,
	# OR a destroyed BODY — the torso carries the engine core, so when it is
	# gone there is no power left for any light.
	_pilot_light.visible = _piloted and not is_destroyed \
		and not is_part_destroyed("body")


# Damaged parts throw electrical sparks at their joints — but only while a
# pilot is running the machine.
func _process(delta: float) -> void:
	# No pilot, a wrecked mech, OR a destroyed BODY: the torso holds the engine
	# core, so when it is gone nothing on the mech is powered — no electrical
	# sparks anywhere, even from other destroyed limbs.
	if not _piloted or is_destroyed or is_part_destroyed("body"):
		return
	_spark_timer -= delta
	if _spark_timer > 0.0:
		return
	_spark_timer = 0.35
	for slot in parts:
		if parts[slot].get("destroyed", false):
			_spawn_part_spark(slot)


# A brief electric-arc flash at a destroyed part's joint (shoulder for arms,
# hip for legs, head position for a lost head).
func _spawn_part_spark(slot: String) -> void:
	var section := _get_section_node(slot)
	if section == null:
		return
	var world = get_tree().current_scene
	if world == null:
		return
	var spark_pos := section.global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.1, 0.4), randf_range(-0.2, 0.2))
	EffectManager.spawn_hit_spark(spark_pos, Vector3.UP, "kinetic", Vector3.ZERO, 1.2)


func is_armor_broken(slot_name: String) -> bool:
	return parts.get(slot_name, {}).get("armor_broken", false)
