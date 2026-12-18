extends Node
## Panels in HangarHeaderPanel.BELOW_HEADER_GROUP must sit below the header's
## real bottom edge (it grows with padding / shrinks when rows hide).

var _fails := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _ready() -> void:
	var root := Control.new()
	root.size = Vector2(1920, 1080)
	add_child(root)
	var header := PanelContainer.new()
	header.position = Vector2.ZERO
	header.size = Vector2(1920, 152)
	root.add_child(header)
	var side := PanelContainer.new()
	side.offset_top = 128
	side.add_to_group(HangarHeaderPanel.BELOW_HEADER_GROUP)
	root.add_child(side)
	var banner := PanelContainer.new()
	banner.offset_top = 122
	banner.set_meta("header_gap", 2.0)
	banner.add_to_group(HangarHeaderPanel.BELOW_HEADER_GROUP)
	root.add_child(banner)
	var other := PanelContainer.new()
	other.offset_top = 40
	root.add_child(other)

	HangarHeaderPanel.reflow_below_header(header)
	_check(is_equal_approx(side.offset_top, 152.0 + MonoTacticalStyle.GAP), "side panel sits one GAP below the header")
	_check(is_equal_approx(banner.offset_top, 154.0), "header_gap meta overrides the gap")
	_check(is_equal_approx(other.offset_top, 40.0), "panels outside the group are left alone")

	header.size = Vector2(1920, 100)
	HangarHeaderPanel.reflow_below_header(header)
	_check(is_equal_approx(side.offset_top, 100.0 + MonoTacticalStyle.GAP), "panels follow a shorter header")

	header.visible = false
	HangarHeaderPanel.reflow_below_header(header)
	_check(is_equal_approx(side.offset_top, MonoTacticalStyle.GAP), "hidden header frees the top")

	# The real hangar header: every side panel starts below it.
	var hangar: Node = load("res://scenes/ui/hangar_ui.tscn").instantiate()
	add_child(hangar)
	for i in 10:
		await get_tree().process_frame
	var nodes := get_tree().get_nodes_in_group(HangarHeaderPanel.BELOW_HEADER_GROUP)
	var hdr: Control = null
	for n in nodes:
		var parent := (n as Control).get_parent()
		for c in parent.get_children():
			if c is PanelContainer and c.get_anchor(SIDE_RIGHT) == 1.0 and c.get_anchor(SIDE_BOTTOM) == 0.0 and c.position.y == 0.0:
				hdr = c
		if hdr:
			break
	_check(hdr != null, "hangar header found")
	if hdr:
		var bottom := hdr.position.y + hdr.size.y
		var tagged := 0
		for n in nodes:
			if n.get_parent() == hdr.get_parent():
				tagged += 1
				_check((n as Control).offset_top >= bottom, "%s starts below the header" % n.name)
		_check(tagged >= 6, "side panels, rail, roster, pilots, sortie, banner are tagged (%d)" % tagged)
	print("hangar_header_reflow_verify: %d checks, %d failures" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
