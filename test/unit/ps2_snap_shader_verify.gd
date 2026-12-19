extends Node
## Unit test for the PS2 vertex-snap option on mecha_master_pbr.gdshader (plan Step 5).
## Checks the shader compiles, exposes snap_resolution with default 0 (off), and that
## a ShaderMaterial with snapping set keeps its value.

var _checks := 0
var _fails := 0


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PS2_SNAP OK: %s" % message)
	else:
		_fails += 1
		push_error("PS2_SNAP FAIL: %s" % message)


func _ready() -> void:
	var shader := load("res://shaders/mecha_master_pbr.gdshader") as Shader
	_check(shader != null, "master PBR shader loads")
	if shader:
		var found := false
		for u in shader.get_shader_uniform_list():
			if str(u.get("name", "")) == "snap_resolution":
				found = true
		_check(found, "snap_resolution uniform exists")
		# Godot 4.6 does not expose float uniform defaults to scripts, so the default is
		# checked against the shader source declaration (source check, not a render check).
		var src := FileAccess.get_file_as_string("res://shaders/mecha_master_pbr.gdshader")
		var decl := ""
		for line in src.split("\n"):
			if line.begins_with("uniform float snap_resolution"):
				decl = line
		_check(decl.contains("= 0.0"), "snap_resolution declared with default 0.0 in source (off)")

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("snap_resolution", 220.0)
	_check(is_equal_approx(float(mat.get_shader_parameter("snap_resolution")), 220.0),
		"snap_resolution can be set on a material")

	print("PS2_SNAP SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("PS2_SNAP PASS" if _fails == 0 else "PS2_SNAP FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
