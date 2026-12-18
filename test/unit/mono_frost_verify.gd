extends Node

## Verifies frosted-glass panels (style 13 option B):
##   - the MonoFrost autoload frosts a see-through MonoPanelStyle panel
##   - nested panels inside a frosted one are not frosted again
##   - opaque panels, non-Mono panels and frost = false stay plain
##   - the layer draws behind the panel, copies its own rect, and follows the
##     panel's chamfer and size
##   - the frost shader compiles
## Run: godot --headless --path . res://test/unit/mono_frost_verify.tscn

var _fails := 0
var _checks := 0


func _ready() -> void:
	await _verify()
	print("mono_frost_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		push_error("FAIL: " + label)
		print("FAIL: " + label)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _verify() -> void:
	_check(get_node_or_null("/root/MonoFrost") != null, "MonoFrost autoload is registered")
	_check(FrostLayer.SHADER != null and FrostLayer.SHADER.get_mode() == Shader.MODE_CANVAS_ITEM, "frost shader loads as a canvas_item shader")

	var root := Control.new()
	root.size = Vector2(800, 600)
	add_child(root)

	# A see-through themed panel gets frost.
	var outer := PanelContainer.new()
	outer.custom_minimum_size = Vector2(300, 200)
	outer.add_theme_stylebox_override("panel", MonoTacticalStyle.panel())
	root.add_child(outer)
	# A nested see-through panel does not.
	var inner := PanelContainer.new()
	inner.add_theme_stylebox_override("panel", MonoTacticalStyle.panel())
	outer.add_child(inner)
	# Opaque, plain and opted-out panels stay plain.
	var opaque := PanelContainer.new()
	opaque.add_theme_stylebox_override("panel", MonoTacticalStyle.panel(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE, 10, 1.0))
	root.add_child(opaque)
	var flat := PanelContainer.new()
	flat.add_theme_stylebox_override("panel", MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE))
	root.add_child(flat)
	var off := PanelContainer.new()
	var off_sb := MonoTacticalStyle.panel()
	off_sb.frost = false
	off.add_theme_stylebox_override("panel", off_sb)
	root.add_child(off)
	await _frames(3)

	var layer := outer.get_meta(FrostLayer.META) as FrostLayer if outer.has_meta(FrostLayer.META) else null
	_check(layer != null, "see-through MonoPanelStyle panel gets a FrostLayer")
	_check(layer != null and layer.show_behind_parent, "frost draws behind the panel's own fill")
	_check(layer != null and layer.get_child_count() >= 2 and layer.get_child(0) is BackBufferCopy, "frost copies its own rect first (BackBufferCopy)")
	_check(not inner.has_meta(FrostLayer.META), "a panel inside a frosted panel is not frosted again")
	_check(not opaque.has_meta(FrostLayer.META), "an opaque panel stays plain")
	_check(not flat.has_meta(FrostLayer.META), "a StyleBoxFlat panel stays plain")
	_check(not off.has_meta(FrostLayer.META), "frost = false keeps a panel plain")
	_check(outer.get_children().size() == 1, "frost is an internal child (screens' get_children() unchanged)")

	if layer != null:
		await _frames(2)
		var mat := (layer.get_child(1) as ColorRect).material as ShaderMaterial
		var rs: Vector2 = mat.get_shader_parameter("rect_size")
		_check(rs.is_equal_approx(outer.size), "frost size follows the panel (%s vs %s)" % [rs, outer.size])
		var sb := outer.get_theme_stylebox("panel") as MonoPanelStyle
		_check(is_equal_approx(float(mat.get_shader_parameter("cut")), sb.cut_for(outer.size)), "frost corners follow the panel chamfer")
		# Switching the panel to an opaque style hides the frost.
		outer.add_theme_stylebox_override("panel", MonoTacticalStyle.box(MonoTacticalStyle.SURFACE, MonoTacticalStyle.HAIRLINE))
		outer.queue_redraw()
		await _frames(3)
		_check(not layer.visible, "frost hides when the panel stops being see-through")

	# Global switch.
	var mf = get_node_or_null("/root/MonoFrost")
	if mf != null:
		mf.enabled = false
		var later := PanelContainer.new()
		later.add_theme_stylebox_override("panel", MonoTacticalStyle.panel())
		root.add_child(later)
		await _frames(3)
		_check(not later.has_meta(FrostLayer.META), "MonoFrost.enabled = false stops new frost")
		mf.enabled = true
	root.queue_free()
