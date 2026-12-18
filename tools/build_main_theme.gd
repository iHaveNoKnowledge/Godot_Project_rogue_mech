extends SceneTree

## Regenerates resources/theme/main_theme.tres (the project theme) from
## MonoTacticalStyle.build_theme(). Run after changing MonoTacticalStyle:
##   godot --headless --path . --script res://tools/build_main_theme.gd

const OUT := "res://resources/theme/main_theme.tres"


func _init() -> void:
	var t: Theme = MonoTacticalStyle.build_theme()
	t.take_over_path(OUT)
	var err := ResourceSaver.save(t, OUT)
	if err != OK:
		push_error("build_main_theme: save failed (%d)" % err)
		quit(1)
		return
	print("build_main_theme: wrote ", OUT)
	quit(0)
