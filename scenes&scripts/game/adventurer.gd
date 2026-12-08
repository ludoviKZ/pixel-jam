extends Node
class_name Adventurer

var data: AdventurerData
var hp: int = 0
var has_used_ability: bool = false


func setup(adventurer_data: AdventurerData) -> void:
	data = adventurer_data
	hp = data.max_hp
	has_used_ability = false


func take_damage(amount: int, damage_type: int = CardData.DamageType.FIS) -> void:
	# e.g. a living Fire Mage blocks all fire damage to the party
	var party := get_parent() as AdventurerParty
	if party != null:
		var protector := party.get_protector(damage_type)
		if protector != null:
			party.notice.emit("Blocked by %s" % protector.data.hero_name)
			return
	var applied_damage := maxi(amount, 0)
	var was_alive := is_alive()
	hp = maxi(0, hp - applied_damage)
	if was_alive and not is_alive():
		Soundlibrary.play_sfx(Soundlibrary.SFX_HERO_DIES)
	AdventurerSkills.trigger(data.on_take_damage_skill, {
		"adventurer": self,
		"value": data.skill_value,
		"damage": applied_damage,
		"damage_type": damage_type
	})


func heal(amount: int) -> void:
	hp = mini(data.max_hp, hp + maxi(amount, 0))


func is_alive() -> bool:
	return hp > 0


func get_status_text() -> String:
	return "%s  %d/%d HP" % [data.hero_name, hp, data.max_hp]
