extends Node
## Verifies the dusty field-grade in AtmosphereManager: colour desaturation/value helpers and
## the Environment adjustment targets (saturation, contrast, brightness, exposure).

const AtmosphereManagerScript = preload("res://scripts/arena/atmosphere_manager.gd")

var _checks := 0
var _fails := 0


func _check(cond: bool, test_name: String) -> void:
	_checks += 1
	if cond:
		print("ATMO_GRADE_OK: " + test_name)
	else:
		_fails += 1
		printerr("ATMO_GRADE_FAIL: " + test_name)


func _chroma(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))


func _ready() -> void:
	var vivid_sky := Color(0.28, 0.52, 0.88, 1.0)

	var untouched: Color = AtmosphereManagerScript.grade_color(vivid_sky, 0.0, 1.0)
	_check(untouched.is_equal_approx(vivid_sky), "desaturation 0 / scale 1 leaves colour unchanged")

	var grey: Color = AtmosphereManagerScript.grade_color(vivid_sky, 1.0, 1.0)
	_check(is_equal_approx(grey.r, grey.g) and is_equal_approx(grey.g, grey.b),
		"desaturation 1 yields neutral grey")

	var graded: Color = AtmosphereManagerScript.grade_color(vivid_sky, 0.40, 1.0)
	_check(_chroma(graded) < _chroma(vivid_sky) * 0.7,
		"desaturation 0.40 cuts chroma by at least 30%% (%.3f -> %.3f)" % [_chroma(vivid_sky), _chroma(graded)])

	var lum_before := vivid_sky.get_luminance()
	var lum_after := graded.get_luminance()
	_check(absf(lum_before - lum_after) < 0.02,
		"desaturation keeps perceived luminance (%.3f vs %.3f)" % [lum_before, lum_after])

	var dimmed: Color = AtmosphereManagerScript.grade_color(Color(0.5, 0.4, 0.2, 1.0), 0.0, 0.5)
	_check(is_equal_approx(dimmed.r, 0.25) and is_equal_approx(dimmed.g, 0.2) and is_equal_approx(dimmed.b, 0.1),
		"value scale 0.5 halves RGB")

	var translucent: Color = AtmosphereManagerScript.grade_color(Color(0.3, 0.6, 0.9, 0.4), 0.5, 0.9)
	_check(is_equal_approx(translucent.a, 0.4), "alpha is preserved by grade_color")

	var env := Environment.new()
	AtmosphereManagerScript.grade_environment(env)
	_check(env.adjustment_enabled, "grade_environment enables colour adjustment")
	_check(is_equal_approx(env.adjustment_saturation, AtmosphereManagerScript.GRADE_ADJ_SATURATION)
		and env.adjustment_saturation < 0.85,
		"grade_environment desaturates the frame (saturation < 0.85)")
	_check(is_equal_approx(env.adjustment_brightness, 1.0),
		"grade_environment keeps brightness neutral (grade is colour style, not lighting)")
	_check(env.adjustment_contrast > 1.0, "grade_environment adds contrast above 1.0")
	_check(is_equal_approx(env.tonemap_exposure, AtmosphereManagerScript.GRADE_TONEMAP_EXPOSURE)
		and env.tonemap_exposure >= 1.0,
		"grade_environment does not darken tonemap exposure (>= 1.0)")

	print("ATMO_GRADE SUMMARY: %d checks, %d failed" % [_checks, _fails])
	print("ATMO_GRADE PASS" if _fails == 0 else "ATMO_GRADE FAIL")
	get_tree().quit(0 if _fails == 0 else 1)
