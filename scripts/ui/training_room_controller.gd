extends Control
## Training Room (ห้องซ้อม) — SCAFFOLD ONLY.
## Shell screen reachable from the main menu. No combat, no mech spawn, no AI yet.
## Intended future role (GDD §1.1 "Combat Simulator"): free-play 3rd-person sandbox for
## testing loadouts and sparring with AI pilot types. Scene changes go through GameManager.

const TITLE_TEXT := "TRAINING  ROOM"
const STATUS_TEXT := "UNDER CONSTRUCTION  //  combat simulator not yet enabled"
const BACK_TEXT := "BACK  TO  MENU"

var title_label: Label = null
var status_label: Label = null
var back_button: Button = null


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.06, 0.06, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	title_label = Label.new()
	title_label.text = TITLE_TEXT
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", Color(0.96, 0.96, 0.96, 1.0))
	vbox.add_child(title_label)

	status_label = Label.new()
	status_label.text = STATUS_TEXT
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.add_theme_color_override("font_color", Color(0.68, 0.68, 0.68, 1.0))
	vbox.add_child(status_label)

	back_button = Button.new()
	back_button.text = BACK_TEXT
	back_button.custom_minimum_size = Vector2(284, 38)
	back_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_button.pressed.connect(_on_back_pressed)
	vbox.add_child(back_button)


func _on_back_pressed() -> void:
	GameManager.return_to_menu()
