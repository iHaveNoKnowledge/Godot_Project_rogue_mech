extends Node
## Verifies that the CORE BREACH countdown popup is shown only for the player's own mech,
## and that toggling play mode in the training room does not crash when an AI dummy has
## already been freed (the pasted "previously freed" error).

const PlayerHealthScript = preload("res://scripts/mecha/mecha_health.gd")
const EnemyHealthScript = preload("res://scripts/mecha/enemy_health.gd")
const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("BREACH_POPUP_OK: " + test_name)
	else:
		_fails += 1
		printerr("BREACH_POPUP_FAIL: " + test_name)


func _breach_layer_for(is_player_mech: bool) -> Node:
	var mecha := Node3D.new()
	add_child(mecha)
	# Use the real class for each side: _init_parts() sets is_player itself.
	var health = PlayerHealthScript.new() if is_player_mech else EnemyHealthScript.new()
	mecha.add_child(health)
	health._init_parts()
	# Starts the sequence. The popup spawn runs before the first await, so it is checked
	# synchronously. The coroutine keeps running and is cut off when the test quits.
	health._start_core_breach_sequence()
	var layer := mecha.get_node_or_null("BreachCountdown")
	return layer


func _ready() -> void:
	# Another mech's core breach: no popup on the player's screen.
	var enemy_layer := _breach_layer_for(false)
	_check(enemy_layer == null, "enemy core breach shows no CORE BREACH popup")

	# A mecha_base.tscn mech spawned as an enemy (convoy ambush tags it "enemy") uses the
	# shared mecha_health.gd script. It must not be treated as the player's mech.
	var convoy := Node3D.new()
	convoy.add_to_group("enemy")
	add_child(convoy)
	var convoy_health = PlayerHealthScript.new()
	convoy.add_child(convoy_health)
	convoy_health._init_parts()
	_check(convoy_health.is_player == false, "mecha_base mech tagged enemy is not the player's mech")
	convoy_health._start_core_breach_sequence()
	_check(convoy.get_node_or_null("BreachCountdown") == null, "mecha_base enemy shows no CORE BREACH popup")

	# A friendly squad mech tagged after it enters the tree (war pilot agent does this).
	# Its destruction must not run the player's path, so the flag is settled at death.
	var squad := Node3D.new()
	add_child(squad)
	var squad_health = PlayerHealthScript.new()
	squad.add_child(squad_health)
	squad_health._init_parts()
	squad.add_to_group("friendly")
	squad_health._on_mecha_destroyed()
	_check(squad_health.is_player == false, "friendly squad mech tagged after entry is not the player's at death")
	_check(squad.get_node_or_null("BreachCountdown") == null, "friendly squad mech shows no CORE BREACH popup")

	# The player's own mech: the popup is shown.
	var player_layer := _breach_layer_for(true)
	_check(player_layer != null, "player core breach shows the CORE BREACH popup")

	# Play-mode toggle with a freed AI dummy still in the list must not error.
	var packed: PackedScene = load(TRAINING_SCENE)
	_check(packed != null, "training room scene loads")
	if packed != null:
		var room := packed.instantiate()
		add_child(room)
		var dead := Node3D.new()
		room.spawned_ai.append(dead)
		dead.free()
		room._set_play_mode(true)
		room._set_play_mode(false)
		_check(true, "play-mode toggle survives a freed AI dummy in spawned_ai")

	print("CORE_BREACH_POPUP_SCOPE_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
