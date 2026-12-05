extends Control

const MAIN_GAME_SCENE_PATH: String = "res://scenes&scripts/game/main_game.tscn"
const OPTIONS_SCENE_PATH: String = "res://scenes&scripts/menu/options_menu.tscn"

@onready var start_button: Button = $StartButton
@onready var options_button: Button = $OptionsButton
@onready var exit_button: Button = $ExitButton


func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)
	options_button.pressed.connect(_change_scene.bind(OPTIONS_SCENE_PATH))
	exit_button.pressed.connect(get_tree().quit)


func _on_start_pressed() -> void:
	RunState.reset()
	_change_scene(MAIN_GAME_SCENE_PATH)


func _change_scene(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("MainMenu: Could not open %s: %s" % [path, error_string(error)])
