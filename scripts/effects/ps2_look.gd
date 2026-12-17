class_name Ps2Look
extends RefCounted

## Adds the PS2-era screen look to the 3D world. Install once per scene; it is idempotent.
## The layer sits at -1, so it draws over the 3D world and under every HUD CanvasLayer.

const SHADER_PATH := "res://shaders/ps2_look.gdshader"
const LAYER_NAME := "Ps2LookLayer"
const LAYER_INDEX := -1


static func install(host: Node) -> CanvasLayer:
	if host == null:
		return null
	var existing := host.get_node_or_null(LAYER_NAME) as CanvasLayer
	if existing != null:
		return existing

	var layer := CanvasLayer.new()
	layer.name = LAYER_NAME
	layer.layer = LAYER_INDEX

	var rect := ColorRect.new()
	rect.name = "Ps2LookRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	rect.material = mat
	layer.add_child(rect)

	host.add_child(layer)
	return layer
