extends Node2D
class_name MainGame

enum GameState { PLAYER_TURN, AUTO_RESOLUTION, BOSS_FIGHT, COMPLETE }

class BossState extends RefCounted:
	var max_hp: int = 20
	var hp: int = 20
	var shield: int = 0

	func add_shield(amount: int) -> void:
		shield += maxi(amount, 0)

	func heal(amount: int) -> void:
		hp = mini(max_hp, hp + maxi(amount, 0))


const ADVENTURER_PARTY_SCENE: PackedScene = preload("res://scenes&scripts/game/adventurer_party.tscn")

@export var party_rosters: Array[PartyData] = [
	preload("res://resources/party_one.tres"),
	preload("res://resources/party_two.tres"),
	preload("res://resources/party_three.tres")
]

@onready var card_hand: CardHand = $DeckAndHand
@onready var room_board: RoomBoard = $Rooms
var current_party: AdventurerParty
var boss_state := BossState.new()
var game_state: GameState = GameState.PLAYER_TURN
var current_party_index: int = -1
var pending_end_turn_draw: int = 0

@onready var turn_status_label: Label = $TurnStatus
@onready var end_turn_button: Button = $EndTurnButton
@onready var enemy_party_list: Label = $Adventures/EnemyPartyList
@onready var upcoming_party_lists: Array[Label] = [
	$Adventures/UpcomingPartyOneList,
	$Adventures/UpcomingPartyTwoList
]


func _ready() -> void:
	room_board.initialize()
	card_hand.initialize()
	end_turn_button.pressed.connect(_end_player_turn)
	_start_party(0)


func _input(event: InputEvent) -> void:
	if game_state != GameState.PLAYER_TURN:
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return

	var mouse_position := get_global_mouse_position()
	var room_index := room_board.get_room_index(mouse_position)
	if card_hand.get_selected_card() != null and room_index >= 0:
		_play_selected_card(room_index)
		return
	card_hand.select_card_at(mouse_position)


func _start_party(party_index: int) -> void:
	if party_index < 0 or party_index >= party_rosters.size():
		_return_to_main_menu()
		return

	if current_party_index >= 0:
		_clear_room_layout()
	current_party_index = party_index
	if party_rosters[party_index] == null:
		push_error("MainGame: Party %d has no party data." % (party_index + 1))
		_advance_party()
		return

	if is_instance_valid(current_party):
		remove_child(current_party)
		current_party.queue_free()
	current_party = ADVENTURER_PARTY_SCENE.instantiate() as AdventurerParty
	if current_party == null:
		push_error("MainGame: Could not instantiate the adventurer party scene.")
		return
	current_party.name = "CurrentAdventurerParty"
	add_child(current_party)
	current_party.setup(party_rosters[party_index])
	if current_party.adventurers.is_empty():
		push_error("MainGame: %s has no adventurers." % party_rosters[party_index].party_name)
		_advance_party()
		return

	draw_cards(CardHand.MAX_HAND_SIZE - card_hand.get_hand_size())
	_update_party_labels()
	_set_game_state(GameState.PLAYER_TURN)


func _end_player_turn() -> void:
	if game_state != GameState.PLAYER_TURN:
		return

	card_hand.clear_selection()
	_set_game_state(GameState.AUTO_RESOLUTION)
	await _resolve_party_adventure()


func _resolve_party_adventure() -> void:
	pending_end_turn_draw = 0
	for room_index in room_board.get_room_count():
		if current_party.get_alive().is_empty():
			break

		var room_card := room_board.get_room_card(room_index)
		if room_card != null:
			turn_status_label.text = "Party %d/%d\nRoom %d: %s" % [
				current_party_index + 1,
				party_rosters.size(),
				room_index + 1,
				room_card.card_name
			]
			current_party.resolve_room(room_board.get_room_state(room_index), self)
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

	if current_party.get_alive().is_empty():
		_advance_party()
		return

	_set_game_state(GameState.BOSS_FIGHT)
	await get_tree().create_timer(0.35).timeout
	boss_fight()
	if boss_state.hp <= 0:
		_return_to_main_menu()
	else:
		_advance_party()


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
	if is_instance_valid(current_party):
		set_enemy_party_names(current_party.get_status_lines())
	else:
		var no_party_names: Array[String] = []
		set_enemy_party_names(no_party_names)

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
	card_hand.discard_cards(room_board.clear_layout())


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
	card_hand.set_deck_count(count)


func set_hand_cards(cards: Array[CardData]) -> void:
	card_hand.set_hand_cards(cards)


func draw_cards(amount: int) -> void:
	card_hand.draw_cards(amount)


func _play_selected_card(room_index: int) -> void:
	var selected_card := card_hand.get_selected_card()
	var result := room_board.try_play_card(selected_card, room_index, boss_state)
	if not result.is_empty():
		turn_status_label.text = result
		return

	var played_card := card_hand.consume_selected_card()
	if played_card == null:
		return
	if played_card.card_type == CardData.CardType.BUFF:
		card_hand.discard_card(played_card)
