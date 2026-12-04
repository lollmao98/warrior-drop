extends Node2D

var target_time: float = 0.0
var lane: int = 0
var start_y: float = -50.0
var hit_y: float = 588.0
var travel_time: float = 1.2

func update_position(song_pos: float) -> void:
	var progress: float = 1.0 - ((target_time - song_pos) / travel_time)
	position.y = lerpf(start_y, hit_y, progress)
