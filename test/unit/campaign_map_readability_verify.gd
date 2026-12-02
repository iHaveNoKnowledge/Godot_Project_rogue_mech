extends Node
## MAP READABILITY VERIFY (user decisions 2026-12-02, OPEN_ISSUES C5-17 follow-ups
## and C5-18).
##
## A. Map colours go by faction slot: the player is always blue, then red,
##    green, yellow in registry order. Battle paint is unchanged.
## B. Tokens use the slot colours; the convoy is the player's blue.
## C. Controlled blocks are tinted with the same slot colours.
## D. Every route is drawn through the street its two blocks share, so no
##    route line crosses a third block.
## E. block_frontier: Outland is hostile to every faction.
## F. The Territory panel uses the sidebar fonts and sizes.

const CampaignMapColors = preload("res://scripts/ui/campaign_map_colors.gd")
const CampaignSquadTokens = preload("res://scripts/ui/campaign_squad_tokens.gd")
const CampaignTerritoryVisualizer = preload("res://scripts/ui/campaign_territory_visualizer.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignNodeMapScene = preload("res://scenes/ui/campaign_node_map.tscn")
const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")

var _fails := 0
var _checks := 0
var _save_backup := ""


func _check(cond: bool, name: String) -> void:
	_checks += 1
	if cond:
		print("MAP_READ OK: " + name)
	else:
		_fails += 1
		printerr("MAP_READ FAIL: " + name)


func _ready() -> void:
	if FileAccess.file_exists(GlobalData.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(GlobalData.SAVE_PATH)
	await get_tree().process_frame
	var res := RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	_check(bool(res.get("ok", false)), "block_frontier starts")

	_test_a_slot_colours()
	_test_b_tokens()
	_test_c_territory_tint()
	_test_d_route_paths()
	_test_e_outland_hostile()

	var map = CampaignNodeMapScene.instantiate()
	add_child(map)
	map.size = Vector2(1900, 1000)
	await get_tree().process_frame
	await get_tree().process_frame
	_test_d_map_uses_street_paths(map)
	_test_f_territory_fonts(map)
	map.queue_free()

	if _save_backup != "":
		var f := FileAccess.open(GlobalData.SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_save_backup)
			f.close()
	print("MAP_READABILITY_VERIFY: checks=%d fails=%d" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_a_slot_colours() -> void:
	var player := FactionSystem.get_player_faction()
	_check(player == "federation", "A: the default player faction is federation")
	_check(CampaignMapColors.color_for("federation") == CampaignMapColors.SLOT_COLORS[0], "A: the player is blue (slot 1)")
	_check(CampaignMapColors.color_for("zeon") == CampaignMapColors.SLOT_COLORS[1], "A: Zeon is red (slot 2)")
	_check(CampaignMapColors.color_for("outland") == CampaignMapColors.SLOT_COLORS[2], "A: Outland is green (slot 3)")
	_check(CampaignMapColors.color_for("scavenger") == CampaignMapColors.SLOT_COLORS[3], "A: Scavenger is yellow (slot 4)")
	_check(CampaignMapColors.color_for("") == CampaignMapColors.COLOR_UNKNOWN, "A: no faction is grey")
	_check(CampaignMapColors.color_for("nobody") == CampaignMapColors.COLOR_UNKNOWN, "A: an unknown faction is grey")
	# Playing another faction keeps the player blue and shifts the others.
	_check(FactionSystem.set_player_faction("zeon"), "A: the player faction can be switched to zeon")
	_check(CampaignMapColors.color_for("zeon") == CampaignMapColors.SLOT_COLORS[0], "A: as Zeon, Zeon is blue")
	_check(CampaignMapColors.color_for("federation") == CampaignMapColors.SLOT_COLORS[1], "A: as Zeon, Federation is red")
	FactionSystem.set_player_faction(player)
	_check(FactionSystem.get_player_faction() == player, "A: the player faction is restored")
	# Battle paint is untouched.
	_check(FactionSystem.get_faction_paint("outland")["base"] != CampaignMapColors.color_for("outland"), "A: Outland battle paint is not the map green")


func _test_b_tokens() -> void:
	_check(CampaignSquadTokens.color_for_faction("zeon") == CampaignMapColors.color_for("zeon"), "B: token colour comes from the map slot colours")
	var tokens := CampaignSquadTokens.build_tokens({"blk_01": Vector2(100, 100)}, [], [], "federation", "blk_01")
	var convoy := {}
	for t in tokens:
		if str(t.get("kind", "")) == CampaignSquadTokens.KIND_CONVOY:
			convoy = t
	_check(not convoy.is_empty(), "B: the convoy token is built")
	_check(convoy.get("color", Color.BLACK) == CampaignMapColors.color_for("federation"), "B: the convoy is the player's blue")


func _test_c_territory_tint() -> void:
	var style := CampaignTerritoryVisualizer.style_for({"control": CampaignTerritory.ControlState.CONTROLLED, "controller": "zeon"})
	var fill: Color = style.get("fill", Color.BLACK)
	var want := CampaignMapColors.color_for("zeon")
	_check(is_equal_approx(fill.r, want.r) and is_equal_approx(fill.g, want.g) and is_equal_approx(fill.b, want.b), "C: a Zeon block is tinted with the map red")


func _test_d_route_paths() -> void:
	var blocks := CampaignMapBlocks.get_blocks()
	var by_id := {}
	for b in blocks:
		by_id[str(b["id"])] = b
	var pairs := CampaignMapBlocks.adjacency_pairs(blocks)
	_check(pairs.size() > 0, "D: the block map has adjacent pairs")
	var all_four := true
	var ends_ok := true
	var crossings := 0
	for p in pairs:
		var a: Dictionary = by_id[p[0]]
		var b: Dictionary = by_id[p[1]]
		var path := CampaignMapBlocks.route_path(a, b)
		if path.size() != 4:
			all_four = false
			continue
		if path[0] != (a["rect"] as Rect2).get_center() or path[3] != (b["rect"] as Rect2).get_center():
			ends_ok = false
		for other in blocks:
			var oid := str(other["id"])
			if oid == p[0] or oid == p[1]:
				continue
			if _path_enters(path, other["polygon"]):
				crossings += 1
	_check(all_four, "D: every route between adjacent blocks bends through the street (4 points)")
	_check(ends_ok, "D: every route starts and ends at the block centres")
	_check(crossings == 0, "D: no route line crosses a third block (crossings=%d)" % crossings)
	# The middle leg is the street crossing: straight across (axis-aligned) and
	# exactly one STREET wide, so the player sees which street links the blocks.
	var street_ok := true
	for p in pairs:
		var path := CampaignMapBlocks.route_path(by_id[p[0]], by_id[p[1]])
		if path.size() != 4:
			continue
		var leg: Vector2 = path[2] - path[1]
		var axis_aligned := is_zero_approx(leg.x) or is_zero_approx(leg.y)
		if not axis_aligned or not is_equal_approx(leg.length(), CampaignMapBlocks.STREET):
			street_ok = false
	_check(street_ok, "D: every route crosses its street straight across, one street wide")


func _test_d_map_uses_street_paths(map: Node) -> void:
	var pairs := CampaignMapBlocks.adjacency_pairs(CampaignMapBlocks.get_blocks())
	var p: Array = pairs[0]
	var drawn: PackedVector2Array = map.get_route_path(str(p[0]), str(p[1]))
	_check(drawn.size() == 4, "D: the map draws a block route as a street path")


func _test_e_outland_hostile() -> void:
	var hostile := FactionSystem.Relation.HOSTILE
	_check(FactionSystem.get_relation("federation", "outland") == hostile, "E: Outland is hostile to Federation")
	_check(FactionSystem.get_relation("zeon", "outland") == hostile, "E: Outland is hostile to Zeon")
	_check(FactionSystem.get_relation("federation", "zeon") == hostile, "E: Federation and Zeon stay hostile")


func _test_f_territory_fonts(map: Node) -> void:
	var title: Label = map._territory_title
	var info: Label = map._territory_info
	_check(title.get_theme_font_size("font_size") == 14, "F: the territory title is 14 px")
	_check(info.get_theme_font_size("font_size") == 11, "F: the territory details are 11 px, like the node details")
	_check(title.get_theme_font("font") == map.FONT_SEMIBOLD, "F: the territory title uses the sidebar title font")
	_check(info.get_theme_font("font") == map.FONT_REGULAR, "F: the territory details use the sidebar body font")


## True when any leg of the path touches the inside or the edge of `poly`.
func _path_enters(path: PackedVector2Array, poly: PackedVector2Array) -> bool:
	for i in range(path.size() - 1):
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
			return true
		for k in range(poly.size()):
			if Geometry2D.segment_intersects_segment(a, b, poly[k], poly[(k + 1) % poly.size()]) != null:
				return true
	return false
