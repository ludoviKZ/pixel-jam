extends Node2D
class_name CardHand

const CARD_VIEW_SCENE: PackedScene = preload("res://scenes&scripts/cards/card_view.tscn")
# The hand refills to BASE_HAND_SIZE at the start of each turn.
# Extra draws (e.g. Small pile of gold) can push it up to MAX_HAND_SIZE.
const BASE_HAND_SIZE: int = 6
const MAX_HAND_SIZE: int = 8
const HAND_CARD_SIZE := Vector2(220, 320)
const HAND_CARD_SCALE := Vector2(0.72, 0.72)
# Hovered card grows to almost full size so its description can be read
const HAND_HOVER_SCALE := Vector2(0.95, 0.95)
const HAND_CARD_STEP := 172.0
# Empty slot placeholders are this much bigger than a card on each side
const HAND_SLOT_MARGIN := 4.0
# Width the hand is laid out in. Uses the project's base resolution instead of the
# live viewport so the hand stays lined up with the rest of the fixed-position UI
# when the window is stretched wider (stretch aspect = expand).
const LAYOUT_WIDTH := 1280.0
# Horizontal space the hand may use when it holds more than BASE_HAND_SIZE cards
# (from the left edge to the end-turn button); cards squeeze closer together.
const HAND_AREA_LEFT := 24.0
const HAND_AREA_RIGHT := 1106.0
const HAND_CARD_TOP := 482.0

# Every run gets a new random deck built from this pool.
# The deck_*_count settings say how many cards of each type it gets.
@export var card_pool: Array[CardData] = [
	preload("res://resources/spike_pit.tres"),
	preload("res://resources/Goblin.tres"),
	preload("res://resources/Skull.tres"),
	preload("res://resources/small_pile.tres"),
	preload("res://resources/fire_mod.tres"),
	preload("res://resources/ice_mod.tres"),
	preload("res://resources/whater_mod.tres"),
	preload("res://resources/ice_weapons.tres"),
	preload("res://resources/shield.tres")
]
@export var deck_room_count: int = 10
@export var deck_modifier_count: int = 4
@export var deck_buff_count: int = 1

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
	var next_hovered_index := _card_index_at(get_global_mouse_position())
	if next_hovered_index != hovered_index:
		hovered_index = next_hovered_index
		_update_visuals()


# Builds the draw pile from `deck` (the run's deck, see RunState.deck).
# Picks random cards from card_pool: deck_room_count rooms, deck_modifier_count
# modifiers and deck_buff_count buffs. Call it several times to offer deck choices.
func build_random_deck() -> Array[CardData]:
	var deck: Array[CardData] = []
	_add_random_cards(deck, CardData.CardType.ROOM, deck_room_count)
	_add_random_cards(deck, CardData.CardType.MODIFIER, deck_modifier_count)
	_add_random_cards(deck, CardData.CardType.BUFF, deck_buff_count)
	deck.shuffle()
	return deck


func _add_random_cards(deck: Array[CardData], card_type: CardData.CardType, count: int) -> void:
	var options: Array[CardData] = []
	for card in card_pool:
		if card != null and card.card_type == card_type:
			options.append(card)
	if options.is_empty():
		return
	for _index in range(count):
		deck.append(options.pick_random())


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
	deck_count_label.text = "%d Cards" % count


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
	var index := _card_index_at(global_position)
	if index < 0:
		return false
	selected_index = -1 if selected_index == index else index
	_update_visuals()
	return true


# The enlarged hovered card covers its neighbours, so it is checked first.
func _card_index_at(global_position: Vector2) -> int:
	if hovered_index >= 0 and hovered_index < card_views.size() and _is_over_card(hovered_index, global_position):
		return hovered_index
	for index in range(card_views.size() - 1, -1, -1):
		if _is_over_card(index, global_position):
			return index
	return -1


func _is_over_card(index: int, global_position: Vector2) -> bool:
	return Rect2(Vector2.ZERO, HAND_CARD_SIZE).has_point(card_views[index].to_local(global_position))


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
	var card_size := HAND_CARD_SIZE * HAND_CARD_SCALE
	var slots_width := card_size.x + HAND_CARD_STEP * float(BASE_HAND_SIZE - 1)
	var first_slot_x := HAND_AREA_LEFT + (HAND_AREA_RIGHT - HAND_AREA_LEFT - slots_width) * 0.5
	var slot_size := card_size + Vector2.ONE * HAND_SLOT_MARGIN * 2.0

	for index in range(hand_slots.size()):
		var slot_position := Vector2(first_slot_x + HAND_CARD_STEP * float(index), HAND_CARD_TOP) - Vector2.ONE * HAND_SLOT_MARGIN
		hand_slots[index].position = slot_position
		hand_slots[index].size = slot_size
		hand_slot_labels[index].position = slot_position + Vector2(10, 10)
		hand_slot_labels[index].size = slot_size - Vector2(20, 20)
		var slot_filled := index < hand_cards.size()
		hand_slots[index].visible = not slot_filled
		hand_slot_labels[index].visible = not slot_filled

	# With more than 6 cards, spread them across the hand area instead.
	var card_count := mini(hand_cards.size(), card_views.size())
	var step := HAND_CARD_STEP
	var first_card_x := first_slot_x
	if card_count > BASE_HAND_SIZE:
		step = (HAND_AREA_RIGHT - HAND_AREA_LEFT - card_size.x) / float(card_count - 1)
		first_card_x = HAND_AREA_LEFT

	for index in range(card_count):
		var card_view := card_views[index]
		card_view.card_data = hand_cards[index]
		var is_hovered := index == hovered_index
		var is_selected := index == selected_index
		card_view.set_interaction_state(is_hovered, is_selected)

		var card_position := Vector2(first_card_x + step * float(index), HAND_CARD_TOP)
		var card_scale := HAND_CARD_SCALE
		if is_hovered:
			# Grow from the bottom centre so the card rises out of the hand
			card_scale = HAND_HOVER_SCALE
			var hover_size := HAND_CARD_SIZE * HAND_HOVER_SCALE
			card_position += Vector2((card_size.x - hover_size.x) * 0.5, card_size.y - hover_size.y - 8.0)
		elif is_selected:
			card_position.y -= 16.0
		card_view.move_to(card_position)
		card_view.scale = card_scale
		# Hovered/selected card draws above its neighbours
		card_view.z_index = 2 if is_hovered else (1 if is_selected else 0)


func _make_card_view(card_data: CardData) -> CardView:
	var card_view := CARD_VIEW_SCENE.instantiate() as CardView
	if card_view == null:
		push_error("CardHand: Could not instantiate the card view scene.")
		return null

	card_view.card_data = card_data
	return card_view
