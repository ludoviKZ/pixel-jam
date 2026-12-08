extends Node
## Autoload "RunState": the deck for the current run, kept outside the game scene
## (e.g. for a future deck-choice screen before the game starts).

signal deck_changed

var deck: Array[CardData] = []


func reset() -> void:
	deck.clear()
	deck_changed.emit()


func set_deck(cards: Array[CardData]) -> void:
	deck.clear()
	for card in cards:
		if card != null:
			deck.append(card)
	deck_changed.emit()
