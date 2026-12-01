extends Control

const PANEL_COLOR := Color("#24213d")

@onready var options_panel: PanelContainer = $OptionsPage/OptionsPanel
@onready var back_button: Button = $OptionsPage/OptionsPanel/Margins/OptionsContent/BackButton
@onready var volume_slider: HSlider = $OptionsPage/OptionsPanel/Margins/OptionsContent/VolumeSlider


func _ready() -> void:
	_style_panel(options_panel)
	back_button.pressed.connect(_show_main_menu)
	volume_slider.value_changed.connect(_on_volume_changed)

	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		volume_slider.value = AudioServer.get_bus_volume_linear(master_bus)


func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = Color("#393454")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)


func _show_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://scenes&scripts/menu/main_menu.tscn")
	if error != OK:
		push_error("Could not return to main menu: %s" % error_string(error))


func _on_volume_changed(value: float) -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_linear(master_bus, value)
