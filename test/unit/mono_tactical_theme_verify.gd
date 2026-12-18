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
	_verify_to_panel()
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

	var p := t.get_stylebox("panel", "PanelContainer") as MonoPanelStyle
	_check(p != null, "PanelContainer uses MonoPanelStyle (gradient panel)")
	if p != null:
		_check(Color(p.fill, 1.0).is_equal_approx(MonoTacticalStyle.SURFACE), "panel fill is SURFACE")
		_check(is_equal_approx(p.fill.a, MonoTacticalStyle.PANEL_ALPHA), "panels are %d%% opaque" % int(MonoTacticalStyle.PANEL_ALPHA * 100))
		_check(p.fill_top().get_luminance() > p.fill_bottom().get_luminance(), "panel fill fades from a lighter top to a darker bottom")
		_check(p.cut == MonoTacticalStyle.CUT_PANEL and p.cut_top_left and p.cut_bottom_right, "panels are chamfered top-left / bottom-right")
		var pts := p.outline(Rect2(0, 0, 200, 100))
		var c := float(MonoTacticalStyle.CUT_PANEL)
		_check(pts.size() == 6 and pts[0] == Vector2(0, c) and pts[1] == Vector2(c, 0), "chamfer is a shallow 45-degree cut at the top-left")
		_check(p.cut_for(Vector2(40, 16)) < c, "chamfer shrinks on small panels")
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
	_check(vk != null and not vk.bg_color.is_equal_approx(MonoTacticalStyle.VALKYRION), "ValkyrionButton stays grey (no cyan in the chrome)")
	var vp := t.get_stylebox("panel", "ValkyrionPanel") as MonoPanelStyle
	_check(vp != null and vp.glow_size == 0, "ValkyrionPanel has no glow")

	_check(t.get_font("medium", "ChakraPetch") != null, "v1 alias ChakraPetch/medium still resolves")
	_check(t.get_font("display", "Orbitron") != null, "Orbitron display font is in the theme")

	# Saved theme is in step with the code.
	var bp := built.get_stylebox("panel", "PanelContainer") as MonoPanelStyle
	_check(p != null and bp != null and p.fill.is_equal_approx(bp.fill) and p.border_color.is_equal_approx(bp.border_color) and is_equal_approx(p.lift, bp.lift),
		"main_theme.tres PanelContainer/panel matches build_theme() (run tools/build_main_theme.gd)")
	for pair in [["normal", "Button"], ["hover", "Button"], ["panel", "ItemList"], ["normal", "LineEdit"]]:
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


# to_panel: interface chrome becomes a gradient panel, meaning boxes don't.
func _verify_to_panel() -> void:
	var chrome := StyleBoxFlat.new()
	chrome.bg_color = Color(MonoTacticalStyle.SURFACE, 0.96)
	chrome.border_color = MonoTacticalStyle.HAIRLINE
	chrome.set_border_width_all(2)
	chrome.content_margin_left = 7
	var out := MonoTacticalStyle.to_panel(chrome)
	_check(out is MonoPanelStyle, "to_panel converts a dark grey StyleBoxFlat")
	if out is MonoPanelStyle:
		_check(is_equal_approx(out.fill.a, MonoTacticalStyle.PANEL_ALPHA), "to_panel caps opacity at PANEL_ALPHA")
		_check(out.border_width == 2, "to_panel keeps border width")
		_check(is_equal_approx(out.content_margin_left, MonoTacticalStyle.PAD_PANEL_X), "to_panel raises a tight margin to PAD_PANEL_X")
		_check(out.content_margin_top >= MonoTacticalStyle.PAD_PANEL_Y, "to_panel gives a panel at least PAD_PANEL_Y vertical padding")
	var roomy := StyleBoxFlat.new()
	roomy.bg_color = Color(MonoTacticalStyle.SURFACE, 0.96)
	roomy.content_margin_left = 24
	var roomy_out := MonoTacticalStyle.to_panel(roomy)
	if roomy_out is MonoPanelStyle:
		_check(is_equal_approx(roomy_out.content_margin_left, 24.0), "to_panel keeps margins that are already roomy")
		_check(roomy_out.border_width >= 1, "to_panel gives a borderless panel a hairline")
	var theme := MonoTacticalStyle.build_theme()
	_check(theme.get_constant("separation", "VBoxContainer") == MonoTacticalStyle.GAP, "theme VBox separation uses GAP")
	_check(theme.get_constant("separation", "HBoxContainer") >= MonoTacticalStyle.GAP, "theme HBox separation is at least GAP")
	var tab := Button.new()
	MonoTacticalStyle.style_tab(tab, false)
	var tab_sb := tab.get_theme_stylebox("normal")
	_check(tab_sb != null and is_equal_approx(tab_sb.content_margin_left, MonoTacticalStyle.TAB_PAD_X), "style_tab pads tabs by TAB_PAD_X")
	tab.free()
	# Skewed shapes stay inside their rect (slanted corners never cross a border).
	var sk := MonoTacticalStyle.skewed(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE)
	var lean_44 := MonoTacticalStyle.BUTTON_SKEW * 44.0 * 0.5
	_check(-sk.expand_margin_left >= lean_44 and -sk.expand_margin_right >= lean_44, "skewed() insets enough for a 44px button")
	_check(is_equal_approx(MonoTacticalStyle.skew_inset_for(28), ceilf(MonoTacticalStyle.BUTTON_SKEW * 14.0)), "skew_inset_for matches the lean of a 28px chip")
	var chip := MonoTacticalStyle.skewed(Color.RED, Color.WHITE, 3.0)
	_check(is_equal_approx(chip.expand_margin_left, -3.0), "skewed() takes a custom inset")
	var btn_sb := MonoTacticalStyle.build_theme().get_stylebox("normal", "Button") as StyleBoxFlat
	_check(btn_sb != null and btn_sb.expand_margin_left < 0.0, "theme Button style is pulled inside its rect")
	var warn := StyleBoxFlat.new()
	warn.bg_color = Color(0.4, 0.05, 0.05, 0.9)
	_check(MonoTacticalStyle.to_panel(warn) == warn, "to_panel leaves a red warning box alone")
