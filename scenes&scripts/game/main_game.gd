extends Node2D
class_name MainGame

enum GameState { PLAYER_TURN, AUTO_RESOLUTION, BOSS_FIGHT, COMPLETE }

class AdventurerState extends RefCounted:
	var data: AdventurerData
	var hp: int
	var has_used_ability: bool = false

	func _init(adventurer_data: AdventurerData) -> void:
		data = adventurer_data
		hp = data.max_hp

	func take_damage(amount: int, _damage_type: int = CardData.DamageType.FIS) -> void:
		hp = maxi(0, hp - maxi(amount, 0))

	func heal(amount: int) -> void:
		hp = mini(data.max_hp, hp + maxi(amount, 0))


class RoomState extends RefCounted:
	var card_data: CardData
	var bonus_damage: int = 0
	var override_damage_type: int = -1
	var applied_modifiers: Array[CardData] = []


class BossState extends RefCounted:
	var max_hp: int = 20
	var hp: int = 20
	var shield: int = 0

	func add_shield(amount: int) -> void:
		shield += maxi(amount, 0)

	func heal(amount: int) -> void:
		hp = mini(max_hp, hp + maxi(amount, 0))


const CARD_VIEW_SCENE: PackedScene = preload("res://scenes&scripts/cards/card_view.tscn")
const MAX_HAND_SIZE: int = 6
const HAND_CARD_SIZE := Vector2(220, 320)
const HAND_CARD_SCALE := Vector2(0.48, 0.48)
const HAND_CARD_STEP := 120.0
const HAND_CARD_TOP := 520.0
const ROOM_TILE_SIZES: Array[Vector2] = [
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(110, 124),
	Vector2(220, 184)
]
const ROOM_CARD_SCALE := Vector2(0.35, 0.35)
const ROOM_TILE_POSITIONS: Array[Vector2] = [
	Vector2(290, 252),
	Vector2(450, 252),
	Vector2(610, 252),
	Vector2(770, 252),
	Vector2(1000, 222)
]

@export var current_deck: Array[CardData] = [
	preload("res://resources/spike_pit.tres"),
	preload("res://resources/Goblin.tres"),
	preload("res://resources/spike_pit.tres"),
	preload("res://resources/Goblin.tres"),
	preload("res://resources/small_pile.tres"),
	preload("res://resources/fire_mod.tres"),
	preload("res://resources/spike_pit.tres"),
	preload("res://resources/Goblin.tres"),
	preload("res://resources/small_pile.tres"),
	preload("res://resources/fire_mod.tres")
]
@export var party_rosters: Array[PartyData] = [
	preload("res://resources/party_one.tres"),
	preload("res://resources/party_two.tres"),
	preload("res://resources/party_three.tres")
]

@export var current_room_card: CardData:
	set(value):
		current_room_card = value
		if not placed_room_cards.is_empty():
			placed_room_cards[0] = value
		if not room_states.is_empty():
			room_states[0].card_data = value
		_refresh_room_cards()

var draw_pile: Array[CardData] = []
var discard_pile: Array[CardData] = []
var hand_cards: Array[CardData] = []
var placed_room_cards: Array[CardData] = []
var room_states: Array[RoomState] = []
var room_card_views: Array[CardView] = []
var hand_card_views: Array[CardView] = []
var active_party: Array[AdventurerState] = []
var boss_state := BossState.new()
var game_state: GameState = GameState.PLAYER_TURN
var current_party_index: int = -1
var pending_end_turn_draw: int = 0
var selected_hand_index: int = -1
var hovered_hand_index: int = -1

@onready var deck_count_label: Label = $DeckAndHand/DeckCount
@onready var turn_status_label: Label = $TurnStatus
@onready var end_turn_button: Button = $EndTurnButton
@onready var enemy_party_list: Label = $Adventures/EnemyPartyList
@onready var upcoming_party_lists: Array[Label] = [
	$Adventures/UpcomingPartyOneList,
	$Adventures/UpcomingPartyTwoList
]
@onready var rooms_layer: Node2D = $Rooms
@onready var deck_and_hand_layer: Node2D = $DeckAndHand
@onready var hand_slots: Array[ColorRect] = [
	$DeckAndHand/HandSlot1,
	$DeckAndHand/HandSlot2,
	$DeckAndHand/HandSlot3,
	$DeckAndHand/HandSlot4,
	$DeckAndHand/HandSlot5,
	$DeckAndHand/HandSlot6
]
@onready var hand_slot_labels: Array[Label] = [
	$DeckAndHand/HandSlot1Label,
	$DeckAndHand/HandSlot2Label,
	$DeckAndHand/HandSlot3Label,
	$DeckAndHand/HandSlot4Label,
	$DeckAndHand/HandSlot5Label,
	$DeckAndHand/HandSlot6Label
]


func _ready() -> void:
	for index in range(ROOM_TILE_POSITIONS.size() - 1):
		var room_state := RoomState.new()
		if index == 0:
			room_state.card_data = current_room_card
		room_states.append(room_state)
		placed_room_cards.append(room_state.card_data)
		room_card_views.append(null)
	placed_room_cards.append(null)
	room_card_views.append(null)
	_refresh_room_cards()
	_initialize_hand(current_deck)
	end_turn_button.pressed.connect(_end_player_turn)
	_start_party(0)


func _process(_delta: float) -> void:
	var mouse_position := get_global_mouse_position()
	var next_hovered_index := -1
	for index in range(hand_card_views.size() - 1, -1, -1):
		if Rect2(Vector2.ZERO, HAND_CARD_SIZE).has_point(hand_card_views[index].to_local(mouse_position)):
			next_hovered_index = index
			break

	if next_hovered_index != hovered_hand_index:
		hovered_hand_index = next_hovered_index
		_update_hand_card_visuals()


func _input(event: InputEvent) -> void:
	if game_state != GameState.PLAYER_TURN:
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return

	var click_position := to_local(get_global_mouse_position())
	if selected_hand_index >= 0:
		for index in range(ROOM_TILE_POSITIONS.size()):
			if Rect2(ROOM_TILE_POSITIONS[index], ROOM_TILE_SIZES[index]).has_point(click_position):
				_play_selected_card(index)
				return

	for index in range(hand_card_views.size() - 1, -1, -1):
		if Rect2(Vector2.ZERO, HAND_CARD_SIZE).has_point(hand_card_views[index].to_local(get_global_mouse_position())):
			selected_hand_index = -1 if selected_hand_index == index else index
			_update_hand_card_visuals()
			return


func _start_party(party_index: int) -> void:
	if party_index < 0 or party_index >= party_rosters.size():
		_return_to_main_menu()
		return

	if current_party_index >= 0:
		_clear_room_layout()
	current_party_index = party_index
	active_party.clear()
	for adventurer_data in party_rosters[party_index].members:
		if adventurer_data == null:
			push_warning("MainGame: Ignoring an empty adventurer in %s." % party_rosters[party_index].party_name)
			continue
		active_party.append(AdventurerState.new(adventurer_data))

	if active_party.is_empty():
		push_error("MainGame: %s has no adventurers." % party_rosters[party_index].party_name)
		_advance_party()
		return

	draw_cards(MAX_HAND_SIZE - hand_cards.size())
	_update_party_labels()
	_set_game_state(GameState.PLAYER_TURN)


func _end_player_turn() -> void:
	if game_state != GameState.PLAYER_TURN:
		return

	selected_hand_index = -1
	hovered_hand_index = -1
	_update_hand_card_visuals()
	_set_game_state(GameState.AUTO_RESOLUTION)
	await _resolve_party_adventure()


func _resolve_party_adventure() -> void:
	pending_end_turn_draw = 0
	for room_index in room_states.size():
		if PartyManager.get_alive(active_party).is_empty():
			break

		var room_state := room_states[room_index]
		if room_state.card_data != null:
			turn_status_label.text = "Party %d/%d\nRoom %d: %s" % [
				current_party_index + 1,
				party_rosters.size(),
				room_index + 1,
				room_state.card_data.card_name
			]
			_resolve_room(room_state)
			_update_party_labels()
		else:
			turn_status_label.text = "Party %d/%d\nCrossing room %d" % [
				current_party_index + 1,
				party_rosters.size(),
				room_index + 1
			]
		await get_tree().create_timer(0.35).timeout

	if pending_end_turn_draw > 0:
		draw_cards(pending_end_turn_draw)
		pending_end_turn_draw = 0

	if PartyManager.get_alive(active_party).is_empty():
		_advance_party()
		return

	_set_game_state(GameState.BOSS_FIGHT)
	await get_tree().create_timer(0.35).timeout
	boss_fight()
	if boss_state.hp <= 0:
		_return_to_main_menu()
	else:
		_advance_party()


func _resolve_room(room_state: RoomState) -> void:
	var room_context := {
		"dungeon": self,
		"party": active_party,
		"room": room_state
	}
	for adventurer in PartyManager.get_alive(active_party):
		var skill_context := {
			"adventurer": adventurer,
			"room": room_state
		}
		AdventurerSkills.trigger(adventurer.data.on_enter_room_skill, skill_context)
		if skill_context.get("cancel_room_damage", false):
			return

	CardEffects.execute(room_state.card_data, room_context)


func boss_fight() -> void:
	pass


func _advance_party() -> void:
	var next_party_index := current_party_index + 1
	if boss_state.hp <= 0 or next_party_index >= party_rosters.size():
		_return_to_main_menu()
		return
	_start_party(next_party_index)


func _return_to_main_menu() -> void:
	_set_game_state(GameState.COMPLETE)
	var error := get_tree().change_scene_to_file("res://scenes&scripts/menu/main_menu.tscn")
	if error != OK:
		push_error("Could not return to main menu: %s" % error_string(error))


func _set_game_state(next_state: GameState) -> void:
	game_state = next_state
	end_turn_button.disabled = game_state != GameState.PLAYER_TURN
	match game_state:
		GameState.PLAYER_TURN:
			turn_status_label.text = "Party %d/%d\nPlayer turn" % [current_party_index + 1, party_rosters.size()]
		GameState.AUTO_RESOLUTION:
			turn_status_label.text = "Party %d/%d\nResolving adventure..." % [current_party_index + 1, party_rosters.size()]
		GameState.BOSS_FIGHT:
			turn_status_label.text = "Party %d/%d\nBoss fight" % [current_party_index + 1, party_rosters.size()]
		GameState.COMPLETE:
			turn_status_label.text = "Run complete"


func _update_party_labels() -> void:
	var current_names: Array[String] = []
	for adventurer in active_party:
		current_names.append("%s  %d/%d HP" % [adventurer.data.hero_name, adventurer.hp, adventurer.data.max_hp])
	set_enemy_party_names(current_names)

	for slot_index in upcoming_party_lists.size():
		var upcoming_index := current_party_index + slot_index + 1
		if upcoming_index >= party_rosters.size():
			var no_party_names: Array[String] = []
			set_upcoming_party_names(slot_index, no_party_names)
			continue
		var names: Array[String] = [party_rosters[upcoming_index].party_name]
		for adventurer_data in party_rosters[upcoming_index].members:
			if adventurer_data != null:
				names.append(adventurer_data.hero_name)
		set_upcoming_party_names(slot_index, names)


func _clear_room_layout() -> void:
	for room_state in room_states:
		if room_state.card_data != null:
			discard_pile.append(room_state.card_data)
		for modifier in room_state.applied_modifiers:
			discard_pile.append(modifier)
		room_state.card_data = null
		room_state.bonus_damage = 0
		room_state.override_damage_type = -1
		room_state.applied_modifiers.clear()
	current_room_card = null
	placed_room_cards[0] = null
	for index in range(1, placed_room_cards.size()):
		placed_room_cards[index] = null
	_refresh_room_cards()


func queue_end_turn_draw(amount: int) -> void:
	pending_end_turn_draw += maxi(int(amount), 0)


func set_enemy_party_names(member_names: Array[String]) -> void:
	enemy_party_list.text = "\n".join(member_names) if not member_names.is_empty() else "No enemies"


func set_upcoming_party_names(party_index: int, member_names: Array[String]) -> void:
	if party_index < 0 or party_index >= upcoming_party_lists.size():
		push_warning("MainGame: Upcoming party index must be 0 or 1.")
		return

	upcoming_party_lists[party_index].text = "\n".join(member_names) if not member_names.is_empty() else "No party"


func set_deck_count(count: int) -> void:
	if count < 0:
		push_warning("MainGame: Deck count cannot be negative.")
		return

	deck_count_label.text = "%d cards" % count


func set_hand_cards(cards: Array[CardData]) -> void:
	if cards.size() > MAX_HAND_SIZE:
		push_warning("MainGame: The hand display supports up to %d cards." % MAX_HAND_SIZE)

	hand_cards.clear()
	for index in range(mini(cards.size(), MAX_HAND_SIZE)):
		hand_cards.append(cards[index])
	selected_hand_index = -1
	hovered_hand_index = -1
	_refresh_hand_cards()


func draw_cards(amount: int) -> void:
	if amount < 0:
		push_warning("MainGame: Cannot draw a negative number of cards.")
		return

	var draw_count := mini(amount, MAX_HAND_SIZE - hand_cards.size())
	for _index in range(draw_count):
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			draw_pile.append_array(discard_pile)
			discard_pile.clear()
			draw_pile.shuffle()
		hand_cards.append(draw_pile.pop_back())

	set_deck_count(draw_pile.size())
	_refresh_hand_cards()


func _initialize_hand(deck: Array[CardData]) -> void:
	draw_pile.clear()
	discard_pile.clear()
	for card in deck:
		if card == null:
			push_warning("MainGame: Ignoring an empty card in the deck.")
			continue
		draw_pile.append(card)
	draw_pile.shuffle()
	hand_cards.clear()
	selected_hand_index = -1
	hovered_hand_index = -1
	draw_cards(6)


func _refresh_room_cards() -> void:
	if not is_node_ready():
		return

	for index in range(room_card_views.size()):
		if is_instance_valid(room_card_views[index]):
			room_card_views[index].queue_free()
		room_card_views[index] = null

		if placed_room_cards[index] == null:
			continue
		var card_view := _make_card_view(placed_room_cards[index])
		if card_view == null:
			continue
		var card_offset := Vector2(16.5, 6) if index < 4 else Vector2(71.5, 36)
		card_view.position = ROOM_TILE_POSITIONS[index] + card_offset
		card_view.scale = ROOM_CARD_SCALE
		rooms_layer.add_child(card_view)
		room_card_views[index] = card_view


func _play_selected_card(room_index: int) -> void:
	if selected_hand_index < 0 or selected_hand_index >= hand_cards.size():
		return
	if room_index < 0 or room_index >= ROOM_TILE_POSITIONS.size():
		return

	var selected_card := hand_cards[selected_hand_index]
	var played := false
	match selected_card.card_type:
		CardData.CardType.ROOM:
			if room_index >= room_states.size():
				turn_status_label.text = "Room cards go in the four adventure rooms"
				return
			if room_states[room_index].card_data != null:
				turn_status_label.text = "That room already has a card"
				return
			room_states[room_index].card_data = selected_card
			placed_room_cards[room_index] = selected_card
			if room_index == 0:
				current_room_card = selected_card
			played = true
		CardData.CardType.MODIFIER:
			if room_index >= room_states.size():
				turn_status_label.text = "Choose an adventure room for this modifier"
				return
			played = CardEffects.execute(selected_card, {
				"target_room": room_states[room_index]
			})
		CardData.CardType.BUFF:
			if room_index != ROOM_TILE_POSITIONS.size() - 1:
				turn_status_label.text = "Choose the boss room for this buff"
				return
			played = CardEffects.execute(selected_card, {
				"boss": boss_state
			})

	if not played:
		return

	if selected_card.card_type == CardData.CardType.BUFF:
		discard_pile.append(selected_card)
	hand_cards.remove_at(selected_hand_index)
	selected_hand_index = -1
	hovered_hand_index = -1
	_refresh_room_cards()
	_refresh_hand_cards()


func _refresh_hand_cards() -> void:
	if not is_node_ready():
		return

	while hand_card_views.size() > hand_cards.size():
		var removed_view: CardView = hand_card_views.pop_back()
		removed_view.queue_free()

	while hand_card_views.size() < hand_cards.size():
		var card_view := _make_card_view(hand_cards[hand_card_views.size()])
		if card_view == null:
			return
		deck_and_hand_layer.add_child(card_view)
		hand_card_views.append(card_view)

	_update_hand_card_visuals()


func _update_hand_card_visuals() -> void:
	if not is_node_ready():
		return

	var card_width := HAND_CARD_SIZE.x * HAND_CARD_SCALE.x
	var total_width := card_width + HAND_CARD_STEP * float(maxi(hand_cards.size() - 1, 0))
	var first_card_x := (get_viewport_rect().size.x - total_width) * 0.5

	for index in range(MAX_HAND_SIZE):
		var has_card := index < hand_cards.size()
		hand_slots[index].visible = not has_card
		hand_slot_labels[index].visible = not has_card
		if not has_card:
			continue

		var card_view := hand_card_views[index]
		card_view.card_data = hand_cards[index]
		var is_hovered := index == hovered_hand_index
		var is_selected := index == selected_hand_index
		card_view.set_interaction_state(is_hovered, is_selected)
		var card_x := first_card_x + HAND_CARD_STEP * float(index)
		var offset_y := -16.0 if is_selected else (-10.0 if is_hovered else 0.0)
		card_view.move_to(Vector2(card_x, HAND_CARD_TOP + offset_y))
		card_view.scale = HAND_CARD_SCALE * (1.05 if is_hovered else 1.0)

		var slot_position := Vector2(card_x - 12, 510)
		hand_slots[index].position = slot_position
		hand_slot_labels[index].position = slot_position + Vector2(10, 10)


func _make_card_view(card_data: CardData) -> CardView:
	var card_view := CARD_VIEW_SCENE.instantiate() as CardView
	if card_view == null:
		push_error("MainGame: Could not instantiate the card view scene.")
		return null

	card_view.card_data = card_data
	return card_view
