class_name AdventurerData
extends Resource

enum HeroClass { KNIGHT, ROGUE, MAGE, PRIEST }

@export var id: StringName = &"base_hero"
@export var hero_name: String = "Novice"
@export var hero_class: HeroClass = HeroClass.KNIGHT

# Visual reference: drag your hero's sprite sheet PNG (or SpriteFrames) here
@export var sprite_sheet: Texture2D
@export var hframes: int = 4
@export var vframes: int = 1

@export var max_hp: int = 4
# Damage this hero deals to the boss each round of the boss fight
@export var attack: int = 1
@export var soul_value: int = 1
@export_multiline var ability_description: String = ""

@export var on_enter_room_skill: StringName = &"none"
@export var on_take_damage_skill: StringName = &"none"
# Triggers after the party finishes a room (only heroes still alive)
@export var on_exit_room_skill: StringName = &"none"
@export var skill_value: int = 0
