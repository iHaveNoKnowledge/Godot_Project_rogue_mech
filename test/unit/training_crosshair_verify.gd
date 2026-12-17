extends Node
## TRAINING CROSSHAIR VERIFY — the training room shows the aim reticle in play mode only.

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"
const CROSSHAIR_SCRIPT := "res://scripts/ui/crosshair.gd"

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("TRAINING_CROSSHAIR OK: " + name)
	else:
		_fails += 1
		printerr("TRAINING_CROSSHAIR FAIL: " + name)


func _find_crosshair(root: Node) -> CanvasLayer:
	for c in root.get_children():
		if c is CanvasLayer and c.get_script() != null and c.get_script().resource_path == CROSSHAIR_SCRIPT:
			return c
	return null


func _ready() -> void:
	var room := (load(TRAINING_SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in 3:
		await get_tree().process_frame

	var cross := _find_crosshair(room)
	_check(cross != null, "the training room has a crosshair")
	if cross != null:
		_check(not room.is_play_mode() and not cross.visible, "the crosshair is hidden while editing (UI mode)")
		room._set_play_mode(true)
		_check(cross.visible, "the crosshair shows once play mode starts")
		room._set_play_mode(false)
		_check(not cross.visible, "the crosshair hides again when play mode ends")

	print("TRAINING_CROSSHAIR_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
