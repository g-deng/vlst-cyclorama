class_name Sfx
extends Node
## Every sound in the experience, by name. Drag audio files into these slots in the inspector.
## An empty slot is silent, so the project runs before any sounds are added.
## Use .ogg or .mp3; loops are set to loop automatically.

@export_group("One-shots")
@export var pickup: AudioStream
@export var dock: AudioStream
@export var undock: AudioStream
@export var ring_spin: AudioStream
@export var beam: AudioStream
@export var wave: AudioStream
@export var shatter: AudioStream
@export var heal: AudioStream
@export var dissolve: AudioStream
@export var rematerialize: AudioStream
@export_group("Loops")
## Follows each orb; rises in pitch near the terminal.
@export var orb_hum: AudioStream
## Always on, quietly, inside the room.
@export var room_hum: AudioStream
## Plays from the nearest point on the wall, louder as the wall is about to break.
@export var glass_creak: AudioStream
@export_group("Mix")
@export var volume_db := 0.0
@export var room_hum_db := -18.0
@export var ambient_db := -6.0
@export var ambient_fade := 1.5

var _room_hum: AudioStreamPlayer
var _creak: AudioStreamPlayer3D
var _ambient: AudioStreamPlayer
var _ambient_tween: Tween


func _ready() -> void:
	add_to_group("sfx")
	_room_hum = AudioStreamPlayer.new()
	_room_hum.volume_db = room_hum_db + volume_db
	add_child(_room_hum)
	if room_hum:
		_room_hum.stream = make_loop(room_hum)
		_room_hum.play()
	_creak = AudioStreamPlayer3D.new()
	_creak.unit_size = 3.0
	add_child(_creak)
	if glass_creak:
		_creak.stream = make_loop(glass_creak)
	_ambient = AudioStreamPlayer.new()
	add_child(_ambient)


## Plays the named one-shot. `at` may be a Vector3, a Node3D (sound follows it) or null (non-positional).
func play(sound: StringName, at: Variant = null, volume := 0.0, pitch := 1.0) -> void:
	var stream := get(sound) as AudioStream
	if stream == null:
		return
	var p: Node
	if at is Node3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.volume_db = volume + volume_db
		p3.pitch_scale = pitch
		p3.stream = stream
		(at as Node3D).add_child(p3)
		p = p3
		p3.play()
	elif at is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.volume_db = volume + volume_db
		p3.pitch_scale = pitch
		p3.stream = stream
		add_child(p3)
		p3.global_position = at
		p = p3
		p3.play()
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume + volume_db
		p2.pitch_scale = pitch
		p2.stream = stream
		add_child(p2)
		p = p2
		p2.play()
	p.finished.connect(p.queue_free)


## Creak loop: `level` 0..1 sets volume and pitch, `at` is the nearest wall point.
func set_creak(level: float, at: Vector3) -> void:
	if _creak.stream == null:
		return
	if level < 0.02:
		if _creak.playing:
			_creak.stop()
		return
	_creak.global_position = at
	_creak.volume_db = linear_to_db(level) + volume_db
	_creak.pitch_scale = 0.8 + 0.5 * level
	if not _creak.playing:
		_creak.play()


## Crossfades the scene ambience to `stream` (null = silence).
func set_ambient(stream: AudioStream) -> void:
	if _ambient_tween:
		_ambient_tween.kill()
	if stream == null and not _ambient.playing:
		return
	_ambient_tween = create_tween()
	if _ambient.playing:
		_ambient_tween.tween_property(_ambient, "volume_db", -60.0, ambient_fade * 0.5)
		_ambient_tween.tween_callback(_ambient.stop)
	if stream:
		_ambient_tween.tween_callback(func():
			_ambient.stream = make_loop(stream)
			_ambient.volume_db = -60.0
			_ambient.play())
		_ambient_tween.tween_property(_ambient, "volume_db", ambient_db + volume_db, ambient_fade)


## Returns `stream` set to loop (MP3 and Ogg Vorbis).
func make_loop(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = true
	return stream
