extends Control


func _ready() -> void:
	_create_ui()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if AudioManager:
		AudioManager.play_menu_music()


func _create_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Mono Tactical — Ultra Minimal: flat near-black + 1px hairlines, no gradients
	var bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = MonoTacticalStyle.SURFACE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Subtle tactical grid (1px lines every 64px, very low alpha)
	var grid = _build_grid_overlay()
	add_child(grid)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(340, 360)
	center.add_child(panel)

	var style = StyleBoxFlat.new()
	style.bg_color = MonoTacticalStyle.SURFACE
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_color = MonoTacticalStyle.HAIRLINE
	panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(style))

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# Header block: readable mono-tactical (Medium/SemiBold, higher contrast)
	var title = Label.new()
	title.text = "MECHA  ROGUELIKE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	title.add_theme_font_override("font", preload("res://resources/fonts/ChakraPetch-SemiBold.ttf"))
	vbox.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "TACTICAL  //  SECTOR 01  //  CONVOY OPS"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 10)
	subtitle.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	subtitle.add_theme_font_override("font", preload("res://resources/fonts/ChakraPetch-Medium.ttf"))
	vbox.add_child(subtitle)

	var sep = HSeparator.new()
	sep.add_theme_stylebox_override("separator", _hairline_style(Color(0.20, 0.20, 0.20, 1.0)))
	vbox.add_child(sep)

	var hint = Label.new()
	hint.text = "SELECT  OPERATION"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	hint.add_theme_font_override("font", preload("res://resources/fonts/ChakraPetch-Medium.ttf"))
	vbox.add_child(hint)

	# Campaign — Strategic Node Map
	var campaign_btn = _make_button("CAMPAIGN  //  STRATEGIC MAP", true)
	campaign_btn.pressed.connect(_on_new_game_pressed)
	vbox.add_child(campaign_btn)

	# War Mode — Battlefield+Red Alert (new)
	var war_btn = _make_button("WAR  MODE  //  BATTLEFIELD", false)
	war_btn.pressed.connect(_on_war_mode_pressed)
	vbox.add_child(war_btn)

	# Training Room — scaffold only (no combat sim yet)
	var training_btn = _make_button("TRAINING  //  ROOM", false)
	training_btn.pressed.connect(_on_training_room_pressed)
	vbox.add_child(training_btn)

	# Continue — secondary
	var continue_btn = _make_button("CONTINUE", false)
	continue_btn.pressed.connect(_on_continue)
	continue_btn.disabled = not FileAccess.file_exists(GlobalData.SAVE_PATH)
	vbox.add_child(continue_btn)

	# Quit — minimal text button (no fill)
	var quit_btn = _make_button("QUIT", false, true)
	quit_btn.pressed.connect(_on_quit)
	vbox.add_child(quit_btn)

	var footer = Label.new()
	footer.text = "v0.6  //  GODOT 4.6  //  MONO TACTICAL"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 9)
	footer.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	footer.add_theme_font_override("font", preload("res://resources/fonts/ChakraPetch-Regular.ttf"))
	vbox.add_child(footer)


func _hairline_style(col: Color) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = col
	s.corner_radius_top_left = 0
	s.corner_radius_top_right = 0
	s.corner_radius_bottom_left = 0
	s.corner_radius_bottom_right = 0
	return s

func _build_grid_overlay() -> Control:
	var overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Drawn via shader-less ColorRect grid: use a CanvasItem script draw callback
	overlay.set_script(preload("res://scripts/ui/main_menu_grid.gd"))
	return overlay

func _make_button(text: String, is_primary: bool = false, is_ghost: bool = false) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(284, 38)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Mono Tactical v2: skewed button, inverts to white on hover.
	MonoTacticalStyle.style_button(btn, "ghost" if is_ghost else ("primary" if is_primary else "normal"))
	btn.add_theme_font_size_override("font_size", 13)
	return btn


func _on_new_game() -> void:
	GlobalData.reset_run_data()
	GameManager.enter_board()


func _on_new_game_pressed() -> void:
	_show_theme_select()


func _show_theme_select() -> void:
	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0, 0, 0, 0.72)
	overlay.name = "ThemeSelect"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 0)
	center.add_child(panel)

	var style = StyleBoxFlat.new()
	style.bg_color = MonoTacticalStyle.SURFACE
	style.corner_radius_top_left = 0
	style.corner_radius_top_right = 0
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_color = MonoTacticalStyle.HAIRLINE
	panel.add_theme_stylebox_override("panel", MonoTacticalStyle.to_panel(style))

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "CHOOSE  STORY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MAIN)
	title.add_theme_font_override("font", preload("res://resources/fonts/ChakraPetch-Regular.ttf"))
	vbox.add_child(title)

	var sub = Label.new()
	sub.text = "SELECT  RUN  THEME  //  1  OF  %d" % GlobalData.run_themes.size()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 8)
	sub.add_theme_color_override("font_color", MonoTacticalStyle.TEXT_MUTED)
	vbox.add_child(sub)

	var sep = HSeparator.new()
	sep.add_theme_stylebox_override("separator", _hairline_style(Color(0.18, 0.18, 0.18, 1.0)))
	vbox.add_child(sep)

	for theme in GlobalData.run_themes:
		if not (theme is Dictionary):
			continue
		var tname = str(theme.get("name", "?")).to_upper()
		var tflavor = str(theme.get("flavor", ""))
		var btn = _make_button("%s  //  %s" % [tname, tflavor], false)
		# Theme buttons: single line, denser
		btn.custom_minimum_size = Vector2(332, 36)
		btn.pressed.connect(_on_theme_chosen.bind(str(theme.get("id", "soldier"))))
		vbox.add_child(btn)

	var sep2 = HSeparator.new()
	sep2.add_theme_stylebox_override("separator", _hairline_style(Color(0.18, 0.18, 0.18, 1.0)))
	vbox.add_child(sep2)

	var cancel = _make_button("BACK", false, true)
	cancel.pressed.connect(overlay.queue_free)
	vbox.add_child(cancel)


func _on_theme_chosen(theme_id: String) -> void:
	var theme_select = get_node_or_null("ThemeSelect")
	if theme_select:
		theme_select.queue_free()
	GlobalData.reset_run_data()
	GlobalData.narrative.theme_id = theme_id
	RunStartSystem.roll_random_start()
	# Phase 5AE: route the canonical scenario through the selection
	# contract (validate-then-start). Only a successfully started
	# campaign enters the node map; anything else stays in the menu.
	var selected := CampaignScenarioSelection.select_scenario("block_frontier")
	if not bool(selected.get("ok", false)):
		printerr("Campaign start refused at selection: %s" % str(selected.get("reason", "")))
		return
	var started := CampaignScenarioSelection.confirm_selection()
	if not bool(started.get("ok", false)) or not bool(started.get("started", false)):
		printerr("Campaign start refused at entry: %s" % str(started.get("reason", "")))
		return
	GameManager.enter_node_map()


func _on_war_mode_pressed() -> void:
	GlobalData.reset_run_data()
	GameManager.enter_war()


func _on_training_room_pressed() -> void:
	GameManager.enter_training_room()


func _on_continue() -> void:
	if GlobalData.load_run():
		if GlobalData.current_campaign_player_node_id != "" or GlobalData.current_campaign_scenario_id != "" or not CampaignNodeRegistry.get_nodes().is_empty():
			GameManager.enter_node_map()
		else:
			GameManager.enter_board()


func _on_quit() -> void:
	get_tree().quit(0)
