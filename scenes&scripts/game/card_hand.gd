extends Node2D
class_name CardHand

const CARD_VIEW_SCENE: PackedScene = preload("res://scenes&scripts/cards/card_view.tscn")
# The hand refills to BASE_HAND_SIZE at the start of each turn.
# Extra draws (e.g. Small pile of gold) can push it up to MAX_HAND_SIZE.
const BASE_HAND_SIZE: int = 6
const MAX_HAND_SIZE: int = 8
const HAND_CARD_SIZE := Vector2(220, 320)
const HAND_CARD_SCALE := Vector2(0.48, 0.48)
const HAND_CARD_STEP := 135.0
# Width the hand is laid out in. Uses the project's base resolution instead of the
# live viewport so the hand stays lined up with the rest of the fixed-position UI
# when the window is stretched wider (stretch aspect = expand).
const LAYOUT_WIDTH := 1280.0
# Horizontal space the hand may use when it holds more than BASE_HAND_SIZE cards
# (between the deck panel and the end-turn button); cards squeeze closer together.
const HAND_AREA_LEFT := 230.0
const HAND_AREA_RIGHT := 1070.0
const HAND_CARD_TOP := 520.0

@export var starting_deck: Array[CardData] = [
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

var draw_pile: Array[CardData] = []
var discard_pile: Array[CardData] = []
var hand_cards: Array[CardData] = []
var card_views: Array[CardView] = []
var selected_index: int = -1
var hovered_index: int = -1

@onready var deck_count_label: Label = $DeckCount
@onready var hand_slots: Array[ColorRect] = [
	$HandSlot1,
	$HandSlot2,
	$HandSlot3,
	$HandSlot4,
	$HandSlot5,
	$HandSlot6
]
@onready var hand_slot_labels: Array[Label] = [
	$HandSlot1Label,
	$HandSlot2Label,
	$HandSlot3Label,
	$HandSlot4Label,
	$HandSlot5Label,
	$HandSlot6Label
]


func _process(_delta: float) -> void:
	var mouse_position := get_global_mouse_position()
	var next_hovered_index := -1
	for index in range(card_views.size() - 1, -1, -1):
		if Rect2(Vector2.ZERO, HAND_CARD_SIZE).has_point(card_views[index].to_local(mouse_position)):
			next_hovered_index = index
			break

	if next_hovered_index != hovered_index:
		hovered_index = next_hovered_index
		_update_visuals()


# Builds the draw pile from `deck` (the run's deck, see RunState.deck).
func initialize(deck: Array[CardData]) -> void:
	draw_pile.clear()
	discard_pile.clear()
	for card in deck:
		if card == null:
			push_warning("CardHand: Ignoring an empty card in the deck.")
			continue
		draw_pile.append(card)
	draw_pile.shuffle()
	hand_cards.clear()
	selected_index = -1
	hovered_index = -1
	draw_cards(BASE_HAND_SIZE)


func set_hand_cards(cards: Array[CardData]) -> void:
	if cards.size() > MAX_HAND_SIZE:
		push_warning("CardHand: The hand display supports up to %d cards." % MAX_HAND_SIZE)

	hand_cards.clear()
	for index in range(mini(cards.size(), MAX_HAND_SIZE)):
		hand_cards.append(cards[index])
	selected_index = -1
	hovered_index = -1
	_refresh_cards()


# Draws until the hand holds target_size cards (never discards).
func refill_hand(target_size: int = BASE_HAND_SIZE) -> void:
	draw_cards(maxi(target_size - hand_cards.size(), 0))


# Draws up to `amount` cards, never exceeding MAX_HAND_SIZE.
func draw_cards(amount: int) -> void:
	if amount < 0:
		push_warning("CardHand: Cannot draw a negative number of cards.")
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
	_refresh_cards()


func set_deck_count(count: int) -> void:
	if count < 0:
		push_warning("CardHand: Deck count cannot be negative.")
		return
	deck_count_label.text = "%d cards" % count


func discard_card(card: CardData) -> void:
	if card != null:
		discard_pile.append(card)


func discard_cards(cards: Array[CardData]) -> void:
	for card in cards:
		discard_card(card)


func get_hand_size() -> int:
	return hand_cards.size()


func clear_selection() -> void:
	selected_index = -1
	hovered_index = -1
	_update_visuals()


func get_selected_card() -> CardData:
	if selected_index < 0 or selected_index >= hand_cards.size():
		return null
	return hand_cards[selected_index]


func consume_selected_card() -> CardData:
	var card := get_selected_card()
	if card == null:
		return null
	hand_cards.remove_at(selected_index)
	selected_index = -1
	hovered_index = -1
	_refresh_cards()
	return card


func select_card_at(global_position: Vector2) -> bool:
	for index in range(card_views.size() - 1, -1, -1):
		if Rect2(Vector2.ZERO, HAND_CARD_SIZE).has_point(card_views[index].to_local(global_position)):
			selected_index = -1 if selected_index == index else index
			_update_visuals()
			return true
	return false


func _refresh_cards() -> void:
	if not is_node_ready():
		return

	while card_views.size() > hand_cards.size():
		var removed_view: CardView = card_views.pop_back()
		removed_view.queue_free()

	while card_views.size() < hand_cards.size():
		var card_view := _make_card_view(hand_cards[card_views.size()])
		if card_view == null:
			return
		add_child(card_view)
		card_views.append(card_view)

	_update_visuals()


func _update_visuals() -> void:
	if not is_node_ready():
		return

	# The 6 placeholder slots sit at fixed positions; cards fill them from the left.
	var card_width := HAND_CARD_SIZE.x * HAND_CARD_SCALE.x
	var slots_width := card_width + HAND_CARD_STEP * float(BASE_HAND_SIZE - 1)
	var first_slot_x := (LAYOUT_WIDTH - slots_width) * 0.5

	for index in range(hand_slots.size()):
		var slot_position := Vector2(first_slot_x + HAND_CARD_STEP * float(index) - 12, 510)
		hand_slots[index].position = slot_position
		hand_slot_labels[index].position = slot_position + Vector2(10, 10)
		var slot_filled := index < hand_cards.size()
		hand_slots[index].visible = not slot_filled
		hand_slot_labels[index].visible = not slot_filled

	# With more than 6 cards, spread them across the hand area instead.
	var card_count := mini(hand_cards.size(), card_views.size())
	var step := HAND_CARD_STEP
	var first_card_x := first_slot_x
	if card_count > BASE_HAND_SIZE:
		step = (HAND_AREA_RIGHT - HAND_AREA_LEFT - card_width) / float(card_count - 1)
		first_card_x = HAND_AREA_LEFT

	for index in range(card_count):
		var card_view := card_views[index]
		card_view.card_data = hand_cards[index]
		var is_hovered := index == hovered_index
		var is_selected := index == selected_index
		card_view.set_interaction_state(is_hovered, is_selected)
		var card_x := first_card_x + step * float(index)
		var offset_y := -16.0 if is_selected else (-10.0 if is_hovered else 0.0)
		card_view.move_to(Vector2(card_x, HAND_CARD_TOP + offset_y))
		card_view.scale = HAND_CARD_SCALE * (1.05 if is_hovered else 1.0)
		# Hovered/selected card draws above its neighbours when cards overlap
		card_view.z_index = 1 if (is_hovered or is_selected) else 0


func _make_card_view(card_data: CardData) -> CardView:
	var card_view := CARD_VIEW_SCENE.instantiate() as CardView
	if card_view == null:
		push_error("CardHand: Could not instantiate the card view scene.")
		return null

	card_view.card_data = card_data
	return card_view
