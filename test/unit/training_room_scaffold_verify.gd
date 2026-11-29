extends Node
## Verifies the Training Room scaffold: the scene instantiates with a title, status and back
## button, the back button text is correct, and GameManager exposes enter_training_room().

const TRAINING_SCENE := "res://scenes/training/training_room.tscn"

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("TRAINING_OK: " + test_name)
	else:
		_fails += 1
		printerr("TRAINING_FAIL: " + test_name)


func _ready() -> void:
	var packed := load(TRAINING_SCENE) as PackedScene
	_check(packed != null, "training room scene loads")
	if packed:
		var room := packed.instantiate()
		add_child(room)
		_check(room.get("title_label") != null, "title label is built")
		_check(room.get("status_label") != null and "UNDER CONSTRUCTION" in room.status_label.text,
			"status label marks the room as under construction")
		_check(room.get("back_button") != null and room.back_button.text == "BACK  TO  MENU",
			"back button is built with the expected text")
		room.queue_free()

	_check(GameManager.has_method("enter_training_room"), "GameManager exposes enter_training_room()")

	print("TRAINING SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("TRAINING PASS" if _fails == 0 else "TRAINING FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
