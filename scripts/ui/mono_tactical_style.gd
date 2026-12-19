class_name MonoTacticalStyle
extends RefCounted

## ---------------------------------------------------------------------------
## MONO TACTICAL v2 — the one look of every screen in the game ("style 13").
##
## Cool near-black see-through panels that fade from a lighter top-left,
## 1px hairlines, chamfered panel corners, skewed
## (parallelogram) buttons that invert to white on hover, Orbitron headings
## over Chakra Petch text, faint fading rules.
##
## Colour rules:
##   * Chrome (panels, buttons, text) is grey only — the tokens below.
##   * Faction colours are accents only (a block border, a token ring).
##   * Meaning colours (DANGER / WARN / OK) are for state, never decoration.
##   * No glow or colour for Valkyrion in the chrome: one grey family. The
##     VALKYRION cyan token is only the T3 tier colour in part lists.
##
## Single owner of these tokens and of the project theme
## (resources/theme/main_theme.tres is generated from build_theme() by
## tools/build_main_theme.gd). Screens read them, they do not redefine them.
## Prefer theme type variations (PrimaryButton, SectionLabel, ...) over
## per-node overrides.
## ---------------------------------------------------------------------------

# ── Surfaces & lines (cool grey, ~5% blue) ──
const BG := Color(0.051, 0.055, 0.063, 1.0)              # #0D0E10
const SURFACE := Color(0.082, 0.090, 0.102, 1.0)         # #15171A
const SURFACE_RAISED := Color(0.114, 0.125, 0.141, 1.0)  # #1D2024
const HAIRLINE := Color(0.227, 0.247, 0.275, 1.0)        # #3A3F46
const HAIRLINE_STRONG := Color(0.420, 0.443, 0.471, 1.0) # #6B7178
const TEXT_MAIN := Color(0.906, 0.918, 0.933, 1.0)       # #E7EAEE
const TEXT_MUTED := Color(0.553, 0.576, 0.608, 1.0)      # #8D939B
const TEXT_DISABLED := Color(0.32, 0.34, 0.37, 1.0)
const INVERT := TEXT_MAIN
const INVERT_TEXT := BG
const GRID := Color(1, 1, 1, 0.035)
const SCRIM := Color(0.0, 0.0, 0.0, 0.55)

# ── Meaning colours (state only) ──
const DANGER := Color(0.898, 0.282, 0.302, 1.0)  # #E5484D
const WARN := Color(0.961, 0.647, 0.141, 1.0)    # #F5A524
const OK := Color(0.275, 0.765, 0.482, 1.0)      # #46C37B

# ── Valkyrion reward glow ──
const VALKYRION := Color(0.369, 0.906, 1.0, 1.0)         # #5EE7FF
const VALKYRION_DIM := Color(0.369, 0.906, 1.0, 0.55)
const VALKYRION_TINT := Color(0.369, 0.906, 1.0, 0.06)
const VALKYRION_TEXT := Color(0.020, 0.031, 0.059, 1.0)  # #05080F

# ── Shape ──
const CUT_PANEL := 10       # chamfer on panel top-left / bottom-right ("/", like the buttons)
const CUT_SMALL := 6
const PANEL_ALPHA := 0.8    # panels and cards are slightly see-through

# ── Spacing ──
const PAD_SCREEN := 16      # gap between UI and the screen edge
const PAD_PANEL_X := 12     # minimum padding inside a panel, left / right
const PAD_PANEL_Y := 8      # minimum padding inside a panel, top / bottom
const GAP := 8              # gap between sibling controls (buttons, cards)
const TAB_PAD_X := 12       # side padding inside a tab (buttons use 18)
const PANEL_LIFT := 0.06    # top-left of a panel fill is this much lighter
const BUTTON_SKEW := 0.22   # parallelogram lean of buttons and tabs
## Godot draws a skewed StyleBoxFlat leaning past its rect by BUTTON_SKEW *
## height / 2 on each side. Skewed boxes are pulled in by this much so the
## slanted corners stay inside the button (covers buttons up to ~54px tall)
## and never cross a window border.
const SKEW_INSET := 6

# ── Fonts ──
const FONT_REGULAR: Font = preload("res://resources/fonts/ChakraPetch-Regular.ttf")
const FONT_MEDIUM: Font = preload("res://resources/fonts/ChakraPetch-Medium.ttf")
const FONT_SEMIBOLD: Font = preload("res://resources/fonts/ChakraPetch-SemiBold.ttf")
const FONT_BOLD: Font = preload("res://resources/fonts/ChakraPetch-Bold.ttf")
const FONT_LIGHT: Font = preload("res://resources/fonts/ChakraPetch-Light.ttf")
const FONT_ITALIC: Font = preload("res://resources/fonts/ChakraPetch-Italic.ttf")
const FONT_BOLD_ITALIC: Font = preload("res://resources/fonts/ChakraPetch-BoldItalic.ttf")
const FONT_MEDIUM_ITALIC: Font = preload("res://resources/fonts/ChakraPetch-MediumItalic.ttf")
const FONT_LIGHT_ITALIC: Font = preload("res://resources/fonts/ChakraPetch-LightItalic.ttf")
const FONT_SEMIBOLD_ITALIC: Font = preload("res://resources/fonts/ChakraPetch-SemiBoldItalic.ttf")
const ORBITRON_FILE: Font = preload("res://resources/fonts/Orbitron-Variable.ttf")

const WGHT_TAG := 2003265652  # OpenType 'wght'

static var _display_bold: FontVariation = null
static var _display_medium: FontVariation = null


## Orbitron 700, wide tracking: screen titles.
static func display_font() -> Font:
	if _display_bold == null:
		_display_bold = FontVariation.new()
		_display_bold.base_font = ORBITRON_FILE
		_display_bold.variation_opentype = {WGHT_TAG: 700}
		_display_bold.spacing_glyph = 4
	return _display_bold


## Orbitron 500, tracked: section labels, buttons, tabs.
static func display_font_medium() -> Font:
	if _display_medium == null:
		_display_medium = FontVariation.new()
		_display_medium.base_font = ORBITRON_FILE
		_display_medium.variation_opentype = {WGHT_TAG: 500}
		_display_medium.spacing_glyph = 2
	return _display_medium


# ---------------------------------------------------------------------------
# StyleBoxes
# ---------------------------------------------------------------------------

## One StyleBoxFlat: square, 1px border, no shadow. (v1 API, still used for
## rows, fields and swatches.)
static func box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## A panel: chamfered top-left and bottom-right corners (cuts run "/", the
## same lean as the skewed buttons), a fill that fades from a lighter top-left
## to a darker bottom-right, see-through at PANEL_ALPHA, and a hairline.
static func panel(bg: Color = SURFACE, border: Color = HAIRLINE, cut: int = CUT_PANEL, alpha: float = PANEL_ALPHA) -> MonoPanelStyle:
	var s := MonoPanelStyle.new()
	s.fill = Color(bg.r, bg.g, bg.b, alpha)
	s.lift = PANEL_LIFT
	s.border_color = border
	s.border_width = 1
	s.cut = cut
	return s


## The modal card (darkest surface, strong hairline, bigger cut).
static func card(cut: int = 14) -> MonoPanelStyle:
	var s := panel(BG, HAIRLINE_STRONG, cut)
	s.lift = PANEL_LIFT * 1.2
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	return s


## Valkyrion-grade panel. The UI stays one grey family (no cyan, no glow),
## so this is the raised panel with a strong hairline. Kept as its own entry
## so screens that mark Valkyrion parts don't need to change.
static func valkyrion_panel(cut: int = CUT_PANEL) -> MonoPanelStyle:
	return panel(SURFACE_RAISED, HAIRLINE_STRONG, cut)


## Turns a screen's own StyleBoxFlat into the v2 panel when it is interface
## chrome (a dark grey surface): keeps its border colour, border width and
## margins, adds the chamfer and gradient. Any other box — a red warning, a
## tier-tinted row, a bright fill — comes back unchanged.
static func to_panel(sb: StyleBox) -> StyleBox:
	if not (sb is StyleBoxFlat):
		return sb
	var f := sb as StyleBoxFlat
	if not f.draw_center or f.bg_color.a < 0.05:
		return sb
	var c := f.bg_color
	if c.s > 0.35 or c.v > 0.30:
		return sb
	var p := panel(Color(c.r, c.g, c.b, 1.0), f.border_color, CUT_PANEL, minf(c.a, PANEL_ALPHA))
	p.border_width = maxi(maxi(f.border_width_left, f.border_width_right), maxi(f.border_width_top, f.border_width_bottom))
	if p.border_width == 0 or f.border_color.a < 0.05:
		# Every panel in the theme has a hairline.
		p.border_width = 1
		p.border_color = HAIRLINE
	# Text never sits on the hairline: at least PAD_PANEL_X / PAD_PANEL_Y inside.
	p.content_margin_left = maxf(f.content_margin_left, PAD_PANEL_X)
	p.content_margin_right = maxf(f.content_margin_right, PAD_PANEL_X)
	p.content_margin_top = maxf(f.content_margin_top, PAD_PANEL_Y)
	p.content_margin_bottom = maxf(f.content_margin_bottom, PAD_PANEL_Y)
	return p


## A parallelogram (skewed) box for buttons and tabs.
## `inset` pulls the slanted shape inside the rect; the default fits buttons up
## to ~54px tall. Small chips can pass skew_inset_for(height) instead.
static func skewed(bg: Color, border: Color, inset: float = SKEW_INSET) -> StyleBoxFlat:
	var s := box(bg, border)
	s.skew = Vector2(BUTTON_SKEW, 0.0)
	s.anti_aliasing = true
	s.expand_margin_left = -inset
	s.expand_margin_right = -inset
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	return s


## The inset that keeps a skewed box of this height inside its rect.
static func skew_inset_for(height: float) -> float:
	return ceilf(BUTTON_SKEW * height * 0.5)


## Full-screen dim behind a modal.
static func scrim() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = SCRIM
	return s


## A 1px rule in the given colour (used for separators).
static func hairline(col: Color = HAIRLINE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(0)
	return s


## A 1px rule that fades out to the right (the v2 separator look).
static func fade_rule(col: Color = HAIRLINE_STRONG) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ---------------------------------------------------------------------------
# Per-node helpers (for nodes built in code). They set theme type variations
# where one exists, so the look stays owned by build_theme().
# ---------------------------------------------------------------------------

## kind: "normal", "primary", "ghost", "danger" or "valkyrion".
static func style_button(btn: Button, kind: String = "normal") -> void:
	match kind:
		"primary":
			btn.theme_type_variation = &"PrimaryButton"
		"ghost":
			btn.theme_type_variation = &"GhostButton"
		"danger":
			btn.theme_type_variation = &"DangerButton"
		"valkyrion":
			btn.theme_type_variation = &"ValkyrionButton"
		_:
			btn.theme_type_variation = &""
	# Explicit overrides as well, so code-built buttons look right even under a
	# parent that set its own theme.
	var t := _button_states(kind)
	for state in t["styles"]:
		btn.add_theme_stylebox_override(state, t["styles"][state])
	for key in t["colors"]:
		btn.add_theme_color_override(key, t["colors"][key])
	btn.add_theme_font_override("font", display_font_medium())


## A selectable tab (on = inverted white, or cyan for Valkyrion).
static func style_tab(btn: Button, on: bool, valkyrion: bool = false) -> void:
	var kind := "normal"
	if on:
		kind = "tab_on"
	var t := _button_states(kind)
	for state in t["styles"]:
		var sb: StyleBox = t["styles"][state]
		if sb is StyleBoxFlat:
			# Tabs sit in long rows: a little less side padding than buttons.
			(sb as StyleBoxFlat).content_margin_left = TAB_PAD_X
			(sb as StyleBoxFlat).content_margin_right = TAB_PAD_X
		btn.add_theme_stylebox_override(state, sb)
	for key in t["colors"]:
		btn.add_theme_color_override(key, t["colors"][key])
	btn.add_theme_font_override("font", display_font_medium())


## role: "title", "heading", "section", "body", "muted", "value".
static func style_label(lbl: Label, role: String = "body", size: int = -1) -> void:
	match role:
		"title":
			lbl.theme_type_variation = &"TitleLabel"
		"heading":
			lbl.theme_type_variation = &"HeadingLabel"
		"section":
			lbl.theme_type_variation = &"SectionLabel"
		"muted":
			lbl.theme_type_variation = &"MutedLabel"
		"value":
			lbl.theme_type_variation = &"ValueLabel"
		_:
			lbl.theme_type_variation = &""
	var spec: Dictionary = _label_spec(role)
	lbl.add_theme_font_override("font", spec["font"])
	lbl.add_theme_color_override("font_color", spec["color"])
	lbl.add_theme_font_size_override("font_size", size if size > 0 else int(spec["size"]))


## Applies the chamfered panel to a Panel / PanelContainer.
static func style_panel(p: Control, kind: String = "panel") -> void:
	var sb: StyleBox
	match kind:
		"card":
			sb = card()
		"raised":
			sb = panel(SURFACE_RAISED, HAIRLINE)
		"valkyrion":
			sb = valkyrion_panel()
		"scrim":
			sb = scrim()
		"clear":
			sb = StyleBoxEmpty.new()
		_:
			sb = panel()
	p.add_theme_stylebox_override("panel", sb)


static func _label_spec(role: String) -> Dictionary:
	match role:
		"title":
			return {"font": display_font(), "color": TEXT_MAIN, "size": 26}
		"heading":
			return {"font": display_font_medium(), "color": TEXT_MAIN, "size": 15}
		"section":
			return {"font": display_font_medium(), "color": TEXT_MUTED, "size": 10}
		"muted":
			return {"font": FONT_MEDIUM, "color": TEXT_MUTED, "size": 12}
		"value":
			return {"font": FONT_SEMIBOLD, "color": TEXT_MAIN, "size": 15}
		_:
			return {"font": FONT_MEDIUM, "color": TEXT_MAIN, "size": 14}


static func _button_states(kind: String) -> Dictionary:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat = skewed(INVERT, INVERT)
	var pressed: StyleBoxFlat = skewed(Color(0.78, 0.80, 0.82, 1.0), Color(0.78, 0.80, 0.82, 1.0))
	var font_col := TEXT_MAIN
	var hover_col := INVERT_TEXT
	match kind:
		"primary":
			normal = skewed(SURFACE_RAISED, HAIRLINE_STRONG)
		"ghost":
			# Same frame as every button (one shape for all); only the fill is
			# empty and the text muted, so it reads as the secondary action.
			normal = skewed(Color(0, 0, 0, 0), HAIRLINE)
			hover = skewed(SURFACE, HAIRLINE_STRONG)
			font_col = TEXT_MUTED
			hover_col = TEXT_MAIN
		"danger":
			normal = skewed(Color(DANGER.r * 0.18 + 0.05, DANGER.g * 0.18 + 0.05, DANGER.b * 0.18 + 0.06, 1.0), DANGER)
			hover = skewed(DANGER, DANGER)
			hover_col = TEXT_MAIN
		"valkyrion":
			# Same as primary: the UI stays one grey family.
			normal = skewed(SURFACE_RAISED, HAIRLINE_STRONG)
		"tab_on":
			normal = skewed(INVERT, INVERT)
			font_col = INVERT_TEXT
		_:
			normal = skewed(SURFACE, HAIRLINE)
	var disabled := skewed(Color(0.07, 0.075, 0.085, 1.0), Color(0.15, 0.16, 0.18, 1.0))
	return {
		"styles": {
			"normal": normal, "hover": hover, "pressed": pressed,
			"hover_pressed": pressed, "disabled": disabled, "focus": _focus_ring(),
		},
		"colors": {
			"font_color": font_col, "font_hover_color": hover_col,
			"font_pressed_color": INVERT_TEXT,
			"font_hover_pressed_color": INVERT_TEXT,
			"font_focus_color": font_col, "font_disabled_color": TEXT_DISABLED,
		},
	}


static func _focus_ring() -> StyleBoxFlat:
	var s := skewed(Color(0, 0, 0, 0), HAIRLINE_STRONG)
	s.draw_center = false
	s.expand_margin_left = 2 - SKEW_INSET
	s.expand_margin_right = 2 - SKEW_INSET
	s.expand_margin_top = 2
	s.expand_margin_bottom = 2
	return s


# ---------------------------------------------------------------------------
# The project theme
# ---------------------------------------------------------------------------

## Builds the whole-game Theme. tools/build_main_theme.gd saves it to
## resources/theme/main_theme.tres (the project's theme/custom).
static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT_MEDIUM
	t.default_font_size = 17

	# Font aliases kept from the v1 theme: preload(main_theme).get_font(...)
	var aliases := {
		"regular": FONT_REGULAR, "bold": FONT_BOLD, "semibold": FONT_SEMIBOLD,
		"medium": FONT_MEDIUM, "light": FONT_LIGHT, "italic": FONT_ITALIC,
		"bold_italic": FONT_BOLD_ITALIC, "medium_italic": FONT_MEDIUM_ITALIC,
		"light_italic": FONT_LIGHT_ITALIC, "semibold_italic": FONT_SEMIBOLD_ITALIC,
	}
	for k in aliases:
		t.set_font(k, "ChakraPetch", aliases[k])
	t.set_font("display", "Orbitron", display_font())
	t.set_font("display_medium", "Orbitron", display_font_medium())

	# Panels
	for type_name in ["Panel", "PanelContainer"]:
		t.set_stylebox("panel", type_name, panel())
	t.set_stylebox("panel", "PopupPanel", panel(BG, HAIRLINE_STRONG, CUT_SMALL))
	t.set_stylebox("panel", "TooltipPanel", panel(BG, HAIRLINE_STRONG, CUT_SMALL, 0.95))
	t.set_color("font_color", "TooltipLabel", TEXT_MAIN)
	t.set_stylebox("embedded_border", "Window", panel(BG, HAIRLINE_STRONG, CUT_SMALL))
	t.set_stylebox("embedded_unfocused_border", "Window", panel(BG, HAIRLINE, CUT_SMALL))
	t.set_color("title_color", "Window", TEXT_MAIN)
	t.set_font("title_font", "Window", display_font_medium())
	t.set_stylebox("panel", "AcceptDialog", panel(BG, HAIRLINE_STRONG, CUT_SMALL))
	_variation(t, "CardPanel", "PanelContainer", {"panel": card()})
	_variation(t, "RaisedPanel", "PanelContainer", {"panel": panel(SURFACE_RAISED, HAIRLINE)})
	_variation(t, "ValkyrionPanel", "PanelContainer", {"panel": valkyrion_panel()})
	_variation(t, "ScrimPanel", "PanelContainer", {"panel": scrim()})
	_variation(t, "ClearPanel", "PanelContainer", {"panel": StyleBoxEmpty.new()})

	# Labels
	t.set_color("font_color", "Label", TEXT_MAIN)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	t.set_font("font", "Label", FONT_MEDIUM)
	for role in ["title", "heading", "section", "muted", "value"]:
		var spec: Dictionary = _label_spec(role)
		var vname: String = {"title": "TitleLabel", "heading": "HeadingLabel", "section": "SectionLabel", "muted": "MutedLabel", "value": "ValueLabel"}[role]
		t.set_type_variation(vname, "Label")
		t.set_font("font", vname, spec["font"])
		t.set_color("font_color", vname, spec["color"])
		t.set_font_size("font_size", vname, int(spec["size"]))
	t.set_color("default_color", "RichTextLabel", TEXT_MAIN)
	t.set_font("normal_font", "RichTextLabel", FONT_REGULAR)
	t.set_font("bold_font", "RichTextLabel", FONT_SEMIBOLD)
	t.set_font("italics_font", "RichTextLabel", FONT_ITALIC)
	t.set_font("bold_italics_font", "RichTextLabel", FONT_SEMIBOLD_ITALIC)

	# Buttons (and the kinds as variations)
	for type_name in ["Button", "OptionButton", "MenuButton", "ColorPickerButton"]:
		_apply_button(t, type_name, "normal")
	_variation_button(t, "PrimaryButton", "primary")
	_variation_button(t, "GhostButton", "ghost")
	_variation_button(t, "DangerButton", "danger")
	_variation_button(t, "ValkyrionButton", "valkyrion")
	_variation_button(t, "TabOnButton", "tab_on")
	t.set_font("font", "Button", display_font_medium())
	t.set_font_size("font_size", "Button", 13)

	# Check boxes / buttons: no box, muted text, white when on
	for type_name in ["CheckBox", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(state, type_name, StyleBoxEmpty.new())
		t.set_stylebox("focus", type_name, _focus_ring())
		t.set_color("font_color", type_name, TEXT_MUTED)
		t.set_color("font_hover_color", type_name, TEXT_MAIN)
		t.set_color("font_pressed_color", type_name, TEXT_MAIN)
		t.set_color("font_hover_pressed_color", type_name, TEXT_MAIN)
		t.set_color("font_focus_color", type_name, TEXT_MAIN)
		t.set_color("font_disabled_color", type_name, TEXT_DISABLED)

	# Text fields
	for type_name in ["LineEdit", "TextEdit", "CodeEdit"]:
		t.set_stylebox("normal", type_name, box(SURFACE, HAIRLINE))
		t.set_stylebox("focus", type_name, box(SURFACE, HAIRLINE_STRONG))
		t.set_stylebox("read_only", type_name, box(BG, HAIRLINE))
		t.set_color("font_color", type_name, TEXT_MAIN)
		t.set_color("font_placeholder_color", type_name, TEXT_MUTED)
		t.set_color("caret_color", type_name, TEXT_MAIN)
		t.set_color("selection_color", type_name, HAIRLINE_STRONG)
		t.set_font("font", type_name, FONT_MEDIUM)

	# Lists & trees
	var list_bg := box(BG, HAIRLINE)
	t.set_stylebox("panel", "ItemList", list_bg)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("hovered", "ItemList", box(SURFACE, Color(0, 0, 0, 0)))
	t.set_stylebox("selected", "ItemList", box(SURFACE_RAISED, HAIRLINE_STRONG))
	t.set_stylebox("selected_focus", "ItemList", box(SURFACE_RAISED, TEXT_MAIN))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", TEXT_MUTED)
	t.set_color("font_hovered_color", "ItemList", TEXT_MAIN)
	t.set_color("font_selected_color", "ItemList", TEXT_MAIN)
	t.set_color("guide_color", "ItemList", Color(1, 1, 1, 0.04))
	t.set_stylebox("panel", "Tree", list_bg)
	t.set_stylebox("selected", "Tree", box(SURFACE_RAISED, HAIRLINE_STRONG))
	t.set_stylebox("selected_focus", "Tree", box(SURFACE_RAISED, TEXT_MAIN))
	t.set_color("font_color", "Tree", TEXT_MUTED)
	t.set_color("font_selected_color", "Tree", TEXT_MAIN)

	# Popup menus
	t.set_stylebox("panel", "PopupMenu", panel(BG, HAIRLINE_STRONG, CUT_SMALL, 0.95))
	t.set_stylebox("hover", "PopupMenu", box(INVERT, INVERT))
	t.set_color("font_color", "PopupMenu", TEXT_MAIN)
	t.set_color("font_hover_color", "PopupMenu", INVERT_TEXT)
	t.set_color("font_disabled_color", "PopupMenu", TEXT_DISABLED)
	t.set_stylebox("separator", "PopupMenu", hairline())

	# Tabs
	var tab_off := skewed(SURFACE, HAIRLINE)
	var tab_hover := skewed(SURFACE_RAISED, HAIRLINE_STRONG)
	var tab_on := skewed(INVERT, INVERT)
	for type_name in ["TabBar", "TabContainer"]:
		t.set_stylebox("tab_unselected", type_name, tab_off)
		t.set_stylebox("tab_hovered", type_name, tab_hover)
		t.set_stylebox("tab_selected", type_name, tab_on)
		t.set_stylebox("tab_disabled", type_name, skewed(BG, HAIRLINE))
		t.set_stylebox("tab_focus", type_name, _focus_ring())
		t.set_color("font_unselected_color", type_name, TEXT_MUTED)
		t.set_color("font_hovered_color", type_name, TEXT_MAIN)
		t.set_color("font_selected_color", type_name, INVERT_TEXT)
		t.set_color("font_disabled_color", type_name, TEXT_DISABLED)
		t.set_font("font", type_name, display_font_medium())
		t.set_font_size("font_size", type_name, 12)
		t.set_constant("tab_separation", type_name, 6)
	t.set_stylebox("panel", "TabContainer", panel(BG, HAIRLINE, CUT_SMALL))
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())

	# Scroll bars: thin hairline track, grey grabber
	for type_name in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(1, 1, 1, 0.03)
		track.content_margin_left = 3
		track.content_margin_right = 3
		track.content_margin_top = 3
		track.content_margin_bottom = 3
		t.set_stylebox("scroll", type_name, track)
		t.set_stylebox("scroll_focus", type_name, track)
		t.set_stylebox("grabber", type_name, hairline(HAIRLINE))
		t.set_stylebox("grabber_highlight", type_name, hairline(HAIRLINE_STRONG))
		t.set_stylebox("grabber_pressed", type_name, hairline(TEXT_MUTED))

	# Progress bars and sliders
	var pb_bg := box(BG, HAIRLINE)
	pb_bg.content_margin_top = 0
	pb_bg.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", pb_bg)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = TEXT_MAIN
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", TEXT_MAIN)
	for type_name in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", type_name, hairline(HAIRLINE_STRONG))
		t.set_stylebox("grabber_area", type_name, hairline(TEXT_MAIN))
		t.set_stylebox("grabber_area_highlight", type_name, hairline(TEXT_MAIN))

	# Default gaps between siblings. Horizontal rows keep a little extra so
	# neighbouring slanted edges read as separate shapes.
	t.set_constant("separation", "HBoxContainer", GAP + 4)
	t.set_constant("separation", "VBoxContainer", GAP)
	t.set_constant("h_separation", "GridContainer", GAP + 4)
	t.set_constant("v_separation", "GridContainer", GAP)
	t.set_constant("h_separation", "HFlowContainer", GAP + 4)
	t.set_constant("v_separation", "HFlowContainer", GAP)
	t.set_constant("h_separation", "VFlowContainer", GAP + 4)
	t.set_constant("v_separation", "VFlowContainer", GAP)

	# Separators
	for type_name in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = HAIRLINE
		line.thickness = 1
		line.vertical = type_name == "VSeparator"
		t.set_stylebox("separator", type_name, line)
	return t


static func _apply_button(t: Theme, type_name: String, kind: String) -> void:
	var s := _button_states(kind)
	for state in s["styles"]:
		t.set_stylebox(state, type_name, s["styles"][state])
	for key in s["colors"]:
		t.set_color(key, type_name, s["colors"][key])


static func _variation_button(t: Theme, vname: String, kind: String) -> void:
	t.set_type_variation(vname, "Button")
	_apply_button(t, vname, kind)


static func _variation(t: Theme, vname: String, base: String, styles: Dictionary) -> void:
	t.set_type_variation(vname, base)
	for key in styles:
		t.set_stylebox(key, vname, styles[key])


# ---------------------------------------------------------------------------
# Backdrops (unchanged from v1)
# ---------------------------------------------------------------------------

## The tactical backdrop: a faint grid every `step` px plus four corner brackets,
## the same look as the main menu. Call from a canvas draw callback only.
static func draw_tactical_grid(canvas: CanvasItem, size: Vector2, step: float = 64.0) -> void:
	var x := 0.0
	while x <= size.x:
		canvas.draw_line(Vector2(x, 0), Vector2(x, size.y), GRID, 1.0)
		x += step
	var y := 0.0
	while y <= size.y:
		canvas.draw_line(Vector2(0, y), Vector2(size.x, y), GRID, 1.0)
		y += step
	var b := 14.0
	var bc := Color(0.45, 0.47, 0.50, 0.45)
	for corner in [Vector2(0, 0), Vector2(size.x, 0), Vector2(0, size.y), size]:
		var sx := -1.0 if corner.x > 0.0 else 1.0
		var sy := -1.0 if corner.y > 0.0 else 1.0
		canvas.draw_line(corner, corner + Vector2(sx * b, 0), bc, 1.0)
		canvas.draw_line(corner, corner + Vector2(0, sy * b), bc, 1.0)


## A faint light at the centre of the screen, as if from a monitor. Drawn as a
## few concentric discs of very low alpha (no shaders, no textures).
static func draw_glow(canvas: CanvasItem, size: Vector2) -> void:
	var centre := size * 0.5
	var radius := maxf(size.x, size.y) * 0.55
	for i in range(8):
		var t := float(i) / 7.0
		canvas.draw_circle(centre, radius * (1.0 - t * 0.85), Color(0.75, 0.85, 1.0, 0.006))
