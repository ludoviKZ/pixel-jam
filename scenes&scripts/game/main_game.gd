extends Node2D
class_name MainGame

enum GameState { PLAYER_TURN, AUTO_RESOLUTION, BOSS_FIGHT, COMPLETE }

class BossState extends RefCounted:
	signal changed

	var max_hp: int = 25
	var hp: int = 25
	var shield: int = 0
	var attack: int = 3

	func setup(new_max_hp: int, new_attack: int) -> void:
		max_hp = maxi(new_max_hp, 1)
		hp = max_hp
		shield = 0
		attack = maxi(new_attack, 0)
		changed.emit()

	# Shield absorbs damage first, the rest goes to HP.
	func take_damage(amount: int) -> void:
		var remaining := maxi(amount, 0)
		var absorbed := mini(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
		hp = maxi(0, hp - remaining)
		changed.emit()

	func is_alive() -> bool:
		return hp > 0

	func add_shield(amount: int) -> void:
		shield += maxi(amount, 0)
		changed.emit()

	func heal(amount: int) -> void:
		hp = mini(max_hp, hp + maxi(amount, 0))
		changed.emit()


const ADVENTURER_PARTY_SCENE: PackedScene = preload("res://scenes&scripts/game/adventurer_party.tscn")
# Loaded at runtime (not preloaded) because the shop scene also loads this scene
const SHOP_SCENE_PATH: String = "res://scenes&scripts/shop/shop.tscn"
# TODO: placeholder until the points system is decided
const PLACEHOLDER_POINTS_PER_PARTY: int = 5
const RESOLUTION_STEP_DELAY: float = 1.5
const BOSS_ROUND_DELAY: float = 1.0
const END_OF_RUN_DELAY: float = 2.5
# Safety cap so a fight where nobody can deal damage can't loop forever
const MAX_BOSS_ROUNDS: int = 30

@export var boss_max_hp: int = 25
@export var boss_attack: int = 3
## How many cards the player may play each turn (rooms, modifiers and buffs all count)
@export var cards_per_turn: int = 4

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
# Bonus cards earned during the adventure (e.g. Small pile of gold). They are drawn
# on top of the normal refill at the start of the next turn, up to an 8-card hand.
var pending_end_turn_draw: int = 0
var cards_played_this_turn: int = 0

@onready var turn_status_label: Label = $TurnStatus
@onready var end_turn_button: Button = $EndTurnButton
@onready var enemy_party_list: Label = $Adventures/EnemyPartyList
@onready var boss_hp_label: Label = $BossHPLabel
@onready var boss_hp_bar: ProgressBar = $BossHPBar
@onready var boss_shield_label: Label = $BossShieldLabel
@onready var boss_shield_bar: ProgressBar = $BossShieldBar
@onready var upcoming_party_lists: Array[Label] = [
	$Adventures/UpcomingPartyOneList,
	$Adventures/UpcomingPartyTwoList
]


func _ready() -> void:
	# The deck carries over between runs; the starting deck is only used for a new game
	RunState.ensure_deck(card_hand.starting_deck)
	room_board.initialize()
	card_hand.initialize(RunState.deck)
	end_turn_button.pressed.connect(_end_player_turn)
	room_board.cards_discarded.connect(card_hand.discard_cards)
	boss_state.changed.connect(_update_boss_bars)
	boss_state.setup(boss_max_hp, boss_attack)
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
		_end_run(true)
		return

	# The dungeon (rooms + modifiers) persists from party to party.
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

	_start_player_turn()
	_update_party_labels()
	_set_game_state(GameState.PLAYER_TURN)


func _start_player_turn() -> void:
	cards_played_this_turn = 0
	# Refill to the base hand size, then add any bonus draws on top (max 8 cards).
	card_hand.refill_hand(CardHand.BASE_HAND_SIZE)
	if pending_end_turn_draw > 0:
		draw_cards(pending_end_turn_draw)
		pending_end_turn_draw = 0


func get_plays_left() -> int:
	return maxi(cards_per_turn - cards_played_this_turn, 0)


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
		await get_tree().create_timer(RESOLUTION_STEP_DELAY).timeout

	if current_party.get_alive().is_empty():
		_advance_party()
		return

	_set_game_state(GameState.BOSS_FIGHT)
	await get_tree().create_timer(RESOLUTION_STEP_DELAY).timeout
	await boss_fight()
	_advance_party()


# The surviving adventurers reach the boss room. Each round the boss hits the
# front adventurer, then every adventurer still standing hits the boss.
# Ends when either side is wiped out.
func boss_fight() -> void:
	var round_number := 1
	while boss_state.is_alive() and not current_party.get_alive().is_empty() and round_number <= MAX_BOSS_ROUNDS:
		var lines: Array[String] = ["Boss fight - round %d" % round_number]

		var target := current_party.get_front()
		target.take_damage(boss_state.attack)
		lines.append("Boss hits %s for %d" % [target.data.hero_name, boss_state.attack])

		var party_damage := 0
		for adventurer in current_party.get_alive():
			party_damage += maxi(adventurer.data.attack, 0)
		if party_damage > 0:
			boss_state.take_damage(party_damage)
			lines.append("Party deals %d" % party_damage)

		turn_status_label.text = "\n".join(lines)
		_update_party_labels()
		await get_tree().create_timer(BOSS_ROUND_DELAY).timeout
		round_number += 1


func _advance_party() -> void:
	_award_points()
	if not boss_state.is_alive():
		_end_run(false)
		return
	var next_party_index := current_party_index + 1
	if next_party_index >= party_rosters.size():
		_end_run(true)
		return
	_start_party(next_party_index)


func _award_points() -> void:
	# TODO: points system to be decided (e.g. soul_value of the heroes killed).
	RunState.add_points(PLACEHOLDER_POINTS_PER_PARTY)


func _end_run(won: bool) -> void:
	if game_state == GameState.COMPLETE:
		return
	_set_game_state(GameState.COMPLETE)
	turn_status_label.text = "Every party fell!\nYou win" if won else "The boss was slain\nRun over"
	await get_tree().create_timer(END_OF_RUN_DELAY).timeout
	_go_to_shop()


func _go_to_shop() -> void:
	var shop_scene := load(SHOP_SCENE_PATH) as PackedScene
	if shop_scene == null:
		push_error("MainGame: Could not load the shop scene at %s." % SHOP_SCENE_PATH)
		_return_to_main_menu()
		return
	var error := get_tree().change_scene_to_packed(shop_scene)
	if error != OK:
		push_error("Could not open the shop: %s" % error_string(error))


func _return_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://scenes&scripts/menu/main_menu.tscn")
	if error != OK:
		push_error("Could not return to main menu: %s" % error_string(error))


func _set_game_state(next_state: GameState) -> void:
	game_state = next_state
	end_turn_button.disabled = game_state != GameState.PLAYER_TURN
	match game_state:
		GameState.PLAYER_TURN:
			_update_player_turn_status()
		GameState.AUTO_RESOLUTION:
			turn_status_label.text = "Party %d/%d\nResolving adventure..." % [current_party_index + 1, party_rosters.size()]
		GameState.BOSS_FIGHT:
			turn_status_label.text = "Party %d/%d\nBoss fight" % [current_party_index + 1, party_rosters.size()]
		GameState.COMPLETE:
			turn_status_label.text = "Run complete"
			card_hand.clear_selection()


func _update_player_turn_status() -> void:
	turn_status_label.text = "Party %d/%d\nPlayer turn\nPlays left: %d/%d" % [
		current_party_index + 1,
		party_rosters.size(),
		get_plays_left(),
		cards_per_turn
	]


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


func _update_boss_bars() -> void:
	boss_hp_bar.max_value = boss_state.max_hp
	boss_hp_bar.value = boss_state.hp
	boss_hp_label.text = "BOSS HP  %d/%d" % [boss_state.hp, boss_state.max_hp]

	boss_shield_bar.max_value = boss_state.max_hp
	boss_shield_bar.value = mini(boss_state.shield, boss_state.max_hp)
	boss_shield_label.text = "SHIELD  %d" % boss_state.shield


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
	if get_plays_left() <= 0:
		turn_status_label.text = "No plays left\nEnd your turn"
		return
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
	cards_played_this_turn += 1
	_update_player_turn_status()
