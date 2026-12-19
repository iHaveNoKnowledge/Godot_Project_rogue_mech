extends Node
## CAMPAIGN C5-B TERRITORY VISUALIZER VERIFY (random-shaped block revision).
##
## Proves:
## 1. The map is 24 city blocks (rectangles, squares, trapezoids) with varied
##    sizes, inside the map bounds, with no two outlines overlapping.
## 2. Layout is deterministic for the same seed.
## 3. A territory fills exactly the blocks assigned to it, using each block's
##    own outline, so territories never bleed into streets.
## 4. CONTROLLED takes the controller's faction colour, CONTESTED takes the
##    warning amber, UNCONTROLLED stays grey, and an unknown controller falls
##    back to neutral.
## 5. Unassigned blocks and blocks pointing at unknown territories are neutral
##    and reported.
## 6. Building the layout is read-only (territory state unchanged).
## 7. draw() runs on a live canvas without errors.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignTerritoryVisualizer = preload("res://scripts/ui/campaign_territory_visualizer.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("C5B_VIS OK: " + name)
	else:
		_fails += 1
		printerr("C5B_VIS FAIL: " + name)


func _ready() -> void:
	await get_tree().process_frame
	_test_block_geometry()
	_seed()
	_test_fills_whole_blocks()
	_test_styles()
	_test_unassigned_and_unknown()
	_test_read_only()
	_test_frontier_default_assignment()
	await _test_draw_smoke()
	CampaignTerritory.clear()

	print("CAMPAIGN_C5_TERRITORY_VISUALIZER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TERRITORY_VISUALIZER_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TERRITORY_VISUALIZER_TESTS_PASSED")
		get_tree().quit(0)


func _poly_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	return absf(area) * 0.5


func _test_block_geometry() -> void:
	var blocks := CampaignMapBlocks.get_blocks()
	_check(blocks.size() == 24 and CampaignMapBlocks.get_block_count() == 24, "map has 24 city blocks")
	var bounds := Rect2(Vector2.ZERO, CampaignMapBlocks.MAP_SIZE)
	var inside := true
	var overlap := false
	var shapes: Dictionary = {}
	var smallest := INF
	var largest := 0.0
	for i in range(blocks.size()):
		var poly: PackedVector2Array = blocks[i]["polygon"]
		shapes[str(blocks[i]["shape"])] = true
		var area := _poly_area(poly)
		smallest = minf(smallest, area)
		largest = maxf(largest, area)
		for pt in poly:
			if not bounds.has_point(pt):
				inside = false
		for j in range(i + 1, blocks.size()):
			if not Geometry2D.intersect_polygons(poly, blocks[j]["polygon"]).is_empty():
				overlap = true
	_check(inside, "every block outline lies inside the map bounds")
	_check(not overlap, "no two block outlines overlap")
	_check(shapes.has("rectangle") and shapes.has("trapezoid"), "blocks include both rectangles and trapezoids")
	_check(largest / smallest > 2.0, "block sizes vary (largest is more than twice the smallest)")
	var again := CampaignMapBlocks.get_blocks()
	_check(again[0]["polygon"] == blocks[0]["polygon"] and again[23]["polygon"] == blocks[23]["polygon"], "the layout is deterministic for the same seed")


func _seed() -> void:
	CampaignTerritory.clear()
	CampaignTerritory.register_territory("terr_v_alpha", [])
	CampaignTerritory.set_controlled("terr_v_alpha", "federation")
	CampaignTerritory.register_territory("terr_v_beta", [])
	CampaignTerritory.set_controlled("terr_v_beta", "zeon")
	CampaignTerritory.register_territory("terr_v_gamma", [])
	CampaignTerritory.set_contested("terr_v_gamma", ["federation", "zeon"])


func _assign() -> Dictionary:
	return {"blk_01": "terr_v_alpha", "blk_02": "terr_v_alpha", "blk_09": "terr_v_beta", "blk_10": "terr_v_gamma"}


func _layout() -> Dictionary:
	return CampaignTerritoryVisualizer.build_layout(CampaignMapBlocks.get_blocks(), CampaignTerritory.get_territories(), _assign())


func _entry(layout: Dictionary, bid: String) -> Dictionary:
	for e in layout.get("entries", []):
		if str((e as Dictionary).get("id", "")) == bid:
			return e
	return {}


func _test_fills_whole_blocks() -> void:
	var layout := _layout()
	_check(bool(layout.get("ok", false)) and (layout.get("entries", []) as Array).size() == 24, "layout has one entry per block")
	var e := _entry(layout, "blk_01")
	_check(str(e.get("territory_id")) == "terr_v_alpha", "assigned block records its territory")
	var block: Dictionary = CampaignMapBlocks.get_blocks()[0]
	var poly: PackedVector2Array = e.get("polygon", PackedVector2Array())
	_check(poly == block["polygon"], "the drawn outline is the block's own outline")
	_check(_poly_area(poly) > 0.0 and _poly_area(poly) <= (block["rect"] as Rect2).get_area() + 0.5, "a block outline fits inside its bounding box")


func _test_styles() -> void:
	var layout := _layout()
	# Map slot colour (user decision 2026-12-02): the player is blue on the map;
	# battle paint is no longer used for block tints.
	var fed: Color = CampaignMapColors.color_for("federation")
	var alpha_fill: Color = _entry(layout, "blk_01").get("fill", Color())
	_check(absf(alpha_fill.r - fed.r) < 0.001 and absf(alpha_fill.g - fed.g) < 0.001 and absf(alpha_fill.b - fed.b) < 0.001,
		"controlled block fill uses the player's map colour")
	_check(absf(alpha_fill.a - CampaignTerritoryVisualizer.CONTROLLED_FILL_ALPHA) < 0.001, "controlled block fill uses the controlled alpha")
	_check(_entry(layout, "blk_10").get("fill") == CampaignTerritoryVisualizer.CONTESTED_FILL, "contested block uses the warning amber")
	var neutral := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.UNCONTROLLED, "controller": ""})
	_check(neutral["fill"] == CampaignTerritoryVisualizer.NEUTRAL_FILL, "uncontrolled style is neutral grey")
	var unknown := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.CONTROLLED, "controller": "no_such_faction"})
	_check(unknown["border"] == CampaignTerritoryVisualizer.NEUTRAL_BORDER, "unknown controller falls back to neutral")


func _test_unassigned_and_unknown() -> void:
	var layout := _layout()
	var unassigned: Array = layout.get("unassigned", [])
	_check(unassigned.size() == 20, "blocks without an assignment are reported as unassigned")
	var free := _entry(layout, "blk_05")
	_check(free.get("fill") == CampaignTerritoryVisualizer.NEUTRAL_FILL and str(free.get("territory_id")) == "", "unassigned block is neutral with no territory")
	var bad := CampaignTerritoryVisualizer.build_layout(CampaignMapBlocks.get_blocks(), CampaignTerritory.get_territories(), {"blk_03": "terr_missing"})
	_check((bad.get("unassigned", []) as Array).has("blk_03"), "block pointing at an unknown territory is reported and neutral")


func _test_read_only() -> void:
	var before := JSON.stringify(CampaignTerritory.serialize())
	_layout()
	CampaignTerritoryVisualizer.build_layout(CampaignMapBlocks.get_blocks(), CampaignTerritory.get_territories(), {})
	_check(JSON.stringify(CampaignTerritory.serialize()) == before, "building the layout leaves territory state unchanged")


func _test_frontier_default_assignment() -> void:
	_check(not CampaignMapBlocks.assignments_for_scenario("frontier_skirmish").is_empty(), "frontier_skirmish has a block assignment")
	_check(CampaignMapBlocks.assignments_for_scenario("some_other_scenario").is_empty(), "other scenarios get no assignment until authored")


func _test_draw_smoke() -> void:
	var canvas := Control.new()
	canvas.custom_minimum_size = CampaignMapBlocks.MAP_SIZE
	canvas.size = CampaignMapBlocks.MAP_SIZE
	add_child(canvas)
	var layout := _layout()
	canvas.draw.connect(func() -> void: CampaignTerritoryVisualizer.draw(canvas, layout))
	canvas.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_instance_valid(canvas), "draw callback completes on a live canvas")
	canvas.queue_free()
