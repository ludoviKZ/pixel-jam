extends Control
class_name BossShop
## Boss shop, opened as its own scene after every run.
## Spend points to buy cards. The deck is capped at RunState.MAX_DECK_SIZE: when it
## is full, the player picks a deck card to remove and the bought card replaces it.
## Running this scene on its own (F6) sets up a test deck and points.

const MAIN_GAME_SCENE_PATH: String = "res://scenes&scripts/game/main_game.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes&scripts/menu/main_menu.tscn"
const CARD_VIEW_SCENE: PackedScene = preload("res://scenes&scripts/cards/card_view.tscn")
const CARD_SIZE := Vector2(220, 320)
const OFFER_CARD_SCALE := 0.7
const DECK_CARD_SCALE := 0.35
const SOLD_TINT := Color(0.45, 0.45, 0.5, 1)
const SWAP_TARGET_TINT := Color(1.0, 0.85, 0.85, 1)
const TEST_POINTS := 20

@export var card_pool: Array[CardData] = [
	preload("res://resources/spike_pit.tres"),
	preload("res://resources/Goblin.tres"),
	preload("res://resources/small_pile.tres"),
	preload("res://resources/fire_mod.tres"),
	preload("res://resources/ice_weapons.tres"),
	preload("res://resources/shield.tres"),
	preload("res://resources/Skull.tres"),
	preload("res://resources/ice_mod.tres"),
	preload("res://resources/whater_mod.tres")
]
@export var offer_count: int = 3

@onready var points_label: Label = %PointsLabel
@onready var offers_row: HBoxContainer = %OffersRow
@onready var status_label: Label = %StatusLabel
@onready var deck_title: Label = %DeckTitle
@onready var deck_grid: GridContainer = %DeckGrid
@onready var cancel_swap_button: Button = %CancelSwapButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var next_run_button: Button = %NextRunButton

var offers: Array[CardData] = []
var sold: Array[bool] = []
# Offer waiting for the player to choose which deck card to remove (-1 = none)
var swap_offer_index: int = -1
var message: String = ""


func _ready() -> void:
	cancel_swap_button.pressed.connect(_cancel_swap)
	main_menu_button.pressed.connect(_change_scene.bind(MAIN_MENU_SCENE_PATH))
	next_run_button.pressed.connect(_change_scene.bind(MAIN_GAME_SCENE_PATH))
	if RunState.deck.is_empty():
		_setup_test_deck()
	Soundlibrary.play_music(Soundlibrary.MUSIC_CARD_PHASE)
	# The status line starts with whatever text the StatusLabel has in the scene
	message = status_label.text
	_roll_offers()
	_refresh()


func _roll_offers() -> void:
	offers.clear()
	sold.clear()
	if card_pool.is_empty():
		push_warning("BossShop: card_pool is empty, nothing to sell.")
		return
	for _index in range(offer_count):
		var card: CardData = card_pool.pick_random()
		if card != null:
			offers.append(card)
			sold.append(false)


func _on_buy_pressed(offer_index: int) -> void:
	if swap_offer_index >= 0 or offer_index < 0 or offer_index >= offers.size() or sold[offer_index]:
		return
	var card := offers[offer_index]
	if not RunState.can_afford(card.cost):
		message = "Not enough cash for %s." % card.card_name
		_refresh()
		return
	if RunState.is_deck_full():
		swap_offer_index = offer_index
		_refresh()
		return
	_complete_purchase(offer_index, -1)


func _on_deck_card_input(event: InputEvent, deck_index: int) -> void:
	if swap_offer_index < 0:
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	_complete_purchase(swap_offer_index, deck_index)


func _complete_purchase(offer_index: int, remove_index: int) -> void:
	var card := offers[offer_index]
	if not RunState.spend_points(card.cost):
		return
	var removed_card: CardData = null
	if remove_index >= 0:
		removed_card = RunState.remove_card_at(remove_index)
	if not RunState.add_card(card):
		push_error("BossShop: Could not add %s to the deck." % card.card_name)

	sold[offer_index] = true
	swap_offer_index = -1
	if removed_card != null:
		message = "Bought %s, removed %s." % [card.card_name, removed_card.card_name]
	else:
		message = "Bought %s." % card.card_name
	_refresh()


func _cancel_swap() -> void:
	swap_offer_index = -1
	_refresh()


func _change_scene(path: String) -> void:
	if swap_offer_index >= 0:
		return
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("BossShop: Could not load %s." % path)
		return
	var error := get_tree().change_scene_to_packed(scene)
	if error != OK:
		push_error("BossShop: Could not change scene: %s" % error_string(error))


func _refresh() -> void:
	var in_swap := swap_offer_index >= 0
	points_label.text = "Cash: %d" % RunState.points
	deck_title.text = "Your Deck  %d/%d" % [RunState.deck.size(), RunState.MAX_DECK_SIZE]
	if in_swap:
		status_label.text = "Deck full: click a card in your deck to swap it for %s." % offers[swap_offer_index].card_name
	else:
		status_label.text = message
	cancel_swap_button.visible = in_swap
	main_menu_button.disabled = in_swap
	next_run_button.disabled = in_swap
	_build_offers(in_swap)
	_build_deck(in_swap)


func _build_offers(in_swap: bool) -> void:
	_clear_children(offers_row)
	for index in range(offers.size()):
		var card := offers[index]
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 6)

		var card_slot := _make_card_slot(card, OFFER_CARD_SCALE)
		if sold[index]:
			card_slot.modulate = SOLD_TINT
		column.add_child(card_slot)

		var price_label := Label.new()
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price_label.text = "Sold" if sold[index] else "%d Cash" % card.cost
		column.add_child(price_label)

		var buy_button := Button.new()
		buy_button.text = "Swapping..." if index == swap_offer_index else "Buy"
		buy_button.disabled = sold[index] or in_swap or not RunState.can_afford(card.cost)
		buy_button.pressed.connect(_on_buy_pressed.bind(index))
		column.add_child(buy_button)

		offers_row.add_child(column)


func _build_deck(in_swap: bool) -> void:
	_clear_children(deck_grid)
	for index in range(RunState.deck.size()):
		var card: CardData = RunState.deck[index]
		var card_slot := _make_card_slot(card, DECK_CARD_SCALE)
		if in_swap:
			card_slot.modulate = SWAP_TARGET_TINT
			card_slot.tooltip_text = "Click to remove this card"
			card_slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card_slot.gui_input.connect(_on_deck_card_input.bind(index))
		deck_grid.add_child(card_slot)


# Card views are Node2D, so each one sits inside a Control sized to the scaled card.
func _make_card_slot(card: CardData, card_scale: float) -> Control:
	var card_slot := Control.new()
	card_slot.custom_minimum_size = CARD_SIZE * card_scale
	card_slot.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_view := CARD_VIEW_SCENE.instantiate() as CardView
	card_view.card_data = card
	card_view.scale = Vector2.ONE * card_scale
	card_slot.add_child(card_view)
	card_slot.mouse_entered.connect(card_view.set_interaction_state.bind(true, false))
	card_slot.mouse_exited.connect(card_view.set_interaction_state.bind(false, false))
	return card_slot


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


# Running shop.tscn directly: fill the deck from the card pool and give some points.
func _setup_test_deck() -> void:
	var test_deck: Array[CardData] = []
	while not card_pool.is_empty() and test_deck.size() < RunState.MAX_DECK_SIZE:
		test_deck.append(card_pool[test_deck.size() % card_pool.size()])
	RunState.set_deck(test_deck)
	RunState.add_points(TEST_POINTS)
