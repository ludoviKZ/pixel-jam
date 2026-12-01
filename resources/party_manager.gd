class_name PartyManager
extends RefCounted

static func get_alive(party: Array) -> Array:
	return party.filter(func(member): return member != null and member.hp > 0)

static func get_front(party: Array):
	var alive := get_alive(party)
	return alive[0] if not alive.is_empty() else null

static func get_last(party: Array):
	var alive := get_alive(party)
	return alive[-1] if not alive.is_empty() else null

static func get_by_index(party: Array, index: int):
	var alive := get_alive(party)
	if alive.is_empty():
		return null
	if index < 0:
		index = max(0, alive.size() + index) # -1 = last, -2 = second-to-last
	return alive[min(index, alive.size() - 1)]

static func get_first_with_class(party: Array, target_class: AdventurerData.HeroClass):
	for member in get_alive(party):
		if member.data.hero_class == target_class:
			return member
	return null
