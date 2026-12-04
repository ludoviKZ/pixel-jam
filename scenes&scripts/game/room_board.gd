extends Node2D
class_name RoomBoard

# Emitted when cards leave the board (a room was replaced) so they go to the discard pile
signal cards_discarded(cards: Array[CardData])

class RoomState extends RefCounted:
	var card_data: CardData
	var bonus_damage: int = 0
	var override_damage_type: int = -1
	var applied_modifiers: Array[CardData] = []


const CARD_VIEW_SCENE: PackedScene = preload("res://scenes&scripts/cards/card_view.tscn")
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
const ROOM_CARD_SCALE := Vector2(0.35, 0.35)

var room_states: Array[RoomState] = []
var room_card_views: Array[CardView] = []
@export var initial_room_card: CardData


func initialize() -> void:
	room_states.clear()
	room_card_views.clear()
	for index in range(ROOM_TILE_POSITIONS.size() - 1):
		var room_state := RoomState.new()
		if index == 0:
			room_state.card_data = initial_room_card
		room_states.append(room_state)
		room_card_views.append(null)
	room_card_views.append(null)
	_refresh_room_cards()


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

	for index in range(room_card_views.size()):
		if is_instance_valid(room_card_views[index]):
			room_card_views[index].queue_free()
		room_card_views[index] = null

		var card_data := get_room_card(index)
		if card_data == null:
			continue
		var card_view := CARD_VIEW_SCENE.instantiate() as CardView
		if card_view == null:
			push_error("RoomBoard: Could not instantiate the card view scene.")
			continue
		card_view.card_data = card_data
		var card_offset := Vector2(16.5, 6) if index < 4 else Vector2(71.5, 36)
		card_view.position = ROOM_TILE_POSITIONS[index] + card_offset
		card_view.scale = ROOM_CARD_SCALE
		add_child(card_view)
		room_card_views[index] = card_view
