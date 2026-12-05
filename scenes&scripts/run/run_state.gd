extends Node
signal points_changed(points: int)
signal deck_changed

const MAX_DECK_SIZE: int = 10

var deck: Array[CardData] = []
var points: int = 0


func reset() -> void:
	deck.clear()
	points = 0
	deck_changed.emit()
	points_changed.emit(points)


func set_deck(cards: Array[CardData]) -> void:
	deck.clear()
	for card in cards:
		if card != null:
			deck.append(card)
	if deck.size() > MAX_DECK_SIZE:
		push_warning("RunState: The deck has %d cards, more than MAX_DECK_SIZE (%d)." % [deck.size(), MAX_DECK_SIZE])
	deck_changed.emit()


func ensure_deck(starting_deck: Array[CardData]) -> void:
	if deck.is_empty():
		set_deck(starting_deck)


func add_points(amount: int) -> void:
	points += maxi(amount, 0)
	points_changed.emit(points)


func can_afford(cost: int) -> bool:
	return points >= cost


func spend_points(cost: int) -> bool:
	if cost < 0 or not can_afford(cost):
		return false
	points -= cost
	points_changed.emit(points)
	return true


func is_deck_full() -> bool:
	return deck.size() >= MAX_DECK_SIZE


func add_card(card: CardData) -> bool:
	if card == null or is_deck_full():
		return false
	deck.append(card)
	deck_changed.emit()
	return true


func remove_card_at(index: int) -> CardData:
	if index < 0 or index >= deck.size():
		return null
	var card: CardData = deck[index]
	deck.remove_at(index)
	deck_changed.emit()
	return card
