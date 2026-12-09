extends Node
## VERIFY DRIVER: the squad source picker, driven the way a player would (windowed, real rendering).
## Presses the SOURCE button, picks a saved template from the list, and checks the squad changed.
## Writes screenshots and a result file to the evidence folder (see the verify skill). Never saves the run.

const RunStartSystem = preload("res://scripts/systems/run_start_system.gd")
const CampaignMapBlocks = preload("res://scripts/systems/campaign_map_blocks.gd")
const CampaignBase = preload("res://scripts/systems/campaign_base.gd")
const CampaignHiring = preload("res://scripts/systems/campaign_hiring.gd")
const CampaignPilotPool = preload("res://scripts/systems/campaign_pilot_pool.gd")
const CampaignSquadPhase = preload("res://scripts/systems/campaign_squad_phase.gd")
const CampaignResearch = preload("res://scripts/systems/campaign_research.gd")
const CampaignTemplates = preload("res://scripts/systems/campaign_templates.gd")
const CampaignPlayerForcePanel = preload("res://scripts/ui/campaign_player_force_panel.gd")

const EVIDENCE_DIR := "source_picker"
var _lines: Array = []
var _failed := false


func _check(ok: bool, text: String) -> void:
	_lines.append(("PASS " if ok else "FAIL ") + text)
	if not ok:
		_failed = true


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := OS.get_user_data_dir().path_join("verify_evidence").path_join(EVIDENCE_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))
	_lines.append("SHOT %s" % dir.path_join(name + ".png"))


func _ready() -> void:
	await get_tree().process_frame
	RunStartSystem.start_campaign_scenario(CampaignMapBlocks.BLOCK_SCENARIO_ID)
	CampaignResearch.reset()
	CampaignTemplates.reset()
	GlobalData.currency.credits = 9000
	GlobalData.currency.data_cores = 50
	CampaignPilotPool.reset()
	CampaignPilotPool.hire(3)
	var ids: Array = []
	for p in CampaignPilotPool.get_pool():
		ids.append(str((p as Dictionary).get("id", "")))
	var base_id := str(CampaignBase.get_base_at_node("blk_01").get("id", ""))
	var fid := str(CampaignHiring.form_squad(base_id, ids).get("force_id", ""))
	var tpl := str(CampaignTemplates.create("Drive Ghost", {"frames": {"body": {"type": "Thanatos Frame"}}, "parts": {}}).get("template_id", ""))

	var panel := CampaignPlayerForcePanel.new()
	panel.name = "SourcePickerDrive"
	panel.size = Vector2(900, 700)
	add_child(panel)
	await get_tree().process_frame
	panel.select_detachment(fid)
	panel.refresh()
	await get_tree().process_frame
	await _shot("1_panel_before")
	_check(CampaignSquadPhase.template_of(fid) == "", "the squad starts on a model, not a template")

	panel._model_button.pressed.emit()
	await get_tree().process_frame
	var menu: PopupMenu = panel._source_menu
	_check(menu.visible, "pressing SOURCE opens the list")
	await _shot("2_list_open")

	var index := -1
	for i in menu.item_count:
		if menu.get_item_text(i).find("Drive Ghost") >= 0:
			index = i
	_check(index >= 0, "the list offers the saved template")
	if index >= 0:
		menu.id_pressed.emit(index)
		await get_tree().process_frame
		await get_tree().process_frame
	_check(CampaignSquadPhase.template_of(fid) == tpl, "picking the template changes the squad to it")
	_check(panel._model_button.text.begins_with("MODEL: NONE"), "the SOURCE button shows NONE while a template is in use")
	await _shot("3_template_chosen")

	# Pick the model back from the same list: the squad returns to a model, and the label shows that model.
	panel._model_button.pressed.emit()
	await get_tree().process_frame
	var model_index := -1
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("MODEL: Standard"):
			model_index = i
	_check(model_index >= 0, "the list offers the Standard model again")
	if model_index >= 0:
		menu.id_pressed.emit(model_index)
		await get_tree().process_frame
		await get_tree().process_frame
	_check(CampaignSquadPhase.template_of(fid) == "" and CampaignSquadPhase.model_of(fid) == "standard", "picking Standard from the list returns the squad to the model")
	_check(panel._model_button.text.begins_with("MODEL: Standard"), "the SOURCE button names the model again")
	await _shot("4_model_chosen")

	var dir := OS.get_user_data_dir().path_join("verify_evidence").path_join(EVIDENCE_DIR)
	var f := FileAccess.open(dir.path_join("result.txt"), FileAccess.WRITE)
	f.store_string("\n".join(_lines) + "\n")
	f.close()
	for l in _lines:
		print("SOURCE_PICKER_DRIVE " + str(l))
	get_tree().quit(1 if _failed else 0)
