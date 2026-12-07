extends Control
## Simple "how to play" screen. Opened on top of the main menu or the game.
## Each tutorial_thing node holds one Label: duplicate one to add a new tip.

signal closed

@onready var close_button: Button = $CloseButton


func _ready() -> void:
	close_button.pressed.connect(close)
	# In the game scene the parent is a Node2D, so the anchors have nothing to
	# stretch to: cover the whole screen by hand
	if not get_parent() is Control:
		position = Vector2.ZERO
		size = get_viewport_rect().size
	# Long text uses Godot's default font, which is easier to read than DungeonFont
	var readable_font := ThemeDB.get_default_theme().default_font
	for child in get_children():
		if child.name.begins_with("tutorial_thing"):
			for label in child.get_children():
				if label is Label:
					label.add_theme_font_override("font", readable_font)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	closed.emit()
	queue_free()
