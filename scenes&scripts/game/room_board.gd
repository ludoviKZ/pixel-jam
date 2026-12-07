extends Node2D
class_name RoomBoard

# Emitted when cards leave the board (a room was replaced) so they go to the discard pile
signal cards_discarded(cards: Array[CardData])

class RoomState extends RefCounted:
	var card_data: CardData
	var bonus_damage: int = 0
	var override_damage_type: int = -1
	var applied_modifiers: Array[CardData] = []


const ROOM_TILE_SIZES: Array[Vector2] = [
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(220, 184)
]
const ROOM_TILE_POSITIONS: Array[Vector2] = [
	Vector2(290, 252),
	Vector2(450, 252),
	Vector2(610, 252),
	Vector2(770, 252),
	Vector2(1000, 222)
]
# Placeholder squares (and their labels) hidden once a room card is placed
const ROOM_SLOT_NODES: Array[String] = ["CurrentRoomSlot", "RoomOneSlot", "RoomTwoSlot", "RoomThreeSlot"]
const ROOM_LABEL_NODES: Array[String] = ["", "RoomOneLabel", "RoomTwoLabel", "RoomThreeLabel"]
const ROOM_BORDER_COLOR := Color("#393454")
# Shown when a room card has no icon yet
const ROOM_PLACEHOLDER_COLORS := {
	CardData.RoomType.TRAP: Color(0.35, 0.20, 0.18, 1),
	CardData.RoomType.ENEMIES: Color(0.40, 0.16, 0.20, 1),
	CardData.RoomType.TREASURE: Color(0.42, 0.34, 0.14, 1)
}
const DAMAGE_TYPE_NAMES := {
	CardData.DamageType.FIS: "physical",
	CardData.DamageType.ICE: "ice",
	CardData.DamageType.FIRE: "fire",
	CardData.DamageType.WATER: "water",
	CardData.DamageType.DARK: "dark"
}
const POPUP_WIDTH := 260.0
const POPUP_GAP := 8.0
const LAYOUT_SIZE := Vector2(1280, 720)

var room_states: Array[RoomState] = []
var room_art_nodes: Array[Control] = []
var hovered_room_index: int = -1
var room_popup: PanelContainer
var popup_title: Label
var popup_description: Label
var popup_modifiers: Label
@export var initial_room_card: CardData


func initialize() -> void:
	room_states.clear()
	for node in room_art_nodes:
		if is_instance_valid(node):
			node.queue_free()
	room_art_nodes.clear()
	for index in range(ROOM_TILE_POSITIONS.size() - 1):
		var room_state := RoomState.new()
		if index == 0:
			room_state.card_data = initial_room_card
		room_states.append(room_state)
		room_art_nodes.append(null)
	if room_popup == null:
		_build_popup()
	_refresh_room_cards()


func _process(_delta: float) -> void:
	var index := get_room_index(get_global_mouse_position())
	if index >= room_states.size() or get_room_card(index) == null:
		index = -1
	if index != hovered_room_index:
		hovered_room_index = index
		_update_popup()


func get_room_count() -> int:
	return room_states.size()


func get_room_state(index: int) -> RoomState:
	if index < 0 or index >= room_states.size():
		return null
	return room_states[index]


func get_room_card(index: int) -> CardData:
	if index < 0 or index >= room_states.size():
		return null
	return room_states[index].card_data


# Hides the hover popup (e.g. while the tutorial is open)
func clear_hover() -> void:
	hovered_room_index = -1
	_update_popup()


# Room tile in global coordinates (index 4 is the boss room)
func get_room_rect(index: int) -> Rect2:
	return Rect2(to_global(ROOM_TILE_POSITIONS[index]), ROOM_TILE_SIZES[index])


func get_room_index(global_position: Vector2) -> int:
	var local_position := to_local(global_position)
	for index in range(ROOM_TILE_POSITIONS.size()):
		if Rect2(ROOM_TILE_POSITIONS[index], ROOM_TILE_SIZES[index]).has_point(local_position):
			return index
	return -1


func try_play_card(card: CardData, room_index: int, boss: Object) -> String:
	if card == null:
		return "Select a card first"
	if room_index < 0 or room_index >= ROOM_TILE_POSITIONS.size():
		return "Choose a room"

	match card.card_type:
		CardData.CardType.ROOM:
			if room_index >= room_states.size():
				return "Room cards go in the four adventure rooms"
			# The dungeon persists between parties, so a built room can be replaced:
			# the old room card and its modifiers go to the discard pile.
			var old_room := room_states[room_index]
			if old_room.card_data != null:
				var replaced_cards: Array[CardData] = [old_room.card_data]
				replaced_cards.append_array(old_room.applied_modifiers)
				old_room.bonus_damage = 0
				old_room.override_damage_type = -1
				old_room.applied_modifiers.clear()
				cards_discarded.emit(replaced_cards)
			old_room.card_data = card
		CardData.CardType.MODIFIER:
			if room_index >= room_states.size():
				return "Choose an adventure room for this modifier"
			var room := room_states[room_index]
			if not CardEffects.can_apply(card, {"target_room": room}):
				return "This modifier does not apply to that room"
			if not CardEffects.execute(card, {"target_room": room}):
				return "Could not apply that modifier"
		CardData.CardType.BUFF:
			if room_index != ROOM_TILE_POSITIONS.size() - 1:
				return "Choose the boss room for this buff"
			if not CardEffects.can_apply(card, {"boss": boss}):
				return "This buff cannot be applied to the boss"
			if not CardEffects.execute(card, {"boss": boss}):
				return "Could not apply that buff"

	_refresh_room_cards()
	return ""


# Empties every room. Not used during a run any more (the dungeon persists
# between parties); kept for resets / future use.
func clear_layout() -> Array[CardData]:
	var discarded_cards: Array[CardData] = []
	for room in room_states:
		if room.card_data != null:
			discarded_cards.append(room.card_data)
		discarded_cards.append_array(room.applied_modifiers)
		room.card_data = null
		room.bonus_damage = 0
		room.override_damage_type = -1
		room.applied_modifiers.clear()
	_refresh_room_cards()
	return discarded_cards


func _refresh_room_cards() -> void:
	if not is_node_ready():
		return

	for index in range(room_states.size()):
		if is_instance_valid(room_art_nodes[index]):
			room_art_nodes[index].queue_free()
		room_art_nodes[index] = null

		var room := room_states[index]
		_set_slot_visible(index, room.card_data == null)
		if room.card_data == null:
			continue
		var art := _make_room_art(room, ROOM_TILE_SIZES[index])
		art.position = ROOM_TILE_POSITIONS[index]
		add_child(art)
		room_art_nodes[index] = art

	# Content may have changed under the mouse (e.g. a modifier was just added)
	_update_popup()


func _set_slot_visible(index: int, slot_visible: bool) -> void:
	var slot := get_node_or_null(ROOM_SLOT_NODES[index]) as CanvasItem
	if slot:
		slot.visible = slot_visible
	if ROOM_LABEL_NODES[index] != "":
		var label := get_node_or_null(ROOM_LABEL_NODES[index]) as CanvasItem
		if label:
			label.visible = slot_visible


# The card's art fills the room square. Without art, a coloured tile with the card name.
func _make_room_art(room: RoomState, tile_size: Vector2) -> Control:
	var card := room.card_data
	var frame := Panel.new()
	frame.size = tile_size
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = ROOM_PLACEHOLDER_COLORS.get(card.room_type, Color(0.13, 0.11, 0.19, 1))
	style.border_color = ROOM_BORDER_COLOR
	style.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", style)

	if card.icon != null:
		var art := TextureRect.new()
		art.texture = card.icon
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.position = Vector2(2, 2)
		art.size = tile_size - Vector2(4, 4)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(art)
	else:
		var name_label := Label.new()
		name_label.text = card.card_name
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.add_theme_font_size_override("font_size", 15)
		name_label.position = Vector2(6, 6)
		name_label.size = tile_size - Vector2(12, 12)
		frame.add_child(name_label)

	# Small badge so modified rooms are visible at a glance
	if not room.applied_modifiers.is_empty():
		var badge := Label.new()
		badge.text = "+%d Mod" % room.applied_modifiers.size()
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", Color(0.85, 0.78, 1, 1))
		badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		badge.add_theme_constant_override("outline_size", 4)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.position = Vector2(4, tile_size.y - 22)
		badge.size = Vector2(tile_size.x - 8, 18)
		frame.add_child(badge)
	return frame


# --- Hover popup ---

func _build_popup() -> void:
	room_popup = PanelContainer.new()
	room_popup.visible = false
	room_popup.z_index = 50
	room_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_popup.custom_minimum_size = Vector2(POPUP_WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.08, 0.15, 0.96)
	style.border_color = ROOM_BORDER_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	room_popup.add_theme_stylebox_override("panel", style)

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	room_popup.add_child(content)

	popup_title = Label.new()
	popup_title.add_theme_font_size_override("font_size", 20)
	popup_title.add_theme_color_override("font_color", Color(0.956863, 0.78, 0.58, 1))
	content.add_child(popup_title)

	# Descriptions use Godot's default font, like on the cards
	var description_font := ThemeDB.get_default_theme().default_font
	popup_description = _make_popup_text(description_font, Color(0.88, 0.86, 0.95, 1))
	content.add_child(popup_description)
	popup_modifiers = _make_popup_text(description_font, Color(0.80, 0.72, 1, 1))
	content.add_child(popup_modifiers)

	add_child(room_popup)


func _make_popup_text(font: Font, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(POPUP_WIDTH - 24, 0)
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	return label


func _update_popup() -> void:
	if room_popup == null:
		return
	var room := get_room_state(hovered_room_index)
	if room == null or room.card_data == null:
		room_popup.visible = false
		return

	popup_title.text = room.card_data.card_name
	popup_description.text = room.card_data.description

	var lines: Array[String] = []
	for modifier in room.applied_modifiers:
		lines.append("+ %s: %s" % [modifier.card_name, modifier.description.replace("\n", " ")])
	var totals: Array[String] = []
	if room.bonus_damage != 0:
		totals.append("%+d damage" % room.bonus_damage)
	if room.override_damage_type >= 0:
		totals.append("%s damage" % DAMAGE_TYPE_NAMES.get(room.override_damage_type, "?"))
	if not totals.is_empty():
		lines.append("Total: " + ", ".join(totals))
	popup_modifiers.text = "\n".join(lines)
	popup_modifiers.visible = not lines.is_empty()

	room_popup.visible = true
	_layout_popup()
	# Wrapped text only knows its final height after the container sorts, so lay out again next frame
	_layout_popup.call_deferred()


# Below the room (above it if there's no space), kept inside the screen
func _layout_popup() -> void:
	var index := hovered_room_index
	if room_popup == null or index < 0 or index >= room_states.size():
		return
	room_popup.reset_size()
	var tile_rect := Rect2(ROOM_TILE_POSITIONS[index], ROOM_TILE_SIZES[index])
	var popup_size := room_popup.get_combined_minimum_size()
	var popup_position := Vector2(
		tile_rect.get_center().x - popup_size.x * 0.5,
		tile_rect.end.y + POPUP_GAP
	)
	var screen_rect := Rect2(to_local(Vector2.ZERO), LAYOUT_SIZE)
	popup_position.x = clampf(popup_position.x, screen_rect.position.x + 8, screen_rect.end.x - popup_size.x - 8)
	if popup_position.y + popup_size.y > screen_rect.end.y - 8:
		popup_position.y = tile_rect.position.y - popup_size.y - POPUP_GAP
	room_popup.position = popup_position
