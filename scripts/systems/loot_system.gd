extends Node3D

var loot_items: Array = []
var pickup_radius: float = 3.5

func _ready() -> void:
	add_to_group("loot_system")


func spawn_loot(position: Vector3, loot_table: Array) -> void:
	for item in loot_table:
		if randf() < item.get("drop_chance", 0.5):
			_create_loot_pickup(position + Vector3(randf_range(-2, 2), 0.5, randf_range(-2, 2)), item)


func _create_loot_pickup(pos: Vector3, loot_data: Dictionary) -> void:
	# Weapon drops use the same interactable pickup as stock pickups so the player
	# can decide (press F) whether to take the weapon or just its ammo.
	if loot_data.get("type", "ammo") == "weapon" and loot_data.get("weapon") is WeaponPart:
		_create_weapon_pickup(pos, loot_data["weapon"])
		return

	var pickup = Area3D.new()
	pickup.collision_layer = 1
	pickup.collision_mask = 1

	var collision = CollisionShape3D.new()
	var shape = SphereShape3D.new()
	shape.radius = pickup_radius
	collision.shape = shape
	pickup.add_child(collision)

	var mesh = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.55, 0.55, 0.55)
	mesh.mesh = box
	mesh.position.y = 0.6
	pickup.add_child(mesh)

	# Vertical beacon light / pillar
	var beacon = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.08
	cyl.height = 3.5
	beacon.mesh = cyl
	beacon.position.y = 2.0
	pickup.add_child(beacon)

	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.emission_enabled = true
	var beacon_mat = StandardMaterial3D.new()
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	match loot_data.get("type", "ammo"):
		"weapon":
			material.albedo_color = Color(0.9, 0.7, 0.1)
			material.emission = Color(0.9, 0.7, 0.1)
			material.emission_energy_multiplier = 1.5
			beacon_mat.albedo_color = Color(0.9, 0.7, 0.1, 0.35)
		"ammo":
			material.albedo_color = Color(0.2, 0.85, 0.2)
			material.emission = Color(0.2, 0.85, 0.2)
			material.emission_energy_multiplier = 1.5
			beacon_mat.albedo_color = Color(0.2, 0.85, 0.2, 0.35)
		"repair":
			material.albedo_color = Color(0.2, 0.3, 0.95)
			material.emission = Color(0.2, 0.3, 0.95)
			material.emission_energy_multiplier = 1.5
			beacon_mat.albedo_color = Color(0.2, 0.3, 0.95, 0.35)
		"scrap":
			material.albedo_color = Color(0.85, 0.65, 0.25)
			material.emission = Color(0.85, 0.65, 0.25)
			material.emission_energy_multiplier = 1.2
			box.size = Vector3(0.45, 0.45, 0.45)
			beacon_mat.albedo_color = Color(0.85, 0.65, 0.25, 0.3)
		"armor":
			material.albedo_color = Color(0.85, 0.35, 0.85)
			material.emission = Color(0.85, 0.35, 0.85)
			material.emission_energy_multiplier = 1.5
			beacon_mat.albedo_color = Color(0.85, 0.35, 0.85, 0.35)
		"fuel":
			material.albedo_color = Color(0.1, 0.85, 1.0)
			material.emission = Color(0.1, 0.85, 1.0)
			material.emission_energy_multiplier = 2.5
			box.size = Vector3(0.5, 0.65, 0.5)
			beacon_mat.albedo_color = Color(0.1, 0.85, 1.0, 0.45)
		"module":
			# High-tier Inner Frame module / Relic (Luminescent Cyber Violet / Gold)
			material.albedo_color = Color(0.85, 0.25, 0.95)
			material.emission = Color(0.85, 0.25, 0.95)
			material.emission_energy_multiplier = 3.5
			box.size = Vector3(0.5, 0.5, 0.5)
			beacon_mat.albedo_color = Color(0.85, 0.25, 0.95, 0.6)

	mesh.set_surface_override_material(0, material)
	beacon.set_surface_override_material(0, beacon_mat)

	# Floating bob tween
	var tw = pickup.create_tween().set_loops()
	tw.tween_property(mesh, "position:y", 0.9, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(mesh, "position:y", 0.5, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	pickup.set_meta("loot_data", loot_data)
	pickup.add_to_group("loot_pickup")
	pickup.body_entered.connect(_on_pickup_body_entered.bind(pickup))
	get_parent().add_child(pickup)
	pickup.global_position = pos


func _create_weapon_pickup(pos: Vector3, weapon: WeaponPart) -> void:
	var pickup := Area3D.new()
	pickup.collision_layer = 0
	pickup.collision_mask = 1
	pickup.set_script(load("res://scripts/mecha/weapon_pickup.gd"))
	pickup.weapon_resource = weapon
	get_parent().add_child(pickup)
	pickup.global_position = pos

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.5, 1.3)
	collision.shape = shape
	pickup.add_child(collision)


func _on_pickup_body_entered(body: Node3D, pickup: Area3D) -> void:
	if not is_instance_valid(pickup) or pickup.is_queued_for_deletion():
		return
	if pickup.get_meta("is_collected", false) == true:
		return
	if not body.is_in_group("mecha") and not body.is_in_group("pilot"):
		return
	pickup.set_meta("is_collected", true)
	pickup.set_deferred("monitoring", false)
	var loot_data = pickup.get_meta("loot_data", {})
	match loot_data.get("type", "ammo"):
		"weapon":
			var weapon: WeaponPart = loot_data.get("weapon")
			if weapon:
				var wm = body.get_node_or_null("WeaponManager")
				if wm:
					var looted := weapon.duplicate(true) as WeaponPart
					if not weapon.resource_path.is_empty():
						looted.source_path = weapon.resource_path # a duplicate loses its path
					wm.add_weapon(looted)
		"ammo":
			var amount: int = loot_data.get("amount", 10)
			if body.is_in_group("mecha"):
				var wm = body.get_node_or_null("WeaponManager")
				if wm:
					wm.add_ammo(amount)
			elif body.is_in_group("pilot"):
				# Pilots run human-scale ammo — grant what their current weapon
				# chambers, never mech-scale rounds.
				var ptype := "sidearm"
				if body.has_method("get_current_weapon_ammo_type"):
					ptype = str(body.get_current_weapon_ammo_type())
				if ptype == "none" or ptype == "":
					ptype = "sidearm"
				PilotSystem.add_ammo(ptype, amount)
		"repair":
			var slot: String = loot_data.get("slot", "")
			if slot:
				# Armor damage key is the bare slot name ("body"); frame damage
				# uses the "_frame" suffix. (Do NOT use slot + "_armor".)
				GlobalData.weapons.part_damage.erase(slot)
				GlobalData.weapons.part_damage.erase(slot + "_frame")
				GlobalData.weapons.part_hit_meta.erase(slot)
				EventBus.weight_changed.emit(0.0)
			if body.is_in_group("pilot"):
				PilotSystem.heal(30)
		"scrap":
			GlobalData.currency.gain_scrap(loot_data.get("amount", 1))
		"armor":
			# Salvaged plate from a destroyed enemy: grants a real armor instance
			# (slot picked at drop time) into the convoy's armor inventory.
			var inst: Dictionary = loot_data.get("instance", {})
			if not inst.is_empty() and ArmorSystem.get_armor_instance(str(inst.get("uid", ""))).is_empty():
				GlobalData.weapons.armor_inventory.append(inst)
				GlobalData.board.run_notice = "Salvaged armor: %s" % str(inst.get("name", "plate"))
		"fuel":
			var item_id: String = str(loot_data.get("id", "fuel_canister"))
			var amount: int = int(loot_data.get("amount", 1))
			GlobalData.add_fuel_item(item_id, amount)
			var item_name: String = str(loot_data.get("name", "Fuel Canister"))
			GlobalData.board.run_notice = "Collected %s x%d (Use in Inventory to refuel Convoy)" % [item_name, amount]
		"module":
			var mod_id: String = CampaignResearch.loot_module_id(str(loot_data.get("module_id", "")))
			if mod_id != "":
				GlobalData.weapons.module_inventory.append(mod_id)
				var mod_info = FrameModuleSystem.get_module(mod_id)
				var mod_name: String = str(mod_info.get("name", mod_id))
				GlobalData.board.run_notice = "Acquired Inner Frame Module: %s!" % mod_name
			else:
				GlobalData.board.run_notice = "A genuine module with no blueprint is useless to you."
				if AudioManager:
					AudioManager.play_sfx("pickup_ammo", global_position, 1.3)
	pickup.queue_free()


## Automatically called on mission victory: scans all remaining ground pickups for tagged items
## and deposits them into the permanent convoy stash/inventory.
func collect_convoy_tagged_loot() -> Array:
	var salvaged_weapons: Array = []
	for node in get_tree().get_nodes_in_group("weapon_pickup"):
		if node and is_instance_valid(node):
			var tagged: bool = node.get("is_tagged_for_convoy") == true or node.get_meta("tagged_for_convoy", false) == true
			if tagged and node.weapon_resource:
				LoadoutSystem.register_weapon(node.weapon_resource.resource_path, node.weapon_resource.weapon_name)
				salvaged_weapons.append(node.weapon_resource.weapon_name)
				node.queue_free()

	# Auto-sweep all remaining uncollected ground loot pickups (fuel, scrap, armor) into convoy stash
	for node in get_tree().get_nodes_in_group("loot_pickup"):
		if node and is_instance_valid(node) and node is Area3D:
			var loot_data: Dictionary = node.get_meta("loot_data", {})
			match str(loot_data.get("type", "")):
				"fuel":
					var item_id: String = str(loot_data.get("id", "fuel_canister"))
					var amount: int = int(loot_data.get("amount", 1))
					GlobalData.add_fuel_item(item_id, amount)
				"scrap":
					GlobalData.currency.gain_scrap(int(loot_data.get("amount", 1)))
				"armor":
					var inst: Dictionary = loot_data.get("instance", {})
					if not inst.is_empty() and ArmorSystem.get_armor_instance(str(inst.get("uid", ""))).is_empty():
						GlobalData.weapons.armor_inventory.append(inst)
				"module":
					var mod_id: String = CampaignResearch.loot_module_id(str(loot_data.get("module_id", "")))
					if mod_id != "":
						GlobalData.weapons.module_inventory.append(mod_id)
			node.queue_free()
	return salvaged_weapons


# Spawns a single scrap-material pickup (used by wreckage debris when a player
# part is destroyed mid-combat). Amount is the scrap granted on collection.
func spawn_scrap_pickup(pos: Vector3, amount: int) -> void:
	_create_loot_pickup(pos, {"type": "scrap", "amount": maxi(1, amount)})


# Weapon pools per enemy archetype. Loot drops the SAME kind of weapon the
# enemy fought with (melee rushers drop blades, ranged drop guns, heavies drop
# heavy cannons, supports drop support systems), picked occasionally.
const ARCHETYPE_WEAPON_POOLS: Dictionary = {
	0: [
		preload("res://resources/mech/stock/weapon_combat_knife.tres"),
		preload("res://resources/mech/stock/weapon_mace.tres"),
		preload("res://resources/mech/stock/weapon_sawed_off.tres"),
		preload("res://resources/mech/stock/weapon_heat_blade.tres"),
		preload("res://resources/mech/stock/weapon_pile_bunker.tres"),
		preload("res://resources/mech/stock/weapon_combat_shotgun.tres"),
	],
	1: [
		preload("res://resources/mech/stock/weapon_beam_carbine.tres"),
		preload("res://resources/mech/stock/weapon_light_machine_gun.tres"),
		preload("res://resources/mech/stock/weapon_machine_gun.tres"),
		preload("res://resources/mech/stock/weapon_beam_rifle.tres"),
		preload("res://resources/mech/stock/weapon_beam_rifle_mk2.tres"),
		preload("res://resources/mech/stock/weapon_beam_sniper.tres"),
		preload("res://resources/mech/stock/weapon_railgun.tres"),
	],
	2: [
		preload("res://resources/mech/stock/weapon_heavy_machine_gun.tres"),
		preload("res://resources/mech/stock/weapon_assault_cannon.tres"),
		preload("res://resources/mech/stock/weapon_gatling_gun.tres"),
		preload("res://resources/mech/stock/weapon_heavy_missile.tres"),
	],
	3: [
		preload("res://resources/mech/stock/weapon_micro_missile.tres"),
		preload("res://resources/mech/stock/weapon_swarm_missile.tres"),
		preload("res://resources/mech/stock/weapon_light_buckler.tres"),
		preload("res://resources/mech/stock/weapon_heavy_shield.tres"),
	],
	4: [
		# Shield melee: blades + shields (drop what it fought with)
		preload("res://resources/mech/stock/weapon_combat_knife.tres"),
		preload("res://resources/mech/stock/weapon_mace.tres"),
		preload("res://resources/mech/stock/weapon_heat_blade.tres"),
		preload("res://resources/mech/stock/weapon_pile_bunker.tres"),
		preload("res://resources/mech/stock/weapon_light_buckler.tres"),
		preload("res://resources/mech/stock/weapon_shield.tres"),
	],
	5: [
		# Shield ranged: guns + shields
		preload("res://resources/mech/stock/weapon_beam_carbine.tres"),
		preload("res://resources/mech/stock/weapon_machine_gun.tres"),
		preload("res://resources/mech/stock/weapon_light_machine_gun.tres"),
		preload("res://resources/mech/stock/weapon_light_buckler.tres"),
		preload("res://resources/mech/stock/weapon_shield.tres"),
	],
}

# Chance a defeated enemy drops the weapon it actually used (grunts modest,
# aces/bosses richer). Tuned so loot stays occasional.
const BASE_WEAPON_DROP_CHANCE: float = 0.12
# Arm destroyed: weapon falls off the hand with HIGH chance (player sees it drop), core explosion lower.
const ARM_WEAPON_DROP_CHANCE: float = 0.70
const ARM_SHIELD_DROP_CHANCE: float = 0.60


func spawn_enemy_loot(enemy_position: Vector3, archetype: int = -1) -> void:
	var loot_table = [
		{"type": "ammo", "amount": 15, "drop_chance": 0.7},
		{"type": "ammo", "amount": 25, "drop_chance": 0.3},
		{"type": "scrap", "amount": 3, "drop_chance": 0.35},
		{"type": "scrap", "amount": 5, "drop_chance": 0.2},
		{"type": "repair", "slot": "body", "drop_chance": 0.15},
		{"type": "armor", "instance": _roll_salvaged_armor(), "drop_chance": 0.14},
		{"type": "fuel", "id": "fuel_canister", "name": "Diesel Fuel Canister", "amount": 1, "drop_chance": 0.25},
		{"type": "fuel", "id": "energy_cell_pack", "name": "Energy Cell Battery", "amount": 1, "drop_chance": 0.20},
	]

	# Occasionally drop the same kind of weapon the enemy used in combat. A
	# single archetype-matched pool keeps the drop thematic and readable.
	if archetype >= 0 and ARCHETYPE_WEAPON_POOLS.has(archetype):
		var pool: Array = ARCHETYPE_WEAPON_POOLS[archetype]
		if not pool.is_empty():
			var weapon: WeaponPart = pool[randi() % pool.size()]
			loot_table.append({"type": "weapon", "weapon": weapon, "drop_chance": BASE_WEAPON_DROP_CHANCE})

	# Also note: arm loss drops are handled separately via spawn_arm_weapon_drop() with HIGH chance (0.70) vs core 0.12

	# Weapons and armor parts are held for the POST-BATTLE summary instead of
	# becoming walk-over pickups: the player picks what to take back from the
	# summary screen (combat_rewards_ui). Ammo / scrap / repair still drop as
	# physical pickups for instant use mid-battle.
	var pickup_table: Array = []
	for item in loot_table:
		var drop_type := str(item.get("type", "ammo"))
		if drop_type == "weapon" or drop_type == "armor":
			if randf() < item.get("drop_chance", 0.5):
				GlobalData.weapons.battle_loot.append(item)
		else:
			pickup_table.append(item)
	spawn_loot(enemy_position, pickup_table)


## Spawns a physical weapon pickup at the exact arm position when that arm is destroyed.
## High chance (0.70) so player sees the gun fall, vs 0.12 when core explodes (may vaporize).
func spawn_arm_weapon_drop(drop_pos: Vector3, archetype: int, arm_slot: String) -> void:
	var is_left := arm_slot == "arm_left"
	# Shield arms drop shields with slightly lower chance (shields are bulky)
	if is_left and (archetype == 4 or archetype == 5):
		if randf() > ARM_SHIELD_DROP_CHANCE:
			return
		var shield_pool: Array = [preload("res://resources/mech/stock/weapon_shield.tres"), preload("res://resources/mech/stock/weapon_light_buckler.tres")]
		var shield: WeaponPart = shield_pool[randi() % shield_pool.size()]
		_create_weapon_pickup(drop_pos + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)), shield)
		# Also add to battle loot summary for post-battle choosing
		GlobalData.weapons.battle_loot.append({"type": "weapon", "weapon": shield, "drop_chance": 1.0})
		return
	# Right arm (or non-shield left) drops archetype weapon with high chance
	if randf() > ARM_WEAPON_DROP_CHANCE:
		return
	if archetype >= 0 and ARCHETYPE_WEAPON_POOLS.has(archetype):
		var pool: Array = ARCHETYPE_WEAPON_POOLS[archetype]
		if not pool.is_empty():
			var weapon: WeaponPart = pool[randi() % pool.size()]
			# Physical drop at arm with slight scatter so it doesn't clip the wreck
			_create_weapon_pickup(drop_pos + Vector3(randf_range(-0.7, 0.7), 0.4, randf_range(-0.7, 0.7)), weapon)
			GlobalData.weapons.battle_loot.append({"type": "weapon", "weapon": weapon, "drop_chance": 1.0})


# A random non-blueprint armor plate off the enemy's wreck, as a real armor
# instance the hangar can equip. Occasional (not every kill) by design.
func _roll_salvaged_armor() -> Dictionary:
	var slots: Array[String] = ["body", "arm_left", "arm_right", "leg"]
	var slot: String = slots[randi() % slots.size()]
	var catalog: Array = GlobalData.armor_catalog.get(slot, [])
	var eligible: Array = []
	for entry in catalog:
		if entry is Dictionary and not entry.get("blueprint_only", false):
			eligible.append(entry)
	if eligible.is_empty():
		return {}
	var picked: Dictionary = eligible[randi() % eligible.size()]
	# Build the instance WITHOUT adding it to the inventory — the pickup grants
	# it when the player actually walks over the wreck (make_armor_instance_from_catalog
	# appends immediately, which would hand out the plate even if never picked up).
	var instance := picked.duplicate(true)
	instance["uid"] = GlobalData._new_uid("a")
	instance["db_id"] = picked.get("id", "")
	instance["slot"] = slot
	instance["durability"] = 1.0
	instance["upgrade_level"] = 1
	instance["equipped"] = false
	return instance
