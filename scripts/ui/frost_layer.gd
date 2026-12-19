class_name FrostLayer
extends Control

## Frosted glass behind one see-through Mono Tactical panel: blurs whatever is
## on screen behind the panel, so 3D scenes and other UI show as soft colour
## instead of sharp edges under the text (style 13, option B).
##
## Lives as an internal child of the panel with show_behind_parent, so it is
## drawn before the panel's own MonoPanelStyle fill. A BackBufferCopy of just
## this rect comes first, so each panel blurs what is really behind it (scrims
## and other panels included), not a stale copy of the screen.
##
## MonoFrost (autoload) adds these on its own; FrostLayer.ensure(panel) adds
## one by hand. It hides itself while the panel's style is not a see-through
## MonoPanelStyle with frost on.

const META := &"mono_frost"
const SHADER: Shader = preload("res://resources/theme/frost.gdshader")
const BLUR_RADIUS := 14.0

var panel: Control = null
var _copy: BackBufferCopy = null
var _rect: ColorRect = null
var _material: ShaderMaterial = null


## Adds frost behind `p` once. Returns the layer (or null if `p` is null).
static func ensure(p: Control) -> FrostLayer:
	if p == null:
		return null
	if p.has_meta(META):
		var existing = p.get_meta(META)
		if is_instance_valid(existing):
			return existing
	var f := FrostLayer.new()
	f.name = "FrostLayer"
	f.panel = p
	p.set_meta(META, f)
	p.add_child(f, false, Node.INTERNAL_MODE_FRONT)
	return f


## True when `p` should be frosted: a see-through MonoPanelStyle with frost on.
static func wants_frost(p: Control) -> bool:
	if p == null:
		return false
	var sb := p.get_theme_stylebox("panel")
	return sb is MonoPanelStyle and (sb as MonoPanelStyle).frost and (sb as MonoPanelStyle).fill.a < 0.99


func _ready() -> void:
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_copy = BackBufferCopy.new()
	_copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	add_child(_copy)
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("radius_px", BLUR_RADIUS)
	_rect.material = _material
	add_child(_rect)
	resized.connect(_sync)
	if panel != null:
		panel.draw.connect(_sync, CONNECT_DEFERRED)
		panel.resized.connect(_fit, CONNECT_DEFERRED)
		# A PanelContainer lays its children inside its margins; the frost must
		# cover the whole panel, so re-fit after every sort.
		if panel is Container:
			(panel as Container).sort_children.connect(_fit, CONNECT_DEFERRED)
	_fit()
	_sync()


func _fit() -> void:
	if panel == null:
		return
	if position != Vector2.ZERO:
		position = Vector2.ZERO
	if size != panel.size:
		size = panel.size


func _sync() -> void:
	if panel == null or _material == null:
		return
	var on := wants_frost(panel)
	if visible != on:
		visible = on
	if not on:
		return
	var sb := panel.get_theme_stylebox("panel") as MonoPanelStyle
	_material.set_shader_parameter("rect_size", size)
	_material.set_shader_parameter("cut", sb.cut_for(size) if sb.cut_top_left else 0.0)
	_copy.rect = Rect2(Vector2(-BLUR_RADIUS, -BLUR_RADIUS), size + Vector2(BLUR_RADIUS, BLUR_RADIUS) * 2.0)
