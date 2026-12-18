extends CanvasLayer

var root_control: Control
var panel: PanelContainer
var title_label: Label
var rewards_label: Label
var continue_button: Button
var loot_picker: HBoxContainer = null
var loot_left_list: VBoxContainer = null
var loot_right_list: VBoxContainer = null
var take_all_button: Button = null

var rewards: Dictionary = {}

# Items from this battle still waiting on the left ("dropped") / picked to take
# back on the right. Populated from GlobalData.weapons.battle_loot on the victory screen;
# Continue grants the right-side entries and discards the left.
var _left_items: Array = []
var _right_items: Array = []

# Live loot-summary state: the fixed "Rewards:..." tail that stays pinned below
# the summary line, and whether the loot summary owns the label (vs. duel /
# ending text). Moving items between the columns calls _refresh_loot_summary()
# so the "stripped for +X Scrap" figure updates in real time.
var _rewards_tail: String = ""
var _loot_summary_active: bool = false

# Heat gained when the player abandons a battle through a retreat zone.
const ESCAPE_HEAT_PENALTY := 4

var is_escaped := false
var _rewards_claimed: bool = false
var _continue_processing: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_ui()
	visible = false
	reset_reward_state()
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.combat_escaped_directional.connect(_on_combat_escaped_directional)
	EventBus.combat_escaped.connect(_on_combat_escaped)


func _exit_tree() -> void:
	if EventBus.combat_ended.is_connected(_on_combat_ended):
		EventBus.combat_ended.disconnect(_on_combat_ended)
	if EventBus.combat_escaped_directional.is_connected(_on_combat_escaped_directional):
		EventBus.combat_escaped_directional.disconnect(_on_combat_escaped_directional)
	if EventBus.combat_escaped.is_connected(_on_combat_escaped):
		EventBus.combat_escaped.disconnect(_on_combat_escaped)



func reset_reward_state() -> void:
	_rewards_claimed = false
	_continue_processing = false
	if continue_button:
		continue_button.disabled = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_pressed() and not event.is_echo():
		if event is InputEventKey:
			if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]:
				get_viewport().set_input_as_handled()
				_on_continue_pressed()


func _create_ui() -> void:
	root_control = Control.new()
	root_control.process_mode = Node.PROCESS_MODE_ALWAYS
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_control)

	# Center panel
	panel = PanelContainer.new()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -240
	panel.offset_bottom = 240
	root_control.add_child(panel)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(MonoTacticalStyle.SURFACE_RAISED, 0.95)
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.content_margin_left = 25
	style.content_margin_right = 25
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(style))

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	title_label = Label.new()
	title_label.text = "COMBAT VICTORY"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title_label)

	var separator = HSeparator.new()
	vbox.add_child(separator)

	# Two-column battle loot picker: left = items that dropped this battle,
	# right = items the player takes back. Click an item to move it across.
	loot_picker = HBoxContainer.new()
	loot_picker.add_theme_constant_override("separation", 18)
	loot_picker.custom_minimum_size = Vector2(0, 220)
	vbox.add_child(loot_picker)

	loot_left_list = _new_loot_list()
	loot_right_list = _new_loot_list()
	loot_picker.add_child(_column_frame("BATTLE DROPS — click to take", loot_left_list, true))
	loot_picker.add_child(_column_frame("TAKE BACK — click to return", loot_right_list))

	rewards_label = Label.new()
	rewards_label.text = ""
	rewards_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rewards_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rewards_label.custom_minimum_size = Vector2(0, 60)
	vbox.add_child(rewards_label)

	continue_button = Button.new()
	continue_button.process_mode = Node.PROCESS_MODE_ALWAYS
	continue_button.mouse_filter = Control.MOUSE_FILTER_STOP
	continue_button.text = "Continue [Enter / Space / Click]"
	continue_button.custom_minimum_size = Vector2(200, 44)
	continue_button.pressed.connect(_on_continue_pressed)
	vbox.add_child(continue_button)


func _new_loot_list() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return list


func _column_frame(header: String, list: VBoxContainer, with_take_all: bool = false) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(310, 0)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(MonoTacticalStyle.SURFACE, 0.6)
	frame_style.corner_radius_top_left = 0
	frame_style.corner_radius_top_right = 0
	frame_style.corner_radius_bottom_left = 0
	frame_style.corner_radius_bottom_right = 0
	frame_style.content_margin_left = 12
	frame_style.content_margin_right = 12
	frame_style.content_margin_top = 10
	frame_style.content_margin_bottom = 10
	frame.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(frame_style))

	var column_vbox := VBoxContainer.new()
	column_vbox.add_theme_constant_override("separation", 8)
	frame.add_child(column_vbox)

	var head := Label.new()
	head.text = header
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 15)
	column_vbox.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column_vbox.add_child(scroll)

	scroll.add_child(list)

	# One-click "take every drop" — moves the whole BATTLE DROPS column to
	# TAKE BACK instead of clicking each row. Lives under the left column.
	if with_take_all:
		take_all_button = Button.new()
		take_all_button.process_mode = Node.PROCESS_MODE_ALWAYS
		take_all_button.mouse_filter = Control.MOUSE_FILTER_STOP
		take_all_button.text = "Take All ▸"
		take_all_button.custom_minimum_size = Vector2(0, 34)
		take_all_button.pressed.connect(_on_take_all_pressed)
		column_vbox.add_child(take_all_button)
	return frame


# Populates both loot columns from the battle pool. Called when the victory
# screen opens; keeps whatever the player already moved on re-population.
func _populate_loot_picker() -> void:
	for child in loot_left_list.get_children():
		child.queue_free()
	for child in loot_right_list.get_children():
		child.queue_free()
	for entry in _left_items:
		_add_loot_row(loot_left_list, entry, false)
	for entry in _right_items:
		_add_loot_row(loot_right_list, entry, true)
	if take_all_button:
		take_all_button.disabled = _left_items.is_empty()


func _add_loot_row(list: VBoxContainer, entry: Dictionary, in_right: bool) -> void:
	var btn := Button.new()
	btn.text = "%s %s" % [PartTierStyle.tier_tag(PartTierStyle.loot_entry_tier(entry)), _loot_entry_label(entry)]
	btn.custom_minimum_size = Vector2(0, 34)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "Click to move to the other column."
	PartTierStyle.style_button(btn, PartTierStyle.loot_entry_tier(entry))
	btn.pressed.connect(func() -> void:
		_toggle_loot_entry(entry)
	)
	list.add_child(btn)


func _loot_entry_label(entry: Dictionary) -> String:
	match str(entry.get("type", "")):
		"weapon":
			var w: WeaponPart = entry.get("weapon")
			if w:
				return "[W] %s (%d scrap)" % [w.weapon_name, _salvage_value(entry)]
			return "[W] Weapon"
		"armor":
			var inst: Dictionary = entry.get("instance", {})
			var name := str(inst.get("name", "Plate"))
			var slot := str(inst.get("slot", ""))
			var dur := int(float(inst.get("durability", 1.0)) * 100.0)
			return "[A] %s [%s] %d%% (%d scrap)" % [name, slot, dur, _salvage_value(entry)]
	return str(entry.get("type", "Item"))


func _toggle_loot_entry(entry: Dictionary) -> void:
	if _left_items.has(entry):
		_left_items.erase(entry)
		_right_items.append(entry)
	elif _right_items.has(entry):
		_right_items.erase(entry)
		_left_items.append(entry)
	_populate_loot_picker()
	_refresh_loot_summary()
	AudioManager.play_ui_confirm()


# "Take All ▸" moves every remaining BATTLE DROPS item to TAKE BACK at once.
func _on_take_all_pressed() -> void:
	if _left_items.is_empty():
		return
	for entry in _left_items:
		_right_items.append(entry)
	_left_items.clear()
	_populate_loot_picker()
	_refresh_loot_summary()
	AudioManager.play_ui_confirm()


# Guns knocked from your hands mid-battle (arm-frame destroyed, manual drop)
# land as field pickups and the sweep above files them under BATTLE DROPS while
# the loadout slots stay "" (synced at combat end). One hurried Continue press
# would then convert your own guns into tile wreckage and the NEXT battle would
# start unarmed. So drops matching a slot that was filled pre-battle but is
# empty now default to TAKE BACK (one click moves them back to drops to scrap).
func _auto_take_back_own_drops() -> void:
	var pre: Dictionary = GlobalData.pre_combat_weapon_loadout
	if pre.is_empty():
		return
	var cur: Dictionary = GlobalData.weapons.weapon_loadout
	var lost_paths: Array = []
	for key in ["left", "right", "shoulder_left", "shoulder_right"]:
		if str(cur.get(key, "")) == "" and str(pre.get(key, "")) != "":
			lost_paths.append(LoadoutSystem.ref_to_path(pre.get(key, "")))
	var cur_carry = cur.get("carry", [])
	var pre_carry = pre.get("carry", [])
	if cur_carry is Array and pre_carry is Array and (cur_carry as Array).is_empty() and not (pre_carry as Array).is_empty():
		for ref in pre_carry:
			lost_paths.append(LoadoutSystem.ref_to_path(ref))
	if lost_paths.is_empty():
		return
	var keep_left: Array = []
	for entry in _left_items:
		if str(entry.get("type", "")) == "weapon" and entry.get("weapon") != null:
			var w: WeaponPart = entry["weapon"]
			if str(w.resource_path) in lost_paths:
				_right_items.append(entry)
				continue
		keep_left.append(entry)
	_left_items = keep_left


# Grants every item on the TAKE BACK side: weapons are registered into the depot
# stash, armor instances appended to the convoy inventory. Items the player left
# in BATTLE DROPS are NOT wasted — they are auto-salvaged into scrap (the convoy
# mechanics strip whatever the player didn't pick). Clears the battle pool either way.
func _grant_take_back_loot() -> void:
	var fresh_weapon_uids: Array = []
	for entry in _right_items:
		match str(entry.get("type", "")):
			"weapon":
				var w: WeaponPart = entry.get("weapon")
				if w:
					var new_uid := LoadoutSystem.register_weapon(w.resource_path, w.weapon_name)
					if new_uid != "":
						fresh_weapon_uids.append({"uid": new_uid, "weight": float(w.weight)})
			"armor":
				var inst: Dictionary = entry.get("instance", {})
				if not inst.is_empty():
					var uid := str(inst.get("uid", ""))
					if uid == "" or ArmorSystem.get_armor_instance(uid).is_empty():
						GlobalData.weapons.armor_inventory.append(inst)
	_rearm_empty_slots(fresh_weapon_uids)

	# If player left items in BATTLE DROPS, register them on the board tile as a Wreckage Marker
	if not _left_items.is_empty():
		var board_pos: Vector2i = GlobalData.board.current_tile
		ScavengerSystem.register_tile_wreckage(board_pos, _left_items)
		GlobalData.board.run_notice = "Leftover battlefield wreckage marked on world map."

	GlobalData.weapons.battle_loot.clear()
	_left_items.clear()
	_right_items.clear()
	HangarManager.save_active()


# Refills loadout slots emptied by mid-battle drops from just-registered
# take-backs (hands first, then back-carry), so the next battle starts armed
# instead of fists-only. Slots the player deliberately left empty with nothing
# taken back are untouched, and overweight leftovers stay in the stash.
func _rearm_empty_slots(fresh_weapons: Array) -> void:
	if fresh_weapons.is_empty():
		return
	var cap := LoadoutSystem.get_field_pack_capacity()
	var idx := 0
	for key in ["left", "right"]:
		if idx >= fresh_weapons.size():
			break
		if str(GlobalData.weapons.weapon_loadout.get(key, "")) != "":
			continue
		var cand: Dictionary = fresh_weapons[idx]
		if LoadoutSystem.get_field_pack_weight() + float(cand.get("weight", 0.0)) <= cap:
			LoadoutSystem.set_hand_weapon("left" if key == "left" else "right", str(cand.get("uid", "")))
			idx += 1
	while idx < fresh_weapons.size():
		var cand2: Dictionary = fresh_weapons[idx]
		idx += 1
		if LoadoutSystem.get_field_pack_weight() + float(cand2.get("weight", 0.0)) > cap:
			continue
		LoadoutSystem.add_carry_weapon(str(cand2.get("uid", "")))


# Scrap value of a loot entry the player did not take back: the convoy strips
# armor plates with the same base formula the craftery uses to price them, and
# weapons by their combat weight + damage tier — then multiplies by the part's
# RARITY TIER so higher-tier loot sells for noticeably more. 0 for anything
# not strippable.
func _salvage_value(entry: Dictionary) -> int:
	match str(entry.get("type", "")):
		"weapon":
			var w: WeaponPart = entry.get("weapon")
			if w == null:
				return 0
			var base := w.weight * 1.5 + w.damage * 0.2
			return maxi(2, int(round(base * RARITY_SCRAP_MULTIPLIERS[clampi(w.rarity, 0, 3)])))
		"armor":
			var inst: Dictionary = entry.get("instance", {})
			if inst.is_empty():
				return 0
			var base_cost := ArmorSystem.get_armor_scrap_cost(inst)
			return maxi(1, int(round(base_cost * RARITY_SCRAP_MULTIPLIERS[_armor_rarity_tier(inst)])))
	return 0


# Scrap multiplier per rarity tier (indexed by tier 0..3): common parts strip
# for their base value, while rare/legendary loot is worth several times more.
# Weapons carry an explicit rarity 0-3; armor has no rarity field, so its tier
# is derived from the catalog type label below.
const RARITY_SCRAP_MULTIPLIERS: Array[float] = [1.0, 1.6, 2.5, 4.0]


# Armor rarity tier derived from the catalog type label — delegates to
# PartTierStyle so loot pricing and list border colors never drift apart.
func _armor_rarity_tier(inst: Dictionary) -> int:
	return PartTierStyle.armor_tier(inst)


# Rebuilds the loot-summary block from the CURRENT left/right split so the
# "stripped for +X Scrap" figure is always accurate while the player moves
# items between the columns. Splices the fixed rewards tail back underneath.
func _refresh_loot_summary() -> void:
	if not _loot_summary_active or rewards_label == null:
		return
	var loot_summary := ""
	if _left_items.is_empty():
		loot_summary = "No salvage dropped in this battle.\n"
	else:
		var unclaimed_scrap := 0
		for entry in _left_items:
			unclaimed_scrap += _salvage_value(entry)
		loot_summary = "Click items in BATTLE DROPS to take them back.\n"
		if unclaimed_scrap > 0:
			loot_summary += "Unclaimed drops are stripped for +%d Scrap.\n" % unclaimed_scrap
	rewards_label.text = loot_summary + _rewards_tail


func _on_combat_ended(victory: bool) -> void:
	print("COMBAT_REWARDS: _on_combat_ended(victory=%s) visible=%s" % [victory, visible])
	if victory:
		_show_victory_rewards()
	else:
		_show_defeat_screen()


var _last_escape_type: String = "retreat"
var _last_delta_tile: Vector2i = Vector2i.ZERO


func _on_combat_escaped_directional(esc_type: String, delta: Vector2i) -> void:
	_last_escape_type = esc_type
	_last_delta_tile = delta


func _on_combat_escaped() -> void:
	if is_escaped:
		return
	is_escaped = true
	if HeatWantedSystem:
		HeatWantedSystem.modify_heat(ESCAPE_HEAT_PENALTY)
	_show_escape_screen()


func _show_victory_rewards() -> void:
	if _rewards_claimed:
		return
	_rewards_claimed = true
	_continue_processing = false
	if continue_button:
		continue_button.disabled = false
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var is_duel := (GameManager.combat_node_type == "duel")
	var is_boss = GameManager.is_boss_combat
	var is_final_sector = (GlobalData.board.current_sector >= GlobalData.board.max_sectors)
	var is_raid = (GameManager.combat_node_type == "enemy_base")

	var credits_gained = randi_range(30, 80) + randi_range(1, 5)
	var scrap_gained = randi_range(4, 10)
	var heat_gained = 2
	var data_cores_gained = 0

	if is_duel:
		# Duel wins grant no standard loot — the outcome is the rival joining,
		# a salvaged wreck, or parts (already applied by RecruitSystem).
		credits_gained = 0
		scrap_gained = 0
		heat_gained = 1

	if is_raid:
		credits_gained += 60
		scrap_gained += 10

	if is_boss:
		var ending: Dictionary = ThemeSystem.get_theme_ending()
		title_label.text = "SECTOR %d CLEARED!" % GlobalData.board.current_sector
		credits_gained += 105
		scrap_gained += 15
		data_cores_gained = 1
		GlobalData.currency.gain_data_cores(data_cores_gained)

		if is_final_sector:
			title_label.text = "CAMPAIGN VICTORY!"
			rewards_label.text = "%s\n\n" % ending.get("victory_text", "The war is over. You won.")
			continue_button.text = "Finish Run [Enter / Space]"
		else:
			rewards_label.text = "%s\n\n" % ending.get("name", "Sector Battle")
			continue_button.text = "Proceed to Sector %d [Enter / Space]" % (GlobalData.board.current_sector + 1)
	else:
		if is_raid:
			title_label.text = "RESEARCH BASE DESTROYED!"
			continue_button.text = "Continue [Enter / Space / Click]"
		elif is_duel:
			title_label.text = "DUEL RESOLVED"
			continue_button.text = "Return to Board [Enter / Space / Click]"
		else:
			title_label.text = "COMBAT VICTORY"
			continue_button.text = "Continue [Enter / Space / Click]"

	GlobalData.currency.gain_credits(credits_gained)
	GlobalData.currency.gain_scrap(scrap_gained)

	rewards = {
		"credits": credits_gained,
		"scrap": scrap_gained,
		"heat": heat_gained,
		"data_cores": data_cores_gained
	}

	# Load the battle loot into the two-column picker (drops on the left).
	_left_items = GlobalData.weapons.battle_loot.duplicate()

	# Sweep any remaining ground weapon pickups in the arena into battle loot
	if get_tree():
		for node in get_tree().get_nodes_in_group("weapon_pickup"):
			if node and is_instance_valid(node) and ("weapon_resource" in node) and node.weapon_resource:
				_left_items.append({"type": "weapon", "weapon": node.weapon_resource, "drop_chance": 1.0})
				node.queue_free()

	_right_items.clear()
	_auto_take_back_own_drops()
	_populate_loot_picker()
	if loot_picker:
		loot_picker.visible = not _left_items.is_empty()

	if is_duel:
		_loot_summary_active = false
		var duel_text := GlobalData.hangar.duel_result_text
		GlobalData.hangar.duel_result_text = ""
		if duel_text != "":
			rewards_label.text = "%s\n" % duel_text
	else:
		_loot_summary_active = true
		# The fixed block under the live summary line (rebuilt each toggle via
		# _refresh_loot_summary, which splices it back below the updated figure).
		_rewards_tail = ""
		if not is_boss or not is_final_sector:
			_rewards_tail = "Rewards:\n"
			_rewards_tail += "+%d Credits\n" % credits_gained
			_rewards_tail += "+%d Scrap (Material)\n" % scrap_gained
			if data_cores_gained > 0:
				_rewards_tail += "+%d Data Cores (Research Item)\n" % data_cores_gained
			_rewards_tail += "+%d Heat\n" % heat_gained
			_rewards_tail += "\nTotal Credits: %d | Scrap: %d" % [GlobalData.currency.credits, GlobalData.currency.scrap]
		_refresh_loot_summary()

	await get_tree().process_frame
	if continue_button:
		continue_button.grab_focus()


func _show_escape_screen() -> void:
	_continue_processing = false
	if continue_button:
		continue_button.disabled = false
	visible = true
	_loot_summary_active = false
	if _last_escape_type == "breakthrough":
		title_label.text = "BREAKTHROUGH SUCCESSFUL!"
		rewards_label.text = "You smashed through the enemy blockade and forced a path forward!\n\n+1 Free Tile Advance across the sector grid.\n+%d Heat — enemy reinforcements alert to your push." % ESCAPE_HEAT_PENALTY
	elif _last_escape_type == "retreat":
		title_label.text = "TACTICAL RETREAT"
		rewards_label.text = "You fell back through the rear corridor to previous lines.\n\n-1 Tile fallback across the sector grid.\n+%d Heat — enemy forces tighten their pursuit." % ESCAPE_HEAT_PENALTY
	else:
		title_label.text = "FLANK DISENGAGEMENT"
		rewards_label.text = "You broke out laterally through the flank.\n\nRepositioned to adjacent sector tile.\n+%d Heat." % ESCAPE_HEAT_PENALTY

	continue_button.text = "Return to Board [Enter / Space / Click]"
	# Abandoned loot is left on the field.
	GlobalData.weapons.battle_loot.clear()
	_left_items.clear()
	_right_items.clear()
	_populate_loot_picker()
	if loot_picker:
		loot_picker.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	await get_tree().process_frame
	if continue_button:
		continue_button.grab_focus()


func _show_defeat_screen() -> void:
	_continue_processing = false
	if continue_button:
		continue_button.disabled = false
	visible = true
	_loot_summary_active = false
	var ending: Dictionary = ThemeSystem.get_theme_ending()
	title_label.text = "DEFEATED"
	rewards_label.text = ending.get("defeat_text", "Your mech has been destroyed.\n\nReturning to main menu...")
	continue_button.text = "Continue [Enter / Space / Click]"
	# Lost loot is left on the field.
	GlobalData.weapons.battle_loot.clear()
	_left_items.clear()
	_right_items.clear()
	_populate_loot_picker()
	if loot_picker:
		loot_picker.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	await get_tree().process_frame
	if continue_button:
		continue_button.grab_focus()


func _on_continue_pressed() -> void:
	if _continue_processing:
		return
	_continue_processing = true
	if continue_button:
		continue_button.disabled = true
	visible = false
	get_tree().paused = false
	if is_escaped:
		is_escaped = false
		GameManager.is_escaping = false
		if _last_delta_tile != Vector2i.ZERO:
			var old_tile: Vector2i = GlobalData.board.current_tile
			var new_tile: Vector2i = old_tile + _last_delta_tile
			new_tile.x = clampi(new_tile.x, 0, BoardConfig.GRID_SIZE - 1)
			new_tile.y = clampi(new_tile.y, 0, BoardConfig.GRID_SIZE - 1)
			GlobalData.board.current_tile = new_tile
			if _last_escape_type == "breakthrough":
				GlobalData.board.run_notice = "BREAKTHROUGH: Smashed through enemy lines! Advanced forward to sector tile (%d, %d)." % [new_tile.x, new_tile.y]
			elif _last_escape_type == "retreat":
				GlobalData.board.run_notice = "TACTICAL RETREAT: Withdrew to sector tile (%d, %d)." % [new_tile.x, new_tile.y]
			else:
				GlobalData.board.run_notice = "FLANK ESCAPE: Disengaged laterally to sector tile (%d, %d)." % [new_tile.x, new_tile.y]
		GameManager.return_to_board()
	elif title_label.text == "DEFEATED":
		if PilotSystem.is_dead() or (GlobalData.narrative.mech_less and not HangarManager.can_mechless_retreat()):
			GameManager.game_over()
		else:
			GameManager.return_to_board()
	elif GameManager.is_boss_combat:
		_grant_take_back_loot()
		if GlobalData.board.current_sector >= GlobalData.board.max_sectors:
			GameManager.end_run(true)
		else:
			GameManager.advance_to_next_sector()
	else:
		_grant_take_back_loot()
		GameManager.return_to_board()
