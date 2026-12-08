class_name AdventurerSkills
extends RefCounted

static func trigger(skill_id: StringName, context: Dictionary) -> void:
	if skill_id == &"none" or skill_id == &"":
		return
	var skills := AdventurerSkills.new()
	if skills.has_method(skill_id):
		skills.call(skill_id, context)
	else:
		push_warning("AdventurerSkills: Unknown skill '%s'" % skill_id)
# --- Specific Hero Abilities ---

# Example: Rogue disarms traps on first entry
static func disarm_first_trap(ctx: Dictionary) -> void:
	var hero = ctx.get("adventurer")
	var room = ctx.get("room")
	if not hero.has_used_ability and room.card_data.room_type == CardData.RoomType.TRAP:
		hero.has_used_ability = true
		ctx["cancel_room_damage"] = true
		var party = hero.get_parent()
		if party is AdventurerParty:
			party.notice.emit("%s disarmed the trap" % hero.data.hero_name)

# Priest: heals self after each room it survives (use as on_exit_room_skill)
static func heal_on_survive(ctx: Dictionary) -> void:
	var hero = ctx.get("adventurer")
	var heal_amount: int = ctx.get("value", 1)
	if hero.hp > 0:
		hero.heal(heal_amount)
