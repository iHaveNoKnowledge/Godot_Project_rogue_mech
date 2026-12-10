extends Node
## PS2 LOOK VERIFY — the screen look installs once, under the HUD, and its shader loads.

const Ps2LookScript = preload("res://scripts/effects/ps2_look.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("PS2_LOOK OK: " + name)
	else:
		_fails += 1
		printerr("PS2_LOOK FAIL: " + name)


func _ready() -> void:
	var host := Node.new()
	add_child(host)

	var shader_res := load("res://shaders/ps2_look.gdshader") as Shader
	_check(shader_res != null, "the PS2 look shader loads")

	var layer: CanvasLayer = Ps2LookScript.install(host)
	_check(layer != null, "install returns a CanvasLayer")
	_check(layer != null and layer.layer < 0, "the look draws below every HUD layer (layer %d)" % (layer.layer if layer else 99))

	var again: CanvasLayer = Ps2LookScript.install(host)
	_check(again == layer, "installing twice returns the same layer")
	var layers := 0
	for c in host.get_children():
		if c is CanvasLayer:
			layers += 1
	_check(layers == 1, "only one look layer exists after two installs (%d)" % layers)

	var rect := layer.get_node_or_null("Ps2LookRect") as ColorRect if layer else null
	_check(rect != null, "the look layer holds a full-screen ColorRect")
	if rect != null:
		_check(rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the look does not block mouse input")
		var mat := rect.material as ShaderMaterial
		_check(mat != null and mat.shader == shader_res, "the rect uses the PS2 look shader")

	# Dither is pinned to screen pixels, so strong dither shimmers while the camera moves.
	# Godot does not expose float uniform defaults to scripts, so the default is read from source.
	var src := FileAccess.get_file_as_string("res://shaders/ps2_look.gdshader")
	var dither_decl := ""
	for line in src.split("\n"):
		if line.begins_with("uniform float dither_strength"):
			dither_decl = line
	_check(dither_decl.contains("= 0.3;"), "dither strength defaults to 0.3 so moving frames do not shimmer")
	# 3 px blocks made distant targets too soft to aim at; 2 px keeps a light PS2 grain without that cost.
	var block_decl := ""
	for line in src.split("\n"):
		if line.begins_with("uniform float block_px"):
			block_decl = line
	_check(block_decl.contains("= 2.0;"), "pixel blocks default to 2 px: a light PS2 grain that still lets enemies be aimed at")

	print("PS2_LOOK_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
