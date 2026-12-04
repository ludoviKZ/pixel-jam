extends Control

const PANEL_COLOR := Color("#24213d")

@onready var main_panel: PanelContainer = $MainPage/MainPanel
@onready var start_button: Button = $MainPage/MainPanel/MainContent/StartButton
@onready var options_button: Button = $MainPage/MainPanel/MainContent/OptionsButton
@onready var exit_button: Button = $MainPage/MainPanel/MainContent/ExitButton


func _ready() -> void:
	_style_panel(main_panel)

	start_button.pressed.connect(_on_start_pressed)
	options_button.pressed.connect(_show_options)
	exit_button.pressed.connect(_on_exit_pressed)


func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = Color("#393454")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)


func _show_options() -> void:
	var error := get_tree().change_scene_to_file("res://scenes&scripts/menu/options_menu.tscn")
	if error != OK:
		push_error("Could not open options menu: %s" % error_string(error))


func _on_start_pressed() -> void:
	var error := get_tree().change_scene_to_file("res://scenes&scripts/game/main_game.tscn")
	if error != OK:
		push_error("Could not start the game: %s" % error_string(error))


func _on_exit_pressed() -> void:
	get_tree().quit()
