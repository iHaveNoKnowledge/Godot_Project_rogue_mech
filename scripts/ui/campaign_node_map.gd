class_name CampaignNodeMap
extends Control

## ---------------------------------------------------------------------------
## STRATEGIC NODE MAP UI & NAVIGATION CONTROLLER — Phase C2.7
##
## Crime Boss: Rockay City & FTL-inspired strategic campaign interface.
## Consumes authoritative strategic systems:
##   - CampaignNodeRegistry: strategic Nodes & explicit Routes
##   - CampaignPlayerMovement: strategic player position and route movement
##   - CampaignNodeInspection: read-only node situation observation
##   - CampaignPlayerDispatch: action intent validation & routing
##   - CampaignTurnExecutive: sole campaign-turn authority
##   - FactionSystem, CampaignTerritory, CampaignBase, CampaignForce
##   - CampaignPlayerForce (read-only, for squad tokens)
##
## Block map: a node whose id is a city block has no button; the block is
## clicked instead and squads are drawn on it as tokens (CampaignSquadTokens).
##   - SaveGameIO / GlobalData: persistence & run state
##
## Zero duplicate authorities. Zero tactical grid traversal.
## ---------------------------------------------------------------------------

const CampaignNodeRegistry = preload("res://scripts/systems/campaign_node_registry.gd")
const CampaignPlayerMovement = preload("res://scripts/systems/campaign_player_movement.gd")
const CampaignNodeInspection = preload("res://scripts/systems/campaign_node_inspection.gd")
const CampaignPlayerDispatch = preload("res://scripts/systems/campaign_player_dispatch.gd")
const CampaignTurnExecutive = preload("res://scripts/systems/campaign_turn_executive.gd")
const CampaignTerritory = preload("res://scripts/systems/campaign_territory.gd")
const CampaignTerritoryVisualizer = preload("res://scripts/ui/campaign_territory_visualizer.gd")
const CampaignSquadTokens = preload("res://scripts/ui/campaign_squad_tokens.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignTurfWarManager = preload("res://scripts/systems/campaign_turf_war_manager.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
const CampaignTerritoryClaimAction = preload("res://scripts/systems/campaign_territory_claim_action.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const MonoTacticalStyle = preload("res://scripts/ui/mono_tactical_style.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
var _research_info: Label
var _research_buttons: VBoxContainer
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResupplyAction = preload("res://scripts/systems/campaign_resupply_action.gd")
const CampaignTradeAction = preload("res://scripts/systems/campaign_trade_action.gd")

const FONT_SEMIBOLD = preload("res://resources/fonts/ChakraPetch-SemiBold.ttf")
const FONT_MEDIUM = preload("res://resources/fonts/ChakraPetch-Medium.ttf")
const FONT_REGULAR = preload("res://resources/fonts/ChakraPetch-Regular.ttf")

const COLOR_BG = MonoTacticalStyle.BG
const COLOR_PANEL_BG = Color(MonoTacticalStyle.SURFACE, 0.97)
const COLOR_BORDER = MonoTacticalStyle.HAIRLINE
const COLOR_BORDER_HIGHLIGHT = MonoTacticalStyle.HAIRLINE_STRONG
const COLOR_TEXT_MAIN = MonoTacticalStyle.TEXT_MAIN
const COLOR_TEXT_MUTED = MonoTacticalStyle.TEXT_MUTED
const COLOR_REACHABLE = Color(0.72, 0.74, 0.76, 0.9)
const COLOR_CURRENT_PLAYER = Color(0.95, 0.78, 0.25, 1.0)
const COLOR_UNREACHABLE = Color(0.35, 0.38, 0.42, 1.0)
const COLOR_SUCCESS = Color(0.28, 0.85, 0.45, 1.0)
const COLOR_DANGER = Color(0.90, 0.30, 0.30, 1.0)

var _selected_node_id: String = ""
var _hovered_node_id: String = ""
var _rendered_nodes: Dictionary = {} # node_id -> Dictionary of layout data
var _rendered_routes: Array = [] # list of Dictionary { "a": String, "b": String }
var _node_buttons: Dictionary = {} # node_id -> Button
var _last_action_result: Dictionary = {}

# UI Component References
var _header_scenario_label: Label
var _header_turn_label: Label
var _header_faction_label: Label
var _header_resources_label: Label

var _map_scroll: ScrollContainer
var _map_canvas: Control
var _map_nodes_container: Control

var _info_title: Label
var _info_type: Label
var _info_presence_status: Label
var _info_details_label: Label
var _info_forces_label: Label

var _travel_button: Button
var _actions_container: VBoxContainer
var _feedback_label: Label

var _turn_label: Label
var _end_turn_button: Button
var _turn_status_label: Label
var _player_force_panel: CampaignPlayerForcePanel

# Territory block selection and Turf War panel (C5 UI)
var _selected_block_id: String = ""
var _blocks_cache: Array = []
var _block_id_set: Dictionary = {}
## Token picked for a move (a detachment id, CONVOY_TOKEN_ID, or ""). UI only.
var _picked_token_id: String = ""
const CONVOY_TOKEN_ID := CampaignSquadTokens.CONVOY_ID
## Shown when a unit that already moved this turn is picked or ordered.
const MOVED_THIS_TURN_TEXT := "%s has already moved this turn. End the turn to move again."
const NO_POINTS_TEXT := "The pilot has no action points left. End the turn to continue."
var _territory_title: Label
var _territory_info: Label
var _territory_buttons: VBoxContainer


func _ready() -> void:
	# C5-H: a fresh scene with no live engagement cannot own a "deployed" war,
	# so any such war is a stranded Mecha from an exit that skipped the funnels.
	CampaignTurfCombatBridge.recover_stranded()
	_create_ui_structure()
	refresh_map()
	# Auto-select player's current node if available
	var current_node := CampaignPlayerMovement.get_current_node_id()
	if current_node != "" and CampaignNodeRegistry.has_node(current_node):
		select_node(current_node)
	elif not _rendered_nodes.is_empty():
		select_node(str(_rendered_nodes.keys()[0]))


# -----------------------------------------------------------------------------
# UI CONSTRUCTION
# -----------------------------------------------------------------------------
func _create_ui_structure() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Main background
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Root Vertical Layout
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	# --- TOP HEADER BAR ---
	var header_panel := PanelContainer.new()
	header_panel.custom_minimum_size = Vector2(0, 52)
	var header_style := _create_flat_stylebox(Color(0.07, 0.08, 0.09, 0.98), COLOR_BORDER, 0, 1)
	header_style.content_margin_left = 16
	header_style.content_margin_right = 16
	header_style.content_margin_top = 8
	header_style.content_margin_bottom = 8
	header_panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(header_style))
	root_vbox.add_child(header_panel)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 16)
	header_panel.add_child(header_hbox)

	_header_scenario_label = Label.new()
	_header_scenario_label.text = "STRATEGIC OPERATIONS MAP"
	_header_scenario_label.add_theme_font_override("font", FONT_SEMIBOLD)
	_header_scenario_label.add_theme_font_size_override("font_size", 16)
	_header_scenario_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	header_hbox.add_child(_header_scenario_label)

	_header_turn_label = Label.new()
	_header_turn_label.text = "TURN: 1"
	_header_turn_label.add_theme_font_override("font", FONT_MEDIUM)
	_header_turn_label.add_theme_font_size_override("font_size", 13)
	_header_turn_label.add_theme_color_override("font_color", COLOR_REACHABLE)
	header_hbox.add_child(_header_turn_label)

	_header_faction_label = Label.new()
	_header_faction_label.text = "FACTION: FEDERATION"
	_header_faction_label.add_theme_font_override("font", FONT_MEDIUM)
	_header_faction_label.add_theme_font_size_override("font_size", 12)
	_header_faction_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	header_hbox.add_child(_header_faction_label)

	_header_resources_label = Label.new()
	_header_resources_label.text = "CREDITS: 0 | SCRAP: 0 | CORES: 0"
	_header_resources_label.add_theme_font_override("font", FONT_MEDIUM)
	_header_resources_label.add_theme_font_size_override("font_size", 12)
	_header_resources_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	_header_resources_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_resources_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_hbox.add_child(_header_resources_label)

	var save_btn := _create_button("SAVE", false, false, Vector2(70, 32))
	save_btn.pressed.connect(_on_save_pressed)
	header_hbox.add_child(save_btn)

	var hangar_btn := _create_button("HANGAR", false, false, Vector2(80, 32))
	hangar_btn.pressed.connect(_on_hangar_pressed)
	header_hbox.add_child(hangar_btn)

	var menu_btn := _create_button("MAIN MENU", false, true, Vector2(90, 32))
	menu_btn.pressed.connect(_on_menu_pressed)
	header_hbox.add_child(menu_btn)

	# --- MAIN WORKSPACE AREA (MAP CANVAS + RIGHT SIDEBAR) ---
	var workspace_hbox := HBoxContainer.new()
	workspace_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace_hbox.add_theme_constant_override("separation", 0)
	root_vbox.add_child(workspace_hbox)

	# Left/Center: Interactive Map Canvas Container
	var map_container := PanelContainer.new()
	map_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var map_bg_style := _create_flat_stylebox(MonoTacticalStyle.BG, COLOR_BORDER, 0, 1)
	map_container.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(map_bg_style))
	workspace_hbox.add_child(map_container)

	_map_scroll = ScrollContainer.new()
	_map_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_container.add_child(_map_scroll)

	_map_canvas = Control.new()
	_map_canvas.custom_minimum_size = CampaignMapBlocks.MAP_SIZE
	_map_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_map_canvas.draw.connect(_on_map_canvas_draw)
	_map_canvas.gui_input.connect(_on_map_canvas_gui_input)
	_map_scroll.add_child(_map_canvas)

	_map_nodes_container = Control.new()
	_map_nodes_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_nodes_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_canvas.add_child(_map_nodes_container)

	# Right: Information & Action Dock
	var sidebar_panel := PanelContainer.new()
	sidebar_panel.custom_minimum_size = Vector2(350, 0)
	sidebar_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sidebar_style := _create_flat_stylebox(COLOR_PANEL_BG, COLOR_BORDER, 0, 1)
	sidebar_style.content_margin_left = 18
	sidebar_style.content_margin_right = 18
	sidebar_style.content_margin_top = 16
	sidebar_style.content_margin_bottom = 16
	sidebar_panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(sidebar_style))
	workspace_hbox.add_child(sidebar_panel)

	var sidebar_scroll := ScrollContainer.new()
	sidebar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar_panel.add_child(sidebar_scroll)

	var sidebar_vbox := VBoxContainer.new()
	sidebar_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar_vbox.add_theme_constant_override("separation", 12)
	sidebar_scroll.add_child(sidebar_vbox)

	# --- Sidebar Section 1: Selected Node Header & Situation ---
	var sec1_label := _hud_section_label("LOCATION INTELLIGENCE")
	sidebar_vbox.add_child(sec1_label)

	_info_title = Label.new()
	_info_title.text = "NO SELECTION"
	_info_title.add_theme_font_override("font", FONT_SEMIBOLD)
	_info_title.add_theme_font_size_override("font_size", 18)
	_info_title.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	sidebar_vbox.add_child(_info_title)

	_info_type = Label.new()
	_info_type.text = "TYPE: -- // SECTOR: --"
	_info_type.add_theme_font_override("font", FONT_MEDIUM)
	_info_type.add_theme_font_size_override("font_size", 12)
	_info_type.add_theme_color_override("font_color", COLOR_REACHABLE)
	sidebar_vbox.add_child(_info_type)

	_info_presence_status = Label.new()
	_info_presence_status.text = "STATUS: --"
	_info_presence_status.add_theme_font_override("font", FONT_MEDIUM)
	_info_presence_status.add_theme_font_size_override("font_size", 12)
	_info_presence_status.add_theme_color_override("font_color", COLOR_CURRENT_PLAYER)
	sidebar_vbox.add_child(_info_presence_status)

	_info_details_label = Label.new()
	_info_details_label.text = "Territory: --\nBase: --"
	_info_details_label.add_theme_font_override("font", FONT_REGULAR)
	_info_details_label.add_theme_font_size_override("font_size", 11)
	_info_details_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	# Wrap: a long territory line widened the sidebar past its scroll area.
	_info_details_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_vbox.add_child(_info_details_label)

	_info_forces_label = Label.new()
	_info_forces_label.text = "Forces: none"
	_info_forces_label.add_theme_font_override("font", FONT_REGULAR)
	_info_forces_label.add_theme_font_size_override("font_size", 11)
	_info_forces_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_info_forces_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_vbox.add_child(_info_forces_label)

	sidebar_vbox.add_child(_create_separator())

	# --- Sidebar Section 2: Strategic Navigation & Actions ---
	var sec2_label := _hud_section_label("STRATEGIC OPERATIONS")
	sidebar_vbox.add_child(sec2_label)

	_travel_button = _create_button("TRAVEL TO NODE", true, false, Vector2(0, 36))
	_travel_button.pressed.connect(_on_travel_pressed)
	sidebar_vbox.add_child(_travel_button)

	_actions_container = VBoxContainer.new()
	_actions_container.add_theme_constant_override("separation", 6)
	sidebar_vbox.add_child(_actions_container)

	_feedback_label = Label.new()
	_feedback_label.text = "Ready"
	_feedback_label.add_theme_font_override("font", FONT_REGULAR)
	_feedback_label.add_theme_font_size_override("font_size", 11)
	_feedback_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_vbox.add_child(_feedback_label)
	sidebar_vbox.add_child(_build_territory_panel())

	sidebar_vbox.add_child(_create_separator())

	# --- Sidebar Section 2b: Player Detachments (Phase C8-B) ---
	# ADR 0006: research lines (BASTION, RAPTOR) and the data cores that pay for them.
	var sec_research := _hud_section_label("RESEARCH")
	sidebar_vbox.add_child(sec_research)
	_research_info = Label.new()
	_research_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_research_info.add_theme_font_override("font", FONT_REGULAR)
	_research_info.add_theme_font_size_override("font_size", 11)
	_research_info.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	sidebar_vbox.add_child(_research_info)
	_research_buttons = VBoxContainer.new()
	sidebar_vbox.add_child(_research_buttons)
	_refresh_research_panel()
	var sec_forces_label := _hud_section_label("YOUR DETACHMENTS")
	sidebar_vbox.add_child(sec_forces_label)

	_player_force_panel = CampaignPlayerForcePanel.new()
	_player_force_panel.name = "PlayerForcePanel"
	sidebar_vbox.add_child(_player_force_panel)
	# A squad moved from the panel's own buttons must move its token too.
	_player_force_panel.refreshed.connect(_on_player_force_panel_refreshed)

	# --- Sidebar Section 3: Campaign Turn Progression ---
	var sec3_label := _hud_section_label("CAMPAIGN SIMULATION")
	sidebar_vbox.add_child(sec3_label)

	_turn_label = Label.new()
	_turn_label.text = "Turn: 1"
	_turn_label.add_theme_font_override("font", FONT_MEDIUM)
	_turn_label.add_theme_font_size_override("font_size", 13)
	_turn_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	sidebar_vbox.add_child(_turn_label)

	_end_turn_button = _create_button("END CAMPAIGN TURN", false, false, Vector2(0, 36))
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	sidebar_vbox.add_child(_end_turn_button)

	_turn_status_label = Label.new()
	_turn_status_label.text = "Turn ready."
	_turn_status_label.add_theme_font_override("font", FONT_REGULAR)
	_turn_status_label.add_theme_font_size_override("font_size", 10)
	_turn_status_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_turn_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_vbox.add_child(_turn_status_label)


# -----------------------------------------------------------------------------
# STRATEGIC MAP RENDERING & TOPOLOGY SYNCHRONIZATION
# -----------------------------------------------------------------------------
func refresh_map() -> void:
	_update_header()
	_refresh_research_panel()
	_rebuild_node_widgets()
	_rebuild_routes_data()
	if _map_canvas:
		_map_canvas.queue_redraw()
	_update_info_panel()
	if _player_force_panel:
		_player_force_panel.refresh()


func _update_header() -> void:
	if _header_scenario_label:
		var s_id := GlobalData.current_campaign_scenario_id if GlobalData else ""
		_header_scenario_label.text = "SCENARIO: %s" % (s_id.to_upper() if s_id != "" else "TACTICAL CAMPAIGN")
	if _header_turn_label:
		_header_turn_label.text = "TURN: %d  ·  PILOT AP %d/%d" % [
			CampaignTurnExecutive.get_turn(), CampaignPilotPoints.points_left(), CampaignPilotPoints.points_per_turn()]
	# The sidebar turn line was set once to "Turn: 1" and never updated.
	if _turn_label:
		_turn_label.text = "Turn: %d" % CampaignTurnExecutive.get_turn()
	if _header_faction_label:
		var f_id := GlobalData.current_campaign_faction_id if GlobalData else ""
		_header_faction_label.text = "FACTION: %s" % (f_id.to_upper() if f_id != "" else "FEDERATION")
	if _header_resources_label:
		var creds := int(GlobalData.currency.credits) if (GlobalData and GlobalData.currency) else 0
		var scrap := int(GlobalData.currency.scrap) if (GlobalData and GlobalData.currency) else 0
		var cores := int(GlobalData.currency.data_cores) if (GlobalData and GlobalData.currency) else 0
		var fuel_cur := int(GlobalData.fuel.convoy_fuel) if (GlobalData and GlobalData.fuel) else 0
		var fuel_max := int(GlobalData.fuel.convoy_max_fuel) if (GlobalData and GlobalData.fuel) else 0
		_header_resources_label.text = "CREDITS: %d | SCRAP: %d | CORES: %d | FUEL: %d/%d" % [
			creds, scrap, cores, fuel_cur, fuel_max
		]


func _rebuild_node_widgets() -> void:
	if not _map_nodes_container:
		return

	# Clear previous node widgets
	for child in _map_nodes_container.get_children():
		child.queue_free()
	_rendered_nodes.clear()
	_node_buttons.clear()

	var nodes := CampaignNodeRegistry.get_nodes()
	var total_nodes := nodes.size()
	var player_node_id := CampaignPlayerMovement.get_current_node_id()

	for i in total_nodes:
		var node_data: Dictionary = nodes[i]
		var node_id := str(node_data.get("id", ""))
		if node_id == "":
			continue

		# Resolve map position or fallback
		var pos := _resolve_node_position(node_data, i, total_nodes)
		_rendered_nodes[node_id] = {
			"id": node_id,
			"node_type": str(node_data.get("node_type", "")),
			"sector": int(node_data.get("sector", 1)),
			"position": pos,
			"data": node_data,
		}

		# A node that is a city block is shown and clicked through the block
		# itself (and its squads as tokens); only block-less nodes keep a button.
		if _is_block_node(node_id):
			continue

		# Create node UI button
		var btn := _create_node_button(node_id, _rendered_nodes[node_id], player_node_id)
		btn.position = pos - btn.custom_minimum_size * 0.5
		_map_nodes_container.add_child(btn)
		_node_buttons[node_id] = btn


func _resolve_node_position(node_data: Dictionary, index: int, total: int) -> Vector2:
	var raw_pos = node_data.get("map_position", Vector2(-1, -1))
	if raw_pos is Vector2 and raw_pos.x >= 0 and raw_pos.y >= 0 and raw_pos != Vector2.ZERO:
		return raw_pos

	# Deterministic layout fallback: distribute across comfortable canvas space
	return calculate_fallback_position(index, total, int(node_data.get("sector", 1)))


static func calculate_fallback_position(index: int, total: int, sector: int = 1, bounds: Rect2 = Rect2(120, 100, 700, 480)) -> Vector2:
	if total <= 1:
		return bounds.position + bounds.size * 0.5
	var step_x := bounds.size.x / maxf(1.0, float(total - 1))
	var x := bounds.position.x + float(index) * step_x
	var wave := sin(float(index) * 1.2) * (bounds.size.y * 0.22)
	var y := bounds.position.y + bounds.size.y * 0.5 + wave
	return Vector2(round(x), round(y))


func _create_node_button(node_id: String, layout_info: Dictionary, player_node_id: String) -> Button:
	var btn := Button.new()
	btn.name = "NodeBtn_%s" % node_id
	btn.custom_minimum_size = Vector2(130, 48)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP

	var is_player_here := (node_id == player_node_id)
	var is_reachable := is_node_reachable(node_id)
	var is_selected := (node_id == _selected_node_id)

	var node_type := str(layout_info.get("node_type", "")).to_upper()
	var short_name := node_id.replace("node_frontier_", "").replace("node_", "").to_upper()

	var prefix := ""
	if is_player_here:
		prefix = "◆ "
	elif is_reachable:
		prefix = "► "

	btn.text = "%s%s\n[%s]" % [prefix, short_name, node_type]
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Styling
	var bg_col := Color(0.10, 0.12, 0.14, 0.95)
	var border_col := COLOR_BORDER
	var text_col := COLOR_TEXT_MAIN

	if is_player_here:
		bg_col = Color(0.18, 0.15, 0.08, 0.98)
		border_col = COLOR_CURRENT_PLAYER
		text_col = COLOR_CURRENT_PLAYER
	elif is_selected:
		bg_col = Color(0.12, 0.18, 0.22, 0.98)
		border_col = COLOR_BORDER_HIGHLIGHT
		text_col = COLOR_TEXT_MAIN
	elif is_reachable:
		bg_col = Color(0.08, 0.16, 0.18, 0.95)
		border_col = COLOR_REACHABLE
		text_col = COLOR_REACHABLE

	var normal_style := _create_flat_stylebox(bg_col, border_col, 0, 2 if (is_player_here or is_selected) else 1)
	var hover_style := _create_flat_stylebox(bg_col.lightened(0.12), COLOR_BORDER_HIGHLIGHT, 0, 2)
	var pressed_style := _create_flat_stylebox(bg_col.lightened(0.20), COLOR_BORDER_HIGHLIGHT, 0, 2)

	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	btn.add_theme_font_override("font", FONT_MEDIUM)
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_color_override("font_color", text_col)

	btn.pressed.connect(_on_node_clicked.bind(node_id))
	btn.mouse_entered.connect(_on_node_hovered.bind(node_id))
	btn.mouse_exited.connect(_on_node_unhovered.bind(node_id))

	return btn


func _rebuild_routes_data() -> void:
	_rendered_routes.clear()
	var raw_routes := CampaignNodeRegistry.get_routes()
	var seen: Dictionary = {}

	for r in raw_routes:
		var a := str(r.get("a", ""))
		var b := str(r.get("b", ""))
		if a == "" or b == "" or a == b:
			continue
		var key := "%s<->%s" % [a, b] if a < b else "%s<->%s" % [b, a]
		if not seen.has(key):
			seen[key] = true
			_rendered_routes.append({ "a": a, "b": b })


## HUD section heading for the sidebar: "// TITLE", bright, semibold, 11 px.
func _hud_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = "// " + text
	lbl.add_theme_font_override("font", FONT_SEMIBOLD)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	return lbl


func _on_map_canvas_draw() -> void:
	MonoTacticalStyle.draw_glow(_map_canvas, _map_canvas.size)
	MonoTacticalStyle.draw_tactical_grid(_map_canvas, _map_canvas.size)
	if not _map_canvas:
		return

	var player_node_id := CampaignPlayerMovement.get_current_node_id()
	# Routes out of the convoy's block are drawn cyan ("you can travel here")
	# only while the pilot can still pay for a move (ADR 0004 action points).
	var convoy_can_move := CampaignPilotPoints.can_afford("move")

	# Draw block-based territory layer (read-only; beneath routes)
	var district_layout := CampaignTerritoryVisualizer.build_layout(
		CampaignMapBlocks.get_blocks(),
		CampaignTerritory.get_territories(),
		CampaignMapBlocks.assignments_for_scenario(GlobalData.current_campaign_scenario_id)
	)
	CampaignTerritoryVisualizer.draw(_map_canvas, district_layout)

	# Draw Route Connections
	for r in _rendered_routes:
		var a_id := str(r.get("a", ""))
		var b_id := str(r.get("b", ""))
		if not _rendered_nodes.has(a_id) or not _rendered_nodes.has(b_id):
			continue

		var path := get_route_path(a_id, b_id)

		var is_connected_to_player := convoy_can_move and (a_id == player_node_id or b_id == player_node_id)
		var is_selected_route := (is_connected_to_player and (a_id == _selected_node_id or b_id == _selected_node_id))

		var line_color := Color(0.20, 0.23, 0.28, 0.8)
		var line_width := 2.0

		if is_selected_route:
			line_color = Color(1.0, 1.0, 1.0, 1.0)
			line_width = 4.0
		elif is_connected_to_player:
			line_color = COLOR_REACHABLE
			line_width = 3.0

		_map_canvas.draw_polyline(path, line_color, line_width, true)

		# Waypoint indicator: the street crossing (or the midpoint of a straight line)
		var mid := (path[1] + path[2]) * 0.5 if path.size() == 4 else (path[0] + path[path.size() - 1]) * 0.5
		_map_canvas.draw_circle(mid, 3.0, line_color)

	# With a token picked, outline where it can move (green); otherwise outline
	# the blocks one route away from the convoy (where TRAVEL can go, cyan),
	# but only while the convoy still has its move this turn.
	var targets := get_move_targets()
	for b in _map_blocks():
		var bid := str((b as Dictionary).get("id", ""))
		if bid == _selected_block_id:
			continue
		if _picked_token_id != "":
			if targets.has(bid):
				_draw_block_outline(b, Color(COLOR_SUCCESS.r, COLOR_SUCCESS.g, COLOR_SUCCESS.b, 0.95), 3.0)
		elif convoy_can_move and is_node_reachable(bid):
			_draw_block_outline(b, Color(COLOR_REACHABLE.r, COLOR_REACHABLE.g, COLOR_REACHABLE.b, 0.85), 2.0)

	# Highlight the selected territory block
	if _selected_block_id != "":
		for b in _map_blocks():
			if str((b as Dictionary).get("id", "")) == _selected_block_id:
				_draw_block_outline(b, Color(MonoTacticalStyle.HAIRLINE_STRONG, 0.95), 4.0)

	# Data core points (ADR 0006) and the arms dealer (ADR 0006) sit under the tokens.
	_draw_data_core_markers()
	_draw_dealer_marker()
	# Squad tokens and the convoy marker sit on top of everything
	var tokens := get_squad_tokens()
	for t in tokens:
		if str(t.get("id", "")) == _picked_token_id:
			var r := float(t.get("radius", CampaignSquadTokens.RADIUS)) + 6.0
			_map_canvas.draw_arc(t["position"], r, 0.0, TAU, 40, COLOR_SUCCESS, 3.0, true)
	CampaignSquadTokens.draw(_map_canvas, tokens, FONT_SEMIBOLD)


## Points used to draw the route between two rendered nodes. Two blocks of the
## block map get a path through their shared street (C5-18), so the line never
## crosses a third block; anything else is a straight line between the nodes.
func get_route_path(a_id: String, b_id: String) -> PackedVector2Array:
	if _is_block_node(a_id) and _is_block_node(b_id):
		var ba := {}
		var bb := {}
		for b in _map_blocks():
			var bid := str((b as Dictionary).get("id", ""))
			if bid == a_id:
				ba = b
			elif bid == b_id:
				bb = b
		if not ba.is_empty() and not bb.is_empty():
			return CampaignMapBlocks.route_path(ba, bb)
	if not _rendered_nodes.has(a_id) or not _rendered_nodes.has(b_id):
		return PackedVector2Array()
	return PackedVector2Array([_rendered_nodes[a_id]["position"], _rendered_nodes[b_id]["position"]])


## The arms dealer (ADR 0006): a magenta diamond on its block while it is out.
func _draw_dealer_marker() -> void:
	var node := CampaignDealer.dealer_node()
	if node == "" or not _rendered_nodes.has(node):
		return
	var c: Vector2 = _rendered_nodes[node]["position"] + Vector2(30.0, -30.0)
	var pts := PackedVector2Array([c + Vector2(0, -9), c + Vector2(9, 0), c + Vector2(0, 9), c + Vector2(-9, 0), c + Vector2(0, -9)])
	_map_canvas.draw_colored_polygon(pts, Color(0.9, 0.3, 0.85, 0.95))
	_map_canvas.draw_polyline(pts, Color(0.0, 0.0, 0.0, 0.85), 1.5, true)


## Data core points (ADR 0006): a gold disc on each open point's block, grey when guarded.
func _draw_data_core_markers() -> void:
	var stacked := {}
	for p in CampaignDataCorePoints.get_points():
		var d: Dictionary = p
		if str(d.get("state", "")) != "open":
			continue
		var bid := str(d.get("block_id", ""))
		if not _rendered_nodes.has(bid):
			continue
		var index := int(stacked.get(bid, 0))
		stacked[bid] = index + 1
		var at: Vector2 = _rendered_nodes[bid]["position"] + Vector2(-30.0, -30.0 - 16.0 * index)
		var guarded := CampaignDataCorePoints.is_guarded(bid)
		var fill := Color(0.55, 0.55, 0.55, 0.95) if guarded else Color(1.0, 0.82, 0.25, 0.95)
		_map_canvas.draw_circle(at, 7.0, fill)
		_map_canvas.draw_arc(at, 7.0, 0.0, TAU, 24, Color(0.0, 0.0, 0.0, 0.85), 1.5, true)


func _draw_block_outline(block: Dictionary, color: Color, width: float) -> void:
	var outline: PackedVector2Array = block["polygon"]
	var closed := outline.duplicate()
	closed.append(outline[0])
	_map_canvas.draw_polyline(closed, color, width, true)


## Current squad tokens (player detachments, NPC squads, convoy marker),
## built fresh from the owners each call. Units that used their move this
## turn are marked spent (drawn dimmed). Read-only.
func get_squad_tokens() -> Array:
	var spent := {}
	for mid in CampaignMoveLedger.get_spent_ids():
		spent[str(mid)] = true
	# The convoy is spent when the pilot cannot pay for another move.
	if not CampaignPilotPoints.can_afford("move"):
		spent[CONVOY_TOKEN_ID] = true
	return CampaignSquadTokens.build_tokens(
		_token_positions(),
		CampaignForce.get_forces(),
		CampaignPlayerForce.get_detachments(),
		FactionSystem.get_player_faction(),
		CampaignPlayerMovement.get_current_node_id(),
		spent)


## Where a squad on each node is drawn: the block centre, or just under the
## button for a block-less node so the token does not hide the button text.
func _token_positions() -> Dictionary:
	var out := {}
	for nid in _rendered_nodes.keys():
		var pos: Vector2 = _rendered_nodes[nid]["position"]
		out[nid] = pos if _is_block_node(str(nid)) else pos + Vector2(0, 38)
	return out


func _map_blocks() -> Array:
	if _blocks_cache.is_empty():
		_blocks_cache = CampaignMapBlocks.get_blocks()
		for b in _blocks_cache:
			_block_id_set[str((b as Dictionary).get("id", ""))] = true
	return _blocks_cache


func _is_block_node(node_id: String) -> bool:
	_map_blocks()
	return _block_id_set.has(node_id)


# -----------------------------------------------------------------------------
# SELECTION, INSPECTION & INFORMATION DOCK
# -----------------------------------------------------------------------------
func select_node(node_id: String) -> void:
	if node_id == "" or not CampaignNodeRegistry.has_node(node_id):
		return
	_selected_node_id = node_id
	# A block node and its block are one place: keep both selections together.
	if _is_block_node(node_id) and _selected_block_id != node_id:
		_selected_block_id = node_id
		if _territory_buttons != null:
			_refresh_territory_panel()
	_rebuild_node_widgets()
	if _map_canvas:
		_map_canvas.queue_redraw()
	_update_info_panel()


func get_selected_node_id() -> String:
	return _selected_node_id


func get_current_player_node_id() -> String:
	return CampaignPlayerMovement.get_current_node_id()


func get_rendered_nodes() -> Array:
	return _rendered_nodes.keys()


func get_rendered_routes() -> Array:
	return _rendered_routes.duplicate(true)


func is_node_reachable(node_id: String) -> bool:
	if node_id == "":
		return false
	var player_node_id := CampaignPlayerMovement.get_current_node_id()
	if player_node_id == "" or player_node_id == node_id:
		return false
	return CampaignNodeRegistry.has_route(CampaignNodeRegistry.make_route_id(player_node_id, node_id))


func _update_info_panel() -> void:
	if _selected_node_id == "" or not CampaignNodeRegistry.has_node(_selected_node_id):
		_clear_info_panel()
		return

	var inspection := CampaignNodeInspection.inspect_node(_selected_node_id)
	if not bool(inspection.get("ok", false)):
		_clear_info_panel()
		return

	var node: Dictionary = inspection.get("node", {})
	var node_type := str(node.get("node_type", "")).to_upper()
	var sector := int(node.get("sector", 1))
	var player_node_id := CampaignPlayerMovement.get_current_node_id()
	var is_player_here := (_selected_node_id == player_node_id)
	var is_reachable := is_node_reachable(_selected_node_id)

	_info_title.text = _selected_node_id.replace("node_frontier_", "").replace("node_", "").to_upper()
	_info_type.text = "TYPE: %s // SECTOR: %d" % [node_type, sector]

	if is_player_here:
		_info_presence_status.text = "STATUS: ◆ CURRENT PLAYER LOCATION"
		_info_presence_status.add_theme_color_override("font_color", COLOR_CURRENT_PLAYER)
	elif is_reachable:
		_info_presence_status.text = "STATUS: ► REACHABLE (1 ROUTE HOP)"
		_info_presence_status.add_theme_color_override("font_color", COLOR_REACHABLE)
	else:
		_info_presence_status.text = "STATUS: × UNREACHABLE (NO DIRECT ROUTE)"
		_info_presence_status.add_theme_color_override("font_color", COLOR_UNREACHABLE)

	# Territory & Base details
	var terr: Dictionary = inspection.get("territory", {})
	var base: Dictionary = inspection.get("base", {})
	var details_text := ""
	if not terr.is_empty():
		details_text += "Territory: %s (Control: %s, Controller: %s)\n" % [
			str(terr.get("id", "")),
			CampaignTerritory.control_to_name(int(terr.get("control", 0))),
			str(terr.get("controller", "none")).to_upper()
		]
	else:
		details_text += "Territory: Unclaimed\n"

	if not base.is_empty():
		details_text += "Base: %s [%s] (Controller: %s)" % [
			str(base.get("id", "")),
			str(base.get("base_type", "")),
			str(base.get("controller", "none")).to_upper()
		]
		var assault_status := get_assault_status_text(str(base.get("id", "")))
		if assault_status != "":
			details_text += "\nAssault: %s" % assault_status
	else:
		details_text += "Base: None"

	_info_details_label.text = details_text

	# Forces details
	var forces: Array = inspection.get("forces", [])
	if forces.is_empty():
		_info_forces_label.text = "Forces: none present"
	else:
		var f_lines: Array = []
		for f in forces:
			f_lines.append("• %s [%s] Faction: %s | Units: %s | Str: %s" % [
				str(f.get("slug", f.get("id", ""))),
				str(f.get("force_type", "")),
				str(f.get("faction", "")).to_upper(),
				str(f.get("unit_count", "0")),
				str(f.get("strength", "0"))
			])
		_info_forces_label.text = "\n".join(f_lines)

	# Update Movement & Contextual Action Buttons
	_update_action_buttons(is_player_here, is_reachable, node_type, inspection)


## Read-only assault status for one base, composed purely from authoritative
## campaign state (no mutation, no new state). Returns "" when no ACTIVE
## defense battle exists for the base (terminal / no assault: no label):
##   PENDING (TURN cur/deadline) — assault record exists, deadline not passed.
##   EXPIRED — RESOLUTION PENDING — record past deadline, still unresolved.
##   DEFERRED — DEFEND AVAILABLE — ACTIVE battle with no scheduler record
##     (legacy/manual assault) while can_intervene() proves DEFEND eligible.
##   ACTIVE — ACTIVE battle with no record and no current eligibility.
static func get_assault_status_text(base_id: String) -> String:
	if base_id == "" or not CampaignBase.has_base(base_id):
		return ""
	var battle := CampaignBaseDefense.get_defense_battle_for_base(base_id)
	if battle.is_empty():
		return ""
	var battle_id := str(battle.get("id", ""))
	var record := CampaignBaseDefense.get_assault(battle_id)
	if record.is_empty():
		if CampaignBaseDefense.can_intervene(battle_id).get("ok", false):
			return "DEFERRED — DEFEND AVAILABLE"
		return "ACTIVE"
	if bool(record.get("expired", false)):
		return "EXPIRED — RESOLUTION PENDING"
	return "PENDING (TURN %d/%d)" % [
		CampaignTurnExecutive.get_turn(),
		int(record.get("deadline_turn", -1)),
	]


func _clear_info_panel() -> void:
	_info_title.text = "NO SELECTION"
	_info_type.text = "TYPE: -- // SECTOR: --"
	_info_presence_status.text = "STATUS: --"
	_info_details_label.text = "Territory: --\nBase: --"
	_info_forces_label.text = "Forces: none"
	_travel_button.visible = false
	for child in _actions_container.get_children():
		child.queue_free()


func _update_action_buttons(is_player_here: bool, is_reachable: bool, node_type: String, inspection: Dictionary) -> void:
	# Travel button: enabled only when reachable and not currently at the node
	_travel_button.visible = is_reachable and not is_player_here
	_travel_button.disabled = not is_reachable

	# Clear previous contextual action buttons
	for child in _actions_container.get_children():
		child.queue_free()

	if not is_player_here:
		return

	# Player is at this node: expose authoritative campaign actions
	# 1. Investigate (Always available at current node)
	var inv_btn := _create_button("INVESTIGATE LOCATION", false, false, Vector2(0, 32))
	inv_btn.pressed.connect(_on_action_investigate_pressed)
	_actions_container.add_child(inv_btn)

	# 2. Resupply (if valid resupply node type)
	if CampaignResupplyAction.is_resupply_node_type(node_type):
		var resupply_btn := _create_button("RESUPPLY CONVOY / MECHA", false, false, Vector2(0, 32))
		resupply_btn.pressed.connect(_on_action_resupply_pressed)
		_actions_container.add_child(resupply_btn)

	# 3. Trade (if valid trade node type)
	if CampaignTradeAction.is_trade_node_type(node_type):
		var trade_btn := _create_button("TRADE SUPPLIES", false, false, Vector2(0, 32))
		trade_btn.pressed.connect(_on_action_trade_pressed)
		_actions_container.add_child(trade_btn)

	# 4. Capture (if hostile/neutral base present)
	var base: Dictionary = inspection.get("base", {})
	if not base.is_empty() and str(base.get("controller", "")) != GlobalData.current_campaign_faction_id:
		var capture_btn := _create_button("CAPTURE BASE", false, false, Vector2(0, 32))
		capture_btn.pressed.connect(_on_action_capture_pressed)
		_actions_container.add_child(capture_btn)

	# 4b. Claim territory (C5-C): player stands at a node in an adjacent unowned territory
	if is_player_here and CampaignTerritoryClaimAction.get_claimable_territory_for_node(_selected_node_id) != "":
		var claim_btn := _create_button("CLAIM TERRITORY", false, false, Vector2(0, 32))
		claim_btn.pressed.connect(_on_action_claim_pressed)
		_actions_container.add_child(claim_btn)

	# 5. Attack (if hostile forces present)
	var forces: Array = inspection.get("forces", [])
	var has_hostiles := false
	for f in forces:
		if str(f.get("faction", "")) != GlobalData.current_campaign_faction_id:
			has_hostiles = true
			break
	if has_hostiles:
		var attack_btn := _create_button("ENGAGE ENEMY FORCES", false, false, Vector2(0, 32))
		attack_btn.pressed.connect(_on_action_attack_pressed)
		_actions_container.add_child(attack_btn)

	# 6. Defend (S2-A: only when the player-owned base here is under an
	#    ACTIVE assault; the domain handler re-validates everything, so the
	#    button is a trigger, never a state mutation)
	if not base.is_empty() \
			and str(base.get("controller", "")) == GlobalData.current_campaign_faction_id \
			and CampaignBaseDefense.is_base_under_attack(str(base.get("id", ""))):
		var defend_btn := _create_button("DEFEND BASE", false, false, Vector2(0, 32))
		defend_btn.pressed.connect(_on_action_defend_pressed)
		_actions_container.add_child(defend_btn)

	# 7. Recover (Phase 2D-1: only for a DISABLED player-owned base with no
	#    ACTIVE assault; the domain handler re-validates everything, so the
	#    button is a trigger, never a state mutation)
	if not base.is_empty() \
			and str(base.get("controller", "")) == GlobalData.current_campaign_faction_id \
			and int(base.get("state", -1)) == CampaignBase.BaseState.DISABLED \
			and not CampaignBaseDefense.is_base_under_attack(str(base.get("id", ""))):
		var recover_btn := _create_button("REACTIVATE BASE (150 CREDITS)", false, false, Vector2(0, 32))
		recover_btn.pressed.connect(_on_action_recover_pressed)
		_actions_container.add_child(recover_btn)


# -----------------------------------------------------------------------------
# STRATEGIC MOVEMENT & ACTION EXECUTION
# -----------------------------------------------------------------------------
func travel_to_node(destination_node_id: String) -> Dictionary:
	var cur := CampaignPlayerMovement.get_current_node_id()
	if destination_node_id == cur:
		var fail_res := {
			"ok": false,
			"changed": false,
			"from_node_id": cur,
			"to_node_id": destination_node_id,
			"reason": "already_at_node"
		}
		if _feedback_label:
			_feedback_label.text = "Already at %s" % destination_node_id
			_feedback_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
		return fail_res

	# The player-facing order: one hop for one pilot action point (ADR 0004).
	var receipt := CampaignPlayerMovement.order_move(destination_node_id)
	if bool(receipt.get("ok", false)) and bool(receipt.get("changed", false)):
		if _feedback_label:
			_feedback_label.text = "Traveled to %s%s%s" % [destination_node_id, _data_core_note(receipt), _dealer_note(receipt)]
			_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
		select_node(destination_node_id)
		refresh_map()
		if GlobalData:
			GlobalData.save_run()
		return receipt
	else:
		var reason := str(receipt.get("reason", "failed"))
		if _feedback_label:
			if reason == "no_action_points":
				_feedback_label.text = NO_POINTS_TEXT
			else:
				_feedback_label.text = "Travel rejected: %s" % reason
			_feedback_label.add_theme_color_override("font_color", COLOR_DANGER)
		return {
			"ok": false,
			"changed": false,
			"from_node_id": cur,
			"to_node_id": destination_node_id,
			"reason": reason
		}


func dispatch_node_action(action_id: String, payload: Dictionary = {}) -> Dictionary:
	var intent := CampaignPlayerDispatch.create_intent(action_id, _selected_node_id, payload)
	# Player-facing order: costs pilot action points (ADR 0004).
	var result := CampaignPlayerDispatch.dispatch_order(intent)
	_last_action_result = result.duplicate(true)

	if bool(result.get("ok", false)):
		var reason := str(result.get("reason", "success"))
		_feedback_label.text = "Action '%s' succeeded: %s" % [action_id.to_upper(), reason]
		_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
		refresh_map()
	else:
		var reason := str(result.get("reason", "failed"))
		if reason == "no_action_points":
			_feedback_label.text = NO_POINTS_TEXT
		else:
			_feedback_label.text = "Action '%s' rejected: %s" % [action_id.to_upper(), reason]
		_feedback_label.add_theme_color_override("font_color", COLOR_DANGER)

	return result


## Builds player-facing consequence lines purely from an already-returned
## turn receipt (plus read-only battle/base lookups for assault identity).
## Never re-runs simulation, emits no signals, mutates nothing. Only
## surfaces outcomes the receipt data proves: spy events (pre-formatted),
## newly created assaults, outcomes applied this tick, still-unresolved
## expiries, rival log entries, era changes, and enemy-base milestones.
## Routine noise (heat/detection/economy ticks, farmed counters) is skipped.
static func build_turn_consequence_lines(receipt: Dictionary) -> Array:
	var lines: Array = []
	if not bool(receipt.get("ok", false)):
		return lines
	var arrivals: Dictionary = receipt.get("arrivals", {})
	for entry in Array(arrivals.get("arrived", [])):
		var e: Dictionary = entry
		lines.append("%s squad (%d units) entered the map at %s." % [
			str(e.get("faction", "Unknown")).capitalize(),
			int(e.get("unit_count", 0)),
			str(e.get("node_id", "?"))])
	var spy: Dictionary = receipt.get("spy_event", {})
	if not spy.is_empty() and str(spy.get("name", "")) != "":
		lines.append("%s: %s" % [str(spy.get("name", "")), str(spy.get("desc", ""))])
	var assault: Dictionary = receipt.get("strategic_assault", {})
	var resolved_ids := {}
	for entry in Array(assault.get("auto_resolved", [])):
		var rbid := str((entry as Dictionary).get("battle_id", ""))
		if rbid != "":
			resolved_ids[rbid] = str((entry as Dictionary).get("outcome", ""))
	for entry in Array(assault.get("auto_resolved", [])):
		var rbid2 := str((entry as Dictionary).get("battle_id", ""))
		var where := _assault_site_name(rbid2)
		if str((entry as Dictionary).get("outcome", "")) == "defender_success":
			lines.append("Assault on %s broken. Defending forces hold." % where)
		else:
			lines.append("No relief reached %s in time. The base is disabled." % where)
	for bid in Array(assault.get("created", [])):
		lines.append("New assault reported at %s." % _assault_site_name(str(bid)))
	for bid in Array(assault.get("expired_marked", [])):
		var ebid := str(bid)
		if not resolved_ids.has(ebid):
			lines.append("Assault at %s passed its deadline unresolved." % _assault_site_name(ebid))
	var rival: Dictionary = receipt.get("rival", {})
	for entry in Array(rival.get("event_log", [])):
		if str(entry) != "":
			lines.append(str(entry))
	var era: Dictionary = receipt.get("era", {})
	if bool(era.get("phase_changed", false)) and str(era.get("era_name", "")) != "":
		lines.append("Entered new era: %s." % str(era.get("era_name", "")))
	if bool(receipt.get("enemy_base_spawn_requested", false)):
		lines.append("Enemy research base signature detected.")
	if bool(receipt.get("enemy_base_completed", false)):
		lines.append("Enemy research base completed its program.")
	return lines


## Names the assault site for a battle id from authoritative records only:
## base id when a base anchors the battle node, else the node id, else the
## battle id itself. Never invents or resolves anything.
static func _assault_site_name(battle_id: String) -> String:
	if battle_id == "" or not CampaignBattle.has_battle(battle_id):
		return battle_id
	var node_id := str(CampaignBattle.get_battle(battle_id).get("node_id", ""))
	if node_id != "":
		var base := CampaignBase.get_base_at_node(node_id)
		if not base.is_empty():
			return str(base.get("id", node_id))
		return node_id
	return battle_id


func advance_turn() -> Dictionary:
	var receipt := CampaignTurnExecutive.advance_campaign_turn("player_end_turn")
	if bool(receipt.get("ok", false)):
		var status_lines: Array = ["Turn %d completed successfully." % int(receipt.get("turn", 0))]
		status_lines.append_array(build_turn_consequence_lines(receipt))
		_turn_status_label.text = "\n".join(status_lines)
		_turn_status_label.add_theme_color_override("font_color", COLOR_SUCCESS)
	else:
		_turn_status_label.text = "Turn advance rejected: %s" % str(receipt.get("error", "failed"))
		_turn_status_label.add_theme_color_override("font_color", COLOR_DANGER)
	refresh_map()
	GlobalData.save_run()
	return receipt


func _on_action_investigate_pressed() -> void:
	dispatch_node_action("investigate")


func _on_action_resupply_pressed() -> void:
	dispatch_node_action("resupply")


func _on_action_trade_pressed() -> void:
	dispatch_node_action("trade", { "operation": "buy", "item_id": "fuel_canister", "quantity": 1 })


func _on_action_capture_pressed() -> void:
	dispatch_node_action("capture")


func _on_action_claim_pressed() -> void:
	dispatch_node_action("claim")


func _on_action_attack_pressed() -> void:
	dispatch_node_action("attack")


func _on_action_defend_pressed() -> void:
	dispatch_node_action("defend")


func _on_action_recover_pressed() -> void:
	dispatch_node_action("recover")


func _on_node_clicked(node_id: String) -> void:
	select_node(node_id)


func _on_node_hovered(node_id: String) -> void:
	_hovered_node_id = node_id
	if _map_canvas:
		_map_canvas.queue_redraw()


func _on_node_unhovered(node_id: String) -> void:
	if _hovered_node_id == node_id:
		_hovered_node_id = ""
		if _map_canvas:
			_map_canvas.queue_redraw()


func _on_travel_pressed() -> void:
	if _selected_node_id != "":
		travel_to_node(_selected_node_id)


func _on_end_turn_pressed() -> void:
	advance_turn()


func _on_save_pressed() -> void:
	var ok := GlobalData.save_run()
	if ok:
		_feedback_label.text = "Campaign saved successfully."
		_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
	else:
		_feedback_label.text = "Failed to save campaign."
		_feedback_label.add_theme_color_override("font_color", COLOR_DANGER)


func _on_hangar_pressed() -> void:
	GlobalData.save_run()
	GameManager.enter_hangar()


func _on_menu_pressed() -> void:
	GlobalData.save_run()
	GameManager.return_to_menu()


# -----------------------------------------------------------------------------
# UI STYLE HELPERS
# -----------------------------------------------------------------------------
func _create_button(text: String, is_primary: bool = false, is_ghost: bool = false, min_size: Vector2 = Vector2.ZERO) -> Button:
	var btn := Button.new()
	btn.text = text
	if min_size != Vector2.ZERO:
		btn.custom_minimum_size = min_size
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER

	MonoTacticalStyle.style_button(btn, "primary" if is_primary else ("ghost" if is_ghost else "normal"))
	btn.add_theme_font_override("font", FONT_MEDIUM)
	btn.add_theme_font_size_override("font_size", 11)

	return btn


func _create_flat_stylebox(bg_color: Color, border_color: Color, corner_radius: int = 0, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.corner_radius_top_left = corner_radius
	style.corner_radius_top_right = corner_radius
	style.corner_radius_bottom_left = corner_radius
	style.corner_radius_bottom_right = corner_radius
	style.border_width_left = border_width
	style.border_width_right = border_width
	style.border_width_top = border_width
	style.border_width_bottom = border_width
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _create_separator() -> HSeparator:
	var sep := HSeparator.new()
	var s := StyleBoxFlat.new()
	s.bg_color = MonoTacticalStyle.SURFACE_RAISED
	s.border_width_top = 1
	s.border_color = MonoTacticalStyle.HAIRLINE
	sep.add_theme_stylebox_override("separator", s)
	return sep


# -----------------------------------------------------------------------------
# TERRITORY BLOCKS & TURF WAR PANEL
# -----------------------------------------------------------------------------
func _build_territory_panel() -> Control:
	var box := VBoxContainer.new()
	# Same fonts and sizes as the rest of the sidebar (title 14, details 11).
	_territory_title = Label.new()
	_territory_title.add_theme_font_override("font", FONT_SEMIBOLD)
	_territory_title.add_theme_font_size_override("font_size", 14)
	_territory_title.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	box.add_child(_territory_title)
	_territory_info = Label.new()
	_territory_info.add_theme_font_override("font", FONT_REGULAR)
	_territory_info.add_theme_font_size_override("font_size", 11)
	_territory_info.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	_territory_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_territory_info)
	_territory_buttons = VBoxContainer.new()
	box.add_child(_territory_buttons)
	_refresh_territory_panel()
	return box


func _on_map_canvas_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		cancel_token_pick()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		handle_map_click(event.position)


## One left click on the map, G-Gen / SRW style:
##   - on your squad or the convoy: pick it (click it again to drop it)
##   - with a token picked, on a green block: move it there
##   - anywhere else: drop the pick and select the block under the click
## Returns what happened: {"action": "picked"|"unpicked"|"moved"|"move_failed"|
## "selected"|"none", ...}. Moves go through the existing actions only
## (CampaignPlayerForceAction via the detachment panel, CampaignPlayerMovement
## via travel_to_node); the map never moves a squad itself.
func handle_map_click(pos: Vector2) -> Dictionary:
	var tok := CampaignSquadTokens.token_at(pos, get_squad_tokens())
	var kind := str(tok.get("kind", ""))
	if kind == CampaignSquadTokens.KIND_PLAYER or kind == CampaignSquadTokens.KIND_CONVOY:
		var tid := str(tok.get("id", ""))
		if tid == _picked_token_id:
			cancel_token_pick()
			return {"action": "unpicked", "token_id": tid}
		pick_token(tid)
		var left := _moves_left(tid)
		if left <= 0 and _feedback_label:
			if tid == CONVOY_TOKEN_ID:
				_feedback_label.text = NO_POINTS_TEXT
			else:
				_feedback_label.text = MOVED_THIS_TURN_TEXT % ("Squad %s" % tid)
			_feedback_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
		return {"action": "picked", "token_id": tid, "moves_left": left}

	var hit := CampaignMapBlocks.block_at(pos, _map_blocks())
	var bid := str(hit.get("id", ""))
	if _picked_token_id != "" and bid != "" and get_move_targets().has(bid):
		var receipt := move_picked_token(bid)
		receipt["action"] = "moved" if bool(receipt.get("ok", false)) else "move_failed"
		return receipt

	cancel_token_pick()
	if bid == "":
		return {"action": "none"}
	select_block(bid)
	return {"action": "selected", "block_id": bid}


## Picks a squad token (detachment id) or the convoy (CONVOY_TOKEN_ID).
## Picking a detachment also selects it in the detachment panel.
func pick_token(token_id: String) -> bool:
	var node_id := _node_of_token(token_id)
	if node_id == "":
		return false
	_picked_token_id = token_id
	if token_id != CONVOY_TOKEN_ID and _player_force_panel:
		_player_force_panel.select_detachment(token_id)
	if _is_block_node(node_id):
		select_block(node_id)
	if _map_canvas:
		_map_canvas.queue_redraw()
	return true


func cancel_token_pick() -> void:
	if _picked_token_id == "":
		return
	_picked_token_id = ""
	if _map_canvas:
		_map_canvas.queue_redraw()


func get_picked_token_id() -> String:
	return _picked_token_id


## Nodes the picked token can move to now: one route hop from where it is.
## Empty when nothing is picked, the picked squad cannot move, it already used
## its move this turn (CampaignMoveLedger), or (convoy) the pilot has no action
## point left for a move.
func get_move_targets() -> Array:
	if _picked_token_id == "":
		return []
	if _picked_token_id != CONVOY_TOKEN_ID and not CampaignPlayerForce.is_active(_picked_token_id):
		return []
	if _moves_left(_picked_token_id) <= 0:
		return []
	var node_id := _node_of_token(_picked_token_id)
	if node_id == "" or not CampaignNodeRegistry.has_node(node_id):
		return []
	var out: Array = []
	for nid in CampaignNodeRegistry.get_connected_node_ids(node_id):
		out.append(str(nid))
	out.sort()
	return out


## Moves the picked token one route hop. The convoy travels through
## travel_to_node; a detachment moves through the detachment panel, which
## validates through CampaignPlayerForceAction and saves.
func move_picked_token(destination_node_id: String) -> Dictionary:
	var tid := _picked_token_id
	if tid == "":
		return {"ok": false, "reason": "no_token_picked"}
	var receipt: Dictionary
	if tid == CONVOY_TOKEN_ID:
		receipt = travel_to_node(destination_node_id)
	elif _player_force_panel == null:
		receipt = {"ok": false, "reason": "no_detachment_panel"}
	else:
		_player_force_panel.select_detachment(tid)
		if not _player_force_panel.select_destination(destination_node_id):
			receipt = {"ok": false, "reason": "not_a_destination"}
		else:
			receipt = _player_force_panel.execute_move()
		if _feedback_label:
			if bool(receipt.get("ok", false)):
				_feedback_label.text = "Squad %s moved to %s" % [tid, destination_node_id]
				_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS)
			elif str(receipt.get("reason", "")) == "already_moved_this_turn":
				_feedback_label.text = MOVED_THIS_TURN_TEXT % ("Squad %s" % tid)
				_feedback_label.add_theme_color_override("font_color", COLOR_DANGER)
			else:
				_feedback_label.text = "Squad move rejected: %s" % str(receipt.get("reason", "failed"))
				_feedback_label.add_theme_color_override("font_color", COLOR_DANGER)
	_picked_token_id = ""
	if bool(receipt.get("ok", false)) and _is_block_node(destination_node_id):
		select_block(destination_node_id)
	if _map_canvas:
		_map_canvas.queue_redraw()
	return receipt


## Moves a token can still make this turn: the convoy as many as the pilot's
## points pay for, a squad what CampaignMoveLedger allows (one hop per turn).
func _moves_left(token_id: String) -> int:
	if token_id == CONVOY_TOKEN_ID:
		var cost := CampaignPilotPoints.cost_of("move")
		return CampaignPilotPoints.points_left() / cost if cost > 0 else 99
	return CampaignMoveLedger.moves_left(token_id)


func _node_of_token(token_id: String) -> String:
	if token_id == CONVOY_TOKEN_ID:
		return CampaignPlayerMovement.get_current_node_id()
	if token_id == "" or not CampaignPlayerForce.has_detachment(token_id):
		return ""
	return str(CampaignPlayerForce.get_detachment(token_id).get("node_id", ""))


func _on_player_force_panel_refreshed() -> void:
	if _map_canvas:
		_map_canvas.queue_redraw()


func select_block(block_id: String) -> void:
	_selected_block_id = block_id
	_refresh_territory_panel()
	# One block = one node: clicking the block also selects its node, so the
	# info panel (TRAVEL and node actions) follows the click.
	if CampaignNodeRegistry.has_node(block_id) and _selected_node_id != block_id:
		select_node(block_id)
	elif _map_canvas:
		_map_canvas.queue_redraw()


func _territory_id_for_selected() -> String:
	var assign := CampaignMapBlocks.assignments_for_scenario(GlobalData.current_campaign_scenario_id)
	return str(assign.get(_selected_block_id, ""))


func _clear_territory_buttons() -> void:
	# Detach first so stale buttons are never found or pressed in the same frame.
	for c in _territory_buttons.get_children():
		_territory_buttons.remove_child(c)
		c.queue_free()


## The data core line of a block's panel (ADR 0006); empty when the block has no open point.
func _data_core_text(block_id: String) -> String:
	var n := CampaignDataCorePoints.open_points_at(block_id).size()
	if n == 0:
		return ""
	return "\nData core points: %d%s" % [n, " (guarded: take the block first)" if CampaignDataCorePoints.is_guarded(block_id) else ""]


func _refresh_territory_panel() -> void:
	if _territory_title == null:
		return
	_clear_territory_buttons()
	if _selected_block_id == "":
		_territory_title.text = "TERRITORY"
		_territory_info.text = "คลิกบล็อกบนแผนที่เพื่อดูดินแดน"
		return
	var tid := _territory_id_for_selected()
	if tid == "" or not CampaignTerritory.has_territory(tid):
		_territory_title.text = "BLOCK %s" % _selected_block_id.to_upper()
		_territory_info.text = "บล็อกนี้ยังไม่มีดินแดน"
		_territory_info.text += _data_core_text(_selected_block_id)
		_build_dealer_buttons(_selected_block_id)
		return
	var controller := CampaignTerritory.get_controller(tid)
	var owner_name := FactionSystem.get_faction_name(controller) if controller != "" else "ไม่มีเจ้าของ"
	var state := CampaignTerritory.control_to_name(CampaignTerritory.get_control_state(tid))
	_territory_title.text = tid
	# The pilots hired at bases are the pool squads are formed from (ADR 0005); the old Grunt pool is not shown.
	var dc_text := _data_core_text(_selected_block_id)
	_territory_info.text = "สถานะ: %s\nเจ้าของ: %s\nนักบินว่าง: %d%s" % [state, owner_name, CampaignPilotPool.get_pool().size(), dc_text]
	var wars := CampaignTurfWarManager.get_war_for_territory(tid)
	if not wars.is_empty():
		_build_war_buttons(wars[0])
	else:
		_build_idle_buttons(tid)
	_build_dealer_buttons(_selected_block_id)


## ADR 0006 arms dealer: its offer on this block, and the two ways to buy it when the convoy is here.
func _build_dealer_buttons(block_id: String) -> void:
	var offer := CampaignDealer.offer_at(block_id)
	if offer.is_empty():
		return
	var price := int(offer.get("price", 0))
	var label := str(offer.get("name", ""))
	var here := str(CampaignPlayerMovement.get_current_node_id()) == block_id
	_territory_info.text += "
ARMS DEALER: %s, %d cr (%s)" % [label, price, "here" if here else "bring the convoy here to trade"]
	if not here:
		return
	var install_btn := _create_button("BUY & INSTALL (%d cr)" % price, false, false, Vector2(0, 32))
	install_btn.pressed.connect(_on_dealer_buy_pressed.bind(block_id, "install"))
	_territory_buttons.add_child(install_btn)
	var research_btn := _create_button("BUY & RESEARCH (%d cr, %d DC)" % [price, int(offer.get("cores", 1))], false, false, Vector2(0, 32))
	research_btn.pressed.connect(_on_dealer_buy_pressed.bind(block_id, "research"))
	_territory_buttons.add_child(research_btn)


func _on_dealer_buy_pressed(block_id: String, mode: String) -> void:
	var r := CampaignDealer.buy(block_id, mode)
	var ok := bool(r.get("ok", false))
	var detail := "Bought %s (%s); it reaches a base with the convoy" % [str(r.get("name", "")), mode] if ok else "Dealer: %s" % str(r.get("reason", "failed"))
	if ok:
		GlobalData.save_run()
	_set_territory_feedback(detail, ok)


func _build_idle_buttons(tid: String) -> void:
	_build_hiring_buttons()
	var claim := CampaignTerritoryClaimAction.check_claim(tid)
	if bool(claim.get("ok", false)):
		var claim_btn := _create_button("CLAIM TERRITORY (%d cr)" % int(claim.get("cost", 0)), false, false, Vector2(0, 32))
		claim_btn.pressed.connect(_on_territory_claim_pressed.bind(tid))
		_territory_buttons.add_child(claim_btn)
	var war := CampaignTurfWarManager.can_start_war(tid)
	if bool(war.get("ok", false)):
		var war_btn := _create_button("START TURF WAR", false, false, Vector2(0, 32))
		war_btn.pressed.connect(_on_start_war_pressed.bind(tid))
		_territory_buttons.add_child(war_btn)


## ADR 0005: troops are pilots. Hire 1 or 5 pilots (any place once a base is held);
## a squad of pilots is formed on a held base's block, first pilot = leader.
func _build_hiring_buttons() -> void:
	var price := CampaignC5Balance.load_default().pilot_hire_cost
	for count in [1, 5]:
		var hire_btn := _create_button("HIRE %d PILOT%s (%d cr each)" % [count, "S" if count > 1 else "", price], false, false, Vector2(0, 32))
		hire_btn.pressed.connect(_on_hire_pilot_pressed.bind(count))
		_territory_buttons.add_child(hire_btn)
	var base := CampaignBase.get_base_at_node(_selected_block_id)
	if base.is_empty() or not CampaignHiring.held_bases().has(base):
		return
	var form_btn := _create_button("FORM SQUAD: UP TO 5 PILOTS ON THIS BASE", false, false, Vector2(0, 32))
	form_btn.pressed.connect(_on_form_squad_pressed.bind(str(base.get("id", "")), 5))
	_territory_buttons.add_child(form_btn)

func _build_war_buttons(w: Dictionary) -> void:
	var wid := str(w.get("id", ""))
	var balance := CampaignC5Balance.load_default()
	_territory_info.text += "\nTURF WAR %s: ผู้โจม %d (รอทาง %d) | ผู้ป้องกัน %d | segment %d/%d" % [
		wid, int(w.get("attacker_units", 0)), int(w.get("pending_grunts", 0)),
		int(w.get("defender_units", 0)), int(w.get("segment_days_elapsed", 0)), int(w.get("segment_length", 1))]
	_build_hiring_buttons()
	var round_btn := _create_button("FIGHT ROUND (pilots)", false, false, Vector2(0, 32))
	round_btn.pressed.connect(_on_fight_round_pressed.bind(wid))
	_territory_buttons.add_child(round_btn)
	var auto_btn := _create_button("AUTO-RESOLVE (ให้ระบบสรุป)", false, false, Vector2(0, 32))
	auto_btn.pressed.connect(_on_auto_resolve_pressed.bind(wid, balance.auto_config()))
	_territory_buttons.add_child(auto_btn)
	var mecha_btn := _create_button("SEND MECHA (ส่งเมคเข้าสู้)", false, false, Vector2(0, 32))
	mecha_btn.disabled = str(w.get("mecha_status", "none")) != "none" \
		or CampaignTurfCombatBridge.get_pending_war_id() != ""
	mecha_btn.pressed.connect(_on_send_mecha_pressed.bind(wid, balance.tactical_config()))
	_territory_buttons.add_child(mecha_btn)


## " | N dealer parts delivered" when the convoy reached a base with bought parts (ADR 0006), else "".
func _dealer_note(receipt: Dictionary) -> String:
	var n := Array((receipt.get("dealer_delivery", {}) as Dictionary).get("delivered", [])).size()
	return "" if n <= 0 else " | %d dealer part%s delivered" % [n, "" if n == 1 else "s"]


## " | data cores +N" when the arrival collected data cores (ADR 0006), else "".
func _data_core_note(receipt: Dictionary) -> String:
	var found := 0
	for c in Array((receipt.get("data_cores", {}) as Dictionary).get("collected", [])):
		found += int((c as Dictionary).get("cores", 0))
	return "" if found <= 0 else " | data cores +%d" % found


func _set_territory_feedback(text: String, ok: bool) -> void:
	if _feedback_label:
		_feedback_label.text = text
		_feedback_label.add_theme_color_override("font_color", COLOR_SUCCESS if ok else COLOR_DANGER)
	_refresh_territory_panel()
	if _map_canvas:
		_map_canvas.queue_redraw()


func _on_territory_claim_pressed(tid: String) -> void:
	var r := CampaignPilotPoints.run_order("claim", func() -> Dictionary: return CampaignTerritoryClaimAction.claim(tid))
	var ok := bool(r.get("ok", false))
	_set_territory_feedback("Claim %s: %s" % [tid, "ok" if ok else str(r.get("reason", "rejected"))], ok)


func _on_start_war_pressed(tid: String) -> void:
	var balance := CampaignC5Balance.load_default()
	var r := CampaignPilotPoints.run_order("start_turf_war", func() -> Dictionary:
		return CampaignTurfWarManager.start_war(tid, balance.default_defender_units, balance.segment_days))
	var ok := bool(r.get("ok", false))
	_set_territory_feedback("Turf War %s: %s" % [tid, "started" if ok else str(r.get("reason", "rejected"))], ok)


## Shows the research lines: the data-core balance, unlocked models, and one button per
## next step (ADR 0006). A step is researched through CampaignResearch.
func _refresh_research_panel() -> void:
	if _research_info == null or _research_buttons == null:
		return
	for c in _research_buttons.get_children():
		c.queue_free()
	var unlocked := CampaignResearch.get_unlocked()
	_research_info.text = "DATA CORES: %d  |  UNLOCKED: %s
DEFAULT MODEL: %s" % [
		int(GlobalData.currency.data_cores), ", ".join(unlocked),
		str(CampaignResearch.MODELS[CampaignResearch.default_model()]["name"])]
	for line in CampaignResearch.LINES.keys():
		var step := CampaignResearch.next_step(str(line))
		if step == "":
			continue
		var model: Dictionary = CampaignResearch.MODELS[step]
		var btn := _create_button("RESEARCH %s (%d DC)" % [str(model["name"]), int(model["cost"])], false, false, Vector2(0, 32))
		btn.pressed.connect(_on_research_pressed.bind(step))
		_research_buttons.add_child(btn)
	# Genuine modules: a blueprint is researched once; with it owned, the genuine module can be fabricated.
	for mid in FrameModuleSystem.MODULE_CATALOG:
		if not CampaignResearch.is_genuine(str(mid)):
			continue
		var mod_name := str(FrameModuleSystem.get_module(str(mid)).get("name", mid))
		var owned := CampaignResearch.has_blueprint(str(mid))
		var label := ("FABRICATE %s" % mod_name) if owned else ("BLUEPRINT %s (%d DC)" % [mod_name, CampaignResearch.BLUEPRINT_CORE_COST])
		var mbtn := _create_button(label, false, false, Vector2(0, 32))
		mbtn.pressed.connect(_on_blueprint_pressed.bind(str(mid), owned))
		_research_buttons.add_child(mbtn)


## Researches a module's blueprint, or fabricates the genuine module from an owned blueprint.
func _on_blueprint_pressed(module_id: String, owned: bool) -> void:
	var r: Dictionary = CampaignResearch.fabricate_genuine(module_id) if owned else CampaignResearch.research_blueprint(module_id)
	var ok := bool(r.get("ok", false))
	var mod_name := str(FrameModuleSystem.get_module(module_id).get("name", module_id))
	var what := "fabricate %s" % mod_name if owned else "blueprint %s" % mod_name
	_set_territory_feedback("%s: %s" % [what, "done" if ok else str(r.get("reason", "rejected"))], ok)
	_refresh_research_panel()
	if GlobalData:
		GlobalData.save_run()


func _on_research_pressed(model_id: String) -> void:
	var r := CampaignResearch.research(model_id)
	var ok := bool(r.get("ok", false))
	var name := str(CampaignResearch.MODELS[model_id]["name"])
	_set_territory_feedback("Research %s: %s" % [name, "unlocked" if ok else str(r.get("reason", "rejected"))], ok)
	_refresh_research_panel()
	if GlobalData:
		GlobalData.save_run()


func _on_hire_pilot_pressed(count: int) -> void:
	var r := CampaignPilotPool.hire(count)
	var ok := bool(r.get("ok", false))
	_set_territory_feedback("Hire %d pilot(s): %s" % [count, "ok" if ok else str(r.get("reason", "rejected"))], ok)

func _on_form_squad_pressed(base_id: String, count: int) -> void:
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		if ids.size() >= count:
			break
		ids.append(str((p as Dictionary).get("id", "")))
	if ids.is_empty():
		_set_territory_feedback("Form squad: no pilots waiting in the pool", false)
		return
	var r := CampaignHiring.form_squad(base_id, ids)
	var ok := bool(r.get("ok", false))
	var detail := "squad %s formed, leader %s" % [str(r.get("force_id", "")), str(r.get("leader_id", ""))] if ok else str(r.get("reason", "rejected"))
	_set_territory_feedback("Form squad: %s" % detail, ok)
	refresh_map()

func _on_send_mecha_pressed(wid: String, config: Dictionary) -> void:
	var r := CampaignPilotPoints.run_order("send_mecha", func() -> Dictionary:
		return CampaignTurfCombatBridge.begin_engagement(wid, config))
	if not bool(r.get("ok", false)):
		_set_territory_feedback("Send Mecha: %s" % str(r.get("reason", "rejected")), false)
		return
	GameManager.enter_combat("grunt")


## ADR 0005 step 4: one round with the pilots in the war.
func _on_fight_round_pressed(wid: String) -> void:
	var r := CampaignSquadPhase.resolve_war_round(wid)
	var ok := bool(r.get("ok", false))
	var detail := "round: %s, pilots left %d, defenders left %d" % [str(r.get("outcome", "")), int(r.get("attackers_left", 0)), int(r.get("defenders_left", 0))] if ok else str(r.get("reason", "rejected"))
	_set_territory_feedback("Fight round: %s" % detail, ok)
	refresh_map()


func _on_auto_resolve_pressed(wid: String, config: Dictionary) -> void:
	var r := CampaignSquadPhase.auto_resolve_war(wid, config)
	var ok := bool(r.get("ok", false))
	var detail := str(r.get("outcome", "")) if ok else str(r.get("reason", "rejected"))
	_set_territory_feedback("Auto-battle: %s" % detail, ok)
