extends Node
class_name AdventurerParty

# Short event text for the game to show (e.g. "Blocked by Fire Mage")
signal notice(text: String)

var party_data: PartyData
var adventurers: Array[Adventurer] = []


func setup(data: PartyData) -> void:
	if data == null:
		push_error("AdventurerParty: Cannot set up a party from empty data.")
		return

	party_data = data
	for adventurer in adventurers:
		remove_child(adventurer)
		adventurer.queue_free()
	adventurers.clear()

	for adventurer_data in party_data.members:
		if adventurer_data == null:
			push_warning("AdventurerParty: Ignoring an empty adventurer in %s." % party_data.party_name)
			continue
		var adventurer := Adventurer.new()
		adventurer.name = String(adventurer_data.id)
		adventurer.setup(adventurer_data)
		add_child(adventurer)
		adventurers.append(adventurer)


func get_party_name() -> String:
	return party_data.party_name if party_data != null else "Unknown Party"


func get_alive() -> Array[Adventurer]:
	var alive: Array[Adventurer] = []
	for adventurer in adventurers:
		if adventurer.is_alive():
			alive.append(adventurer)
	return alive


func get_front() -> Adventurer:
	var alive := get_alive()
	return alive[0] if not alive.is_empty() else null


func get_last() -> Adventurer:
	var alive := get_alive()
	return alive[-1] if not alive.is_empty() else null


func get_by_index(index: int) -> Adventurer:
	var alive := get_alive()
	if alive.is_empty():
		return null
	if index < 0:
		index = maxi(0, alive.size() + index)
	return alive[mini(index, alive.size() - 1)]


func get_first_with_class(target_class: AdventurerData.HeroClass) -> Adventurer:
	for adventurer in get_alive():
		if adventurer.data.hero_class == target_class:
			return adventurer
	return null


# True if a living member protects the party from this damage type
func is_protected_from(damage_type: int) -> bool:
	return get_protector(damage_type) != null


# The living member that blocks this damage type for the party, if any
func get_protector(damage_type: int) -> Adventurer:
	for adventurer in get_alive():
		if adventurer.data.protects_party_from == damage_type:
			return adventurer
	return null


func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	for adventurer in adventurers:
		lines.append(adventurer.get_status_text())
	return lines


func resolve_room(room, dungeon: Node) -> bool:
	var room_cancelled := false
	for adventurer in get_alive():
		var skill_context := _make_skill_context(adventurer, room)
		AdventurerSkills.trigger(adventurer.data.on_enter_room_skill, skill_context)
		if skill_context.get("cancel_room_damage", false):
			room_cancelled = true
			break

	var resolved := false
	if not room_cancelled:
		var room_context := {
			"dungeon": dungeon,
			"party": self,
			"room": room
		}
		resolved = CardEffects.execute(room.get("card_data"), room_context)

	for adventurer in get_alive():
		AdventurerSkills.trigger(adventurer.data.on_exit_room_skill, _make_skill_context(adventurer, room))
	return resolved


func _make_skill_context(adventurer: Adventurer, room) -> Dictionary:
	return {
		"adventurer": adventurer,
		"party": self,
		"room": room,
		"value": adventurer.data.skill_value
	}
