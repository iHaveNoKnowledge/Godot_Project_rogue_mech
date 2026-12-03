class_name MonoTacticalStyle
extends RefCounted

## ---------------------------------------------------------------------------
## MONO TACTICAL — the shared look of the menus and the campaign map.
##
## Near-black surfaces, 1px hairlines, square corners, no gradients or shadows.
## Buttons invert to white on hover (as on the main menu). Faction colours are
## accents only (a block border, a token ring), never the surface.
## Single owner of these tokens: screens read them, they do not redefine them.
## ---------------------------------------------------------------------------

const BG := Color(0.06, 0.06, 0.06, 1.0)
const SURFACE := Color(0.09, 0.09, 0.09, 1.0)
const SURFACE_RAISED := Color(0.11, 0.11, 0.11, 1.0)
const HAIRLINE := Color(0.20, 0.20, 0.20, 1.0)
const HAIRLINE_STRONG := Color(0.30, 0.30, 0.30, 1.0)
const TEXT_MAIN := Color(0.92, 0.92, 0.92, 1.0)
const TEXT_MUTED := Color(0.55, 0.55, 0.55, 1.0)
const INVERT := Color(0.92, 0.92, 0.92, 1.0)
const INVERT_TEXT := Color(0.06, 0.06, 0.06, 1.0)
const GRID := Color(1, 1, 1, 0.035)


## One StyleBoxFlat: square, 1px border, no shadow.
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


## Applies the mono button look to a Button. kind: "normal", "primary" or "ghost".
static func style_button(btn: Button, kind: String = "normal") -> void:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var font_col := TEXT_MAIN
	var hover_col := INVERT_TEXT
	match kind:
		"primary":
			normal = box(SURFACE_RAISED, HAIRLINE_STRONG)
		"ghost":
			normal = box(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
			font_col = TEXT_MUTED
			hover_col = TEXT_MAIN
		_:
			normal = box(SURFACE, HAIRLINE)
	if kind == "ghost":
		hover = box(SURFACE, HAIRLINE_STRONG)
	else:
		hover = box(INVERT, INVERT)
	var pressed := box(Color(0.80, 0.80, 0.80, 1.0), Color(0.80, 0.80, 0.80, 1.0))
	var disabled := box(Color(0.07, 0.07, 0.07, 1.0), Color(0.13, 0.13, 0.13, 1.0))
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", hover_col)
	btn.add_theme_color_override("font_pressed_color", INVERT_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.32, 0.32, 0.32, 1.0))


## A 1px rule in the given colour (used for separators).
static func hairline(col: Color = HAIRLINE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(0)
	return s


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
	var bc := Color(0.45, 0.45, 0.45, 0.45)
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
		canvas.draw_circle(centre, radius * (1.0 - t * 0.85), Color(1, 1, 1, 0.006))
