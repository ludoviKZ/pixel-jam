extends Node
## Autoload "Soundlibrary": every sound in the game and helpers to play them.
## Music goes through AudioMaster, which blends between tracks.
## Sound effects get a one-shot player on the "sound effect" bus.

const SFX_BUS: StringName = &"sound effect"

const MUSIC_CARD_PHASE: AudioStream = preload("res://assets/music&sounds/scelta-carte-SOFT.mp3")
const MUSIC_RAID: AudioStream = preload("res://assets/music&sounds/battle-theme-RECENTE.mp3")

const SFX_TRANSITION: AudioStream = preload("res://assets/music&sounds/Transition.mp3")
const SFX_TRAP_ROOM: AudioStream = preload("res://assets/music&sounds/fire_3.wav")
const SFX_ENEMY_ROOM: AudioStream = preload("res://assets/music&sounds/hurt_3.wav")
const SFX_HERO_DIES: AudioStream = preload("res://assets/music&sounds/harsh_destruction.wav")


func _ready() -> void:
	# The card music isn't imported as a loop, so loop it here
	var card_music := MUSIC_CARD_PHASE as AudioStreamMP3
	if card_music:
		card_music.loop = true


## Switches the music. Does nothing if that track is already playing.
func play_music(stream: AudioStream) -> void:
	var current: AudioStreamPlayer = AudioMaster.music_stream_player
	if is_instance_valid(current) and current.stream == stream and current.playing:
		return
	AudioMaster.play_stream(stream)


func stop_music() -> void:
	AudioMaster.stop()


## Plays a sound effect once. Several can overlap.
func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = SFX_BUS
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
