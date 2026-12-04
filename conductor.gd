extends Node

@export var bpm: float = 120.0
@export var song_offset: float = 0.0
@onready var music_player: AudioStreamPlayer = get_parent()

var song_position: float = 0.0
var current_beat: float = 0.0
var _using_fallback_clock: bool = false
var _start_ticks_ms: int = 0

func start_song() -> void:
	if music_player != null and music_player.stream != null:
		_using_fallback_clock = false
		music_player.play()
	else:
		_using_fallback_clock = true
		_start_ticks_ms = Time.get_ticks_msec()

func _process(_delta: float) -> void:
	if _using_fallback_clock:
		song_position = ((Time.get_ticks_msec() - _start_ticks_ms) / 1000.0) + song_offset
	elif music_player != null and music_player.playing:
		song_position = (
			music_player.get_playback_position()
			+ AudioServer.get_time_since_last_mix()
			- AudioServer.get_output_latency()
			+ song_offset
		)
	current_beat = song_position / (60.0 / bpm)
