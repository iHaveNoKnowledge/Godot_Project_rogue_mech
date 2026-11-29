extends Node
## CAMPAIGN C5-B TERRITORY VISUALIZER VERIFY (Phase C5-B, pure visualization).
##
## Proves:
## 1. build_layout draws one district per territory with drawable members.
## 2. Districts tile the map bounds (area sums to the bounds area).
## 3. CONTROLLED uses the controller's faction color; CONTESTED and
##    UNCONTROLLED use neutral styles; unknown controllers fall back to neutral.
## 4. Territories with no drawn member nodes are skipped, never invented.
## 5. Layout building is read-only: territory serialization is unchanged.
## 6. generate_voronoi_from_sites rejects non-finite and out-of-bounds sites.
## 7. draw() runs on a real canvas without errors.

const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryGeometry = preload("res://scripts/systems/campaign_territory_geometry.gd")
const CampaignTerritoryVisualizer = preload("res://scripts/ui/campaign_territory_visualizer.gd")
const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

const BOUNDS := Rect2(0, 0, 950, 680)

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
	_seed()

	_test_layout_districts_and_colors()
	_test_tiling_covers_bounds()
	_test_styles()
	_test_skip_without_positions()
	_test_read_only()
	_test_sites_api_rejects_bad_input()
	await _test_draw_smoke()

	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()

	print("CAMPAIGN_C5_TERRITORY_VISUALIZER_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	if _fails > 0:
		printerr("CAMPAIGN_C5_TERRITORY_VISUALIZER_VERIFY_FAILED")
		get_tree().quit(1)
	else:
		print("ALL_CAMPAIGN_C5_TERRITORY_VISUALIZER_TESTS_PASSED")
		get_tree().quit(0)


func _seed() -> void:
	CampaignTerritory.clear()
	CampaignNodeRegistry.clear()
	CampaignNodeRegistry.register_node(1, Vector2i(1, 1), "safehouse", "node_v_a", Vector2(100, 200))
	CampaignNodeRegistry.register_node(1, Vector2i(3, 2), "city", "node_v_b", Vector2(300, 200))
	CampaignNodeRegistry.register_node(1, Vector2i(5, 3), "fuel_depot", "node_v_c", Vector2(500, 300))
	CampaignNodeRegistry.register_node(1, Vector2i(7, 4), "enemy_base", "node_v_d", Vector2(700, 300))
	CampaignTerritory.register_territory("terr_v_alpha", ["node_v_a", "node_v_b"])
	CampaignTerritory.set_controlled("terr_v_alpha", "federation")
	CampaignTerritory.register_territory("terr_v_beta", ["node_v_c", "node_v_d"])
	CampaignTerritory.set_controlled("terr_v_beta", "zeon")
	CampaignTerritory.register_territory("terr_v_empty", [])


func _positions() -> Dictionary:
	var out: Dictionary = {}
	for nid in ["node_v_a", "node_v_b", "node_v_c", "node_v_d"]:
		out[nid] = CampaignNodeRegistry.get_node(nid).get("map_position", Vector2.ZERO)
	return out


func _entry(layout: Dictionary, tid: String) -> Dictionary:
	for e in layout.get("entries", []):
		if e.get("id") == tid:
			return e
	return {}


func _test_layout_districts_and_colors() -> void:
	var layout := CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), _positions())
	_check(bool(layout.get("ok", false)), "layout builds for controlled territories")
	_check(layout.get("entries", []).size() == 2, "one district per drawable territory")
	var alpha := _entry(layout, "terr_v_alpha")
	var beta := _entry(layout, "terr_v_beta")
	_check(not alpha.is_empty() and not beta.is_empty(), "both controlled districts present")
	var fed: Color = FactionSystem.get_faction_paint("federation")["base"]
	var border: Color = alpha.get("border", Color())
	_check(absf(border.r - fed.r) < 0.001 and absf(border.g - fed.g) < 0.001 and absf(border.b - fed.b) < 0.001,
		"controlled district border uses federation faction color")
	_check(int(alpha.get("control", -1)) == CampaignTerritory.ControlState.CONTROLLED, "alpha reports CONTROLLED")
	_check(str(beta.get("controller", "")) == "zeon", "beta reports zeon as controller")
	var poly: PackedVector2Array = alpha.get("polygon", PackedVector2Array())
	_check(poly.size() >= 3, "district polygon has at least three vertices")


func _test_tiling_covers_bounds() -> void:
	var layout := CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), _positions())
	var total := 0.0
	for e in layout.get("entries", []):
		var poly: PackedVector2Array = e["polygon"]
		var area := 0.0
		for i in range(poly.size()):
			var p := poly[i]
			var q := poly[(i + 1) % poly.size()]
			area += p.x * q.y - q.x * p.y
		total += absf(area) * 0.5
	_check(absf(total - BOUNDS.size.x * BOUNDS.size.y) < 1.0, "districts tile the full map bounds")
	var geo := CampaignTerritoryGeometry.validate_regions(
		{"terr_v_alpha": _entry(layout, "terr_v_alpha")["polygon"], "terr_v_beta": _entry(layout, "terr_v_beta")["polygon"]},
		BOUNDS)
	_check(geo.is_empty(), "district regions pass geometry validation")


func _test_styles() -> void:
	var contested := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.CONTESTED, "controller": ""})
	_check(contested["border"] == CampaignTerritoryVisualizer.CONTESTED_BORDER, "CONTESTED uses neutral warning border")
	var neutral := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.UNCONTROLLED, "controller": ""})
	_check(neutral["fill"] == CampaignTerritoryVisualizer.NEUTRAL_FILL, "UNCONTROLLED uses neutral fill")
	var unknown := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.CONTROLLED, "controller": "no_such_faction"})
	_check(unknown["border"] == CampaignTerritoryVisualizer.NEUTRAL_BORDER, "unknown controller falls back to neutral")


func _test_skip_without_positions() -> void:
	var layout := CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), {})
	_check(bool(layout.get("ok", false)) and layout.get("entries", []).is_empty(), "no positions yields an empty but valid layout")
	var skipped: Array = layout.get("skipped", [])
	_check(skipped.has("terr_v_alpha") and skipped.has("terr_v_empty"), "territories without drawn members are reported as skipped")
	var partial := CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(),
		{"node_v_a": Vector2(100, 200), "node_v_c": Vector2(500, 300)})
	_check(partial.get("entries", []).size() == 2, "partial positions still draw each territory with a visible member")


func _test_read_only() -> void:
	var before := CampaignTerritory.serialize()
	var before_text := JSON.stringify(before)
	CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), _positions())
	CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), {})
	_check(JSON.stringify(CampaignTerritory.serialize()) == before_text, "build_layout leaves territory state unchanged")


func _test_sites_api_rejects_bad_input() -> void:
	var ok := CampaignTerritoryGeometry.generate_voronoi_from_sites(
		{"t_left": Vector2(200, 300), "t_right": Vector2(700, 300)}, BOUNDS)
	_check(bool(ok.get("ok", false)) and (ok.get("regions", {}) as Dictionary).size() == 2, "two interior sites partition the bounds")
	var outside := CampaignTerritoryGeometry.generate_voronoi_from_sites({"t_out": Vector2(-5, 10)}, BOUNDS)
	_check(not bool(outside.get("ok", true)), "site outside bounds is rejected")
	var nan_site := CampaignTerritoryGeometry.generate_voronoi_from_sites({"t_nan": Vector2(NAN, 10)}, BOUNDS)
	_check(not bool(nan_site.get("ok", true)), "non-finite site is rejected")
	var empty := CampaignTerritoryGeometry.generate_voronoi_from_sites({}, BOUNDS)
	_check(not bool(empty.get("ok", true)), "empty site set is rejected")


func _test_draw_smoke() -> void:
	var canvas := Control.new()
	canvas.custom_minimum_size = BOUNDS.size
	canvas.size = BOUNDS.size
	add_child(canvas)
	var layout := CampaignTerritoryVisualizer.build_layout(BOUNDS, CampaignTerritory.get_territories(), _positions())
	canvas.draw.connect(func() -> void: CampaignTerritoryVisualizer.draw(canvas, layout))
	canvas.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(is_instance_valid(canvas), "draw callback completes on a live canvas")
	canvas.queue_free()
