extends Node2D
class_name CardView

@export var card_data: CardData:
	set(value):
		card_data = value
		_refresh_card()

@onready var name_label: Label = $NameLabel
@onready var icon_sprite: Sprite2D = $Icon
@onready var description_label: Label = $DescriptionLabel
@onready var background: Polygon2D = $Background
@onready var name_box: Polygon2D = $NameBox
@onready var description_box: Polygon2D = $DescriptionBox
@onready var border: Polygon2D = $Border

var is_hovered: bool = false
var is_selected: bool = false
var move_tween: Tween


func _ready() -> void:
	# The project theme uses DungeonFont everywhere; descriptions keep Godot's default font
	description_label.add_theme_font_override("font", ThemeDB.get_default_theme().default_font)
	_refresh_card()
	set_interaction_state(is_hovered, is_selected)


func set_interaction_state(hovered: bool, selected: bool) -> void:
	is_hovered = hovered
	is_selected = selected
	if not is_node_ready():
		return

	if is_selected:
		border.color = Color(1.0, 0.78, 0.38, 1)
	elif is_hovered:
		border.color = Color(0.45, 0.84, 0.79, 1)
	else:
		border.color = Color(0.223529, 0.203922, 0.329412, 1)


func move_to(target: Vector2) -> void:
	if is_instance_valid(move_tween) and move_tween.is_running():
		move_tween.kill()
	move_tween = create_tween()
	move_tween.set_trans(Tween.TRANS_CUBIC)
	move_tween.set_ease(Tween.EASE_OUT)
	move_tween.tween_property(self, "position", target, 0.18)


func _refresh_card() -> void:
	if not is_node_ready():
		return

	var card_type := CardData.CardType.ROOM
	if card_data != null:
		card_type = card_data.card_type
	_apply_card_style(card_type)

	if card_data == null:
		name_label.text = ""
		icon_sprite.texture = null
		description_label.text = ""
		return

	name_label.text = card_data.card_name
	icon_sprite.texture = card_data.icon
	icon_sprite.scale = Vector2.ONE
	if card_data.icon != null:
		var icon_size := card_data.icon.get_size()
		if icon_size.x > 0.0 and icon_size.y > 0.0:
			var fit_scale := minf(150.0 / icon_size.x, 150.0 / icon_size.y)
			icon_sprite.scale = Vector2.ONE * fit_scale
	description_label.text = card_data.description


func _apply_card_style(card_type: CardData.CardType) -> void:
	match card_type:
		CardData.CardType.BUFF:
			background.color = Color(0.09, 0.17, 0.14, 1)
			name_box.color = Color(0.20, 0.39, 0.31, 1)
			description_box.color = Color(0.20, 0.39, 0.31, 1)
		CardData.CardType.MODIFIER:
			background.color = Color(0.13, 0.11, 0.21, 1)
			name_box.color = Color(0.34, 0.27, 0.52, 1)
			description_box.color = Color(0.34, 0.27, 0.52, 1)
		_:
			background.color = Color(0.19, 0.10, 0.11, 1)
			name_box.color = Color(0.48, 0.25, 0.23, 1)
			description_box.color = Color(0.48, 0.25, 0.23, 1)
