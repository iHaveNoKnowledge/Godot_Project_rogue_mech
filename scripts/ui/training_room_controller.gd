extends Node3D
## Training Room (ห้องซ้อม) — 3D sandbox.
## Spawns the player's mech on a flat range and lets the player place AI pilot mechs
## (archetype + behaviour trait) in front of it. Free-play combat sim per GDD §1.1.
## Scene changes go through GameManager; the room itself owns only its transient UI/spawns.

const TITLE_TEXT := "TRAINING  ROOM"
const BACK_TEXT := "BACK  TO  MENU"
const SPAWN_TEXT := "SPAWN  AI"
const CLEAR_TEXT := "CLEAR  AI"
const IDLE_STATUS := "Pick an AI type and behaviour, then SPAWN. Camera unlock key toggles the mouse."

const PLAYER_SCENE := "res://scenes/mecha/mecha_base.tscn"
const CAMERA_SCENE := "res://scenes/camera/mecha_camera.tscn"
const PLAYER_START := Vector3(0.0, 0.5, 8.0)
const SPAWN_CENTER := Vector3(0.0, 0.5, -12.0)
const SPAWN_SPACING := 4.5
const SPAWN_COLUMNS := 3
const MAX_SPAWN_COUNT := 4
const RANGE_SIZE := Vector3(120.0, 0.2, 120.0)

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

var title_label: Label = null
var status_label: Label = null
var archetype_pick: OptionButton = null
var behavior_pick: OptionButton = null
var count_spin: SpinBox = null
var spawn_button: Button = null
var clear_button: Button = null
var back_button: Button = null

var player_mecha: Node3D = null
var spawned_ai: Array[Node3D] = []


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


func _ready() -> void:
	_build_world()
	_spawn_player()
	_build_hud()
	_set_status(IDLE_STATUS)


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.17, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.47, 0.45, 1.0)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	sun.light_energy = 1.2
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
	ground_mat.albedo_color = Color(0.32, 0.35, 0.33, 1.0)
	ground_mat.roughness = 0.95
	box_mesh.material = ground_mat
	mesh.mesh = box_mesh
	mesh.position = Vector3(0.0, -0.1, 0.0)
	ground.add_child(mesh)
	add_child(ground)

	var camera_scene := load(CAMERA_SCENE) as PackedScene
	if camera_scene:
		var camera := camera_scene.instantiate()
		add_child(camera)
		# Cursor starts free so the HUD is clickable; camera_unlock toggles capture for aiming.
		camera.set("is_mouse_captured", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _spawn_player() -> void:
	var packed := load(PLAYER_SCENE) as PackedScene
	if packed == null:
		push_error("TrainingRoom: player mech scene missing")
		return
	player_mecha = packed.instantiate() as Node3D
	player_mecha.add_to_group("player")
	player_mecha.position = PLAYER_START
	add_child(player_mecha)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	panel.custom_minimum_size = Vector2(300, 0)
	layer.add_child(panel)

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


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	return l


func _set_status(text: String) -> void:
	if status_label:
		status_label.text = text


## Spawns `count` AI mechs of the selected archetype and behaviour. Returns the spawned nodes.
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
