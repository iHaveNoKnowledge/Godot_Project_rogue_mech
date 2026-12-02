extends Node3D
## Training Room (ห้องซ้อม) — 3D sandbox with two modes, toggled by TAB:
##   UI mode   : cursor free, HUD clickable, mech and AI frozen. Spawn AI, customise the mech.
##   PLAY mode : cursor captured, HUD hidden, mech and AI active. TAB returns to UI mode.
## Terrain: walls, cover, a ledge and a raised platform (above mech height) with a ramp.
## Loadout (armor, frames, hand weapons) is sandbox-only and never writes campaign data.
## Falling out of the range returns the mech to the start point. Scene changes go through GameManager.

const AtmosphereScript = preload("res://scripts/arena/atmosphere_manager.gd")
const WeaponManagerScript = preload("res://scripts/mecha/weapon_manager.gd")

const TITLE_TEXT := "TRAINING  ROOM"
const BACK_TEXT := "BACK  TO  MENU"
const SPAWN_TEXT := "SPAWN  AI"
const CLEAR_TEXT := "CLEAR  AI"
const BARE_TEXT := "BARE  FRAME"
const NONE_TEXT := "NONE"
const IDLE_STATUS := "UI mode. Spawn AI, customise the mech, then press TAB to play."
const PLAY_STATUS := "PLAY mode. Press TAB to return to the UI."

const PLAYER_SCENE := "res://scenes/mecha/mecha_base.tscn"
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

var player_mecha: Node3D = null
var weapon_manager: Node3D = null
var spawned_ai: Array[Node3D] = []

var _hud_layer: CanvasLayer = null
var _camera: Node = null
var _play_mode := false

# Sandbox loadout state (slot -> index). Armor index 0 = bare frame; frame index picks eligible frame.
var _armor_options: Dictionary = {}
var _frame_options: Dictionary = {}
var _armor_choice: Dictionary = {}
var _frame_choice: Dictionary = {}
var _weapon_options: Array = []
var _hand_choice: Dictionary = {"left": 0, "right": 0}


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
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if _camera:
		_camera.set("is_mouse_captured", on)
	_set_actor_active(player_mecha, on)
	for ai in spawned_ai:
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
		_armor_choice[slot] = 1 if (_armor_options[slot] as Array).size() > 0 else 0
		_frame_choice[slot] = 0
	_weapon_options.clear()
	for path in list_stock_weapon_paths():
		var w := load(path) as WeaponPart
		if w:
			_weapon_options.append(w)


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.33, 0.34, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.72, 0.70, 1.0)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	AtmosphereScript.grade_environment(env)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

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
	var packed := load(PLAYER_SCENE) as PackedScene
	if packed == null:
		push_error("TrainingRoom: player mech scene missing")
		return
	player_mecha = packed.instantiate() as Node3D
	player_mecha.add_to_group("player")
	player_mecha.position = PLAYER_START
	add_child(player_mecha)

	# Sandbox WeaponManager. Left/right hands are set from the HAND pickers, never from GlobalData.
	weapon_manager = Node3D.new()
	weapon_manager.set_script(WeaponManagerScript)
	weapon_manager.name = "WeaponManager"
	player_mecha.add_child(weapon_manager)


## Dresses the player mech from the current sandbox picks. Returns false if no PartMeshManager.
func _apply_player_loadout() -> bool:
	if player_mecha == null:
		return false
	var pmm = player_mecha.get_node_or_null("PartMeshManager")
	if pmm == null or not pmm.has_method("refresh_from_loadout"):
		return false
	var armor_by_slot: Dictionary = {}
	var frame_by_slot: Dictionary = {}
	for slot in GlobalData.MECHA_SLOTS:
		var armor_list: Array = _armor_options.get(slot, [])
		var armor_idx := int(_armor_choice.get(slot, 0))
		if armor_idx > 0 and armor_idx - 1 < armor_list.size():
			armor_by_slot[slot] = armor_list[armor_idx - 1]
		var frame_list: Array = _frame_options.get(slot, [])
		var frame_idx := int(_frame_choice.get(slot, 0))
		if frame_idx >= 0 and frame_idx < frame_list.size():
			frame_by_slot[slot] = frame_list[frame_idx]
	pmm.refresh_from_loadout(build_loadout(armor_by_slot, frame_by_slot))
	_refresh_player_frame()
	_refresh_player_frame.call_deferred()
	return true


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


## Sets the armor pick for a slot (0 = bare frame). Returns false for an invalid slot or index.
func set_armor_choice(slot: String, option_index: int) -> bool:
	if not _armor_options.has(slot):
		return false
	var count: int = (_armor_options[slot] as Array).size()
	if option_index < 0 or option_index > count:
		return false
	_armor_choice[slot] = option_index
	return _apply_player_loadout()


## Sets the frame pick for a slot. Returns false for an invalid slot or index.
func set_frame_choice(slot: String, frame_index: int) -> bool:
	if not _frame_options.has(slot):
		return false
	var count: int = (_frame_options[slot] as Array).size()
	if frame_index < 0 or frame_index >= count:
		return false
	_frame_choice[slot] = frame_index
	return _apply_player_loadout()


## Equips a stock weapon in "left" or "right" (0 = empty hand). Returns false on bad input.
func set_hand_weapon(hand: String, option_index: int) -> bool:
	if hand != "left" and hand != "right":
		return false
	if option_index < 0 or option_index > _weapon_options.size():
		return false
	if weapon_manager == null:
		return false
	var weapon: WeaponPart = null
	if option_index > 0:
		# Duplicate so each hand owns its own ammo core (WeaponManager keys cores by instance).
		weapon = (_weapon_options[option_index - 1] as WeaponPart).duplicate() as WeaponPart
	if hand == "left":
		weapon_manager.set("left_hand", weapon)
	else:
		weapon_manager.set("right_hand", weapon)
	_hand_choice[hand] = option_index
	if weapon:
		var core = weapon_manager.call("_core_for_weapon", weapon)
		if core:
			core.ammo = weapon.max_ammo
		weapon_manager.call("add_battle_reserve", weapon.get_ammo_type(), SANDBOX_AMMO_RESERVE)
	if weapon_manager.has_method("_enforce_two_hand_grip"):
		weapon_manager.call("_enforce_two_hand_grip")
	weapon_manager.call("_update_weapon_visuals")
	return true


## Number of visible mesh instances on the player mech: the slot sockets (Head/Body/Arm/Leg) plus,
## on a skinned frame, the skinned frame model (it draws the frame the sockets hide).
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

		list.add_child(_caption("FRAME"))
		var frame_pick := OptionButton.new()
		var frame_list: Array = _frame_options.get(slot, [])
		for i in frame_list.size():
			frame_pick.add_item(str((frame_list[i] as Dictionary).get("name", "Frame %d" % (i + 1))), i)
		if frame_list.size() > 0:
			frame_pick.select(int(_frame_choice.get(slot, 0)))
		frame_pick.item_selected.connect(_on_frame_selected.bind(slot))
		list.add_child(frame_pick)


func _on_hand_selected(index: int, hand: String) -> void:
	if set_hand_weapon(hand, index):
		_set_status("%s hand updated." % hand.capitalize())
	else:
		_set_status("Weapon change rejected.")


func _on_armor_selected(index: int, slot: String) -> void:
	if set_armor_choice(slot, index):
		_set_status("%s armor updated." % str(SLOT_LABELS.get(slot, slot)))
	else:
		_set_status("Armor change rejected.")


func _on_frame_selected(index: int, slot: String) -> void:
	if set_frame_choice(slot, index):
		_set_status("%s frame updated." % str(SLOT_LABELS.get(slot, slot)))
	else:
		_set_status("Frame change rejected.")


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
