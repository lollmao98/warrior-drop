extends Node2D

@export var note_scene: PackedScene
@export var auto_generate_chart: bool = true
@export var song_bpm: float = 130.0
@export var beats_per_note: float = 1.0 # 1.0 = every beat, 0.5 = twice per beat, 2.0 = every 2 beats

# Tighter timing windows (less forgiving)
@export var hit_window: float = 0.22
@export var perfect_window: float = 0.05
@export var good_window: float = 0.12

@onready var music_player: AudioStreamPlayer = $AudioStreamPlayer
@onready var conductor: Node = $AudioStreamPlayer/Conductor
@onready var line_node: CanvasItem = $Line
@onready var receptor_nodes: Array[Node2D] = [
	$Receptors/A,
	$Receptors/W,
	$Receptors/S,
	$Receptors/D,
]

# 0 = A (left), 1 = W (up), 2 = S (down), 3 = D (right)
const LANE_ACTIONS: Array[String] = ["left", "up", "down", "right"]
const TRAVEL_TIME: float = 1.2

const COLOR_GOLD := Color(1.0, 0.84, 0.0, 1.0)
const COLOR_BLUE := Color(0.2, 0.65, 1.0, 1.0)
const COLOR_DARK_BLUE := Color(0.05, 0.16, 0.55, 1.0)
const COLOR_RED := Color(1.0, 0.15, 0.15, 1.0)

var lane_x: Array[float] = []
var hit_y: float = 588.0

var chart: Array[Dictionary] = []
var next_note_index: int = 0
var active_notes: Array[Node2D] = []
var score: int = 0
var combo: int = 0
var _fallback_time: float = 0.0
var _song_started: bool = false

func _ready() -> void:
	lane_x.clear()
	for receptor in receptor_nodes:
		if receptor != null and is_instance_valid(receptor):
			lane_x.append(receptor.global_position.x)
		else:
			push_warning("Missing one of the receptor nodes under $Receptors.")

	if receptor_nodes.size() > 0 and receptor_nodes[0] != null and is_instance_valid(receptor_nodes[0]):
		hit_y = receptor_nodes[0].global_position.y

	if line_node != null and is_instance_valid(line_node):
		line_node.modulate = Color.WHITE

	if note_scene == null:
		push_error("Note Scene is not assigned in the Inspector on Main!")

	if auto_generate_chart:
		_generate_beat_chart()

	print("Chart generated with %d notes. Lane X: %s" % [chart.size(), str(lane_x)])
	_start_audio_and_clock()

func _start_audio_and_clock() -> void:
	_fallback_time = 0.0
	_song_started = true

	if conductor != null and is_instance_valid(conductor):
		if "bpm" in conductor:
			conductor.bpm = song_bpm
		if conductor.has_method("start_song"):
			conductor.start_song()

	if music_player != null and is_instance_valid(music_player) and music_player.stream != null:
		if not music_player.playing:
			music_player.play()

func _get_song_time(delta: float) -> float:
	if music_player != null and is_instance_valid(music_player) and music_player.stream != null and music_player.playing:
		var pos: float = music_player.get_playback_position() + AudioServer.get_time_since_last_mix()
		if conductor != null and is_instance_valid(conductor) and "song_position" in conductor:
			conductor.song_position = pos
		return pos

	if _song_started:
		_fallback_time += maxf(delta, 0.0)
		if conductor != null and is_instance_valid(conductor) and "song_position" in conductor:
			conductor.song_position = _fallback_time
		return _fallback_time

	return 0.0

func _generate_beat_chart() -> void:
	chart.clear()
	next_note_index = 0

	var beat_sec: float = 60.0 / maxf(song_bpm, 1.0)
	var step_sec: float = beat_sec * maxf(beats_per_note, 0.25)

	var duration: float = 90.0
	if music_player != null and is_instance_valid(music_player) and music_player.stream != null:
		var stream_len: float = music_player.stream.get_length()
		if stream_len > 2.5:
			duration = stream_len

	var start_beat: int = maxi(1, ceili(2.0 / step_sec))
	var t: float = start_beat * step_sec

	var pattern: Array[int] = [0, 1, 2, 3, 2, 1, 0, 2, 3, 1, 2, 0]
	var idx: int = 0

	while t < duration - 0.5:
		chart.append({
			"time": snappedf(t, 0.001),
			"lane": pattern[idx % pattern.size()]
		})
		idx += 1
		t += step_sec

func _process(delta: float) -> void:
	if note_scene == null or lane_x.is_empty():
		return

	var song_pos: float = _get_song_time(delta)

	while next_note_index < chart.size() and float(chart[next_note_index]["time"]) - TRAVEL_TIME <= song_pos:
		var data: Dictionary = chart[next_note_index]
		next_note_index += 1

		var lane: int = int(data["lane"])
		if lane < 0 or lane >= lane_x.size():
			continue

		var inst := note_scene.instantiate()
		if not (inst is Node2D):
			if inst != null:
				inst.queue_free()
			push_error("note_scene root must be a Node2D!")
			continue

		var note: Node2D = inst
		if "lane" in note:
			note.lane = lane
		if "target_time" in note:
			note.target_time = float(data["time"])
		if "start_y" in note:
			note.start_y = -50.0
		if "hit_y" in note:
			note.hit_y = hit_y
		if "travel_time" in note:
			note.travel_time = TRAVEL_TIME

		note.position = Vector2(lane_x[lane], -50.0)
		add_child(note)
		active_notes.append(note)

	for i in range(active_notes.size() - 1, -1, -1):
		var note: Node2D = active_notes[i]
		if not is_instance_valid(note):
			active_notes.remove_at(i)
			continue

		if note.has_method("update_position"):
			note.update_position(song_pos)

		var target_t: float = float(note.target_time) if "target_time" in note else 0.0
		if song_pos - target_t > hit_window:
			combo = 0
			_set_line_color(COLOR_RED)
			var n_lane: int = int(note.lane) if "lane" in note else -1
			print("MISS! Lane %d | Combo reset" % n_lane)
			active_notes.remove_at(i)
			note.queue_free()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	for lane in range(LANE_ACTIONS.size()):
		if event.is_action_pressed(LANE_ACTIONS[lane]):
			_hit_closest_note(lane)
			return

func _hit_closest_note(lane: int) -> void:
	var song_pos: float = _get_song_time(0.0)
	var best_idx: int = -1
	var best_diff: float = INF

	for i in range(active_notes.size()):
		var note: Node2D = active_notes[i]
		if not is_instance_valid(note):
			continue
		var n_lane: int = int(note.lane) if "lane" in note else -1
		var target_t: float = float(note.target_time) if "target_time" in note else 0.0
		if n_lane == lane:
			var diff: float = absf(song_pos - target_t)
			if diff <= hit_window and diff < best_diff:
				best_diff = diff
				best_idx = i

	if best_idx != -1:
		var hit_note: Node2D = active_notes[best_idx]
		active_notes.remove_at(best_idx)
		if is_instance_valid(hit_note):
			hit_note.queue_free()

		var rating: String
		var line_color: Color
		if best_diff <= perfect_window:
			rating = "PERFECT"
			line_color = COLOR_GOLD
			score += 300
		elif best_diff <= good_window:
			rating = "GOOD"
			line_color = COLOR_BLUE
			score += 150
		else:
			rating = "OK"
			line_color = COLOR_DARK_BLUE
			score += 50

		combo += 1
		_set_line_color(line_color)
		print("%s! Lane %d (diff: %.3fs) | Combo: %d | Score: %d" % [rating, lane, best_diff, combo, score])
	else:
		combo = 0
		_set_line_color(COLOR_RED)
		print("MISS! Pressed Lane %d outside window" % lane)

func _set_line_color(color: Color) -> void:
	if line_node != null and is_instance_valid(line_node):
		line_node.modulate = color
