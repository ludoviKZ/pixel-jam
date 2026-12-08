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
# Which cell of the sheet to use, counted left to right, top to bottom from 0
@export var frame: int = 0

@export var max_hp: int = 4
# Damage this hero deals to the boss each round of the boss fight
@export var attack: int = 3
@export var soul_value: int = 1
@export_multiline var ability_description: String = ""
# While this hero is alive, the whole party takes no damage of this type
@export_enum("None:-1", "Physical:0", "Ice:1", "Fire:2", "Water:3", "Dark:4") var protects_party_from: int = -1

@export var on_enter_room_skill: StringName = &"none"
@export var on_take_damage_skill: StringName = &"none"
# Triggers after the party finishes a room (only heroes still alive)
@export var on_exit_room_skill: StringName = &"none"
@export var skill_value: int = 0


# This hero's frame of the sprite sheet (null if no sheet is set)
func get_portrait() -> Texture2D:
	if sprite_sheet == null:
		return null
	var columns := maxi(hframes, 1)
	var rows := maxi(vframes, 1)
	if columns == 1 and rows == 1:
		return sprite_sheet
	var frame_size := sprite_sheet.get_size() / Vector2(columns, rows)
	var cell := Vector2(frame % columns, floori(float(frame) / columns))
	var atlas := AtlasTexture.new()
	atlas.atlas = sprite_sheet
	atlas.region = Rect2(cell * frame_size, frame_size)
	return atlas
