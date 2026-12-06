class_name CampaignPlayerForcePanel
extends Control

## ---------------------------------------------------------------------------
## CAMPAIGN PLAYER FORCE PANEL — Phase C8-B (move / station UI). Squads are
## formed in CampaignHiring (ADR 0004); this panel no longer raises detachments.
##
## Audit evidence (do not re-decide lightly):
##   - `campaign_node_map.gd` is the single campaign screen and builds its
##     sidebar inline; 5U/5V established the pattern of a dedicated panel
##     class for a distinct flow instead of growing the map script into a
##     god-object. This panel is that dedicated class for detachments.
##   - There was no player-facing entry point for CampaignPlayerForce (C8-A):
##     detachments could only be seeded by RunStartSystem.
##   - CampaignPlayerForceAction (C8-B) owns all validation/pricing; the panel
##     never calls CampaignPlayerForce mutators directly.
##
## Authority split: this panel owns TRANSIENT UI state only (selection, last
## receipt, widgets). It advances no turn, resolves no battle, mutates no base/
## territory/supply, and persists nothing. `refresh()` always re-reads
## canonical state.
## ---------------------------------------------------------------------------

## UI notification only: emitted at the end of every refresh() (which runs
## after each raise / move / attack / station), so the map can redraw its
## squad tokens. Carries no state and changes nothing.
signal refreshed

var _selected_force_id := ""
var _selected_destination_node_id := ""
var _selected_attack_target_id := ""
var _last_result: Dictionary = {}
var _built := false

var _header_label: Label
var _detachment_option: OptionButton
var _info_label: Label
var _destination_option: OptionButton
var _move_button: Button
var _attack_target_option: OptionButton
var _attack_button: Button
var _station_button: Button
var _unstation_button: Button
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignC5Balance = preload("res://scripts/data/campaign_c5_balance.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const FactionSystem = preload("res://scripts/systems/faction_system.gd")
var _lock_button: Button
var _model_button: Button
var _template_button: Button
var _add_pilot_button: Button
var _remove_pilot_button: Button
var _leader_button: Button
var _relief_button: Button
var _result_label: Label


func _ready() -> void:
	var root := VBoxContainer.new()
	root.name = "PlayerForceRoot"
	root.add_theme_constant_override("separation", 6)
	root.set_anchors_preset(Control.PRESET_TOP_WIDE)
	add_child(root)
	# A plain Control does not report its child's height to the sidebar, so the
	# sidebar placed END CAMPAIGN TURN on top of the buttons below. Report it here.
	root.minimum_size_changed.connect(_sync_height.bind(root))
	_sync_height(root)

	_header_label = Label.new()
	_header_label.name = "HeaderLabel"
	# Wrap: the header line is wider than the sidebar.
	_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_header_label)

	_detachment_option = OptionButton.new()
	_detachment_option.name = "DetachmentOption"
	root.add_child(_detachment_option)
	_detachment_option.item_selected.connect(_on_detachment_selected)

	_info_label = Label.new()
	_info_label.name = "DetachmentInfo"
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_info_label)

	_destination_option = OptionButton.new()
	_destination_option.name = "DestinationOption"
	root.add_child(_destination_option)
	_destination_option.item_selected.connect(_on_destination_selected)

	_move_button = Button.new()
	_move_button.name = "MoveButton"
	_move_button.text = "MOVE DETACHMENT"
	root.add_child(_move_button)
	_move_button.pressed.connect(_on_move_pressed)

	_attack_target_option = OptionButton.new()
	_attack_target_option.name = "AttackTargetOption"
	root.add_child(_attack_target_option)
	_attack_target_option.item_selected.connect(_on_attack_target_selected)

	_attack_button = Button.new()
	_attack_button.name = "AttackButton"
	_attack_button.text = "ATTACK HOSTILE FORCE"
	root.add_child(_attack_button)
	_attack_button.pressed.connect(_on_attack_pressed)

	_station_button = Button.new()
	_station_button.name = "StationButton"
	_station_button.text = "STATION AT BASE"
	root.add_child(_station_button)
	_station_button.pressed.connect(_on_station_pressed)

	_unstation_button = Button.new()
	_unstation_button.name = "UnstationButton"
	_unstation_button.text = "UNSTATION"
	root.add_child(_unstation_button)
	_unstation_button.pressed.connect(_on_unstation_pressed)

	# ADR 0004: lock the squad (the AI never moves it) and set its relief threshold.
	_lock_button = Button.new()
	_lock_button.name = "LockButton"
	root.add_child(_lock_button)
	_lock_button.pressed.connect(_on_lock_pressed)

	_relief_button = Button.new()
	_relief_button.name = "ReliefButton"
	root.add_child(_relief_button)
	_relief_button.pressed.connect(_on_relief_pressed)

	# ADR 0006: the squad's model. Changed only at a held base; cycles the unlocked models.
	_model_button = Button.new()
	_model_button.name = "ModelButton"
	root.add_child(_model_button)
	_model_button.pressed.connect(_on_model_pressed)

	# ADR 0006: a saved template the squad uses (chosen at a base). Cycles the templates, then NONE.
	_template_button = Button.new()
	_template_button.name = "TemplateButton"
	root.add_child(_template_button)
	_template_button.pressed.connect(_on_template_pressed)

	# ADR 0005: who is in the squad and who leads it. Changed only at a held base.
	_add_pilot_button = Button.new()
	_add_pilot_button.name = "AddPilotButton"
	root.add_child(_add_pilot_button)
	_add_pilot_button.pressed.connect(_on_add_pilot_pressed)
	_remove_pilot_button = Button.new()
	_remove_pilot_button.name = "RemovePilotButton"
	root.add_child(_remove_pilot_button)
	_remove_pilot_button.pressed.connect(_on_remove_pilot_pressed)
	_leader_button = Button.new()
	_leader_button.name = "LeaderButton"
	root.add_child(_leader_button)
	_leader_button.pressed.connect(_on_leader_pressed)

	_result_label = Label.new()
	_result_label.name = "ResultLabel"
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_result_label)

	_built = true
	_sync_height(root)
	refresh()


## Sorted detachment ids from canonical state. Rebuilds the list widget.
func refresh_detachments() -> Array:
	var ids: Array = []
	for d in CampaignPlayerForce.get_detachments():
		ids.append(str(d.get("id", "")))
	ids.sort()
	if _built:
		_detachment_option.clear()
		for fid in ids:
			_detachment_option.add_item(str(fid))
		_sync_detachment_widget()
	return ids


func select_detachment(force_id: String) -> bool:
	if force_id == "" or not CampaignPlayerForce.has_detachment(force_id):
		return false
	_selected_force_id = force_id
	_selected_destination_node_id = ""
	_selected_attack_target_id = ""
	refresh()
	return true


func get_selected_detachment() -> String:
	return _selected_force_id


## Neighbours of the selected detachment's node along registered routes.
func get_destinations() -> Array:
	if _selected_force_id == "" or not CampaignPlayerForce.has_detachment(_selected_force_id):
		return []
	var node_id := str(CampaignPlayerForce.get_detachment(_selected_force_id).get("node_id", ""))
	if node_id == "" or not CampaignNodeRegistry.has_node(node_id):
		return []
	var out: Array = []
	for nid in CampaignNodeRegistry.get_connected_node_ids(node_id):
		out.append(str(nid))
	out.sort()
	return out


func select_destination(node_id: String) -> bool:
	if not get_destinations().has(node_id):
		return false
	_selected_destination_node_id = node_id
	refresh()
	return true


func get_selected_destination() -> String:
	return _selected_destination_node_id


## Hostile forces the selected detachment may attack (same node, HOSTILE
## relation). Read-only authority query.
func get_attack_targets() -> Array:
	if _selected_force_id == "" or not CampaignPlayerForce.has_detachment(_selected_force_id):
		return []
	var node_id := str(CampaignPlayerForce.get_detachment(_selected_force_id).get("node_id", ""))
	return CampaignPlayerForceAssault.get_hostile_targets_at(node_id)


func select_attack_target(target_force_id: String) -> bool:
	if not get_attack_targets().has(target_force_id):
		return false
	_selected_attack_target_id = target_force_id
	refresh()
	return true


func get_selected_attack_target() -> String:
	return _selected_attack_target_id


## Runs the engagement through the assault domain and refreshes.
func attack_selected() -> Dictionary:
	if _selected_force_id == "" or _selected_attack_target_id == "":
		_last_result = {"ok": false, "reason": "no_selection"}
		refresh()
		return _last_result.duplicate(true)
	_last_result = CampaignPlayerForceAssault.attack(
		_selected_force_id, _selected_attack_target_id)
	if bool(_last_result.get("ok", false)):
		_selected_attack_target_id = ""
		GlobalData.save_run()
	refresh()
	return _last_result.duplicate(true)


func execute_move() -> Dictionary:
	if _selected_force_id == "" or _selected_destination_node_id == "":
		_last_result = {"ok": false, "reason": "no_selection"}
		refresh()
		return _last_result.duplicate(true)
	# The player-facing order: one hop per campaign turn (CampaignMoveLedger).
	_last_result = CampaignPlayerForceAction.order_move(
		_selected_force_id, _selected_destination_node_id)
	if bool(_last_result.get("ok", false)):
		_selected_destination_node_id = ""
		GlobalData.save_run()
	refresh()
	return _last_result.duplicate(true)


func station_at_base() -> Dictionary:
	if _selected_force_id == "":
		_last_result = {"ok": false, "reason": "no_selection"}
		refresh()
		return _last_result.duplicate(true)
	var base := _stationable_base(_selected_force_id)
	if base.is_empty():
		_last_result = {"ok": false, "reason": "no_player_base_at_node"}
		refresh()
		return _last_result.duplicate(true)
	_last_result = CampaignPlayerForceAction.station_player_detachment(
		_selected_force_id, str(base.get("id", "")))
	if bool(_last_result.get("ok", false)):
		GlobalData.save_run()
	refresh()
	return _last_result.duplicate(true)


func unstation() -> Dictionary:
	if _selected_force_id == "":
		_last_result = {"ok": false, "reason": "no_selection"}
		refresh()
		return _last_result.duplicate(true)
	_last_result = CampaignPlayerForceAction.unstation_player_detachment(_selected_force_id)
	if bool(_last_result.get("ok", false)):
		GlobalData.save_run()
	refresh()
	return _last_result.duplicate(true)


func get_last_result() -> Dictionary:
	return _last_result.duplicate(true)


## Display lines for every detachment (UI list text).
func get_detachment_display_lines() -> Array:
	var lines: Array = []
	for fid in refresh_detachments():
		lines.append(CampaignPlayerForceAction.describe_detachment(str(fid)))
	return lines


func get_result_line() -> String:
	if _last_result.is_empty():
		return ""
	if bool(_last_result.get("ok", false)):
		return "OK: %s" % str(_last_result.get("reason", ""))
	return "Rejected: %s" % str(_last_result.get("reason", ""))


## Re-reads canonical state into the widgets (never the reverse).
func refresh() -> void:
	_refresh_widgets()
	refreshed.emit()


func _refresh_widgets() -> void:
	refresh_detachments()
	if not _built:
		return
	_sync_destination_widget()
	_sync_attack_widget()
	_header_label.text = "DETACHMENTS  |  Credits: %d" % int(GlobalData.currency.credits)
	var selected := CampaignPlayerForce.get_detachment(_selected_force_id)
	_lock_button.disabled = selected.is_empty()
	_relief_button.disabled = selected.is_empty()
	_model_button.disabled = selected.is_empty()
	if not selected.is_empty():
		_model_button.text = model_label_for(_selected_force_id)
		_model_button.disabled = not _squad_at_held_base(_selected_force_id)
		var tid := CampaignSquadPhase.template_of(_selected_force_id)
		var tname := "NONE"
		if tid != "" and not CampaignTemplates.get_template(tid).is_empty():
			tname = str(CampaignTemplates.get_template(tid)["name"])
		_template_button.text = "TEMPLATE: %s" % tname
		_template_button.disabled = not _squad_at_held_base(_selected_force_id) or CampaignTemplates.list().is_empty()
		_refresh_pilot_buttons(_selected_force_id)
	if not selected.is_empty():
		var sq := CampaignSquadPhase.get_parts(_selected_force_id)
		_lock_button.text = "UNLOCK SQUAD" if bool(sq["locked"]) else "LOCK SQUAD"
		_relief_button.text = "RELIEF BELOW %d%%  (+10)" % int(sq["threshold"])
	if selected.is_empty():
		_info_label.text = "No detachment selected"
		_move_button.disabled = true
		_attack_button.disabled = true
		_station_button.disabled = true
		_unstation_button.disabled = true
	else:
		var can_move := CampaignPlayerForceAction.get_moves_left(_selected_force_id) > 0
		_info_label.text = CampaignPlayerForceAction.describe_detachment(_selected_force_id)
		var parts := CampaignSquadPhase.get_parts(_selected_force_id)
		_info_label.text += "
READINESS %d%%  (HP %d / AMMO %d / EN %d)  RELIEF < %d%%%s" % [
			int(parts["readiness"]), int(parts["hp"]), int(parts["ammo"]), int(parts["energy"]),
			int(parts["threshold"]), "  LOCKED" if bool(parts["locked"]) else ""]
		if not can_move:
			_info_label.text += "  - moved this turn"
		_move_button.disabled = _selected_destination_node_id == "" or not can_move
		_attack_button.disabled = _selected_attack_target_id == "" \
			or not CampaignPlayerForce.is_active(_selected_force_id)
		_station_button.disabled = _stationable_base(_selected_force_id).is_empty()
		_unstation_button.disabled = str(selected.get("base_id", "")) == ""
	_result_label.text = get_result_line()


func _stationable_base(force_id: String) -> Dictionary:
	if not CampaignPlayerForce.has_detachment(force_id):
		return {}
	var node_id := str(CampaignPlayerForce.get_detachment(force_id).get("node_id", ""))
	if node_id == "":
		return {}
	var base := CampaignBase.get_base_at_node(node_id)
	if base.is_empty():
		return {}
	if int(base.get("state", -1)) == CampaignBase.BaseState.DESTROYED:
		return {}
	if str(base.get("controller", "")) != FactionSystem.get_player_faction():
		return {}
	return base


func _sync_detachment_widget() -> void:
	for i in _detachment_option.item_count:
		if _detachment_option.get_item_text(i) == _selected_force_id:
			_detachment_option.select(i)
			return
	_detachment_option.select(-1)


func _sync_attack_widget() -> void:
	_attack_target_option.clear()
	for fid in get_attack_targets():
		_attack_target_option.add_item(str(fid))
	for i in _attack_target_option.item_count:
		if _attack_target_option.get_item_text(i) == _selected_attack_target_id:
			_attack_target_option.select(i)
			return
	_attack_target_option.select(-1)


func _sync_destination_widget() -> void:
	_destination_option.clear()
	for nid in get_destinations():
		_destination_option.add_item(str(nid))
	for i in _destination_option.item_count:
		if _destination_option.get_item_text(i) == _selected_destination_node_id:
			_destination_option.select(i)
			return
	_destination_option.select(-1)


func _on_detachment_selected(index: int) -> void:
	select_detachment(_detachment_option.get_item_text(index))


func _on_destination_selected(index: int) -> void:
	select_destination(_destination_option.get_item_text(index))


func _on_move_pressed() -> void:
	execute_move()


func _on_attack_target_selected(index: int) -> void:
	select_attack_target(_attack_target_option.get_item_text(index))


func _on_attack_pressed() -> void:
	attack_selected()


func _on_station_pressed() -> void:
	station_at_base()


func _on_unstation_pressed() -> void:
	unstation()


func _on_lock_pressed() -> void:
	if _selected_force_id == "":
		return
	var locked := bool(CampaignSquadPhase.get_parts(_selected_force_id)["locked"])
	CampaignSquadPhase.set_locked(_selected_force_id, not locked)
	GlobalData.save_run()
	refresh()


## Cycles the relief threshold 0 -> 10 -> ... -> 100 -> 0.
## Cycles to the next unlocked model and asks the squad owner to change it (base only).
func _on_model_pressed() -> void:
	if _selected_force_id == "":
		return
	var unlocked := CampaignResearch.get_unlocked()
	var current := CampaignSquadPhase.model_of(_selected_force_id)
	var idx := unlocked.find(current)
	var next_model := str(unlocked[(idx + 1) % unlocked.size()])
	var r := CampaignSquadPhase.set_model(_selected_force_id, next_model)
	_last_result = r
	if bool(r.get("ok", false)):
		GlobalData.save_run()
	refresh()


## Cycles the saved templates for this squad; the step after the last one is NONE (back to the model).
func _on_template_pressed() -> void:
	if _selected_force_id == "":
		return
	var ids: Array = []
	for t in CampaignTemplates.list():
		ids.append(str((t as Dictionary).get("id", "")))
	var current := CampaignSquadPhase.template_of(_selected_force_id)
	var idx := ids.find(current)
	var r: Dictionary
	if idx + 1 < ids.size():
		r = CampaignSquadPhase.set_template(_selected_force_id, str(ids[idx + 1]))
	else:
		r = CampaignSquadPhase.set_model(_selected_force_id, CampaignResearch.default_model())
	_last_result = r
	if bool(r.get("ok", false)):
		GlobalData.save_run()
	refresh()


## The MODEL button text. While a template is in use the model is shown as NONE, so the
## button never suggests a model the squad is not fielding (ADR 0006).
static func model_label_for(force_id: String) -> String:
	var cost := int(CampaignC5Balance.load_default().model_switch_cost_per_pilot)
	var tid := CampaignSquadPhase.template_of(force_id)
	if tid != "" and not CampaignTemplates.get_template(tid).is_empty():
		return "MODEL: NONE, TEMPLATE IN USE  (%d cr per pilot)" % cost
	var current := CampaignSquadPhase.model_of(force_id)
	return "MODEL: %s  (%d cr per pilot)" % [str(CampaignResearch.MODELS[current]["name"]), cost]


func _squad_at_held_base(force_id: String) -> bool:
	var d := CampaignPlayerForce.get_detachment(force_id)
	var node := str(d.get("node_id", ""))
	for b in CampaignBase.get_bases():
		var bd: Dictionary = b
		if str(bd.get("node_id", "")) == node and str(bd.get("controller", "")) == FactionSystem.get_player_faction() 				and int(bd.get("state", CampaignBase.BaseState.DESTROYED)) != CampaignBase.BaseState.DESTROYED:
			return true
	return false


## The pilot buttons: ADD takes the first waiting pilot, REMOVE sends the last pilot who is not the
## leader back to the pool, LEADER cycles the squad's pilots.
func _refresh_pilot_buttons(force_id: String) -> void:
	var at_base := _squad_at_held_base(force_id) and CampaignSquadPhase.get_parts(force_id).has("leader")
	var crew_size := CampaignSquadPhase.pilots_of(force_id).size()
	var leader_name := "NONE"
	for p in CampaignSquadPhase.pilots_of(force_id):
		if bool((p as Dictionary).get("leader", false)):
			leader_name = str((p as Dictionary).get("name", ""))
	_add_pilot_button.text = "ADD PILOT (%d waiting)" % CampaignPilotPool.get_pool().size()
	_add_pilot_button.disabled = not at_base or CampaignPilotPool.get_pool().is_empty() or crew_size >= CampaignC5Balance.load_default().squad_max_grunts
	_remove_pilot_button.text = "REMOVE PILOT"
	_remove_pilot_button.disabled = not at_base or crew_size <= 1
	_leader_button.text = "LEADER: %s" % leader_name
	_leader_button.disabled = not at_base or crew_size <= 1


func _on_add_pilot_pressed() -> void:
	if _selected_force_id == "":
		return
	var waiting := CampaignPilotPool.get_pool()
	if waiting.is_empty():
		_last_result = {"ok": false, "reason": "no_pilot_waiting"}
	else:
		_last_result = CampaignSquadPhase.add_pilot(_selected_force_id, str((waiting[0] as Dictionary).get("id", "")))
	if bool(_last_result.get("ok", false)):
		GlobalData.save_run()
	refresh()


func _on_remove_pilot_pressed() -> void:
	if _selected_force_id == "":
		return
	var people := CampaignSquadPhase.pilots_of(_selected_force_id)
	var pick := ""
	for i in range(people.size() - 1, -1, -1):
		if not bool((people[i] as Dictionary).get("leader", false)):
			pick = str((people[i] as Dictionary).get("id", ""))
			break
	if pick == "":
		_last_result = {"ok": false, "reason": "last_pilot"}
	else:
		_last_result = CampaignSquadPhase.remove_pilot(_selected_force_id, pick)
	if bool(_last_result.get("ok", false)):
		GlobalData.save_run()
	refresh()


func _on_leader_pressed() -> void:
	if _selected_force_id == "":
		return
	var people := CampaignSquadPhase.pilots_of(_selected_force_id)
	if people.size() < 2:
		return
	var at := 0
	for i in range(people.size()):
		if bool((people[i] as Dictionary).get("leader", false)):
			at = i
	var next := str((people[(at + 1) % people.size()] as Dictionary).get("id", ""))
	_last_result = CampaignSquadPhase.set_leader(_selected_force_id, next)
	if bool(_last_result.get("ok", false)):
		GlobalData.save_run()
	refresh()


func _on_relief_pressed() -> void:
	if _selected_force_id == "":
		return
	var t := int(CampaignSquadPhase.get_parts(_selected_force_id)["threshold"])
	CampaignSquadPhase.set_threshold(_selected_force_id, (t + 10) % 110 if t < 100 else 0)
	GlobalData.save_run()
	refresh()


## Keeps this panel as tall as its content so parent containers never overlap it.
func _sync_height(root: Control) -> void:
	if root == null:
		return
	custom_minimum_size = Vector2(0, root.get_combined_minimum_size().y)
	size_flags_horizontal = Control.SIZE_FILL
