extends Node2D

@export var note_scene: PackedScene
@onready var conductor: Node = $AudioStreamPlayer/Conductor
@onready var receptor_nodes: Array[Node2D] = [
	$Receptors/A,
	$Receptors/W,
	$Receptors/S,
	$Receptors/D,
]

# Match these to your exact Input Map action names
const LANE_ACTIONS: Array[String] = ["lane_0", "lane_1", "lane_2", "lane_3"]
const TRAVEL_TIME: float = 1.2

var lane_x: Array[float] = []
var hit_y: float = 588.0

var chart: Array[Dictionary] = [
	{"time": 2.0, "lane": 0},
	{"time": 2.5, "lane": 1},
	{"time": 3.0, "lane": 2},
	{"time": 3.5, "lane": 3},
	{"time": 4.0, "lane": 0},
	{"time": 4.25, "lane": 2},
	{"time": 4.5, "lane": 1},
	{"time": 4.75, "lane": 3},
]

var next_note_index: int = 0
var active_notes: Array[Node2D] = []
var score: int = 0
var combo: int = 0

func _ready() -> void:
	for receptor in receptor_nodes:
		lane_x.append(receptor.global_position.x)
	hit_y = receptor_nodes[0].global_position.y
	conductor.start_song()

func _process(_delta: float) -> void:
	var song_pos: float = conductor.song_position

	while next_note_index < chart.size() and chart[next_note_index]["time"] - TRAVEL_TIME <= song_pos:
		var data: Dictionary = chart[next_note_index]
		var note: Node2D = note_scene.instantiate()
		note.target_time = data["time"]
		note.lane = data["lane"]
		note.hit_y = hit_y
		note.travel_time = TRAVEL_TIME
		note.position = Vector2(lane_x[note.lane], -50.0)
		add_child(note)
		active_notes.append(note)
		next_note_index += 1

	for i in range(active_notes.size() - 1, -1, -1):
		var note: Node2D = active_notes[i]
		note.update_position(song_pos)
		if song_pos - note.target_time > 0.16:
			_register_miss(note, i)

func _unhandled_input(event: InputEvent) -> void:
	for lane in range(4):
		if event.is_action_pressed(LANE_ACTIONS[lane]):
			_pulse_receptor(lane)
			_try_hit_lane(lane)

func _pulse_receptor(lane: int) -> void:
	var rec: Node2D = receptor_nodes[lane]
	var tween: Tween = create_tween()
	rec.scale = Vector2(1.2, 1.2)
	tween.tween_property(rec, "scale", Vector2.ONE, 0.08)

func _try_hit_lane(lane: int) -> void:
	var song_pos: float = conductor.song_position
	for i in range(active_notes.size()):
		var note: Node2D = active_notes[i]
		if note.lane == lane:
			var diff: float = absf(song_pos - note.target_time)
			if diff <= 0.15:
				var rating: String = "PERFECT" if diff <= 0.06 else "GOOD"
				score += 300 if rating == "PERFECT" else 100
				combo += 1
				print("%s! Combo: %d | Score: %d" % [rating, combo, score])
				note.queue_free()
				active_notes.remove_at(i)
				return

func _register_miss(note: Node2D, index: int) -> void:
	combo = 0
	print("MISS! Combo reset")
	note.queue_free()
	active_notes.remove_at(index)
