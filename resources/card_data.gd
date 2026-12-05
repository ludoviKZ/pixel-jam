class_name CardData
extends Resource

enum CardType { BUFF, ROOM, MODIFIER }
enum RoomType { TRAP, ENEMIES, TREASURE }
enum DamageType { FIS, ICE, FIRE, WATER, DARK }
enum TargetPosition { FRONT, LAST, ALL }

@export var id: StringName = &"base_card"
@export var card_name: String = "Empty Room"
@export var icon: Texture2D
@export var card_type: CardType = CardType.ROOM
@export var room_type: RoomType = RoomType.TRAP
@export var damage_type: DamageType = DamageType.FIS
@export var base_target: TargetPosition = TargetPosition.FRONT
@export var damage: int = 1
## Price in the boss shop
@export var cost: int = 3

# For MODIFIER cards: which room_type this modifier is allowed to attach to
@export var modifier_target_room_type: RoomType = RoomType.TRAP

@export_multiline var description: String = "Deals 1 damage to entering heroes."

# Links to the function name inside CardEffects
@export var effect_id: StringName = &"none"
@export var effect_value: int = 0
