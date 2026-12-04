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
	var applied_damage := maxi(amount, 0)
	hp = maxi(0, hp - applied_damage)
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
