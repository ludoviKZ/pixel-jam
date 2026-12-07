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

# Shared helpers: every room that deals damage goes through these, so modifiers
# (bonus_damage / override_damage_type on the RoomState) always apply the same way.
static func _room_damage(card: CardData, room) -> int:
	var damage: int = card.damage
	if room != null:
		damage += int(room.get("bonus_damage"))
	return damage

static func _room_damage_type(ctx: Dictionary) -> int:
	var dmg_type: int = ctx.get("damage_type", CardData.DamageType.FIS)
	var room = ctx.get("room")
	if room != null:
		var override_damage_type: int = int(room.get("override_damage_type"))
		if override_damage_type >= 0:
			dmg_type = override_damage_type
	return dmg_type

static func _get_targets(party, target_position: int) -> Array:
	if party == null:
		return []
	match target_position:
		CardData.TargetPosition.LAST:
			var last = party.get_last()
			return [last] if last != null else []
		CardData.TargetPosition.ALL:
			return party.get_alive()
		_:
			var front = party.get_front()
			return [front] if front != null else []

# Generic room: deals card.damage (+ modifiers) to the card's base_target.
# Use this as effect_id for simple rooms that need no special rule.
static func room_deal_typed_damage(ctx: Dictionary) -> void:
	var card: CardData = ctx.get("card")
	if card == null:
		return
	var damage := _room_damage(card, ctx.get("room"))
	var dmg_type := _room_damage_type(ctx)
	for target in _get_targets(ctx.get("party"), card.base_target):
		target.take_damage(damage, dmg_type)

func spike_trap(ctx: Dictionary) -> void:
	var party = ctx.get("party")
	var front = party.get_front() if party != null else null
	var card: CardData = ctx.get("card")
	var bonus: int = ctx.get("value", 2)
	if front == null or card == null:
		return
	var damage := _room_damage(card, ctx.get("room"))
	if front.data.hero_class == AdventurerData.HeroClass.KNIGHT:
		damage += bonus
	front.take_damage(damage, _room_damage_type(ctx))

# Hits the front hero, but if the last hero is of `hero_class` it hits that one
# instead for +value damage (Goblin targets priests, Skull targets mages).
static func _hit_last_if_class(ctx: Dictionary, hero_class: AdventurerData.HeroClass) -> void:
	var party = ctx.get("party")
	var card: CardData = ctx.get("card")
	var bonus: int = ctx.get("value", 2)
	if party == null or card == null:
		return
	var target = party.get_front()
	var last = party.get_last()
	var damage := _room_damage(card, ctx.get("room"))
	if last and last.data.hero_class == hero_class:
		target = last
		damage += bonus
		ctx["target_mode"] = CardData.TargetPosition.LAST
	if target == null:
		return
	target.take_damage(damage, _room_damage_type(ctx))

func goblin(ctx: Dictionary) -> void:
	_hit_last_if_class(ctx, AdventurerData.HeroClass.PRIEST)

func skull(ctx: Dictionary) -> void:
	_hit_last_if_class(ctx, AdventurerData.HeroClass.MAGE)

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

# Generic elemental modifier: +value damage and the room deals the modifier
# card's own damage_type (e.g. Ice weapons). fire_mod is a hard-coded version of this.
static func mod_typed_damage(ctx: Dictionary) -> void:
	var target_room = ctx.get("target_room")
	var card: CardData = ctx.get("card")
	if target_room and card:
		target_room.bonus_damage += ctx.get("value", 1)
		target_room.override_damage_type = card.damage_type
		target_room.applied_modifiers.append(card)

# Ice / water versions of fire_mod: +value damage and the trap deals the card's element
static func ice_mod(ctx: Dictionary) -> void:
	mod_typed_damage(ctx)

static func whater_mod(ctx: Dictionary) -> void:
	mod_typed_damage(ctx)
