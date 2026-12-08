extends Node2D
class_name MainGame

enum GameState { PLAYER_TURN, AUTO_RESOLUTION, BOSS_FIGHT, COMPLETE }

class BossState extends RefCounted:
	signal changed

	var max_hp: int = 25
	var hp: int = 25
	var shield: int = 0
	var attack: int = 3

	func setup(new_max_hp: int, new_attack: int) -> void:
		max_hp = maxi(new_max_hp, 1)
		hp = max_hp
		shield = 0
		attack = maxi(new_attack, 0)
		changed.emit()

	# Shield absorbs damage first, the rest goes to HP.
	func take_damage(amount: int) -> void:
		var remaining := maxi(amount, 0)
		var absorbed := mini(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
		hp = maxi(0, hp - remaining)
		changed.emit()

	func is_alive() -> bool:
		return hp > 0

	func add_shield(amount: int) -> void:
		shield += maxi(amount, 0)
		changed.emit()

	func heal(amount: int) -> void:
		hp = mini(max_hp, hp + maxi(amount, 0))
		changed.emit()


const ADVENTURER_PARTY_SCENE: PackedScene = preload("res://scenes&scripts/game/adventurer_party.tscn")
const TUTORIAL_SCENE: PackedScene = preload("res://scenes&scripts/tutorial/tutorial.tscn")
const CURRENT_PORTRAIT_SIZE: float = 64.0
const UPCOMING_PORTRAIT_SIZE: float = 32.0
const DEAD_TINT := Color(0.35, 0.3, 0.4, 0.6)
const PARTY_MARKER_STEP: float = 20.0
const PARTY_MARKER_MOVE_TIME: float = 0.4
const BOSS_ROOM_INDEX: int = 4
const FLOATING_MESSAGE_TIME: float = 1.6
const PARTY_NOTICE_COLOR := Color(1.0, 0.9, 0.55, 1)
const HAND_NOTICE_COLOR := Color(1.0, 0.62, 0.45, 1)
# Hand messages appear centred just above the hand
const HAND_NOTICE_POSITION := Vector2(565, 474)
const DECK_NOTICE_POSITION := Vector2(565, 444)
const HERO_POPUP_WIDTH: float = 240.0
const RESOLUTION_STEP_DELAY: float = 1.5
const BOSS_ROUND_DELAY: float = 1.0
const END_OF_RUN_DELAY: float = 2.5
# Safety cap so a fight where nobody can deal damage can't loop forever
const MAX_BOSS_ROUNDS: int = 30

@export var boss_max_hp: int = 25
@export var boss_attack: int = 3
## How many cards the player may play each turn (rooms, modifiers and buffs all count)
@export var cards_per_turn: int = 4

@export var party_rosters: Array[PartyData] = [
	preload("res://resources/party_one.tres"),
	preload("res://resources/party_two.tres"),
	preload("res://resources/party_three.tres")
]

@onready var card_hand: CardHand = $DeckAndHand
@onready var room_board: RoomBoard = $Rooms
var current_party: AdventurerParty
var boss_state := BossState.new()
var game_state: GameState = GameState.PLAYER_TURN
var current_party_index: int = -1
# Bonus cards earned during the adventure (e.g. Small pile of gold). They are drawn
# on top of the normal refill at the start of the next turn, up to an 8-card hand.
var pending_end_turn_draw: int = 0
var cards_played_this_turn: int = 0
var tutorial: Control
# Party messages arriving close together are stacked instead of overlapping
var _last_party_notice_time: float = -10.0
var _party_notice_stack: int = 0
var hero_popup: PanelContainer
var hero_popup_title: Label
var hero_popup_body: Label

@onready var turn_status_label: Label = $TurnStatus
@onready var end_turn_button: Button = $EndTurnButton
@onready var tutorial_button: Button = $TutorialButton
@onready var party_marker: Node2D = $PartyMarker
@onready var enemy_party_list: Label = $Adventures/EnemyPartyList
@onready var enemy_party_members: VBoxContainer = $Adventures/EnemyPartyMembers
@onready var boss_hp_label: Label = $BossHPLabel
@onready var boss_hp_bar: ProgressBar = $BossHPBar
@onready var boss_shield_label: Label = $BossShieldLabel
@onready var boss_shield_bar: ProgressBar = $BossShieldBar
@onready var upcoming_party_lists: Array[Label] = [
	$Adventures/UpcomingPartyOneList,
	$Adventures/UpcomingPartyTwoList
]
@onready var upcoming_party_members: Array[HBoxContainer] = [
	$Adventures/UpcomingPartyOneMembers,
	$Adventures/UpcomingPartyTwoMembers
]


func _ready() -> void:
	# The deck carries over between runs; the starting deck is only used for a new game
	# A new random deck every run
	RunState.set_deck(card_hand.build_random_deck())
	room_board.initialize()
	card_hand.initialize(RunState.deck)
	end_turn_button.pressed.connect(_end_player_turn)
	tutorial_button.pressed.connect(_open_tutorial)
	room_board.cards_discarded.connect(card_hand.discard_cards)
	boss_state.changed.connect(_update_boss_bars)
	boss_state.setup(boss_max_hp, boss_attack)
	_build_hero_popup()
	_start_party(0)


func _input(event: InputEvent) -> void:
	# Clicks on the tutorial must not play cards underneath it
	if is_instance_valid(tutorial):
		return
	if game_state != GameState.PLAYER_TURN:
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return

	var mouse_position := get_global_mouse_position()
	var room_index := room_board.get_room_index(mouse_position)
	if card_hand.get_selected_card() != null and room_index >= 0:
		_play_selected_card(room_index)
		return
	card_hand.select_card_at(mouse_position)


func _start_party(party_index: int) -> void:
	if party_index < 0 or party_index >= party_rosters.size():
		_end_run(true)
		return

	# The dungeon (rooms + modifiers) persists from party to party.
	current_party_index = party_index
	if party_rosters[party_index] == null:
		push_error("MainGame: Party %d has no party data." % (party_index + 1))
		_advance_party()
		return

	if is_instance_valid(current_party):
		remove_child(current_party)
		current_party.queue_free()
	current_party = ADVENTURER_PARTY_SCENE.instantiate() as AdventurerParty
	if current_party == null:
		push_error("MainGame: Could not instantiate the adventurer party scene.")
		return
	current_party.name = "CurrentAdventurerParty"
	add_child(current_party)
	current_party.setup(party_rosters[party_index])
	current_party.notice.connect(_on_party_notice)
	if current_party.adventurers.is_empty():
		push_error("MainGame: %s has no adventurers." % party_rosters[party_index].party_name)
		_advance_party()
		return

	party_marker.visible = false
	_start_player_turn()
	_update_party_labels()
	_set_game_state(GameState.PLAYER_TURN)
	_check_playable_cards()


func _play_room_sound(room_card: CardData) -> void:
	match room_card.room_type:
		CardData.RoomType.TRAP:
			Soundlibrary.play_sfx(Soundlibrary.SFX_TRAP_ROOM)
		CardData.RoomType.ENEMIES:
			Soundlibrary.play_sfx(Soundlibrary.SFX_ENEMY_ROOM)


func _start_player_turn() -> void:
	cards_played_this_turn = 0
	# Refill to the base hand size, then add any bonus draws on top (max 8 cards).
	var wanted := maxi(CardHand.BASE_HAND_SIZE - card_hand.get_hand_size(), 0) + pending_end_turn_draw
	var hand_before := card_hand.get_hand_size()
	card_hand.refill_hand(CardHand.BASE_HAND_SIZE)
	if pending_end_turn_draw > 0:
		draw_cards(pending_end_turn_draw)
		pending_end_turn_draw = 0
	# Draw and discard piles both empty: say so instead of failing silently
	var drawn := card_hand.get_hand_size() - hand_before
	if drawn < wanted and card_hand.get_hand_size() < CardHand.MAX_HAND_SIZE:
		show_floating_message("No cards left to draw", DECK_NOTICE_POSITION, HAND_NOTICE_COLOR)


func get_plays_left() -> int:
	return maxi(cards_per_turn - cards_played_this_turn, 0)


func _open_tutorial() -> void:
	if is_instance_valid(tutorial):
		return
	card_hand.clear_selection()
	# No card zoom or room popups behind the tutorial
	card_hand.set_process(false)
	room_board.set_process(false)
	room_board.clear_hover()
	tutorial = TUTORIAL_SCENE.instantiate()
	tutorial.connect("closed", _on_tutorial_closed)
	add_child(tutorial)


func _on_tutorial_closed() -> void:
	card_hand.set_process(true)
	room_board.set_process(true)


func _end_player_turn() -> void:
	if game_state != GameState.PLAYER_TURN:
		return

	card_hand.clear_selection()
	_set_game_state(GameState.AUTO_RESOLUTION)
	await _resolve_party_adventure()


func _resolve_party_adventure() -> void:
	pending_end_turn_draw = 0
	_place_party_marker(0)
	for room_index in room_board.get_room_count():
		if current_party.get_alive().is_empty():
			break
		await _move_party_marker(room_index)

		var room_card := room_board.get_room_card(room_index)
		if room_card != null:
			_play_room_sound(room_card)
			turn_status_label.text = "Party %d/%d\nRoom %d: %s" % [
				current_party_index + 1,
				party_rosters.size(),
				room_index + 1,
				room_card.card_name
			]
			current_party.resolve_room(room_board.get_room_state(room_index), self)
			_update_party_labels()
		else:
			turn_status_label.text = "Party %d/%d\nCrossing Room %d" % [
				current_party_index + 1,
				party_rosters.size(),
				room_index + 1
			]
		await get_tree().create_timer(RESOLUTION_STEP_DELAY).timeout

	if current_party.get_alive().is_empty():
		_advance_party()
		return

	_set_game_state(GameState.BOSS_FIGHT)
	await _move_party_marker(BOSS_ROOM_INDEX)
	await get_tree().create_timer(RESOLUTION_STEP_DELAY).timeout
	await boss_fight()
	_advance_party()


# The surviving adventurers reach the boss room. Each round the boss hits the
# front adventurer, then every adventurer still standing hits the boss.
# Ends when either side is wiped out.
func boss_fight() -> void:
	var round_number := 1
	while boss_state.is_alive() and not current_party.get_alive().is_empty() and round_number <= MAX_BOSS_ROUNDS:
		var lines: Array[String] = ["Boss Fight - Round %d" % round_number]

		var target := current_party.get_front()
		target.take_damage(boss_state.attack)
		lines.append("Boss hits %s for %d" % [target.data.hero_name, boss_state.attack])

		var party_damage := 0
		for adventurer in current_party.get_alive():
			party_damage += maxi(adventurer.data.attack, 0)
		if party_damage > 0:
			boss_state.take_damage(party_damage)
			lines.append("Party deals %d" % party_damage)

		turn_status_label.text = "\n".join(lines)
		_update_party_labels()
		await get_tree().create_timer(BOSS_ROUND_DELAY).timeout
		round_number += 1


func _advance_party() -> void:
	if not boss_state.is_alive():
		_end_run(false)
		return
	var next_party_index := current_party_index + 1
	if next_party_index >= party_rosters.size():
		_end_run(true)
		return
	_start_party(next_party_index)


func _end_run(won: bool) -> void:
	if game_state == GameState.COMPLETE:
		return
	_set_game_state(GameState.COMPLETE)
	turn_status_label.text = "Every party fell!\nYou win" if won else "The boss was slain\nRun over"
	await get_tree().create_timer(END_OF_RUN_DELAY).timeout
	_return_to_main_menu()


func _return_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://scenes&scripts/menu/main_menu.tscn")
	if error != OK:
		push_error("Could not return to main menu: %s" % error_string(error))


func _set_game_state(next_state: GameState) -> void:
	game_state = next_state
	end_turn_button.disabled = game_state != GameState.PLAYER_TURN
	match game_state:
		GameState.PLAYER_TURN:
			_update_player_turn_status()
			Soundlibrary.play_music(Soundlibrary.MUSIC_CARD_PHASE)
		GameState.AUTO_RESOLUTION:
			Soundlibrary.play_music(Soundlibrary.MUSIC_RAID)
			turn_status_label.text = "Party %d/%d\nResolving Adventure..." % [current_party_index + 1, party_rosters.size()]
		GameState.BOSS_FIGHT:
			turn_status_label.text = "Party %d/%d\nBoss Fight" % [current_party_index + 1, party_rosters.size()]
		GameState.COMPLETE:
			turn_status_label.text = "Run Complete"
			card_hand.clear_selection()


func _update_player_turn_status() -> void:
	turn_status_label.text = "Party %d/%d\nPlayer Turn\nPlays Left: %d/%d" % [
		current_party_index + 1,
		party_rosters.size(),
		get_plays_left(),
		cards_per_turn
	]


func _update_party_labels() -> void:
	# The portraits are rebuilt, so a popup pointing at an old one would be stale
	_hide_hero_popup()
	var members: Array[Adventurer] = []
	if is_instance_valid(current_party):
		members = current_party.adventurers
	_show_current_party(members)
	_refresh_party_marker()

	for slot_index in upcoming_party_lists.size():
		var upcoming_index := current_party_index + slot_index + 1
		var roster: PartyData = party_rosters[upcoming_index] if upcoming_index < party_rosters.size() else null
		_show_upcoming_party(slot_index, roster)


# One row per hero: portrait, name and HP. Dead heroes are greyed out.
func _show_current_party(members: Array[Adventurer]) -> void:
	_clear_children(enemy_party_members)
	enemy_party_list.text = "No Enemies"
	enemy_party_list.visible = members.is_empty()
	for adventurer in members:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)

		var portrait := _make_portrait(adventurer.data, CURRENT_PORTRAIT_SIZE, adventurer)
		var info := Label.new()
		info.text = "%s\n%d/%d HP" % [adventurer.data.hero_name, adventurer.hp, adventurer.data.max_hp]
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		info.add_theme_font_size_override("font_size", 17)
		info.add_theme_color_override("font_color", Color(0.74, 0.71, 0.82, 1))
		if not adventurer.is_alive():
			portrait.modulate = DEAD_TINT
			info.modulate = DEAD_TINT

		row.add_child(portrait)
		row.add_child(info)
		enemy_party_members.add_child(row)


# Party name plus a row of small portraits
func _show_upcoming_party(slot_index: int, roster: PartyData) -> void:
	var members_box := upcoming_party_members[slot_index]
	_clear_children(members_box)
	if roster == null:
		upcoming_party_lists[slot_index].text = "No Party"
		return
	upcoming_party_lists[slot_index].text = roster.party_name
	for adventurer_data in roster.members:
		if adventurer_data != null:
			members_box.add_child(_make_portrait(adventurer_data, UPCOMING_PORTRAIT_SIZE))


# --- Party marker: the surviving heroes walking from room to room ---

# Heroes stand side by side above the room, the front hero on the right (leading).
func _refresh_party_marker() -> void:
	_clear_children(party_marker)
	if not is_instance_valid(current_party):
		return
	var alive := current_party.get_alive()
	var group_width := 32.0 + PARTY_MARKER_STEP * float(maxi(alive.size() - 1, 0))
	for slot in range(alive.size()):
		var adventurer: Adventurer = alive[alive.size() - 1 - slot]
		var sprite := Sprite2D.new()
		sprite.texture = adventurer.data.get_portrait()
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = Vector2(-group_width * 0.5 + PARTY_MARKER_STEP * float(slot), -32.0)
		party_marker.add_child(sprite)


func _party_marker_position(room_index: int) -> Vector2:
	var rect := room_board.get_room_rect(room_index)
	return Vector2(rect.get_center().x, rect.position.y - 4.0)


func _place_party_marker(room_index: int) -> void:
	_refresh_party_marker()
	party_marker.position = _party_marker_position(room_index)
	party_marker.visible = true


func _move_party_marker(room_index: int) -> void:
	var target := _party_marker_position(room_index)
	if party_marker.position.is_equal_approx(target):
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(party_marker, "position", target, PARTY_MARKER_MOVE_TIME)
	await tween.finished


# `adventurer` is the live hero (for current HP), null for upcoming parties
func _make_portrait(data: AdventurerData, portrait_size: float, adventurer: Adventurer = null) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.texture = data.get_portrait()
	portrait.custom_minimum_size = Vector2(portrait_size, portrait_size)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait.mouse_entered.connect(_show_hero_popup.bind(data, adventurer, portrait))
	portrait.mouse_exited.connect(_hide_hero_popup)
	return portrait


# --- Hero popup: hover a portrait to see what that hero does ---

func _build_hero_popup() -> void:
	hero_popup = PanelContainer.new()
	hero_popup.visible = false
	hero_popup.z_index = 55
	hero_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_popup.custom_minimum_size = Vector2(HERO_POPUP_WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.08, 0.15, 0.96)
	style.border_color = Color("#393454")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	hero_popup.add_theme_stylebox_override("panel", style)

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	hero_popup.add_child(content)

	hero_popup_title = Label.new()
	hero_popup_title.add_theme_font_size_override("font_size", 20)
	hero_popup_title.add_theme_color_override("font_color", Color(0.956863, 0.78, 0.58, 1))
	content.add_child(hero_popup_title)

	# Readable font for the explanation, like card descriptions
	hero_popup_body = Label.new()
	hero_popup_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_popup_body.custom_minimum_size = Vector2(HERO_POPUP_WIDTH - 24, 0)
	hero_popup_body.add_theme_font_override("font", ThemeDB.get_default_theme().default_font)
	hero_popup_body.add_theme_font_size_override("font_size", 14)
	hero_popup_body.add_theme_color_override("font_color", Color(0.88, 0.86, 0.95, 1))
	content.add_child(hero_popup_body)
	add_child(hero_popup)


func _show_hero_popup(data: AdventurerData, adventurer: Adventurer, anchor: Control) -> void:
	if hero_popup == null or is_instance_valid(tutorial):
		return
	var class_name_text: String = String(AdventurerData.HeroClass.keys()[data.hero_class]).capitalize()
	var hp_text := "%d/%d" % [adventurer.hp, data.max_hp] if adventurer != null else str(data.max_hp)
	var ability := data.ability_description.strip_edges()
	hero_popup_title.text = data.hero_name
	hero_popup_body.text = "%s  |  HP %s  |  Attack %d\n%s" % [
		class_name_text, hp_text, data.attack,
		ability if ability != "" else "No special ability."
	]
	hero_popup.visible = true
	_place_hero_popup(anchor)
	# Wrapped text only knows its height after layout, so place it again next frame
	_place_hero_popup.call_deferred(anchor)


# To the right of the portrait, kept inside the screen
func _place_hero_popup(anchor: Control) -> void:
	if not is_instance_valid(anchor) or not hero_popup.visible:
		return
	hero_popup.reset_size()
	var anchor_rect := anchor.get_global_rect()
	var popup_size := hero_popup.get_combined_minimum_size()
	var screen := get_viewport_rect().size
	var popup_position := Vector2(anchor_rect.end.x + 8.0, anchor_rect.position.y)
	if popup_position.x + popup_size.x > screen.x - 8.0:
		popup_position.x = anchor_rect.position.x - popup_size.x - 8.0
	popup_position.y = clampf(popup_position.y, 8.0, screen.y - popup_size.y - 8.0)
	hero_popup.global_position = popup_position


func _hide_hero_popup() -> void:
	if hero_popup != null:
		hero_popup.visible = false


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _update_boss_bars() -> void:
	boss_hp_bar.max_value = boss_state.max_hp
	boss_hp_bar.value = boss_state.hp
	boss_hp_label.text = "Boss HP  %d/%d" % [boss_state.hp, boss_state.max_hp]

	boss_shield_bar.max_value = boss_state.max_hp
	boss_shield_bar.value = mini(boss_state.shield, boss_state.max_hp)
	boss_shield_label.text = "Shield  %d" % boss_state.shield


func _clear_room_layout() -> void:
	card_hand.discard_cards(room_board.clear_layout())


func queue_end_turn_draw(amount: int) -> void:
	pending_end_turn_draw += maxi(int(amount), 0)


func set_deck_count(count: int) -> void:
	card_hand.set_deck_count(count)


func set_hand_cards(cards: Array[CardData]) -> void:
	card_hand.set_hand_cards(cards)


func draw_cards(amount: int) -> void:
	card_hand.draw_cards(amount)


func _play_selected_card(room_index: int) -> void:
	if get_plays_left() <= 0:
		turn_status_label.text = "No plays left\nEnd your turn"
		_show_hand_notice("No plays left, end your turn")
		return
	var selected_card := card_hand.get_selected_card()
	var result := room_board.try_play_card(selected_card, room_index, boss_state)
	if not result.is_empty():
		turn_status_label.text = result
		return

	var played_card := card_hand.consume_selected_card()
	if played_card == null:
		return
	if played_card.card_type == CardData.CardType.BUFF:
		card_hand.discard_card(played_card)
	cards_played_this_turn += 1
	_update_player_turn_status()
	_check_playable_cards()


# --- Floating messages ---

# Tells the player when nothing more can be played this turn
func _check_playable_cards() -> void:
	if game_state != GameState.PLAYER_TURN:
		return
	if card_hand.get_hand_size() == 0:
		_show_hand_notice("Out of cards, end your turn")
	elif get_plays_left() <= 0:
		_show_hand_notice("No plays left, end your turn")
	elif not _has_playable_card():
		_show_hand_notice("No playable cards, end your turn")


# Rooms and buffs can always be played; a modifier needs a room of its type
func _has_playable_card() -> bool:
	for card in card_hand.hand_cards:
		if card == null:
			continue
		if card.card_type != CardData.CardType.MODIFIER:
			return true
		for room_index in room_board.get_room_count():
			var room_card := room_board.get_room_card(room_index)
			if room_card != null and room_card.room_type == card.modifier_target_room_type:
				return true
	return false


func _show_hand_notice(text: String) -> void:
	show_floating_message(text, HAND_NOTICE_POSITION, HAND_NOTICE_COLOR)


# Blocked / disarmed messages appear above the party marker
func _on_party_notice(text: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_party_notice_stack = _party_notice_stack + 1 if now - _last_party_notice_time < 0.6 else 0
	_last_party_notice_time = now
	var at := party_marker.position + Vector2(0, -40.0 - 24.0 * _party_notice_stack)
	show_floating_message(text, at, PARTY_NOTICE_COLOR)


# Text that floats up and fades out. `at` is the bottom centre of the text.
func show_floating_message(text: String, at: Vector2, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.z_index = 60
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	label.reset_size()
	label.position = at - Vector2(label.size.x * 0.5, label.size.y)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 30.0, FLOATING_MESSAGE_TIME)
	tween.tween_property(label, "modulate:a", 0.0, FLOATING_MESSAGE_TIME * 0.5).set_delay(FLOATING_MESSAGE_TIME * 0.5)
	tween.chain().tween_callback(label.queue_free)
