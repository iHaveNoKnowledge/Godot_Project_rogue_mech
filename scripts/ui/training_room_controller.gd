extends Node3D
## Training Room (ห้องซ้อม) — 3D sandbox with two modes, toggled by TAB:
##   UI mode   : cursor free, HUD clickable, mech and AI frozen. Spawn AI, customise the mech.
##   PLAY mode : cursor captured, HUD hidden, mech and AI active. TAB returns to UI mode.
## Terrain: walls, cover, a ledge and a raised platform (above mech height) with a ramp.
## The player is a sandbox copy (`valkren`) of the test hangar's standard_mk1 Valkren, drawn by
## ValkrenSpawner. Frame, armor and hand picks edit that copy only; the hangar and campaign data
## are never written.
## Falling out of the range returns the mech to the start point. Scene changes go through GameManager.

const AtmosphereScript = preload("res://scripts/arena/atmosphere_manager.gd")
const Ps2LookScript = preload("res://scripts/effects/ps2_look.gd")
const WeaponManagerScript = preload("res://scripts/mecha/weapon_manager.gd")

const TITLE_TEXT := "TRAINING  ROOM"
const BACK_TEXT := "BACK  TO  MENU"
const SPAWN_TEXT := "SPAWN  AI"
const CLEAR_TEXT := "CLEAR  AI"
const BARE_TEXT := "BARE  FRAME"
const NONE_TEXT := "NONE"
const IDLE_STATUS := "UI mode. Spawn AI, customise the mech, then press TAB to play."
const PLAY_STATUS := "PLAY mode. Press TAB to return to the UI."

const CAMERA_SCENE := "res://scenes/camera/mecha_camera.tscn"
const WEAPON_DIR := "res://resources/mech/stock"
const PLAYER_START := Vector3(0.0, 0.5, 8.0)
const SPAWN_CENTER := Vector3(0.0, 0.5, -22.0)
const SPAWN_SPACING := 4.5
const SPAWN_COLUMNS := 3
const MAX_SPAWN_COUNT := 4
const RANGE_SIZE := Vector3(120.0, 0.2, 120.0)
const FALL_LIMIT_Y := -6.0
const STEEL_PAINT := Color(0.42, 0.44, 0.40, 1.0)
const SANDBOX_AMMO_RESERVE := 300
const HAND_NAMES := ["left", "right"]
const NO_HANDS: Array = []

const SLOT_LABELS := {
	"body": "BODY",
	"arm_left": "ARM  L",
	"arm_right": "ARM  R",
	"leg": "LEGS",
}

## Archetype order matches AI enemy_attack_templates.gd Archetype enum (RUSHER=0 .. SHIELD_RANGED=5).
const AI_ARCHETYPES := [
	{"label": "RUSHER", "archetype": 0, "scene": "res://scenes/mecha/enemy_dummy_full.tscn"},
	{"label": "RANGED", "archetype": 1, "scene": "res://scenes/mecha/enemy_ranged.tscn"},
	{"label": "HEAVY", "archetype": 2, "scene": "res://scenes/mecha/enemy_heavy.tscn"},
	{"label": "SUPPORT", "archetype": 3, "scene": "res://scenes/mecha/enemy_support.tscn"},
	{"label": "SHIELD MELEE", "archetype": 4, "scene": "res://scenes/mecha/enemy_shield_melee.tscn"},
	{"label": "SHIELD RANGED", "archetype": 5, "scene": "res://scenes/mecha/enemy_shield_ranged.tscn"},
]

## Trait names are the strings AiPilotTraits.get_personality_type() understands.
const AI_BEHAVIORS := [
	{"label": "BALANCED", "trait": "Balanced"},
	{"label": "AGGRESSIVE", "trait": "Aggressive"},
	{"label": "CAUTIOUS", "trait": "Cautious"},
	{"label": "TACTICAL", "trait": "Tactical"},
	{"label": "SCAVENGER", "trait": "Scavenger"},
]

const CONCRETE := Color(0.50, 0.50, 0.47, 1.0)
const OLIVE := Color(0.42, 0.44, 0.30, 1.0)
const RUST := Color(0.48, 0.34, 0.24, 1.0)
const SAND := Color(0.60, 0.55, 0.42, 1.0)

var title_label: Label = null
var status_label: Label = null
var archetype_pick: OptionButton = null
var behavior_pick: OptionButton = null
var count_spin: SpinBox = null
var spawn_button: Button = null
var clear_button: Button = null
var back_button: Button = null

## Sandbox copy of the test hangar's Valkren; the player mech is dressed from it.
var valkren: Valkren = null
var player_mecha: Node3D = null
var weapon_manager: Node3D = null
var spawned_ai: Array[Node3D] = []

var _hud_layer: CanvasLayer = null
var _crosshair: CanvasLayer = null
const CROSSHAIR_SCENE := preload("res://scenes/ui/crosshair.tscn")
var _camera: Node = null
var _play_mode := false

# Sandbox loadout state (slot -> index). Armor index 0 = bare frame; frame index picks eligible frame.
var _armor_options: Dictionary = {}
var _frame_options: Dictionary = {}
var _armor_choice: Dictionary = {}
var _frame_choice: Dictionary = {}
var _weapon_options: Array = []
var _weapon_paths: Array = []
## Valkren reason string (or a bad-input code) of the last refused pick; shown in the status label.
var _last_refusal: String = ""
var _last_refusal_tech: String = ""
var _hand_choice: Dictionary = {"left": 0, "right": 0}
# Picker widgets, so a rejected or dropped pick can be shown back as the Valkren actually is.
var _armor_pickers: Dictionary = {}
var _frame_pickers: Dictionary = {}
var _hand_pickers: Dictionary = {}


static func archetype_options() -> Array:
	return AI_ARCHETYPES.duplicate(true)


static func behavior_options() -> Array:
	return AI_BEHAVIORS.duplicate(true)


## Grid slot for the index-th AI spawn: row-major, centred on x, rows march toward -Z.
static func spawn_position(index: int) -> Vector3:
	var col := index % SPAWN_COLUMNS
	var row := index / SPAWN_COLUMNS
	var x := (col - (SPAWN_COLUMNS - 1) * 0.5) * SPAWN_SPACING
	var z := SPAWN_CENTER.z - row * SPAWN_SPACING
	return Vector3(SPAWN_CENTER.x + x, SPAWN_CENTER.y, z)


## Ramp geometry: a 6.5m rise at 18 degrees. Platform top is 6.5m, above the ~4.7m mech.
const PLATFORM_TOP := 6.5
## Refusal reason for a two-hand pick whose displaced weapon has no room in the carry.
const REFUSE_CARRY_FULL := "carry_full"
const RAMP_PITCH := -18.0
const RAMP_LENGTH := 21.03   # PLATFORM_TOP / sin(18 deg)
const RAMP_CENTER_Z := 4.0   # bottom ground contact near z=-6, top meets the platform edge at z=14

## Static obstacle layout. pos is the box centre; pitch/yaw are degrees about X/Y.
## kind: wall | cover | ledge | platform | ramp.
static func obstacle_layout() -> Array:
	return [
		# Boundary walls, 20m tall (inner faces at x/z = +-60).
		{"kind": "wall", "pos": Vector3(-60.75, 10.0, 0.0), "size": Vector3(1.5, 20.0, 121.5), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		{"kind": "wall", "pos": Vector3(60.75, 10.0, 0.0), "size": Vector3(1.5, 20.0, 121.5), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		{"kind": "wall", "pos": Vector3(0.0, 10.0, -60.75), "size": Vector3(121.5, 20.0, 1.5), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		{"kind": "wall", "pos": Vector3(0.0, 10.0, 60.75), "size": Vector3(121.5, 20.0, 1.5), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		# Inner walls.
		{"kind": "wall", "pos": Vector3(0.0, 1.0, -8.0), "size": Vector3(14.0, 2.0, 1.0), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		{"kind": "wall", "pos": Vector3(24.0, 5.0, -22.0), "size": Vector3(12.0, 10.0, 1.0), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		{"kind": "wall", "pos": Vector3(-30.0, 5.0, 18.0), "size": Vector3(1.0, 10.0, 12.0), "pitch": 0.0, "yaw": 0.0, "color": CONCRETE},
		# Cover blocks, 2.8m tall (chest-high on the mech).
		{"kind": "cover", "pos": Vector3(-12.0, 1.4, -2.0), "size": Vector3(3.0, 2.8, 1.5), "pitch": 0.0, "yaw": 0.0, "color": OLIVE},
		{"kind": "cover", "pos": Vector3(10.0, 1.4, -4.0), "size": Vector3(3.0, 2.8, 1.5), "pitch": 0.0, "yaw": 0.0, "color": OLIVE},
		{"kind": "cover", "pos": Vector3(-6.0, 1.4, -12.0), "size": Vector3(3.0, 2.8, 1.5), "pitch": 0.0, "yaw": 20.0, "color": OLIVE},
		{"kind": "cover", "pos": Vector3(14.0, 1.4, 6.0), "size": Vector3(3.0, 2.8, 1.5), "pitch": 0.0, "yaw": -15.0, "color": OLIVE},
		{"kind": "cover", "pos": Vector3(-16.0, 1.4, 10.0), "size": Vector3(3.0, 2.8, 1.5), "pitch": 0.0, "yaw": 0.0, "color": OLIVE},
		# Low ledge the mech can step onto.
		{"kind": "ledge", "pos": Vector3(-22.0, 0.3, 0.0), "size": Vector3(8.0, 0.6, 6.0), "pitch": 0.0, "yaw": 0.0, "color": SAND},
		# Raised platform, top at PLATFORM_TOP, with a ramp on its -Z side.
		{"kind": "platform", "pos": Vector3(28.0, PLATFORM_TOP * 0.5, 20.0), "size": Vector3(12.0, PLATFORM_TOP, 12.0), "pitch": 0.0, "yaw": 0.0, "color": RUST},
		{"kind": "ramp", "pos": Vector3(28.0, PLATFORM_TOP * 0.5, RAMP_CENTER_Z), "size": Vector3(4.0, 0.4, RAMP_LENGTH), "pitch": RAMP_PITCH, "yaw": 0.0, "color": RUST},
	]


## Pure check used by _physics_process: a mech below this height has fallen out of the range.
static func needs_respawn(y: float) -> bool:
	return y < FALL_LIMIT_Y


## Armor parts the mech can wear: drops dicts flagged blueprint_only.
static func eligible_armor(entries: Array) -> Array:
	var out: Array = []
	for e in entries:
		if e is Dictionary and not bool((e as Dictionary).get("blueprint_only", false)):
			out.append(e)
	return out


## Frames the mech can use: drops Valkyrion-tier frames (type field), same rule as enemies.
static func eligible_frames(entries: Array) -> Array:
	var out: Array = []
	for e in entries:
		if e is Dictionary and not str((e as Dictionary).get("type", "")).contains("Valkyrion"):
			out.append(e)
	return out


## Turns per-slot picks into a PartMeshManager loadout: slot -> {frame, armor}.
static func build_loadout(armor_by_slot: Dictionary, frame_by_slot: Dictionary) -> Dictionary:
	var loadout: Dictionary = {}
	for slot in GlobalData.MECHA_SLOTS:
		var frame_entry: Dictionary = {}
		if frame_by_slot.get(slot) is Dictionary:
			frame_entry = (frame_by_slot[slot] as Dictionary).duplicate(true)
		var armor_entry: Dictionary = {}
		if armor_by_slot.get(slot) is Dictionary and not (armor_by_slot[slot] as Dictionary).is_empty():
			armor_entry = (armor_by_slot[slot] as Dictionary).duplicate(true)
			armor_entry["equipped"] = true
			armor_entry["color"] = STEEL_PAINT
		loadout[slot] = {"frame": frame_entry, "armor": armor_entry}
	return loadout


## Stock weapon resource paths (weapon_*.tres), sorted. Handles exported .remap entries.
static func list_stock_weapon_paths() -> Array:
	var out: Array = []
	var dir := DirAccess.open(WEAPON_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		var name := f.trim_suffix(".remap")
		if name.begins_with("weapon_") and name.ends_with(".tres"):
			out.append(WEAPON_DIR.path_join(name))
	out.sort()
	return out


func _ready() -> void:
	_load_catalog_options()
	_load_sandbox_valkren()
	_build_world()
	_spawn_player()
	_build_hud()
	_apply_player_loadout()
	_set_play_mode(false)
	_set_status(IDLE_STATUS)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_set_play_mode(not _play_mode)
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if player_mecha and is_instance_valid(player_mecha) and needs_respawn(player_mecha.global_position.y):
		respawn_player()


func is_play_mode() -> bool:
	return _play_mode


## TAB toggles this. UI mode freezes the actors and frees the cursor; play mode does the reverse
## and hides the HUD so clicks go to the mech, not to the panels.
func _set_play_mode(on: bool) -> void:
	_play_mode = on
	if _hud_layer:
		_hud_layer.visible = not on
	if _crosshair:
		_crosshair.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if _camera:
		_camera.set("is_mouse_captured", on)
	_set_actor_active(player_mecha, on)
	# Skip AI that was freed (a destroyed dummy queue_frees itself). Passing a freed
	# object into a typed Node argument errors before any null check runs.
	for ai in spawned_ai:
		if is_instance_valid(ai):
			_set_actor_active(ai, on)
	if status_label:
		_set_status(PLAY_STATUS if on else IDLE_STATUS)


func _set_actor_active(node: Node, on: bool) -> void:
	if node and is_instance_valid(node):
		node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func respawn_player() -> void:
	if player_mecha == null or not is_instance_valid(player_mecha):
		return
	player_mecha.global_position = PLAYER_START
	player_mecha.set("velocity", Vector3.ZERO)
	_set_status("Fell out of the range. Returned to the start point.")


func _load_catalog_options() -> void:
	for slot in GlobalData.MECHA_SLOTS:
		var armors = GlobalData.armor_catalog.get(slot, [])
		var frames = GlobalData.frame_catalog.get(slot, [])
		_armor_options[slot] = eligible_armor(armors if armors is Array else [])
		_frame_options[slot] = eligible_frames(frames if frames is Array else [])
		_armor_choice[slot] = 0
		_frame_choice[slot] = 0
	_weapon_options.clear()
	_weapon_paths.clear()
	for path in list_stock_weapon_paths():
		var w := load(path) as WeaponPart
		if w:
			_weapon_options.append(w)
			_weapon_paths.append(path)


## Copies the test hangar's first Valkren into `valkren` and sets every picker from it.
func _load_sandbox_valkren() -> void:
	var hangar: Hangar = Hangars.test()
	if hangar == null or hangar.size() == 0:
		push_error("TrainingRoom: test hangar has no Valkren")
		return
	var stored: Valkren = hangar.list()[0] as Valkren
	valkren = hangar.copy_valkren(stored.id)
	if valkren == null:
		return
	for slot in GlobalData.MECHA_SLOTS:
		var frame: FrameItem = valkren.frames.get(slot, null) as FrameItem
		if frame != null:
			_frame_choice[slot] = maxi(_index_of_catalog_id(_frame_options.get(slot, []), frame.catalog_id), 0)
		var armor_item: ArmorItem = valkren.armor.get(slot, null) as ArmorItem
		if armor_item != null:
			_armor_choice[slot] = maxi(_index_of_catalog_id(_armor_options.get(slot, []), armor_item.catalog_id) + 1, 0)
	for hand in ["left", "right"]:
		var weapon_item: WeaponItem = valkren.weapons.get(hand, null) as WeaponItem
		if weapon_item != null:
			_hand_choice[hand] = maxi(_weapon_paths.find(weapon_item.weapon_path) + 1, 0)


## Index of the catalog entry with this id in an option list, or -1.
static func _index_of_catalog_id(options: Array, catalog_id: String) -> int:
	for i in options.size():
		if options[i] is Dictionary and str((options[i] as Dictionary).get("id", "")) == catalog_id:
			return i
	return -1


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.33, 0.34, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.72, 0.70, 1.0)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	AtmosphereScript.grade_environment(env)
	# Moderate bloom: only HDR emissive effects (contact sparks) glow.
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 2.0  # only the HDR sparks pass; the white mech and floor stay un-bloomed
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	Ps2LookScript.install(self)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	sun.light_energy = 1.5
	sun.light_color = AtmosphereScript.grade_color(Color(1.0, 0.97, 0.9, 1.0), AtmosphereScript.GRADE_SUN_DESATURATION, 1.0)
	sun.shadow_enabled = true
	add_child(sun)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 2
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = RANGE_SIZE
	shape.shape = box_shape
	shape.position = Vector3(0.0, -0.1, 0.0)
	ground.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = RANGE_SIZE
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.40, 0.43, 0.40, 1.0)
	ground_mat.roughness = 0.95
	box_mesh.material = ground_mat
	mesh.mesh = box_mesh
	mesh.position = Vector3(0.0, -0.1, 0.0)
	ground.add_child(mesh)
	add_child(ground)

	for entry in obstacle_layout():
		_add_block(entry)

	var camera_scene := load(CAMERA_SCENE) as PackedScene
	if camera_scene:
		_camera = camera_scene.instantiate()
		add_child(_camera)


func _add_block(entry: Dictionary) -> void:
	var size: Vector3 = entry["size"]
	var body := StaticBody3D.new()
	body.name = "Obstacle_%s" % str(entry["kind"])
	body.collision_layer = 2
	body.position = entry["pos"]
	body.rotation_degrees = Vector3(float(entry["pitch"]), float(entry["yaw"]), 0.0)
	if str(entry["kind"]) == "cover":
		body.add_to_group("cover")

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = entry["color"]
	mat.roughness = 0.9
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	add_child(body)


func _spawn_player() -> void:
	player_mecha = ValkrenSpawner.spawn(valkren, "player", self, PLAYER_START)
	if player_mecha == null:
		push_error("TrainingRoom: player mech could not be spawned")
		return

	# Sandbox WeaponManager. Its hands come from `valkren` through _apply_player_loadout.
	weapon_manager = Node3D.new()
	weapon_manager.set_script(WeaponManagerScript)
	weapon_manager.name = "WeaponManager"
	player_mecha.add_child(weapon_manager)


## Dresses the player mech from the sandbox Valkren. `hands` lists the WeaponManager hands it may
## write; picks that do not touch a hand pass NO_HANDS so a weapon drawn in PLAY mode survives.
## Returns false if the mech or Valkren is missing.
func _apply_player_loadout(hands: Array = HAND_NAMES) -> bool:
	if player_mecha == null or valkren == null:
		return false
	var dressed: bool = ValkrenSpawner.dress(player_mecha, valkren, {"paint": STEEL_PAINT, "hands": hands})
	_refresh_player_frame()
	_refresh_player_frame.call_deferred()
	return dressed


## The mech is frozen in UI mode, so its MechaAnimation does not run and the rebuilt slots would
## keep showing the pivot frame instead of the Standard Frame's skinned model. Draw the frame once
## after each loadout change: right away (no one-frame flash of the pivot frame) and again deferred,
## because on spawn the mech adds its skinned display deferred. Idempotent.
func _refresh_player_frame() -> void:
	if player_mecha == null or not is_instance_valid(player_mecha):
		return
	for child in player_mecha.get_children():
		if child.has_method("refresh_frozen_frame"):
			child.refresh_frozen_frame()
			return


## Sets the armor pick for a slot (0 = bare frame). Returns false for an invalid slot or index,
## or when the armor cannot be equipped; a rejected pick leaves the previous armor on the mech.
func set_armor_choice(slot: String, option_index: int) -> bool:
	if not _armor_options.has(slot):
		return _refuse("invalid_slot")
	var count: int = (_armor_options[slot] as Array).size()
	if option_index < 0 or option_index > count:
		return _refuse("invalid_index")
	if valkren == null:
		return _refuse("no_mech")
	var previous: ArmorItem = valkren.armor.get(slot, null) as ArmorItem
	valkren.unequip_armor(slot)
	if option_index == 0:
		_armor_choice[slot] = 0
		return _apply_player_loadout(NO_HANDS)
	var entry: Dictionary = (_armor_options[slot] as Array)[option_index - 1]
	var item := ArmorItem.from_catalog(str(entry.get("id", "")))
	var result: Dictionary = valkren.equip_armor(slot, item) if item != null else {"ok": false, "reason": Valkren.R_UNKNOWN}
	if bool(result["ok"]):
		_armor_choice[slot] = option_index
		return _apply_player_loadout(NO_HANDS)
	if previous != null:
		valkren.equip_armor(slot, previous)
	_sync_pickers()
	return _refuse(str(result["reason"]))


## Sets the frame pick for a slot. Returns false for an invalid slot or index. The slot's armor
## and hand weapon move onto the new frame; one that no longer fits is dropped and its pick reset.
func set_frame_choice(slot: String, frame_index: int) -> bool:
	if not _frame_options.has(slot):
		return _refuse("invalid_slot")
	var count: int = (_frame_options[slot] as Array).size()
	if frame_index < 0 or frame_index >= count:
		return _refuse("invalid_index")
	if valkren == null:
		return _refuse("no_mech")
	var entry: Dictionary = (_frame_options[slot] as Array)[frame_index]
	var new_frame := FrameItem.from_catalog(str(entry.get("id", "")))
	if new_frame == null or new_frame.slot != slot:
		return _refuse("unknown_frame")
	var armor_item: ArmorItem = valkren.armor.get(slot, null) as ArmorItem
	var hand: String = str(Valkren.ARM_SLOT_MOUNT.get(slot, ""))
	var hand_item: WeaponItem = valkren.weapons.get(hand, null) as WeaponItem
	if valkren.frames.has(slot):
		valkren.remove_frame(slot)
	valkren.install_frame(slot, new_frame)
	_frame_choice[slot] = frame_index
	if armor_item != null and not bool(valkren.equip_armor(slot, armor_item)["ok"]):
		_armor_choice[slot] = 0
	var dropped_hands: Array = []
	if hand_item != null and not bool(valkren.equip_weapon(hand, hand_item)["ok"]):
		_hand_choice[hand] = 0
		dropped_hands.append(hand)
	_sync_pickers()
	_apply_player_loadout(dropped_hands)
	return true


## Equips a stock weapon in "left" or "right" (0 = empty hand). Returns false on bad input, or when
## the weapon cannot be equipped; a rejected pick leaves the previous weapon in the hand.
func set_hand_weapon(hand: String, option_index: int) -> bool:
	if hand != "left" and hand != "right":
		return _refuse("invalid_hand")
	if option_index < 0 or option_index > _weapon_options.size():
		return _refuse("invalid_index")
	if weapon_manager == null or valkren == null:
		return _refuse("no_mech")
	# Snapshot both sides before any write, so every failure below can put them back exactly.
	var snapshot := _snapshot_loadout()
	valkren.unequip_weapon(hand)
	if option_index == 0:
		_hand_choice[hand] = 0
		_apply_player_loadout([hand])
		_sync_pickers()
		return true
	var item := WeaponItem.from_path(str(_weapon_paths[option_index - 1]))
	var result: Dictionary = {"ok": false, "reason": Valkren.R_UNKNOWN}
	if item != null:
		result = valkren.equip_weapon(hand, item)
	if not bool(result["ok"]):
		_restore_loadout(snapshot)
		return _refuse(str(result["reason"]), item.tech_id() if item != null else "")
	# A pick that ends with one hand holstered moves that weapon into carry: the other hand's weapon
	# for a two-hand pick, or the new weapon when the other hand already holds a two-hand weapon. With
	# no room the pick is refused outright: the previous hand weapon returns, WeaponManager is untouched.
	if _holster_needs_more_room(hand, item, str(result.get("grip", ""))):
		_restore_loadout(snapshot)
		return _refuse(REFUSE_CARRY_FULL)
	_hand_choice[hand] = option_index
	# A two-hand grip (decided by the Valkren's arm power) occupies both hands: holster the other
	# hand on WeaponManager so the mirror below moves its item into the Valkren carry.
	if Valkren.is_two_hand_grip(str(result.get("grip", ""))):
		_holster_other_hand(hand)
	# Show the new weapon in the hand before the two-hand check reads WeaponManager.
	_apply_player_loadout([hand])
	if weapon_manager.has_method("_enforce_two_hand_grip"):
		weapon_manager.call("_enforce_two_hand_grip")
	var hands: Array = [hand]
	var mirrored: Dictionary = _mirror_holstered_hands()
	if not bool(mirrored["ok"]):
		# Reachable, e.g. after a PLAY-mode "bare fists" on the other hand: its Valkren weapon is then
		# moved to carry, which can overflow. Both sides return to the snapshot taken before this pick:
		# the Valkren object state, then the WeaponManager fields directly. Only the visuals are
		# refreshed (NO_HANDS), so no WeaponManager hand is rewritten from the Valkren.
		_restore_loadout(snapshot)
		return _refuse(REFUSE_CARRY_FULL)
	# Ammo and reserve top-ups come last, after the final fallible step, so a refusal never reaches them.
	var weapon: WeaponPart = item.weapon()
	var core = weapon_manager.call("_core_for_weapon", weapon)
	if core:
		core.ammo = weapon.max_ammo
	weapon_manager.call("add_battle_reserve", weapon.get_ammo_type(), SANDBOX_AMMO_RESERVE)
	hands.append_array(mirrored["hands"])
	# Final visual state comes from the Valkren: dress writes the listed WeaponManager hands, refreshes
	# the weapon visuals and mounts the Valkren backpack. It does not rebuild carry. The other hand is
	# left as WeaponManager has it (PLAY-mode draws).
	_apply_player_loadout(hands)
	_sync_pickers()
	return true


## Copies the Valkren hand/carry state, the hand pickers' choices and WeaponManager's hands and carry.
func _snapshot_loadout() -> Dictionary:
	return {
		"weapons": valkren.weapons.duplicate(), "carry": valkren.carry.duplicate(),
		"choice": _hand_choice.duplicate(),
		"wm_left": weapon_manager.get("left_hand"), "wm_right": weapon_manager.get("right_hand"),
		"wm_carry": (weapon_manager.get("carry") as Array).duplicate(),
	}


## Puts the Valkren, the hand picker choices and WeaponManager's hands and carry back to `snapshot`.
## WeaponManager fields are written directly; the visuals are refreshed with NO_HANDS so the Valkren
## never overwrites a WeaponManager hand. carry_updated and weapon_switched are re-emitted for what changed.
func _restore_loadout(snapshot: Dictionary) -> void:
	valkren.weapons = (snapshot["weapons"] as Dictionary).duplicate()
	valkren.carry = (snapshot["carry"] as Array).duplicate()
	_hand_choice = (snapshot["choice"] as Dictionary).duplicate()
	var wm_carry: Array = weapon_manager.get("carry")
	var carry_changed: bool = wm_carry != (snapshot["wm_carry"] as Array)
	for hand in HAND_NAMES:
		var held: Variant = snapshot["wm_" + hand]
		if weapon_manager.get(hand + "_hand") != held:
			weapon_manager.set(hand + "_hand", held)
			weapon_manager.emit_signal("weapon_switched", hand, (held as WeaponPart).weapon_name if held != null else "Empty")
	if carry_changed:
		wm_carry.clear()
		wm_carry.append_array(snapshot["wm_carry"] as Array)
		weapon_manager.emit_signal("carry_updated", wm_carry)
	_apply_player_loadout(NO_HANDS)
	_sync_pickers()


## True when the holster that follows this pick would overflow the carry. `hand` has just taken `item`
## (grip `grip`) on the Valkren. WeaponManager holsters the other hand's weapon when the new one is a
## two-hand grip, or the new weapon when the other hand already holds a two-hand weapon. Hand and carry
## weights share one capacity, so the move changes no total: the carry is full when it is already over.
func _holster_needs_more_room(hand: String, item: WeaponItem, grip: String) -> bool:
	var other := "right" if hand == "left" else "left"
	if not valkren.weapons.has(other):
		return false
	var other_item: WeaponItem = valkren.weapons[other] as WeaponItem
	var holsters: bool = Valkren.is_two_hand_grip(grip) \
			or (item != null and other_item != null and Valkren.is_two_hand_grip(valkren.hand_grip(other, other_item)))
	return holsters and valkren.carry_weight() > valkren.carry_capacity()


## Moves the weapon in the hand opposite `hand` onto WeaponManager's carry list (front), freeing the hand.
func _holster_other_hand(hand: String) -> void:
	var other := "right" if hand == "left" else "left"
	var other_weapon: Variant = weapon_manager.get(other + "_hand")
	if other_weapon == null:
		return
	var holstered: Array = weapon_manager.get("carry")
	holstered.insert(0, other_weapon)
	weapon_manager.set(other + "_hand", null)
	weapon_manager.emit_signal("weapon_switched", other, "Empty")
	weapon_manager.emit_signal("carry_updated", holstered)


## WeaponManager's two-hand grip decides which hand is holstered. The Valkren mirrors that: a hand
## that is empty on WeaponManager but still holds an item moves that item to the Valkren carry.
## set_hand_weapon refuses the pick beforehand when the carry has no room, so the move should always
## fit; if the Valkren still refuses an item, "ok" is false and the caller restores the previous state.
## Returns {"ok": bool, "hands": the hands whose Valkren item was moved, so the caller can dress them}.
func _mirror_holstered_hands() -> Dictionary:
	var moved: Array = []
	for hand in ["left", "right"]:
		if weapon_manager.get(hand + "_hand") != null or not valkren.weapons.has(hand):
			continue
		var item: WeaponItem = valkren.weapons[hand] as WeaponItem
		valkren.unequip_weapon(hand)
		_hand_choice[hand] = 0
		moved.append(hand)
		if not bool(valkren.equip_weapon("carry", item)["ok"]):
			return {"ok": false, "hands": moved}
	return {"ok": true, "hands": moved}


## Points every picker at the current choice values (used after a rejected or dropped pick).
func _sync_pickers() -> void:
	for slot in _armor_pickers:
		(_armor_pickers[slot] as OptionButton).select(int(_armor_choice.get(slot, 0)))
	for slot in _frame_pickers:
		var frame_pick: OptionButton = _frame_pickers[slot]
		if frame_pick.item_count > 0:
			frame_pick.select(int(_frame_choice.get(slot, 0)))
	for hand in _hand_pickers:
		(_hand_pickers[hand] as OptionButton).select(int(_hand_choice.get(hand, 0)))


## Number of visible mesh instances under the player's slot sockets (Head/Body/Arm/Leg).
func visible_player_mesh_count() -> int:
	if player_mecha == null:
		return 0
	var total := 0
	for socket in ["Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight", "AttackRig"]:
		var node := player_mecha.get_node_or_null(socket)
		if node:
			total += _count_visible_meshes(node)
	return total


func _count_visible_meshes(node: Node) -> int:
	var n := 0
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).is_visible_in_tree():
			n += 1
		n += _count_visible_meshes(child)
	return n


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)
	# The reticle only helps while the mech is live, so it shows in play mode alone.
	_crosshair = CROSSHAIR_SCENE.instantiate()
	_crosshair.visible = false
	add_child(_crosshair)

	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	panel.custom_minimum_size = Vector2(300, 0)
	_hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	title_label = Label.new()
	title_label.text = TITLE_TEXT
	title_label.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title_label)

	vbox.add_child(_caption("AI TYPE"))
	archetype_pick = OptionButton.new()
	for i in AI_ARCHETYPES.size():
		archetype_pick.add_item(AI_ARCHETYPES[i]["label"], i)
	vbox.add_child(archetype_pick)

	vbox.add_child(_caption("AI BEHAVIOUR"))
	behavior_pick = OptionButton.new()
	for i in AI_BEHAVIORS.size():
		behavior_pick.add_item(AI_BEHAVIORS[i]["label"], i)
	vbox.add_child(behavior_pick)

	vbox.add_child(_caption("COUNT"))
	count_spin = SpinBox.new()
	count_spin.min_value = 1
	count_spin.max_value = MAX_SPAWN_COUNT
	count_spin.step = 1
	count_spin.value = 1
	vbox.add_child(count_spin)

	spawn_button = Button.new()
	spawn_button.text = SPAWN_TEXT
	spawn_button.pressed.connect(_on_spawn_pressed)
	vbox.add_child(spawn_button)

	clear_button = Button.new()
	clear_button.text = CLEAR_TEXT
	clear_button.pressed.connect(_on_clear_pressed)
	vbox.add_child(clear_button)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 11)
	vbox.add_child(status_label)

	back_button = Button.new()
	back_button.text = BACK_TEXT
	back_button.pressed.connect(_on_back_pressed)
	vbox.add_child(back_button)

	_build_customize_panel()


func _build_customize_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -330.0
	panel.offset_right = -24.0
	panel.offset_top = 24.0
	_hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var heading := Label.new()
	heading.text = "CUSTOMISE  MECH  (sandbox)"
	heading.add_theme_font_size_override("font_size", 16)
	vbox.add_child(heading)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 420)
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	list.add_child(_caption("WEAPONS"))
	for hand in ["left", "right"]:
		list.add_child(_caption("HAND  %s" % hand.to_upper()))
		var pick := OptionButton.new()
		pick.add_item(NONE_TEXT, 0)
		for i in _weapon_options.size():
			pick.add_item((_weapon_options[i] as WeaponPart).weapon_name, i + 1)
		pick.select(int(_hand_choice.get(hand, 0)))
		pick.item_selected.connect(_on_hand_selected.bind(hand))
		list.add_child(pick)
		_hand_pickers[hand] = pick

	for slot in GlobalData.MECHA_SLOTS:
		list.add_child(_caption(str(SLOT_LABELS.get(slot, slot))))

		list.add_child(_caption("ARMOR"))
		var armor_pick := OptionButton.new()
		armor_pick.add_item(BARE_TEXT, 0)
		var armor_list: Array = _armor_options.get(slot, [])
		for i in armor_list.size():
			armor_pick.add_item(str((armor_list[i] as Dictionary).get("name", "Armor %d" % (i + 1))), i + 1)
		armor_pick.select(int(_armor_choice.get(slot, 0)))
		armor_pick.item_selected.connect(_on_armor_selected.bind(slot))
		list.add_child(armor_pick)
		_armor_pickers[slot] = armor_pick

		list.add_child(_caption("FRAME"))
		var frame_pick := OptionButton.new()
		var frame_list: Array = _frame_options.get(slot, [])
		for i in frame_list.size():
			frame_pick.add_item(str((frame_list[i] as Dictionary).get("name", "Frame %d" % (i + 1))), i)
		if frame_list.size() > 0:
			frame_pick.select(int(_frame_choice.get(slot, 0)))
		frame_pick.item_selected.connect(_on_frame_selected.bind(slot))
		list.add_child(frame_pick)
		_frame_pickers[slot] = frame_pick


func _on_hand_selected(index: int, hand: String) -> void:
	if set_hand_weapon(hand, index):
		_set_status("%s hand updated." % hand.capitalize())
	else:
		_set_status("Weapon change rejected: %s" % _refusal_text())


func _on_armor_selected(index: int, slot: String) -> void:
	if set_armor_choice(slot, index):
		_set_status("%s armor updated." % str(SLOT_LABELS.get(slot, slot)))
	else:
		_set_status("Armor change rejected: %s" % _last_refusal)


func _on_frame_selected(index: int, slot: String) -> void:
	if set_frame_choice(slot, index):
		_set_status("%s frame updated." % str(SLOT_LABELS.get(slot, slot)))
	else:
		_set_status("Frame change rejected: %s" % _last_refusal)


## Records why a pick was refused (a Valkren reason string, or a bad-input code) and returns false.
func _refuse(reason: String, tech: String = "") -> bool:
	_last_refusal = reason
	_last_refusal_tech = tech
	return false


## Player-facing wording for the last refusal. A tech_unsupported hand pick means the frame lacks the
## energy module the weapon's technology needs.
func _refusal_text() -> String:
	if _last_refusal == REFUSE_CARRY_FULL:
		return "carry full"
	if _last_refusal == Valkren.R_TECH_UNSUPPORTED and _last_refusal_tech != "":
		return "frame has no energy module for %s" % _last_refusal_tech
	return _last_refusal


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	return l


func _set_status(text: String) -> void:
	if status_label:
		status_label.text = text


## Spawns `count` AI mechs of the selected archetype and behaviour. Returns the spawned nodes.
## Spawned AI follow the current mode: frozen in UI mode, active in play mode.
func spawn_ai(archetype_index: int, behavior_index: int, count: int) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	if archetype_index < 0 or archetype_index >= AI_ARCHETYPES.size():
		return spawned
	if behavior_index < 0 or behavior_index >= AI_BEHAVIORS.size():
		return spawned
	var entry: Dictionary = AI_ARCHETYPES[archetype_index]
	var packed := load(str(entry["scene"])) as PackedScene
	if packed == null:
		push_error("TrainingRoom: AI scene missing for %s" % entry["label"])
		return spawned
	var trait_name := str(AI_BEHAVIORS[behavior_index]["trait"])
	var n := clampi(count, 1, MAX_SPAWN_COUNT)
	for i in n:
		var ai := packed.instantiate() as Node3D
		if ai == null:
			continue
		ai.set("archetype", int(entry["archetype"]))
		ai.position = spawn_position(spawned_ai.size() + i)
		add_child(ai)
		if ai.has_method("setup_beehave_tree"):
			ai.call("setup_beehave_tree", trait_name)
		_set_actor_active(ai, _play_mode)
		spawned.append(ai)
	spawned_ai.append_array(spawned)
	return spawned


func clear_ai() -> int:
	var count := 0
	for ai in spawned_ai:
		if is_instance_valid(ai):
			ai.queue_free()
			count += 1
	spawned_ai.clear()
	return count


func _on_spawn_pressed() -> void:
	var placed := spawn_ai(archetype_pick.selected, behavior_pick.selected, int(count_spin.value))
	if placed.is_empty():
		_set_status("Spawn failed: check the AI scene.")
	else:
		_set_status("Spawned %d %s (%s)." % [placed.size(), AI_ARCHETYPES[archetype_pick.selected]["label"],
			AI_BEHAVIORS[behavior_pick.selected]["label"]])


func _on_clear_pressed() -> void:
	var n := clear_ai()
	_set_status("Cleared %d AI mech(s)." % n)


func _on_back_pressed() -> void:
	GameManager.return_to_menu()
