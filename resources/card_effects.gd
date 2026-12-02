class_name CardEffects
extends RefCounted

# --- Validation & Routing ---

static func can_apply(card: CardData, context: Dictionary) -> bool:
	if card == null:
		return false

	match card.card_type:
		CardData.CardType.ROOM:
			return context.get("dungeon") != null

		CardData.CardType.BUFF:
			return context.get("boss") != null

		CardData.CardType.MODIFIER:
			var target_room = context.get("target_room")
			if target_room == null or target_room.card_data == null:
				return false
			return target_room.card_data.room_type == card.modifier_target_room_type

	return false


static func execute(card: CardData, context: Dictionary) -> bool:
	if card == null or card.effect_id == &"none" or card.effect_id == &"":
		return false

	if not can_apply(card, context):
		push_warning("CardEffects: Cannot apply '%s' in current context." % card.card_name)
		return false
	context["card"] = card
	context["value"] = card.effect_value
	context["damage_type"] = card.damage_type

	var effects := CardEffects.new()
	if effects.has_method(card.effect_id):
		effects.call(card.effect_id, context)
		return true

	push_warning("CardEffects: Unknown effect_id '%s'" % card.effect_id)
	return false


# 1. BUFF EFFECTS 

static func boss_gain_shield(ctx: Dictionary) -> void:
	var boss = ctx.get("boss")
	var amount: int = ctx.get("value", 2)
	if boss:
		boss.add_shield(amount)

static func boss_heal_hp(ctx: Dictionary) -> void:
	var boss = ctx.get("boss")
	var amount: int = ctx.get("value", 3)
	if boss:
		boss.heal(amount)


# 2. ROOM EFFECTS 

static func room_deal_typed_damage(ctx: Dictionary) -> void:
	var adventurer = ctx.get("adventurer")
	var card: CardData = ctx.get("card")
	if adventurer and card:
		adventurer.take_damage(card.damage, card.damage_type)

func spike_trap(ctx: Dictionary) -> void:
	var party = ctx.get("party")
	var front = party.get_front() if party != null else null
	var card: CardData = ctx.get("card")
	var room = ctx.get("room")
	var bonus: int = ctx.get("value", 2)
	var dmg_type: int = ctx.get("damage_type", CardData.DamageType.FIS)

	if front == null or card == null:
		return
	var room_bonus_damage: int = 0
	if room != null:
		room_bonus_damage = int(room.get("bonus_damage"))
	var damage: int = card.damage + room_bonus_damage
	if front.data.hero_class == AdventurerData.HeroClass.KNIGHT:
		damage += bonus
	if room != null:
		var override_damage_type: int = int(room.get("override_damage_type"))
		if override_damage_type >= 0:
			dmg_type = override_damage_type
	front.take_damage(damage, dmg_type)

func goblin(ctx: Dictionary) -> void:
	var party = ctx.get("party")
	var front = party.get_front() if party != null else null
	var last = party.get_last() if party != null else null
	var card: CardData = ctx.get("card")
	var room = ctx.get("room")
	var bonus: int = ctx.get("value", 2)
	var dmg_type: int = ctx.get("damage_type", CardData.DamageType.FIS)
	if card == null:
		return

	var target = front
	var room_bonus_damage: int = 0
	if room != null:
		room_bonus_damage = int(room.get("bonus_damage"))
	var damage: int = card.damage + room_bonus_damage
	if last and last.data.hero_class == AdventurerData.HeroClass.PRIEST:
		target = last
		damage += bonus
		ctx["target_mode"] = CardData.TargetPosition.LAST
	if target == null:
		return
	if room != null:
		var override_damage_type: int = int(room.get("override_damage_type"))
		if override_damage_type >= 0:
			dmg_type = override_damage_type
	target.take_damage(damage, dmg_type)

func draw_eot(ctx: Dictionary) -> void:
	var dungeon = ctx.get("dungeon")
	if dungeon:
		dungeon.queue_end_turn_draw(ctx.get("value", 0))
		
# 3. MODIFIER EFFECTS 

static func mod_add_room_damage(ctx: Dictionary) -> void:
	var target_room = ctx.get("target_room")
	var bonus_dmg: int = ctx.get("value", 1)
	if target_room:
		target_room.bonus_damage += bonus_dmg
		target_room.applied_modifiers.append(ctx.get("card"))
		
func fire_mod(ctx: Dictionary) -> void:
	var target_room = ctx.get("target_room")
	var bonus_dmg: int = ctx.get("value", 1)
	if target_room:
		target_room.bonus_damage += bonus_dmg
		target_room.override_damage_type = CardData.DamageType.FIRE
		target_room.applied_modifiers.append(ctx.get("card"))

static func mod_override_damage_type(ctx: Dictionary) -> void:
	var target_room = ctx.get("target_room")
	var new_type: int = ctx.get("damage_type", CardData.DamageType.FIRE)
	if target_room:
		target_room.override_damage_type = new_type
		target_room.applied_modifiers.append(ctx.get("card"))
		
