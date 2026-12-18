extends Node

## Verifies the whole-game theme (Mono Tactical v2, "style 13"):
##   - project theme/custom points at main_theme.tres and it loads
##   - main_theme.tres matches MonoTacticalStyle.build_theme() (regenerate with
##     tools/build_main_theme.gd after changing the style)
##   - panels are chamfered, buttons skewed and invert to white on hover
##   - the type variations screens rely on exist
##   - the v1 font aliases still resolve
## Run: godot --headless --path . res://test/unit/mono_tactical_theme_verify.tscn

var _fails := 0
var _checks := 0


func _ready() -> void:
	_verify()
	print("mono_tactical_theme_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		push_error("FAIL: " + label)
		print("FAIL: " + label)


func _verify() -> void:
	var path := str(ProjectSettings.get_setting("gui/theme/custom", ""))
	_check(path == "res://resources/theme/main_theme.tres", "project theme is main_theme.tres")
	var t := load(path) as Theme
	_check(t != null, "main_theme.tres loads as a Theme")
	if t == null:
		return
	var built := MonoTacticalStyle.build_theme()

	var p := t.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	_check(p != null and p.bg_color.is_equal_approx(MonoTacticalStyle.SURFACE), "PanelContainer uses SURFACE")
	_check(p != null and p.corner_radius_top_left == MonoTacticalStyle.CUT_PANEL and p.corner_radius_bottom_right == MonoTacticalStyle.CUT_PANEL and p.corner_radius_top_right == 0 and p.corner_detail == 1, "panels are chamfered")
	var bn := t.get_stylebox("normal", "Button") as StyleBoxFlat
	var bh := t.get_stylebox("hover", "Button") as StyleBoxFlat
	_check(bn != null and is_equal_approx(bn.skew.x, MonoTacticalStyle.BUTTON_SKEW), "buttons are skewed")
	_check(bh != null and bh.bg_color.is_equal_approx(MonoTacticalStyle.INVERT), "buttons invert to white on hover")
	_check(t.get_color("font_color", "Label").is_equal_approx(MonoTacticalStyle.TEXT_MAIN), "labels default to TEXT_MAIN")

	for v in ["PrimaryButton", "GhostButton", "DangerButton", "ValkyrionButton", "TabOnButton",
			"TitleLabel", "HeadingLabel", "SectionLabel", "MutedLabel", "ValueLabel",
			"CardPanel", "RaisedPanel", "ValkyrionPanel", "ScrimPanel", "ClearPanel"]:
		_check(t.is_type_variation(v, t.get_type_variation_base(v)) and t.get_type_variation_base(v) != &"", "variation %s exists" % v)
	for v in ["Button", "PrimaryButton", "GhostButton", "DangerButton"]:
		var sb := t.get_stylebox("normal", v) as StyleBoxFlat
		_check(sb != null and sb.border_color.a > 0.0 and sb.border_width_left > 0 and is_equal_approx(sb.skew.x, MonoTacticalStyle.BUTTON_SKEW), "%s has the shared skewed frame" % v)
	var vk := t.get_stylebox("normal", "ValkyrionButton") as StyleBoxFlat
	_check(vk != null and vk.bg_color.is_equal_approx(MonoTacticalStyle.VALKYRION), "ValkyrionButton is cyan")

	_check(t.get_font("medium", "ChakraPetch") != null, "v1 alias ChakraPetch/medium still resolves")
	_check(t.get_font("display", "Orbitron") != null, "Orbitron display font is in the theme")

	# Saved theme is in step with the code.
	for pair in [["panel", "PanelContainer"], ["normal", "Button"], ["hover", "Button"], ["panel", "ItemList"], ["normal", "LineEdit"]]:
		var a := t.get_stylebox(pair[0], pair[1]) as StyleBoxFlat
		var b := built.get_stylebox(pair[0], pair[1]) as StyleBoxFlat
		_check(a != null and b != null and a.bg_color.is_equal_approx(b.bg_color) and a.border_color.is_equal_approx(b.border_color),
			"main_theme.tres %s/%s matches build_theme() (run tools/build_main_theme.gd)" % [pair[1], pair[0]])

	# Contrast: muted text must stay readable on the surfaces.
	_check(_contrast(MonoTacticalStyle.TEXT_MUTED, MonoTacticalStyle.SURFACE) >= 4.5, "TEXT_MUTED on SURFACE >= 4.5:1")
	_check(_contrast(MonoTacticalStyle.TEXT_MAIN, MonoTacticalStyle.SURFACE_RAISED) >= 7.0, "TEXT_MAIN on SURFACE_RAISED >= 7:1")


func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)
